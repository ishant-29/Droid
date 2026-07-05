import 'package:flutter/material.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_palette.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'transfer_provider.dart';
import 'clipboard_history_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../../core/utils/logger.dart';

const String _tag = 'ClipboardSync';
const String _sendActionId = 'send_clipboard_action';
const int _persistentNotifId = 1000;

final flutterLocalNotificationsPluginProvider =
    Provider<FlutterLocalNotificationsPlugin>((ref) {
      return FlutterLocalNotificationsPlugin();
    });

class ClipboardSyncController extends StateNotifier<void>
    with WidgetsBindingObserver {
  final Ref _ref;
  final FlutterLocalNotificationsPlugin _notifications;

  Timer? _pollTimer;
  StreamSubscription? _clipboardSub;
  String _lastClipboardText = '';
  bool _notificationsInitialized = false;

  ClipboardSyncController(this._ref, this._notifications) : super(null) {
    WidgetsBinding.instance.addObserver(this);
    _initNotifications();
    _listenToSettings();
  }

  Future<void> _initNotifications() async {
    if (_notificationsInitialized) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _notificationsInitialized = true;
      return;
    }
    try {
      const AndroidInitializationSettings initAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const InitializationSettings initSettings = InitializationSettings(
        android: initAndroid,
      );
      await _notifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (details) {
          if (details.actionId == _sendActionId) {
            _pushClipboardNow();
            return;
          }
          final text = details.payload;
          if (text != null && text.isNotEmpty) {
            Clipboard.setData(ClipboardData(text: text));
            Logger.info(_tag, 'Notification action: copied text to clipboard');
          }
        },
      );
      if (Platform.isAndroid) {
        await _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      _notificationsInitialized = true;
    } catch (e, st) {
      Logger.error(_tag, 'Failed to initialize notifications', e, st);
    }
  }

  void _listenToSettings() {
    _ref.listen<bool>(settingsProvider.select((s) => s.clipboardSyncEnabled), (
      prev,
      next,
    ) {
      if (next) {
        _startSync();
      } else {
        _stopSync();
      }
    }, fireImmediately: true);
  }

  void _startSync() {
    _clipboardSub?.cancel();
    _clipboardSub = _ref
        .read(transferRepositoryProvider)
        .clipboardEvents
        .listen((event) {
          _handleIncomingClipboard(event.content, event.sessionId);
        });
    _startPolling();
    _showPersistentNotification();
    Logger.info(_tag, 'Clipboard sync started');
  }

  void _stopSync() {
    _clipboardSub?.cancel();
    _clipboardSub = null;
    _stopPolling();
    _cancelPersistentNotification();
    Logger.info(_tag, 'Clipboard sync stopped');
  }

  Future<void> _showPersistentNotification() async {
    if (!Platform.isAndroid) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (!_notificationsInitialized) await _initNotifications();
    try {
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'clipboard_sync_persistent',
            'Clipboard Sync',
            channelDescription: 'Quick action to push your clipboard to peers',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            showWhen: false,
            onlyAlertOnce: true,
            actions: <AndroidNotificationAction>[
              AndroidNotificationAction(
                _sendActionId,
                'Send clipboard now',
                showsUserInterface: true,
              ),
            ],
          );
      await _notifications.show(
        id: _persistentNotifId,
        title: 'Clipboard sync active',
        body: 'Tap "Send clipboard now" to push your latest copy',
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (e, st) {
      Logger.error(_tag, 'Failed to show persistent notification', e, st);
    }
  }

  Future<void> _cancelPersistentNotification() async {
    if (!Platform.isAndroid) return;
    try {
      await _notifications.cancel(id: _persistentNotifId);
    } catch (_) {}
  }

  Future<void> _pushClipboardNow() async {
    for (final delayMs in const [0, 300, 800]) {
      if (delayMs > 0) {
        await Future.delayed(Duration(milliseconds: delayMs));
      }
      try {
        final data = await Clipboard.getData(Clipboard.kTextPlain);
        final text = data?.text ?? '';
        if (text.isNotEmpty) {
          _lastClipboardText = text;
          _broadcastClipboard(text);
          Logger.info(_tag, 'Send-clipboard-now pushed (${text.length} chars)');
          return;
        }
      } catch (_) {}
    }
    Logger.warning(_tag, 'Send-clipboard-now: clipboard empty or unreadable');
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      _pollLocalClipboard();
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _pollLocalClipboard() async {
    final settings = _ref.read(settingsProvider);
    if (!settings.clipboardSyncEnabled) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (text.isNotEmpty && text != _lastClipboardText) {
        Logger.info(_tag, 'Local clipboard changed (${text.length} chars)');
        _lastClipboardText = text;
        _broadcastClipboard(text);
      }
    } catch (_) {}
  }

  static const _aliveStatuses = {
    'accepted',
    'transferring',
    'completed',
    'failed',
    'cancelled',
  };

  void _broadcastClipboard(String text) {
    final sessions = _ref.read(transferProvider);
    final activeSessions = sessions
        .where((s) => _aliveStatuses.contains(s.status))
        .toList();
    for (final s in activeSessions) {
      _ref
          .read(transferRepositoryProvider)
          .sendClipboard(sessionId: s.id, content: text);
    }
    Logger.info(
      _tag,
      'Broadcasted clipboard to ${activeSessions.length} peer(s)',
    );
  }

  Future<void> _handleIncomingClipboard(
    String content,
    String sessionId,
  ) async {
    final settings = _ref.read(settingsProvider);
    if (!settings.clipboardSyncEnabled) {
      Logger.info(_tag, 'Incoming clipboard ignored — sync disabled');
      return;
    }

    _lastClipboardText = content;

    // Log every received clip so the user can recover it later from the
    // clipboard-history screen, regardless of how it's surfaced below.
    _ref.read(clipboardHistoryProvider.notifier).add(content);

    final autoApply = settings.clipboardAutoApply;
    final isDesktop = !Platform.isAndroid && !Platform.isIOS;
    final isForeground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

    Logger.info(
      _tag,
      'Incoming clipboard from $sessionId (${content.length} chars) '
      'autoApply=$autoApply desktop=$isDesktop fg=$isForeground',
    );

    if (autoApply && (isDesktop || isForeground)) {
      await Clipboard.setData(ClipboardData(text: content));
      _showLocalToast('Clipboard updated');
      return;
    }

    if (isDesktop || isForeground) {
      _showApplyPrompt(content);
    } else {
      await _postPasteNotification(content);
    }
  }

  void _showApplyPrompt(String content) {
    final navContext = AppRouter.rootNavigatorKey.currentContext;
    if (navContext == null) {
      Logger.warning(_tag, 'No nav context to show clipboard prompt');
      return;
    }
    final p = navContext.palette;
    final preview = content.length > 40
        ? '${content.substring(0, 40)}…'
        : content;
    ScaffoldMessenger.of(navContext).showSnackBar(
      SnackBar(
        backgroundColor: p.canvasRaised,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.glassStroke),
        ),
        content: Text(
          'Clipboard received: $preview',
          style: TextStyle(color: p.textStrong),
        ),
        action: SnackBarAction(
          label: 'Copy',
          textColor: p.cyan,
          onPressed: () {
            Clipboard.setData(ClipboardData(text: content));
            Logger.info(_tag, 'User applied received clipboard');
          },
        ),
      ),
    );
  }

  void _showLocalToast(String message) {
    final navContext = AppRouter.rootNavigatorKey.currentContext;
    if (navContext != null) {
      final p = navContext.palette;
      ScaffoldMessenger.of(navContext).showSnackBar(
        SnackBar(
          backgroundColor: p.canvasRaised,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: p.glassStroke),
          ),
          content: Text(message, style: TextStyle(color: p.textStrong)),
        ),
      );
    }
  }

  Future<void> _postPasteNotification(String content) async {
    try {
      final preview = content.length > 30
          ? '${content.substring(0, 30)}…'
          : content;
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            'clipboard_sync_channel',
            'Clipboard Sync',
            channelDescription: 'Notifications for received clipboards',
            importance: Importance.high,
            priority: Priority.high,
            showWhen: true,
            actions: <AndroidNotificationAction>[
              AndroidNotificationAction(
                'copy_action',
                'Copy',
                showsUserInterface: true,
              ),
            ],
          );
      await _notifications.show(
        id: 999,
        title: 'Paste sync',
        body: preview,
        notificationDetails: const NotificationDetails(android: androidDetails),
        payload: content,
      );
    } catch (e, st) {
      Logger.error(_tag, 'Failed to show notification', e, st);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollLocalClipboard();
      Future.delayed(const Duration(milliseconds: 300), _pollLocalClipboard);
      Future.delayed(const Duration(milliseconds: 800), _pollLocalClipboard);
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopSync();
    super.dispose();
  }
}

final clipboardSyncControllerProvider =
    StateNotifierProvider<ClipboardSyncController, void>((ref) {
      final notifications = ref.watch(flutterLocalNotificationsPluginProvider);
      return ClipboardSyncController(ref, notifications);
    });
