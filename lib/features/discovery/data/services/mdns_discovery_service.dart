import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:multicast_dns/multicast_dns.dart';
import '../../domain/services/discovery_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/utils/multicast_lock.dart';

const String _tag = 'MDnsDiscovery';

class MDnsDiscoveryService implements DiscoveryService {
  MDnsClient? _client;
  RawDatagramSocket? _responderSocket;
  RawDatagramSocket? _senderSocket;
  StreamController<DiscoveredService>? _controller;
  StreamSubscription<PtrResourceRecord>? _ptrSubscription;
  Timer? _announceTimer;
  Timer? _lookupTimer;
  bool _advertising = false;
  bool _scanning = false;

  String _deviceName = '';
  int _servicePort = 8080;
  String _platform = 'Unknown';
  String _deviceId = '';
  InternetAddress? _localAddress;

  static const String _serviceType = '_droid._tcp.local';
  static const int _mdnsPort = 5353;
  static final InternetAddress _mdnsAddr = InternetAddress('224.0.0.251');
  static final InternetAddress _mdnsAddrV6 = InternetAddress('FF02::FB');

  @override
  bool get isAdvertising => _advertising;

  @override
  bool get isScanning => _scanning;

  @override
  Stream<DiscoveredService> get onServiceDiscovered =>
      (_controller ??= StreamController<DiscoveredService>.broadcast()).stream;

  @override
  Future<void> startAdvertising({
    required String deviceName,
    required int port,
    String platform = 'Unknown',
    String deviceId = '',
  }) async {
    if (_advertising) return;

    _deviceName = deviceName;
    _servicePort = port;
    _platform = platform;
    _deviceId = deviceId;
    _localAddress = await _resolveLocalAddress();

    // Required on Android to receive multicast — without it the responder
    // never sees peers' queries and this device stays undiscoverable.
    await _ensureMulticastLock();

    await _startResponder();
    await _startSender();

    // Announce in a quick burst at startup so a peer that's already scanning
    // discovers us within a second or two, then settle into a steady cadence.
    _sendAnnouncement();
    Timer(const Duration(seconds: 1), _sendAnnouncement);
    Timer(const Duration(seconds: 3), _sendAnnouncement);
    _announceTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      // Self-heal: if no address was available at startup (e.g. Wi-Fi came up
      // late), resolve it now so the responder stops being mute. Resolving the
      // address alone isn't enough — the dedicated sender socket only binds when
      // an address exists, so bring it up here too, or announcements/responses
      // keep falling back to the responder socket that fails to egress Wi-Fi.
      if (_localAddress == null) {
        _localAddress = await _resolveLocalAddress();
        if (_localAddress != null && _senderSocket == null) {
          await _startSender();
          // Rejoin multicast on the now-known interface so inbound queries are
          // reliably delivered (matters on Windows, harmless elsewhere).
          final iface = await _multicastInterfaceFor(_localAddress);
          if (iface != null) {
            try {
              _responderSocket?.joinMulticast(_mdnsAddr, iface);
            } catch (_) {}
          }
          Logger.info(
            _tag,
            'Network address appeared late (${_localAddress?.address}); '
            'sender socket bound, no longer mute',
          );
        }
      }
      _sendAnnouncement();
    });

    _advertising = true;
    Logger.info(
      _tag,
      'mDNS advertising: $_deviceName on $_servicePort, '
      'address ${_localAddress?.address ?? "<none — undiscoverable>"}',
    );
  }

  @override
  Future<void> startScanning() async {
    if (_scanning) return;
    _controller ??= StreamController<DiscoveredService>.broadcast();

    await _ensureMulticastLock();

    try {
      // Inject a socket factory that omits SO_REUSEPORT on Windows, and an
      // interface factory that excludes loopback/link-local interfaces —
      // joining multicast on those fails on Windows (WSAENOPROTOOPT / 10042)
      // and would otherwise abort the whole client start.
      _client = MDnsClient(rawDatagramSocketFactory: _bindMdnsSocket);
      await _client!.start(
        listenAddress: InternetAddress.anyIPv4,
        interfacesFactory: _multicastInterfaces,
      );
    } catch (e, st) {
      Logger.error(_tag, 'Failed to start mDNS client', e, st);
      await _maybeReleaseMulticastLock();
      rethrow;
    }

    // Re-issue the PTR query on a timer rather than relying on a single
    // lookup: a one-shot query only finds peers that respond inside its
    // window, so a phone that starts scanning later (or whose reply is missed)
    // would never appear even though the UI still says "Scanning…".
    _startLookup();
    _lookupTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _startLookup(),
    );

    _scanning = true;
    Logger.info(_tag, 'mDNS scanning started');
  }

  /// Issues a fresh PTR query for the service type. Safe to call repeatedly;
  /// the previous subscription is cancelled first. Discovered devices are
  /// de-duplicated downstream, so re-querying just refreshes/extends results.
  void _startLookup() {
    final client = _client;
    if (client == null) return;
    _ptrSubscription?.cancel();
    _ptrSubscription = client
        .lookup<PtrResourceRecord>(
          ResourceRecordQuery.serverPointer(_serviceType),
          timeout: const Duration(seconds: 5),
        )
        .listen(
          (ptr) => _resolvePtr(ptr),
          onError: (e, st) =>
              Logger.warning(_tag, 'mDNS PTR lookup error', '$e'),
        );
  }

  void _resolvePtr(PtrResourceRecord ptr) {
    if (_client == null) return;

    final client = _client!;
    client
        .lookup<SrvResourceRecord>(
          ResourceRecordQuery.service(ptr.domainName),
          timeout: const Duration(seconds: 5),
        )
        .listen((srv) {
          if (_client != client) return;
          client
              .lookup<TxtResourceRecord>(
                ResourceRecordQuery.text(ptr.domainName),
                timeout: const Duration(seconds: 5),
              )
              .listen((txt) {
                if (_client != client) return;
                final txtMap = _parseTxtRecord(txt.text);
                final name = ptr.domainName
                    .replaceAll('.$_serviceType', '')
                    .replaceAll('.local', '');

                InternetAddress? resolvedAddr;
                int pendingLookups = 2;

                void maybeEmit() {
                  if (--pendingLookups == 0) {
                    _emitService(name, srv, txtMap, resolvedAddr);
                  }
                }

                client
                    .lookup<IPAddressResourceRecord>(
                      ResourceRecordQuery.addressIPv4(srv.target),
                      timeout: const Duration(seconds: 4),
                    )
                    .listen(
                      (ip) {
                        if (_client != client) return;
                        resolvedAddr ??= ip.address;
                        maybeEmit();
                      },
                      onError: (e, st) {
                        maybeEmit();
                      },
                    );

                client
                    .lookup<IPAddressResourceRecord>(
                      ResourceRecordQuery.addressIPv6(srv.target),
                      timeout: const Duration(seconds: 4),
                    )
                    .listen(
                      (ip) {
                        if (_client != client) return;
                        resolvedAddr ??= ip.address;
                        maybeEmit();
                      },
                      onError: (e, st) {
                        maybeEmit();
                      },
                    );
              });
        });
  }

  void _emitService(
    String name,
    SrvResourceRecord srv,
    Map<String, String> txt,
    InternetAddress? address,
  ) {
    _emitDiscovered(name, srv.target, srv.port, txt, address);
  }

  void _emitDiscovered(
    String name,
    String hostname,
    int port,
    Map<String, String> txt,
    InternetAddress? address,
  ) {
    // Skip our own advertisement — otherwise we list ourselves as a peer.
    if (name == _deviceName ||
        (address != null && address.address == _localAddress?.address)) {
      return;
    }

    final service = DiscoveredService(
      name: name,
      hostname: hostname,
      port: port,
      txt: txt,
      address: address,
    );
    _controller?.add(service);
    Logger.info(
      _tag,
      'Discovered service: $name at ${address?.address ?? "unknown"}',
    );
  }

  /// Parses an incoming mDNS *response* (announcement) directly and emits the
  /// discovered peer. This runs on the responder socket so discovery works
  /// even when the OS delivers the multicast to it instead of the
  /// [MDnsClient] socket — the norm on Windows, where a packet on a shared
  /// port goes to a single socket rather than every group member.
  void _handleResponse(Datagram datagram) {
    try {
      final data = datagram.data;
      if (data.length < 12) return;
      final qd = (data[4] << 8) | data[5];
      final an = (data[6] << 8) | data[7];
      if (an == 0) return;

      int offset = 12;
      for (var i = 0; i < qd; i++) {
        offset += _dnsNameLength(data, offset);
        offset += 4; // qtype + qclass
        if (offset > data.length) return;
      }

      String? instance;
      String? target;
      int? port;
      String? ipStr;
      final txt = <String, String>{};

      for (var i = 0; i < an; i++) {
        if (offset + 1 > data.length) break;
        offset += _dnsNameLength(data, offset);
        if (offset + 10 > data.length) break;
        final type = (data[offset] << 8) | data[offset + 1];
        final rdlen = (data[offset + 8] << 8) | data[offset + 9];
        offset += 10;
        if (offset + rdlen > data.length) break;
        final rd = offset;
        switch (type) {
          case 12: // PTR -> instance name
            instance = _readDnsName(data, rd);
            break;
          case 33: // SRV -> port + target host
            if (rdlen >= 7) {
              port = (data[rd + 4] << 8) | data[rd + 5];
              target = _readDnsName(data, rd + 6);
            }
            break;
          case 16: // TXT -> key=value pairs
            int p = rd;
            while (p < rd + rdlen && p < data.length) {
              final len = data[p++];
              if (p + len > data.length) break;
              final s = utf8.decode(
                data.sublist(p, p + len),
                allowMalformed: true,
              );
              final eq = s.indexOf('=');
              if (eq > 0) txt[s.substring(0, eq)] = s.substring(eq + 1);
              p += len;
            }
            break;
          case 1: // A -> IPv4 address
            if (rdlen == 4) {
              ipStr =
                  '${data[rd]}.${data[rd + 1]}.${data[rd + 2]}.${data[rd + 3]}';
            }
            break;
        }
        offset += rdlen;
      }

      // Only our own service; ignore other mDNS chatter on the network.
      final fqdn = instance ?? target ?? '';
      if (!fqdn.contains('_droid') || port == null) return;
      final name = fqdn
          .replaceAll('.$_serviceType', '')
          .replaceAll('.local', '');
      if (name.isEmpty) return;
      ipStr ??= txt['address'];
      final address = ipStr != null ? InternetAddress.tryParse(ipStr) : null;
      _emitDiscovered(name, target ?? '$name.local', port, txt, address);
    } catch (e) {
      Logger.warning(_tag, 'Error parsing mDNS response', '$e');
    }
  }

  Map<String, String> _parseTxtRecord(String txt) {
    final map = <String, String>{};
    for (final line in txt.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final eq = trimmed.indexOf('=');
      if (eq > 0) {
        map[trimmed.substring(0, eq).trim()] = trimmed.substring(eq + 1).trim();
      }
    }
    return map;
  }

  Future<void> _startResponder() async {
    // Prefer IPv4 — it's what peers query on the LAN and what we advertise.
    // Join on the specific local interface so Windows doesn't reject the join.
    final iface = await _multicastInterfaceFor(_localAddress);
    if (await _bindResponder(InternetAddress.anyIPv4, _mdnsAddr, iface)) {
      Logger.info(_tag, 'mDNS responder started on port $_mdnsPort (IPv4)');
      return;
    }
    if (await _bindResponder(InternetAddress.anyIPv6, _mdnsAddrV6, null)) {
      Logger.info(_tag, 'mDNS responder started on port $_mdnsPort (IPv6)');
      return;
    }
    Logger.error(
      _tag,
      'Failed to start mDNS responder (port may be in use)',
      'all bind attempts failed',
    );
  }

  /// Dedicated socket for *sending* announcements/responses, bound to our LAN
  /// address on an ephemeral port. Binding to the interface's own IP forces
  /// multicast egress out that interface deterministically — unlike sending
  /// from the anyIPv4 responder socket, which (sharing port 5353 with the
  /// mDNS client, adb, etc.) was silently failing to reach the wire.
  Future<void> _startSender() async {
    final local = _localAddress;
    if (local == null) return;
    try {
      final socket = await RawDatagramSocket.bind(local, 0, ttl: 255);
      socket.multicastLoopback = true;
      _senderSocket = socket;
      Logger.info(_tag, 'mDNS sender bound to ${local.address}');
    } catch (e) {
      Logger.warning(_tag, 'Failed to bind mDNS sender on ${local.address}', e);
    }
  }

  Future<bool> _bindResponder(
    InternetAddress bindAddress,
    InternetAddress groupAddress,
    NetworkInterface? iface,
  ) async {
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(
        bindAddress,
        _mdnsPort,
        reuseAddress: true,
        reusePort: !Platform.isWindows,
        // Match multicast_dns's client socket: a default TTL of 1 makes our
        // multicast announcements get dropped on some stacks, while the
        // client's queries (ttl 255) get through — the asymmetry we observed.
        ttl: 255,
      );
      if (iface != null) {
        socket.joinMulticast(groupAddress, iface);
      } else {
        socket.joinMulticast(groupAddress);
      }
      socket.listen(_handleQuery);
      _responderSocket = socket;
      return true;
    } catch (e) {
      Logger.warning(
        _tag,
        'mDNS responder bind failed on ${bindAddress.address}',
        e,
      );
      socket?.close();
      return false;
    }
  }

  /// Finds the [NetworkInterface] that owns [addr], so multicast joins can
  /// target a concrete interface (required for reliable joins on Windows).
  Future<NetworkInterface?> _multicastInterfaceFor(
    InternetAddress? addr,
  ) async {
    if (addr == null) return null;
    try {
      final interfaces = await NetworkInterface.list(
        includeLinkLocal: false,
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        if (iface.addresses.any((a) => a.address == addr.address)) {
          return iface;
        }
      }
    } catch (_) {}
    return null;
  }

  void _handleQuery(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _responderSocket;
    if (socket == null) return;

    final datagram = socket.receive();
    if (datagram == null) return;

    final data = datagram.data;
    if (data.length < 12) return;

    final flags = (data[2] << 8) | data[3];
    final isResponse = (flags & 0x8000) != 0;
    if (isResponse) {
      // A peer's announcement — parse it here too, since on Windows the OS may
      // deliver it to this socket rather than the MDnsClient's.
      _handleResponse(datagram);
      return;
    }

    _tryRespondQuery(datagram);
  }

  void _tryRespondQuery(Datagram query) {
    try {
      final data = query.data;
      if (data.length < 12) return;

      final qdcount = (data[4] << 8) | data[5];
      final ancount = (data[6] << 8) | data[7];

      if (ancount != 0) return;
      if (qdcount == 0) return;

      int offset = 12;
      final qname = _readDnsName(data, offset);
      offset += _dnsNameLength(data, offset);

      final qtype = (data[offset] << 8) | data[offset + 1];

      if ((qtype == ResourceRecordType.serverPointer &&
              qname == _serviceType) ||
          (qtype == ResourceRecordType.service &&
              qname.startsWith(_deviceName)) ||
          (qtype == ResourceRecordType.text && qname.startsWith(_deviceName))) {
        _sendResponse(query);
      }
    } catch (e) {
      Logger.warning(_tag, 'Error processing mDNS query', '$e');
    }
  }

  String _readDnsName(List<int> data, int offset) {
    final parts = <String>[];
    int pos = offset;
    while (true) {
      if (pos >= data.length) throw Exception('truncated');
      final len = data[pos];
      if (len == 0) break;
      if ((len & 0xc0) == 0xc0) break;
      pos++;
      if (pos + len > data.length) throw Exception('truncated');
      parts.add(utf8.decode(data.sublist(pos, pos + len)));
      pos += len;
    }
    return parts.join('.');
  }

  int _dnsNameLength(List<int> data, int offset) {
    int pos = offset;
    while (pos < data.length) {
      final len = data[pos];
      if (len == 0) return pos - offset + 1;
      if ((len & 0xc0) == 0xc0) return pos - offset + 2;
      pos += 1 + len;
    }
    return pos - offset;
  }

  void _sendResponse(Datagram query) {
    // Don't advertise if we couldn't resolve a real LAN address — broadcasting
    // a loopback address would make peers try to connect to themselves.
    if (_localAddress == null) return;
    try {
      final packet = _buildResponse();
      final socket = _senderSocket ?? _responderSocket;
      socket?.send(packet, _mdnsAddr, _mdnsPort);
      // Also answer the querier directly. Unicast bypasses any multicast
      // delivery quirks on the asking host and reaches its socket reliably.
      socket?.send(packet, query.address, query.port);
    } catch (e) {
      Logger.warning(_tag, 'Failed to send mDNS response', '$e');
    }
  }

  List<int> _buildResponse() {
    // Callers guard against a null address, so this is always a real LAN IP.
    final rawIp = _localAddress!.rawAddress;
    final hostname = _deviceName.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '-');
    final instanceFqdn = '$_deviceName.$_serviceType';
    final hostFqdn = '$hostname.local';

    final bytes = <int>[];

    bytes.addAll([0, 0]);
    bytes.addAll([0x84, 0x00]);
    bytes.addAll([0, 0]);
    bytes.addAll([0, 4]);
    bytes.addAll([0, 0]);
    bytes.addAll([0, 0]);

    bytes.addAll(_encodeName(_serviceType));
    bytes.addAll([0, 12]);
    bytes.addAll([0x80, 0x01]);
    bytes.addAll([0, 0, 0, 120]);
    final ptrData = _encodeName(instanceFqdn);
    bytes.addAll([(ptrData.length >> 8) & 0xFF, ptrData.length & 0xFF]);
    bytes.addAll(ptrData);

    bytes.addAll(_encodeName(instanceFqdn));
    bytes.addAll([0, 33]);
    bytes.addAll([0x80, 0x01]);
    bytes.addAll([0, 0, 0, 120]);
    final targetData = _encodeName(hostFqdn);
    final srvData = <int>[
      0,
      0,
      0,
      0,
      (_servicePort >> 8) & 0xFF,
      _servicePort & 0xFF,
    ];
    srvData.addAll(targetData);
    bytes.addAll([(srvData.length >> 8) & 0xFF, srvData.length & 0xFF]);
    bytes.addAll(srvData);

    bytes.addAll(_encodeName(instanceFqdn));
    bytes.addAll([0, 16]);
    bytes.addAll([0x80, 0x01]);
    bytes.addAll([0, 0, 0, 120]);
    final txtParts = <int>[];
    final platformStr = 'platform=$_platform';
    final platformEnc = utf8.encode(platformStr);
    txtParts.add(platformEnc.length);
    txtParts.addAll(platformEnc);

    if (_deviceId.isNotEmpty) {
      final idStr = 'id=$_deviceId';
      final idEnc = utf8.encode(idStr);
      txtParts.add(idEnc.length);
      txtParts.addAll(idEnc);
    }
    if (_localAddress != null) {
      final ipStr = 'address=${_localAddress!.address}';
      final ipEnc = utf8.encode(ipStr);
      txtParts.add(ipEnc.length);
      txtParts.addAll(ipEnc);
    }
    bytes.addAll([(txtParts.length >> 8) & 0xFF, txtParts.length & 0xFF]);
    bytes.addAll(txtParts);

    bytes.addAll(_encodeName(hostFqdn));
    bytes.addAll([0, 1]);
    bytes.addAll([0x80, 0x01]);
    bytes.addAll([0, 0, 0, 120]);
    bytes.addAll([0, rawIp.length]);
    bytes.addAll(rawIp);

    return bytes;
  }

  List<int> _encodeName(String name) {
    final parts = name.split('.');
    final bytes = <int>[];
    for (final part in parts) {
      final encoded = utf8.encode(part);
      bytes.add(encoded.length);
      bytes.addAll(encoded);
    }
    bytes.add(0);
    return bytes;
  }

  Future<InternetAddress?> _resolveLocalAddress() async {
    // Advertise the IPv4 LAN address: it's what we emit as an A record and
    // what peers actually connect to. (An IPv6 link-local address can't be
    // packed into an A record and isn't routable for them anyway.) Without a
    // real address the responder stays mute (see _sendResponse), so the device
    // becomes undiscoverable even though it can still discover others.
    try {
      final interfaces = await NetworkInterface.list(
        includeLinkLocal: false,
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      InternetAddress? fallback;
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.address.startsWith('169.254')) continue;
          // Prefer a private-LAN address (Wi-Fi/Ethernet a peer can reach)
          // over anything else that slipped past the link-local filter.
          if (_isPrivateLan(addr.address)) {
            Logger.info(_tag, 'Local address: ${addr.address} (${iface.name})');
            return addr;
          }
          fallback ??= addr;
        }
      }
      if (fallback != null) {
        Logger.info(_tag, 'Local address (fallback): ${fallback.address}');
        return fallback;
      }
      Logger.warning(
        _tag,
        'No routable IPv4 address — responder will be mute',
        'interfaces=${interfaces.length}',
      );
      return null;
    } catch (e, st) {
      Logger.error(_tag, 'Failed to resolve local network address', e, st);
      return null;
    }
  }

  /// True for RFC-1918 private ranges — the LAN addresses peers can reach.
  bool _isPrivateLan(String ip) =>
      ip.startsWith('192.168.') ||
      ip.startsWith('10.') ||
      RegExp(r'^172\.(1[6-9]|2[0-9]|3[01])\.').hasMatch(ip);

  /// Socket factory for [MDnsClient] that omits SO_REUSEPORT on Windows
  /// (unsupported there — requesting it logs a socket error).
  static Future<RawDatagramSocket> _bindMdnsSocket(
    dynamic host,
    int port, {
    bool reuseAddress = true,
    bool reusePort = false,
    int ttl = 255,
  }) {
    return RawDatagramSocket.bind(
      host,
      port,
      reuseAddress: reuseAddress,
      reusePort: Platform.isWindows ? false : reusePort,
      ttl: ttl,
    );
  }

  /// Interface factory for [MDnsClient] that returns only real, routable
  /// interfaces. Joining multicast on loopback/link-local interfaces throws
  /// on Windows (WSAENOPROTOOPT / errno 10042) and aborts client startup.
  ///
  /// When possible it returns just the adapter that owns our advertised
  /// address, so a multicast-join failure on a virtual/VPN adapter (common on
  /// Windows: Hyper-V, VMware, WSL) can't abort the whole client.
  Future<Iterable<NetworkInterface>> _multicastInterfaces(
    InternetAddressType type,
  ) async {
    final interfaces =
        (await NetworkInterface.list(
              includeLinkLocal: false,
              includeLoopback: false,
              type: type,
            ))
            .where(
              (iface) =>
                  iface.addresses.isNotEmpty &&
                  !iface.addresses.first.isLoopback &&
                  !iface.addresses.first.isLinkLocal,
            )
            .toList();

    final local = _localAddress;
    if (local != null) {
      final match = interfaces.where(
        (iface) => iface.addresses.any((a) => a.address == local.address),
      );
      if (match.isNotEmpty) return match;
    }
    return interfaces;
  }

  int _announceLogCount = 0;

  void _sendAnnouncement() {
    // Skip announcing until we have a routable LAN address (see _sendResponse).
    if (_localAddress == null) return;
    try {
      final packet = _buildResponse();
      // Send via the dedicated sender socket (bound to our LAN interface), so
      // the multicast actually egresses Wi-Fi. Falls back to the responder
      // socket only if the sender failed to bind.
      final socket = _senderSocket ?? _responderSocket;
      final sent = socket?.send(packet, _mdnsAddr, _mdnsPort) ?? -1;
      if (_announceLogCount < 4) {
        _announceLogCount++;
        Logger.info(
          _tag,
          'Announcement send -> $sent/${packet.length} bytes via '
          '${_senderSocket != null ? "sender" : "responder"}',
        );
      }
    } catch (e) {
      Logger.warning(_tag, 'Failed to send mDNS announcement', '$e');
    }
  }

  @override
  Future<void> stopAdvertising() async {
    if (!_advertising) return;
    _advertising = false;
    _announceTimer?.cancel();
    _announceTimer = null;
    _responderSocket?.close();
    _responderSocket = null;
    _senderSocket?.close();
    _senderSocket = null;
    await _maybeReleaseMulticastLock();
    Logger.info(_tag, 'mDNS advertising stopped');
  }

  @override
  Future<void> stopScanning() async {
    if (!_scanning) return;
    _scanning = false;
    _lookupTimer?.cancel();
    _lookupTimer = null;
    _ptrSubscription?.cancel();
    _ptrSubscription = null;
    _client?.stop();
    _client = null;
    await _maybeReleaseMulticastLock();
    Logger.info(_tag, 'mDNS scanning stopped');
  }

  /// The multicast lock is shared by advertising (responder) and scanning
  /// (client). Acquire on the first of either; release only once both are off.
  Future<void> _ensureMulticastLock() async {
    if (!_advertising && !_scanning) {
      await MulticastLock.acquire();
    }
  }

  Future<void> _maybeReleaseMulticastLock() async {
    if (!_advertising && !_scanning) {
      await MulticastLock.release();
    }
  }
}
