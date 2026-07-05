import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

// Screens
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/discovery/presentation/screens/devices_screen.dart';
import '../../features/transfer/presentation/screens/transfer_screen.dart';
import '../../features/transfer/presentation/screens/connection_detail_screen.dart';
import '../../features/transfer/presentation/screens/clipboard_history_screen.dart';
import '../../features/transfer/presentation/screens/link_share_screen.dart';
import '../../features/history/presentation/screens/history_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/discovery/domain/entities/device.dart';
import '../utils/motion.dart';

class AppRouter {
  /// Key for the app-level Navigator GoRouter drives. Held statically so a
  /// global dialog (e.g. the incoming-connection popup) can be pushed above
  /// whatever route is currently on screen.
  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>();

  /// Shared page wrapper: a quick fade-through with a subtle rise and scale,
  /// so switching tabs/routes feels layered instead of teleporting. Falls back
  /// to no transition when the OS asks for reduced motion.
  static CustomTransitionPage<void> _page(LocalKey key, Widget child) {
    return CustomTransitionPage<void>(
      key: key,
      child: child,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (Motion.reduced(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Motion.easeOut,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.985, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
  }

  static final GoRouter router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        name: 'home',
        pageBuilder: (context, state) =>
            _page(state.pageKey, const HomeScreen()),
      ),
      GoRoute(
        path: '/devices',
        name: 'devices',
        pageBuilder: (context, state) =>
            _page(state.pageKey, const DevicesScreen()),
      ),
      GoRoute(
        path: '/transfer',
        name: 'transfer',
        pageBuilder: (context, state) {
          final extra = state.extra;
          Device? device;
          List<String>? pendingFiles;
          if (extra is Device) {
            device = extra;
          } else if (extra is Map<String, dynamic>) {
            device = extra['device'] as Device?;
            pendingFiles = (extra['files'] as List?)?.cast<String>();
          }
          return _page(
            state.pageKey,
            TransferScreen(device: device, pendingFiles: pendingFiles),
          );
        },
      ),
      GoRoute(
        path: '/connection/:id',
        name: 'connection',
        pageBuilder: (context, state) => _page(
          state.pageKey,
          ConnectionDetailScreen(sessionId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/clips',
        name: 'clips',
        pageBuilder: (context, state) =>
            _page(state.pageKey, const ClipboardHistoryScreen()),
      ),
      GoRoute(
        path: '/link',
        name: 'link',
        pageBuilder: (context, state) =>
            _page(state.pageKey, const LinkShareScreen()),
      ),
      GoRoute(
        path: '/history',
        name: 'history',
        pageBuilder: (context, state) =>
            _page(state.pageKey, const HistoryScreen()),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        pageBuilder: (context, state) =>
            _page(state.pageKey, const SettingsScreen()),
      ),
    ],
    errorBuilder: (context, state) => const HomeScreen(),
  );
}
