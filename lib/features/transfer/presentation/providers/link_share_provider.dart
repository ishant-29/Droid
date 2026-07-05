import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/link_share_server.dart';
import '../../../../core/utils/logger.dart';

class LinkShareState {
  final bool running;

  /// Full browser URL ('' until running). Empty host means the device has no
  /// routable LAN address — the UI explains instead of showing a dead link.
  final String url;
  final List<String> files;

  const LinkShareState({
    this.running = false,
    this.url = '',
    this.files = const [],
  });
}

class LinkShareNotifier extends StateNotifier<LinkShareState> {
  final LinkShareServer _server;

  LinkShareNotifier(this._server) : super(const LinkShareState());

  Future<void> start(List<String> filePaths) async {
    if (filePaths.isEmpty) return;
    try {
      final port = await _server.start(filePaths);
      final ip = await _localIp();
      state = LinkShareState(
        running: true,
        url: ip.isEmpty ? '' : 'http://$ip:$port',
        files: filePaths,
      );
    } catch (e, st) {
      Logger.error('LinkShare', 'Failed to start link share', e, st);
      await stop();
    }
  }

  Future<void> stop() async {
    await _server.stop();
    if (mounted) state = const LinkShareState();
  }

  Future<String> _localIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLinkLocal: false,
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('169.254')) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return '';
  }

  @override
  void dispose() {
    _server.stop();
    super.dispose();
  }
}

final linkShareProvider =
    StateNotifierProvider<LinkShareNotifier, LinkShareState>((ref) {
      return LinkShareNotifier(LinkShareServer());
    });
