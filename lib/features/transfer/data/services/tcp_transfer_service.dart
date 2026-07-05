import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/services/transfer_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/utils/tls_certificate.dart';

const String _tag = 'TcpTransfer';

/// When true, the sender computes a SHA-256 of each file and puts it in the
/// `file_transfer` header; the receiver hashes the incoming bytes and verifies
/// the match, failing (and deleting the partial) on mismatch. Older peers that
/// omit the field are accepted unverified, so this stays backward-compatible.
const bool _verifyIntegrity = true;

/// When true, this build can resume interrupted transfers: the receiver keeps
/// the partial as a `.part` file and tells the sender (via `file_ready`) what
/// byte offset to resume from. Resume only engages when BOTH peers advertise it
/// in the connect/accepted handshake; otherwise the immediate-stream path runs
/// unchanged, so older peers keep working.
const bool _supportResume = true;
const String _partSuffix = '.part';

/// Captures the single [Digest] emitted by a chunked SHA-256 conversion.
/// (crypto's own `AccumulatorSink` isn't exported by the package, so we supply
/// the minimal `Sink<Digest>` that `startChunkedConversion` needs.)
class _DigestCapture implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

class _PeerConnection {
  final String id;
  final Socket socket;
  String peerName;
  final String peerIp;
  final int peerPort;
  final ConnectionDirection direction;
  ConnectionStatus status;
  bool handshakeDone = false;
  StreamSubscription? subscription;
  Timer? _pendingTimer;
  int _missedPongs = 0;
  DateTime lastActivity;

  final List<int> _recvBuffer = [];
  bool _readingHeader = true;

  // True once both ends have agreed (in the handshake) to support resume.
  bool resumeSupported = false;
  // Completes once the handshake resolves, so a send can wait for agreement on
  // resume capability before streaming. true == accepted, false == rejected.
  Completer<bool>? acceptedCompleter;

  bool sendingFile = false;
  int _sendFileSize = 0;
  int _sendBytes = 0;
  String? _sendFileName;
  Stopwatch? _sendStopwatch;
  StreamSubscription? _sendSub;
  Completer<void>? sendCompleter;
  // Set when a pause/cancel deliberately tears the socket down mid-send, so
  // the addStream failure in sendFile doesn't overwrite the terminal status.
  bool _sendAborted = false;
  // Sender side: completes with the receiver's resume offset when it sends
  // `file_ready`. Non-null only while a send is awaiting readiness.
  Completer<int>? fileReadyCompleter;

  bool receivingFile = false;
  String? _recvFileName;
  int _recvFileSize = 0;
  int _recvBytes = 0;
  IOSink? _fileSink;
  File? _outputFile;
  Stopwatch? _recvStopwatch;
  String _recvRelPath = '';
  String _recvSha = '';
  String _recvFinalPath = '';
  ByteConversionSink? _recvHashInput;
  _DigestCapture? _recvHashOutput;

  // Active receive batch tracking
  int _recvBatchIndex = 0;
  int _recvBatchCount = 0;
  int _recvBatchTotalSize = 0;
  int _recvBatchTotalBytes = 0;

  _PeerConnection({
    required this.id,
    required this.socket,
    required this.peerName,
    required this.peerIp,
    required this.peerPort,
    required this.direction,
    required this.status,
    required this.lastActivity,
  });
}

class TcpTransferService implements TransferService {
  // Can be ServerSocket or SecureServerSocket — they share no common base
  dynamic _server;
  StreamController<ConnectionEvent>? _connectionController;
  StreamController<FileTransferProgress>? _fileController;
  StreamController<ClipboardEvent>? _clipboardController;
  final Map<String, _PeerConnection> _connections = {};
  int _port = 0;
  bool _running = false;
  bool _isSecure = false;
  int _nextId = 0;
  String? _saveDir;
  Timer? _keepaliveTimer;
  String _requiredPin = '';
  String _localDeviceId = '';

  /// deviceId → expected certificate SHA-256 (trust-on-first-use pins).
  /// An outgoing TLS connection to a pinned device that presents a different
  /// certificate is rejected — someone may be impersonating the peer.
  Map<String, String> pinnedCertificates = {};

  /// Fired when an outgoing TLS handshake completes and the peer's deviceId
  /// is known, with the certificate's SHA-256. The provider layer uses it to
  /// pin trusted devices on first contact.
  void Function(String deviceId, String certSha256)? onCertificateSeen;

  @override
  set localDeviceId(String id) => _localDeviceId = id;

  @override
  @override
  Stream<ClipboardEvent> get clipboardEvents =>
      (_clipboardController ??= StreamController<ClipboardEvent>.broadcast())
          .stream;

  @override
  int get port => _port;

  @override
  bool get isRunning => _running;

  @override
  bool get isSecure => _isSecure;

  @override
  String get requiredPin => _requiredPin;

  @override
  set requiredPin(String pin) {
    _requiredPin = pin;
  }

  @override
  set saveDirectory(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    _saveDir = trimmed;
    // Best-effort create so the directory is ready by the time a file arrives.
    Directory(trimmed).create(recursive: true).catchError((Object e) {
      Logger.warning(_tag, 'Could not create save directory $trimmed', '$e');
      return Directory(trimmed);
    });
  }

  @override
  Stream<ConnectionEvent> get connectionEvents =>
      (_connectionController ??= StreamController<ConnectionEvent>.broadcast())
          .stream;

  @override
  Stream<FileTransferProgress> get fileProgress =>
      (_fileController ??= StreamController<FileTransferProgress>.broadcast())
          .stream;

  @override
  Future<void> start({int port = 0}) async {
    if (_running) return;
    try {
      // Try TLS first, fall back to plain TCP
      if (!TlsCertificate.usePlainTcp) {
        try {
          final ctx = await TlsCertificate.createServerContext();
          try {
            _server = await SecureServerSocket.bind(
              InternetAddress.anyIPv6,
              port,
              ctx,
              v6Only: false,
            );
          } catch (_) {
            _server = await SecureServerSocket.bind(
              InternetAddress.anyIPv4,
              port,
              ctx,
            );
          }
        } catch (e) {
          Logger.warning(_tag, 'TLS bind failed, using plain TCP: $e');
          _server = null;
        }
      }

      // Plain TCP fallback
      if (_server == null) {
        try {
          _server = await ServerSocket.bind(InternetAddress.anyIPv6, port);
        } catch (_) {
          _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
        }
        Logger.info(_tag, 'Using plain TCP (no TLS)');
      }

      _port = _server!.port;
      _isSecure = _server is SecureServerSocket;
      _running = true;
      _server!.listen(
        _handleConnection,
        onError: (e, st) {
          Logger.error(_tag, 'Server socket error', e, st);
        },
      );

      await _initSaveDir();
      _startKeepalive();
      Logger.info(_tag, 'Server started on port $_port');
    } catch (e, st) {
      Logger.error(_tag, 'Failed to start server', e, st);
      rethrow;
    }
  }

  Future<void> _initSaveDir() async {
    // Respect a directory already configured from settings; only ensure it
    // exists. Falls through to the default if it can't be created.
    if (_saveDir != null && _saveDir!.isNotEmpty) {
      try {
        await Directory(_saveDir!).create(recursive: true);
        Logger.info(_tag, 'Save directory: $_saveDir');
        return;
      } catch (e, st) {
        Logger.error(
          _tag,
          'Configured save dir unusable, using default',
          e,
          st,
        );
      }
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      _saveDir = '${dir.path}/DROID';
      await Directory(_saveDir!).create(recursive: true);
      Logger.info(_tag, 'Save directory initialized: $_saveDir');
    } catch (e, st) {
      Logger.error(
        _tag,
        'Failed to create app save dir, using system temp',
        e,
        st,
      );
      _saveDir = Directory.systemTemp.path;
    }
  }

  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _checkKeepalive();
    });
  }

  void _checkKeepalive() {
    final toRemove = <String>[];
    for (final entry in _connections.entries) {
      final conn = entry.value;
      if (conn.status == ConnectionStatus.accepted &&
          !conn.sendingFile &&
          !conn.receivingFile) {
        // Tolerate a few unanswered pings (~45s) before declaring the peer
        // dead: a backgrounded phone may throttle Dart timers/network briefly
        // even though its socket is still perfectly alive.
        if (conn._missedPongs >= 3) {
          Logger.warning(
            _tag,
            'Ping timeout for ${conn.id}, closing stale connection',
          );
          _emitConnectionEvent(
            conn.id,
            conn.peerName,
            conn.peerIp,
            conn.peerPort,
            ConnectionStatus.closed,
            conn.direction,
          );
          toRemove.add(entry.key);
        } else {
          conn._missedPongs++;
          try {
            conn.socket.add(utf8.encode('{"type":"ping"}\n'));
            conn.socket.flush();
          } catch (e, st) {
            Logger.error(_tag, 'Failed to send ping to ${conn.id}', e, st);
            toRemove.add(entry.key);
          }
        }
      }
    }
    for (final id in toRemove) {
      final conn = _connections.remove(id);
      if (conn != null) _cleanupConnectionResources(conn);
    }
  }

  @override
  Future<void> stop() async {
    _running = false;
    _isSecure = false;
    _keepaliveTimer?.cancel();
    _keepaliveTimer = null;
    // Iterate a copy: _closeConnection removes from _connections as it goes.
    for (final conn in _connections.values.toList()) {
      await _closeConnection(conn);
    }
    _connections.clear();
    await _server?.close();
    _server = null;
    Logger.info(_tag, 'Server stopped');
  }

  @override
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  }) async {
    final id = 'out_${DateTime.now().millisecondsSinceEpoch}_${_nextId++}';
    await _connectOutbound(
      id,
      peerName,
      peerIp,
      peerPort,
      pin: pin,
      deviceId: deviceId,
    );
    return id;
  }

  Future<void> _connectOutbound(
    String id,
    String peerName,
    String peerIp,
    int peerPort, {
    String pin = '',
    String deviceId = '',
  }) async {
    try {
      // Always attempt TLS first: dialing needs no local certificate, so this
      // must not be gated on TlsCertificate.usePlainTcp (that flag only means
      // *this* device couldn't create a server cert). Otherwise a cert-less
      // phone could never reach a TLS-enabled desktop.
      Socket socket;
      try {
        socket = await SecureSocket.connect(
          peerIp,
          peerPort,
          timeout: const Duration(seconds: 10),
          onBadCertificate: (_) => true,
        );
      } catch (_) {
        // Peer runs plain TCP (or the TLS handshake failed) — fall back.
        socket = await Socket.connect(
          peerIp,
          peerPort,
          timeout: const Duration(seconds: 10),
        );
      }

      final now = DateTime.now();
      final conn = _PeerConnection(
        id: id,
        socket: socket,
        peerName: peerName,
        peerIp: peerIp,
        peerPort: peerPort,
        direction: ConnectionDirection.outgoing,
        status: ConnectionStatus.pending,
        lastActivity: now,
      );
      _connections[id] = conn;
      _setupListener(conn);
      _setupPendingTimeout(conn);

      final json = {
        'type': 'connect',
        'peerName': peerName,
        if (pin.isNotEmpty) 'pin': pin,
        if (deviceId.isNotEmpty) 'deviceId': deviceId,
        if (_supportResume) 'resume': true,
      };
      final connectMsg = '${jsonEncode(json)}\n';
      socket.add(utf8.encode(connectMsg));
      await socket.flush();
      Logger.info(
        _tag,
        'Outbound connection to $peerIp:$peerPort started ($id)',
      );
    } catch (e, st) {
      Logger.error(_tag, 'Connection failed to $peerIp:$peerPort', e, st);
      _connections.remove(id);
      _emitConnectionEvent(
        id,
        peerName,
        peerIp,
        peerPort,
        ConnectionStatus.rejected,
        ConnectionDirection.outgoing,
      );
      rethrow;
    }
  }

  void _handleConnection(Socket socket) {
    final id = 'in_${DateTime.now().millisecondsSinceEpoch}_${_nextId++}';
    final ip = socket.remoteAddress.address;

    final conn = _PeerConnection(
      id: id,
      socket: socket,
      peerName: 'Unknown',
      peerIp: ip,
      peerPort: _port,
      direction: ConnectionDirection.incoming,
      status: ConnectionStatus.pending,
      lastActivity: DateTime.now(),
    );
    _connections[id] = conn;
    _setupListener(conn);
    _setupPendingTimeout(conn);
    Logger.info(_tag, 'Incoming connection from $ip ($id)');
  }

  void _setupListener(_PeerConnection conn) {
    conn.subscription = conn.socket.listen(
      (data) => _onData(conn, data),
      onError: (e, st) {
        Logger.warning(_tag, 'Socket error for ${conn.id}', '$e');
        _onDisconnected(conn);
      },
      onDone: () => _onDisconnected(conn),
    );
  }

  void _setupPendingTimeout(_PeerConnection conn) {
    conn._pendingTimer?.cancel();
    conn._pendingTimer = Timer(const Duration(seconds: 30), () {
      if (conn.status == ConnectionStatus.pending) {
        Logger.warning(_tag, 'Pending connection ${conn.id} timed out');
        _emitConnectionEvent(
          conn.id,
          conn.peerName,
          conn.peerIp,
          conn.peerPort,
          ConnectionStatus.rejected,
          conn.direction,
        );
        _closeConnection(conn);
      }
    });
  }

  void _onData(_PeerConnection conn, List<int> data) {
    conn.lastActivity = DateTime.now();
    if (!conn.handshakeDone) {
      _handleHandshakeData(conn, data);
      return;
    }
    conn._recvBuffer.addAll(data);
    _processBuffer(conn);
  }

  void _handleHandshakeData(_PeerConnection conn, List<int> data) {
    conn._recvBuffer.addAll(data);

    while (conn._recvBuffer.isNotEmpty && !conn.handshakeDone) {
      final nl = conn._recvBuffer.indexOf(10);
      if (nl < 0) return;

      // allowMalformed: a non-LocalShare peer (port scanner, a TLS probe
      // against a plain server, ...) can send arbitrary bytes — decoding
      // must never throw out of the socket callback.
      final line = utf8.decode(
        conn._recvBuffer.sublist(0, nl),
        allowMalformed: true,
      );
      conn._recvBuffer.removeRange(0, nl + 1);

      try {
        final json = jsonDecode(line) as Map<String, dynamic>;
        final type = json['type'] as String?;

        if (type == 'ping') {
          conn.socket.add(utf8.encode('{"type":"pong"}\n'));
          conn.socket.flush();
          continue;
        }
        if (type == 'pong') {
          conn._missedPongs = 0;
          continue;
        }
      } catch (e) {
        // The first real line MUST be valid handshake JSON. Anything else is
        // noise from a non-peer — drop the connection instead of surfacing a
        // phantom "Unknown Device wants to connect" prompt to the user.
        Logger.warning(
          _tag,
          'Invalid JSON during handshake from ${conn.id}; closing',
          '$e',
        );
        if (conn.direction == ConnectionDirection.outgoing) {
          // Resolve the dialer's pending session; incoming probes were never
          // surfaced to the UI, so those just close silently.
          _emitConnectionEvent(
            conn.id,
            conn.peerName,
            conn.peerIp,
            conn.peerPort,
            ConnectionStatus.rejected,
            conn.direction,
          );
        }
        _closeConnection(conn);
        return;
      }

      conn.handshakeDone = true;
      conn._pendingTimer?.cancel();

      if (conn.direction == ConnectionDirection.incoming) {
        String peerId = '';
        try {
          final json = jsonDecode(line) as Map<String, dynamic>;
          conn.peerName = json['peerName'] as String? ?? 'Unknown';
          peerId = json['deviceId'] as String? ?? '';
          final peerPin = json['pin'] as String? ?? '';
          conn.resumeSupported =
              _supportResume && (json['resume'] as bool? ?? false);
          if (_requiredPin.isNotEmpty) {
            // A PIN is configured, so it is authoritative: a match auto-accepts,
            // a mismatch (or an empty PIN from the peer) is rejected and closed.
            // It must never fall through to a manual-accept prompt.
            if (peerPin == _requiredPin) {
              conn.status = ConnectionStatus.accepted;
              final acceptedJson = {
                'type': 'accepted',
                if (_localDeviceId.isNotEmpty) 'deviceId': _localDeviceId,
                if (_supportResume) 'resume': true,
              };
              conn.socket.add(utf8.encode('${jsonEncode(acceptedJson)}\n'));
              conn.socket.flush();
              conn.acceptedCompleter?.complete(true);
              _emitConnectionEvent(
                conn.id,
                conn.peerName,
                conn.peerIp,
                conn.peerPort,
                ConnectionStatus.accepted,
                ConnectionDirection.incoming,
                peerId: peerId,
              );
            } else {
              Logger.warning(
                _tag,
                'Rejecting ${conn.id}: PIN mismatch (a PIN is required)',
              );
              try {
                conn.socket.add(utf8.encode('{"type":"rejected"}\n'));
                conn.socket.flush();
              } catch (_) {}
              conn.acceptedCompleter?.complete(false);
              _emitConnectionEvent(
                conn.id,
                conn.peerName,
                conn.peerIp,
                conn.peerPort,
                ConnectionStatus.rejected,
                ConnectionDirection.incoming,
                peerId: peerId,
              );
              _closeConnection(conn);
            }
            return;
          }
        } catch (e) {
          Logger.warning(
            _tag,
            'Failed to parse peerName/deviceId from handshake',
            '$e',
          );
        }
        _emitConnectionEvent(
          conn.id,
          conn.peerName,
          conn.peerIp,
          conn.peerPort,
          ConnectionStatus.pending,
          ConnectionDirection.incoming,
          peerId: peerId,
        );
      } else {
        try {
          final json = jsonDecode(line) as Map<String, dynamic>;
          final msgType = json['type'] as String?;
          final peerId = json['deviceId'] as String? ?? '';
          if (msgType == 'accepted') {
            // TOFU certificate pinning (dialer side): if this deviceId was
            // pinned to a certificate and the TLS session presents another,
            // treat it as impersonation and bail before any transfer.
            String certFp = '';
            final rawSocket = conn.socket;
            if (rawSocket is SecureSocket) {
              final cert = rawSocket.peerCertificate;
              if (cert != null) {
                certFp = sha256.convert(cert.der).toString();
              }
            }
            if (peerId.isNotEmpty && certFp.isNotEmpty) {
              final pinned = pinnedCertificates[peerId];
              if (pinned != null && pinned != certFp) {
                Logger.error(
                  _tag,
                  'Pinned certificate mismatch for device $peerId — '
                      'rejecting connection',
                  'expected $pinned got $certFp',
                );
                conn.acceptedCompleter?.complete(false);
                _emitConnectionEvent(
                  conn.id,
                  conn.peerName,
                  conn.peerIp,
                  conn.peerPort,
                  ConnectionStatus.rejected,
                  ConnectionDirection.outgoing,
                  peerId: peerId,
                );
                _closeConnection(conn);
                return;
              }
              onCertificateSeen?.call(peerId, certFp);
            }

            conn.status = ConnectionStatus.accepted;
            conn.resumeSupported =
                _supportResume && (json['resume'] as bool? ?? false);
            conn.acceptedCompleter?.complete(true);
            _emitConnectionEvent(
              conn.id,
              conn.peerName,
              conn.peerIp,
              conn.peerPort,
              ConnectionStatus.accepted,
              ConnectionDirection.outgoing,
              peerId: peerId,
            );
          } else {
            conn.acceptedCompleter?.complete(false);
            _emitConnectionEvent(
              conn.id,
              conn.peerName,
              conn.peerIp,
              conn.peerPort,
              ConnectionStatus.rejected,
              ConnectionDirection.outgoing,
            );
            _closeConnection(conn);
            return;
          }
        } catch (e, st) {
          Logger.error(
            _tag,
            'Failed to parse handshake response from ${conn.id}',
            e,
            st,
          );
          _closeConnection(conn);
          return;
        }
      }
    }
    _processBuffer(conn);
  }

  void _processBuffer(_PeerConnection conn) {
    if (!conn.handshakeDone) return;

    while (conn._recvBuffer.isNotEmpty) {
      if (conn._readingHeader) {
        final nl = conn._recvBuffer.indexOf(10);
        if (nl < 0) return;

        final line = utf8.decode(conn._recvBuffer.sublist(0, nl));
        conn._recvBuffer.removeRange(0, nl + 1);

        try {
          final json = jsonDecode(line) as Map<String, dynamic>;
          final type = json['type'] as String?;

          if (type == 'ping') {
            conn.socket.add(utf8.encode('{"type":"pong"}\n'));
            conn.socket.flush();
            continue;
          }
          if (type == 'pong') {
            conn._missedPongs = 0;
            continue;
          }
          if (type == 'file_ready') {
            // Sender side: the receiver told us how many bytes it already has,
            // so we can seek and stream only the remainder.
            final off = (json['offset'] as num?)?.toInt() ?? 0;
            final c = conn.fileReadyCompleter;
            if (c != null && !c.isCompleted) c.complete(off);
            continue;
          }
          if (type == 'file_result') {
            // Sender side: the receiver verified (or rejected) a file we sent.
            // Only failure needs surfacing — it deleted its corrupt copy.
            if (json['ok'] != true) {
              final fname = json['filename'] as String? ?? 'unknown';
              final fsize = (json['filesize'] as num?)?.toInt() ?? 0;
              Logger.error(
                _tag,
                'Receiver rejected $fname (integrity check failed)',
              );
              _emitFileProgress(
                conn.id,
                fname,
                fsize,
                fsize,
                1.0,
                0,
                0,
                'failed',
                fileDirection: ConnectionDirection.outgoing,
                error:
                    'Receiver integrity check failed — file corrupted '
                    'in transit, resend it',
              );
            }
            continue;
          }
          if (type == 'file_transfer') {
            final rawName = json['filename'] as String? ?? 'unknown';
            conn._recvFileName = _sanitizeFilename(rawName);
            conn._recvFileSize = (json['filesize'] as num?)?.toInt() ?? 0;
            conn._recvRelPath = _sanitizeRelativePath(
              json['relativePath'] as String? ?? '',
            );
            conn._recvSha = json['sha256'] as String? ?? '';
            conn._recvBytes = 0;
            conn._recvBatchIndex = (json['batchIndex'] as num?)?.toInt() ?? 0;
            conn._recvBatchCount = (json['batchCount'] as num?)?.toInt() ?? 0;
            conn._recvBatchTotalSize =
                (json['batchTotalSize'] as num?)?.toInt() ?? 0;
            conn._recvBatchTotalBytes =
                (json['batchTotalBytes'] as num?)?.toInt() ?? 0;
            conn._recvStopwatch = Stopwatch()..start();
            conn._readingHeader = false;
            _startFileReceive(conn);
          } else if (type == 'clipboard') {
            final format = json['format'] as String? ?? 'text';
            final content = json['content'] as String? ?? '';
            final origin = json['origin'] as String? ?? '';
            if (format == 'text' && content.isNotEmpty) {
              if (_clipboardController == null) {
                Logger.warning(
                  _tag,
                  'Clipboard frame from ${conn.id} dropped — no listener '
                  '(is clipboard sync enabled on this device?)',
                );
              } else {
                Logger.info(
                  _tag,
                  'Clipboard frame received from ${conn.id} (${content.length} chars)',
                );
                _clipboardController!.add(
                  ClipboardEvent(
                    sessionId: conn.id,
                    content: content,
                    originDeviceId: origin,
                  ),
                );
              }
            }
            continue;
          } else {
            continue;
          }
        } catch (e) {
          Logger.warning(
            _tag,
            'Failed to parse JSON line from ${conn.id}',
            '$e',
          );
          continue;
        }
        continue;
      }

      if (conn.receivingFile &&
          conn._recvBuffer.isNotEmpty &&
          conn._fileSink != null) {
        final remainingBefore = conn._recvFileSize - conn._recvBytes;
        final writeLen =
            remainingBefore > 0 && conn._recvBuffer.length > remainingBefore
            ? remainingBefore
            : conn._recvBuffer.length;
        // Copy out of the shared buffer before handing it to the sink:
        // IOSink.add() writes asynchronously, so clearing/refilling
        // _recvBuffer right after would corrupt or truncate the bytes that
        // actually land on disk. sublist() always returns an independent copy.
        final toWrite = conn._recvBuffer.sublist(0, writeLen);
        final overflow = writeLen < conn._recvBuffer.length
            ? conn._recvBuffer.sublist(writeLen)
            : <int>[];

        conn._fileSink!.add(toWrite);
        conn._recvHashInput?.add(toWrite);
        conn._recvBytes += toWrite.length;
        conn._recvBuffer
          ..clear()
          ..addAll(overflow);

        final elapsed = conn._recvStopwatch!.elapsedMilliseconds / 1000.0;
        final speed = elapsed > 0 ? conn._recvBytes / elapsed : 0.0;
        final progress = conn._recvFileSize > 0
            ? conn._recvBytes / conn._recvFileSize
            : 0.0;
        final remaining = conn._recvFileSize - conn._recvBytes;
        final eta = speed > 0 ? (remaining / speed).round() : 0;

        _emitFileProgress(
          conn.id,
          conn._recvFileName!,
          conn._recvFileSize,
          conn._recvBytes,
          progress,
          speed,
          eta,
          'transferring',
          fileDirection: ConnectionDirection.incoming,
          batchCurrentIndex: conn._recvBatchIndex,
          batchTotalCount: conn._recvBatchCount,
          batchTotalSize: conn._recvBatchTotalSize,
          batchTotalBytesTransferred:
              conn._recvBatchTotalBytes + conn._recvBytes,
        );

        if (conn._recvBytes >= conn._recvFileSize) {
          _completeFileReceive(conn);
        }
        return;
      }
      break;
    }
  }

  /// Resolves the destination directory for the file currently being received,
  /// creating any folder-send subtree under the save directory.
  String _recvDir(_PeerConnection conn) {
    Directory(_saveDir!).createSync(recursive: true);
    final dir = conn._recvRelPath.isEmpty
        ? _saveDir!
        : '${_saveDir!}${Platform.pathSeparator}${conn._recvRelPath}';
    Directory(dir).createSync(recursive: true);
    return dir;
  }

  void _startFileReceive(_PeerConnection conn) {
    if (conn.resumeSupported) {
      _startResumableReceive(conn);
    } else {
      _startFreshReceive(conn);
    }
  }

  /// Legacy / non-resume path: write straight to a unique final filename and
  /// start fresh from byte 0. Used when the peer doesn't support resume.
  void _startFreshReceive(_PeerConnection conn) {
    try {
      final saveDir = _recvDir(conn);
      final filePath = _uniquePath(saveDir, conn._recvFileName!);
      conn._outputFile = File(filePath);
      conn._recvFinalPath = '';
      conn._recvFileName = filePath.split(Platform.pathSeparator).last;
      conn._fileSink = conn._outputFile!.openWrite();
      conn.receivingFile = true;

      // Begin an incremental SHA-256 only when the sender announced a digest.
      if (_verifyIntegrity && conn._recvSha.isNotEmpty) {
        conn._recvHashOutput = _DigestCapture();
        conn._recvHashInput = sha256.startChunkedConversion(
          conn._recvHashOutput!,
        );
      } else {
        conn._recvHashOutput = null;
        conn._recvHashInput = null;
      }
      Logger.info(_tag, 'Receiving file: ${conn._recvFileName} -> $filePath');

      _emitFileProgress(
        conn.id,
        conn._recvFileName!,
        conn._recvFileSize,
        0,
        0.0,
        0,
        0,
        'transferring',
        fileDirection: ConnectionDirection.incoming,
        batchCurrentIndex: conn._recvBatchIndex,
        batchTotalCount: conn._recvBatchCount,
        batchTotalSize: conn._recvBatchTotalSize,
        batchTotalBytesTransferred: conn._recvBatchTotalBytes,
      );

      _processBuffer(conn);
    } catch (e, st) {
      _failReceiveStart(conn, e, st);
    }
  }

  /// Resume path: write to a deterministic `.part` file keyed by the file's
  /// identity, reusing any bytes already on disk from a prior interrupted run.
  /// Replies `file_ready{offset}` so the sender seeks and streams only the rest.
  Future<void> _startResumableReceive(_PeerConnection conn) async {
    try {
      final saveDir = _recvDir(conn);
      final finalName = conn._recvFileName!;
      conn._recvFinalPath = '$saveDir${Platform.pathSeparator}$finalName';
      final partPath =
          '$saveDir${Platform.pathSeparator}${_partName(finalName, conn._recvSha)}';
      final partFile = File(partPath);
      conn._outputFile = partFile;

      int offset = 0;
      if (await partFile.exists()) {
        final len = await partFile.length();
        // A partial longer than the announced size is stale/corrupt — restart.
        offset = (len >= 0 && len <= conn._recvFileSize) ? len : 0;
        if (offset == 0 && len > 0) {
          try {
            await partFile.delete();
          } catch (_) {}
        }
      }

      // Seed the running hash with the bytes already on disk so verification
      // covers the whole file, not just the resumed remainder.
      if (_verifyIntegrity && conn._recvSha.isNotEmpty) {
        conn._recvHashOutput = _DigestCapture();
        conn._recvHashInput = sha256.startChunkedConversion(
          conn._recvHashOutput!,
        );
        if (offset > 0) {
          await for (final chunk in partFile.openRead(0, offset)) {
            conn._recvHashInput!.add(chunk);
          }
        }
      } else {
        conn._recvHashOutput = null;
        conn._recvHashInput = null;
      }

      conn._fileSink = partFile.openWrite(mode: FileMode.writeOnlyAppend);
      conn._recvBytes = offset;
      conn.receivingFile = true;

      // Tell the sender where to resume from.
      _sendLine(conn, {'type': 'file_ready', 'offset': offset});
      Logger.info(
        _tag,
        'Receiving (resumable) $finalName from offset $offset -> $partPath',
      );

      _emitFileProgress(
        conn.id,
        finalName,
        conn._recvFileSize,
        offset,
        conn._recvFileSize > 0 ? offset / conn._recvFileSize : 0.0,
        0,
        0,
        'transferring',
        fileDirection: ConnectionDirection.incoming,
        batchCurrentIndex: conn._recvBatchIndex,
        batchTotalCount: conn._recvBatchCount,
        batchTotalSize: conn._recvBatchTotalSize,
        batchTotalBytesTransferred: conn._recvBatchTotalBytes + offset,
      );

      // Already complete on disk (e.g. a prior run finished the bytes but never
      // verified/renamed): finalize now — the sender will stream 0 bytes.
      if (offset >= conn._recvFileSize) {
        _completeFileReceive(conn);
        return;
      }

      _processBuffer(conn);
    } catch (e, st) {
      _failReceiveStart(conn, e, st);
    }
  }

  void _failReceiveStart(_PeerConnection conn, Object e, StackTrace st) {
    Logger.error(_tag, 'Failed to start file receive for ${conn.id}', e, st);
    conn.receivingFile = false;
    _emitFileProgress(
      conn.id,
      conn._recvFileName ?? 'unknown',
      conn._recvFileSize,
      0,
      0.0,
      0,
      0,
      'failed',
      fileDirection: ConnectionDirection.incoming,
      error: 'Failed to create file: $e',
      batchCurrentIndex: conn._recvBatchIndex,
      batchTotalCount: conn._recvBatchCount,
      batchTotalSize: conn._recvBatchTotalSize,
      batchTotalBytesTransferred: conn._recvBatchTotalBytes,
    );
    _closeConnection(conn);
  }

  void _completeFileReceive(_PeerConnection conn) {
    // Snapshot everything the async finalize needs, then flip receive state
    // SYNCHRONOUSLY before the first await. A socket data event arriving during
    // the flush/close below would otherwise still see receivingFile == true and
    // get written into the just-finished file; flipping first routes those bytes
    // to the next header (the start of the next file in a batch/folder send).
    final sink = conn._fileSink;
    final outputFile = conn._outputFile;
    final finalPath = conn._recvFinalPath;
    final fileName = conn._recvFileName!;
    final fileSize = conn._recvFileSize;
    final batchIndex = conn._recvBatchIndex;
    final batchCount = conn._recvBatchCount;
    final batchTotalSize = conn._recvBatchTotalSize;
    final hashInput = conn._recvHashInput;
    final hashOutput = conn._recvHashOutput;
    final expectedSha = conn._recvSha;

    conn._recvStopwatch?.stop();
    conn._fileSink = null;
    conn._outputFile = null;
    conn._recvHashInput = null;
    conn._recvHashOutput = null;
    conn._recvSha = '';
    conn._recvRelPath = '';
    conn._recvFinalPath = '';
    conn.receivingFile = false;
    conn._readingHeader = true;
    conn._recvBatchTotalBytes += fileSize;
    final batchTotalBytes = conn._recvBatchTotalBytes;

    // Finalize on disk + verify integrity off the critical path.
    _finalizeReceivedFile(
      conn,
      sink: sink,
      outputFile: outputFile,
      finalPath: finalPath,
      fileName: fileName,
      fileSize: fileSize,
      batchIndex: batchIndex,
      batchCount: batchCount,
      batchTotalSize: batchTotalSize,
      batchTotalBytes: batchTotalBytes,
      hashInput: hashInput,
      hashOutput: hashOutput,
      expectedSha: expectedSha,
    );

    // Drain any bytes already buffered past this file — they are the next
    // message's header (back-to-back files in a batch/folder send).
    _processBuffer(conn);
  }

  Future<void> _finalizeReceivedFile(
    _PeerConnection conn, {
    required IOSink? sink,
    required File? outputFile,
    required String finalPath,
    required String fileName,
    required int fileSize,
    required int batchIndex,
    required int batchCount,
    required int batchTotalSize,
    required int batchTotalBytes,
    required ByteConversionSink? hashInput,
    required _DigestCapture? hashOutput,
    required String expectedSha,
  }) async {
    try {
      await sink?.flush();
      await sink?.close();

      // Integrity verification (only when the sender supplied a digest).
      if (expectedSha.isNotEmpty && hashInput != null && hashOutput != null) {
        hashInput.close();
        final actualSha = hashOutput.value!.toString();
        if (actualSha != expectedSha) {
          Logger.error(
            _tag,
            'Integrity check FAILED for $fileName',
            'expected $expectedSha got $actualSha',
          );
          // Delete the bad partial so a retry starts clean rather than
          // resuming on top of corrupt bytes.
          try {
            if (outputFile != null && await outputFile.exists()) {
              await outputFile.delete();
            }
          } catch (_) {}
          // Tell the sender its copy was rejected — otherwise it shows
          // 'completed' and the user never learns the file didn't land.
          _sendLine(conn, {
            'type': 'file_result',
            'ok': false,
            'filename': fileName,
            'filesize': fileSize,
          });
          _emitFileProgress(
            conn.id,
            fileName,
            fileSize,
            fileSize,
            1.0,
            0,
            0,
            'failed',
            fileDirection: ConnectionDirection.incoming,
            error: 'Integrity check failed (file corrupted in transit)',
            batchCurrentIndex: batchIndex,
            batchTotalCount: batchCount,
            batchTotalSize: batchTotalSize,
            batchTotalBytesTransferred: batchTotalBytes,
          );
          conn.status = ConnectionStatus.accepted;
          _emitConnectionEvent(
            conn.id,
            conn.peerName,
            conn.peerIp,
            conn.peerPort,
            ConnectionStatus.accepted,
            conn.direction,
          );
          return;
        }
        Logger.info(_tag, 'Integrity verified for $fileName');
      }

      // Resume path writes to a `.part`; promote it to the final (uniquified)
      // name now that the bytes are complete and verified.
      var landedName = fileName;
      var landedPath = outputFile?.path ?? '';
      if (finalPath.isNotEmpty && outputFile != null) {
        try {
          final dir = finalPath.substring(
            0,
            finalPath.lastIndexOf(Platform.pathSeparator),
          );
          final uniqueFinal = _uniquePath(dir, fileName);
          await outputFile.rename(uniqueFinal);
          landedName = uniqueFinal.split(RegExp(r'[\\/]')).last;
          landedPath = uniqueFinal;
        } catch (e, st) {
          Logger.error(
            _tag,
            'Failed to rename completed .part for $fileName',
            e,
            st,
          );
        }
      }

      Logger.info(_tag, 'File receive complete: $landedName');
      _emitFileProgress(
        conn.id,
        landedName,
        fileSize,
        fileSize,
        1.0,
        0,
        0,
        'completed',
        fileDirection: ConnectionDirection.incoming,
        filePath: landedPath,
        batchCurrentIndex: batchIndex,
        batchTotalCount: batchCount,
        batchTotalSize: batchTotalSize,
        batchTotalBytesTransferred: batchTotalBytes,
      );

      conn.status = ConnectionStatus.accepted;
      _emitConnectionEvent(
        conn.id,
        conn.peerName,
        conn.peerIp,
        conn.peerPort,
        ConnectionStatus.accepted,
        conn.direction,
      );
    } catch (e, st) {
      Logger.error(
        _tag,
        'Failed to finalize file receive for ${conn.id}',
        e,
        st,
      );
    }
  }

  @override
  Future<void> acceptConnection(String sessionId) async {
    final conn = _connections[sessionId];
    if (conn == null) return;

    try {
      final json = {
        'type': 'accepted',
        if (_localDeviceId.isNotEmpty) 'deviceId': _localDeviceId,
        if (_supportResume) 'resume': true,
      };
      conn.socket.add(utf8.encode('${jsonEncode(json)}\n'));
      await conn.socket.flush();
      conn.status = ConnectionStatus.accepted;
      conn.acceptedCompleter?.complete(true);
      conn._pendingTimer?.cancel();

      _emitConnectionEvent(
        conn.id,
        conn.peerName,
        conn.peerIp,
        conn.peerPort,
        ConnectionStatus.accepted,
        ConnectionDirection.incoming,
      );
      Logger.info(_tag, 'Accepted connection: $sessionId');
    } catch (e, st) {
      Logger.error(_tag, 'Failed to accept connection $sessionId', e, st);
    }
  }

  @override
  Future<void> rejectConnection(String sessionId) async {
    final conn = _connections[sessionId];
    if (conn == null) return;

    try {
      conn.socket.add(utf8.encode('{"type":"rejected"}\n'));
      await conn.socket.flush();
    } catch (e) {
      Logger.warning(_tag, 'Failed to send reject notice for $sessionId', '$e');
    }

    conn.acceptedCompleter?.complete(false);
    _emitConnectionEvent(
      conn.id,
      conn.peerName,
      conn.peerIp,
      conn.peerPort,
      ConnectionStatus.rejected,
      conn.direction,
    );
    await _closeConnection(conn);
    Logger.info(_tag, 'Rejected connection: $sessionId');
  }

  @override
  Future<void> closeConnection(String sessionId) async {
    final conn = _connections[sessionId];
    if (conn == null) return;

    _emitConnectionEvent(
      conn.id,
      conn.peerName,
      conn.peerIp,
      conn.peerPort,
      ConnectionStatus.closed,
      conn.direction,
    );
    await _closeConnection(conn);
    Logger.info(_tag, 'Closed connection: $sessionId');
  }

  @override
  @override
  Future<void> sendFile({
    required String sessionId,
    required String filePath,
    int batchIndex = 0,
    int batchCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
    String relativePath = '',
  }) async {
    final conn = _connections[sessionId];
    if (conn == null) {
      Logger.warning(_tag, 'sendFile: session not found: $sessionId');
      return;
    }

    // One outbound send at a time per connection. A second send while one is
    // in flight would interleave bytes on the socket and corrupt both files;
    // simultaneous send-here + receive-here stays fine (independent state).
    if (conn.sendingFile) {
      Logger.warning(
        _tag,
        'sendFile: a send is already in progress on $sessionId; '
        'ignoring request for $filePath',
      );
      return;
    }

    // Don't stream until the handshake has resolved: both ends must have agreed
    // on resume capability (exchanged in connect/accepted) before the first
    // file, or one side could stream from 0 while the other tries to resume.
    if (conn.status == ConnectionStatus.pending) {
      final ac = conn.acceptedCompleter ??= Completer<bool>();
      bool ok;
      try {
        ok = await ac.future.timeout(const Duration(seconds: 35));
      } on TimeoutException {
        ok = false;
      }
      if (!ok || conn.status != ConnectionStatus.accepted) {
        Logger.warning(
          _tag,
          'sendFile: connection $sessionId not accepted; aborting send',
        );
        _emitFileProgress(
          conn.id,
          filePath.split(Platform.pathSeparator).last,
          0,
          0,
          0.0,
          0,
          0,
          'failed',
          fileDirection: ConnectionDirection.outgoing,
          error: 'Connection not accepted',
          batchCurrentIndex: batchIndex,
          batchTotalCount: batchCount,
          batchTotalSize: batchTotalSize,
          batchTotalBytesTransferred: batchTotalBytesTransferred,
        );
        return;
      }
    }

    final completer = Completer<void>();
    conn.sendCompleter = completer;

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logger.error(_tag, 'sendFile: file not found: $filePath');
        _emitFileProgress(
          conn.id,
          filePath.split(Platform.pathSeparator).last,
          0,
          0,
          0.0,
          0,
          0,
          'failed',
          fileDirection: ConnectionDirection.outgoing,
          error: 'File not found',
          batchCurrentIndex: batchIndex,
          batchTotalCount: batchCount,
          batchTotalSize: batchTotalSize,
          batchTotalBytesTransferred: batchTotalBytesTransferred,
        );
        completer.complete();
        return;
      }

      final fileSize = await file.length();
      final fileName = filePath.split(Platform.pathSeparator).last;

      conn._sendFileSize = fileSize;
      conn._sendFileName = fileName;
      conn._sendBytes = 0;
      conn._sendStopwatch = Stopwatch()..start();
      conn.sendingFile = true;

      _emitFileProgress(
        conn.id,
        fileName,
        fileSize,
        0,
        0.0,
        0,
        0,
        'transferring',
        fileDirection: ConnectionDirection.outgoing,
        batchCurrentIndex: batchIndex,
        batchTotalCount: batchCount,
        batchTotalSize: batchTotalSize,
        batchTotalBytesTransferred: batchTotalBytesTransferred,
      );

      // Hash the file before the header so the receiver can verify integrity.
      // This is a second pass over the file (the first being the send stream
      // below); skipped when integrity is disabled to avoid the extra read.
      final sha = _verifyIntegrity ? await _sha256OfFile(file) : '';

      // A file that is still being written (open in Excel, mid cloud-sync,
      // still downloading) can change between the stat above, the hash pass,
      // and the stream below. A stale size desyncs the whole wire protocol —
      // the receiver counts exactly `filesize` bytes — so refuse to start.
      if (await file.length() != fileSize) {
        conn.sendingFile = false;
        _emitFileProgress(
          conn.id,
          fileName,
          fileSize,
          0,
          0.0,
          0,
          0,
          'failed',
          fileDirection: ConnectionDirection.outgoing,
          error:
              'File is changing on disk (still open or syncing?) — '
              'close it and retry',
          batchCurrentIndex: batchIndex,
          batchTotalCount: batchCount,
          batchTotalSize: batchTotalSize,
          batchTotalBytesTransferred: batchTotalBytesTransferred,
        );
        if (!completer.isCompleted) completer.complete();
        return;
      }

      final mime = _guessMimeType(fileName);
      final header = jsonEncode({
        'type': 'file_transfer',
        'filename': fileName,
        'filesize': fileSize,
        'mimeType': mime,
        if (relativePath.isNotEmpty) 'relativePath': relativePath,
        if (sha.isNotEmpty) 'sha256': sha,
        'batchIndex': batchIndex,
        'batchCount': batchCount,
        'batchTotalSize': batchTotalSize,
        'batchTotalBytes': batchTotalBytesTransferred,
      });
      conn.socket.add(utf8.encode('$header\n'));
      await conn.socket.flush();

      // Resume: wait for the receiver to report how many bytes it already has,
      // then stream only the remainder. Falls back to a full send on timeout.
      int offset = 0;
      if (conn.resumeSupported) {
        final ready = Completer<int>();
        conn.fileReadyCompleter = ready;
        try {
          offset = await ready.future.timeout(const Duration(seconds: 30));
        } on TimeoutException {
          offset = 0;
        } finally {
          conn.fileReadyCompleter = null;
        }
        if (offset < 0 || offset > fileSize) offset = 0;
        if (offset > 0) {
          Logger.info(_tag, 'Resuming send of $fileName from offset $offset');
        }
      }

      conn._sendBytes = offset;
      int lastEmitBytes = offset;
      final Stream<List<int>> stream = offset > 0
          ? file.openRead(offset)
          : file.openRead();
      final progressStream = stream.map((List<int> chunk) {
        conn._sendBytes += chunk.length;

        // Throttling: only emit progress to the UI every 64KB (or at completion)
        // to prevent UI thread starvation on fast connections (e.g. localhost/Wi-Fi).
        if (conn._sendBytes - lastEmitBytes > 64 * 1024) {
          lastEmitBytes = conn._sendBytes;

          final elapsed = conn._sendStopwatch!.elapsedMilliseconds / 1000.0;
          final speed = elapsed > 0 ? conn._sendBytes / elapsed : 0.0;
          final remaining = fileSize - conn._sendBytes;
          final eta = speed > 0 ? (remaining / speed).round() : 0;

          _emitFileProgress(
            conn.id,
            fileName,
            fileSize,
            conn._sendBytes,
            conn._sendBytes / fileSize,
            speed,
            eta,
            'transferring',
            fileDirection: ConnectionDirection.outgoing,
            batchCurrentIndex: batchIndex,
            batchTotalCount: batchCount,
            batchTotalSize: batchTotalSize,
            batchTotalBytesTransferred:
                batchTotalBytesTransferred + conn._sendBytes,
          );
        }
        return chunk;
      });

      // Await addStream: it pauses the file stream when the socket buffer is
      // full, yielding automatic send-side backpressure so memory stays flat.
      await conn.socket.addStream(progressStream);
      await conn.socket.flush();
      conn._sendStopwatch?.stop();
      conn.sendingFile = false;

      // The stream must deliver exactly the announced remainder. If the file
      // grew/shrank mid-send the receiver's byte accounting is now off — its
      // current file will fail integrity, but everything after this point on
      // the wire is garbage, so tear the connection down instead of letting
      // the rest of the batch stream into a desynced protocol.
      if (conn._sendBytes != fileSize) {
        Logger.error(
          _tag,
          'File changed during send: $fileName',
          'announced $fileSize bytes, streamed ${conn._sendBytes}',
        );
        _emitFileProgress(
          conn.id,
          fileName,
          fileSize,
          conn._sendBytes,
          fileSize > 0 ? conn._sendBytes / fileSize : 0.0,
          0,
          0,
          'failed',
          fileDirection: ConnectionDirection.outgoing,
          error: 'File changed on disk during send — close it and retry',
          batchCurrentIndex: batchIndex,
          batchTotalCount: batchCount,
          batchTotalSize: batchTotalSize,
          batchTotalBytesTransferred:
              batchTotalBytesTransferred + conn._sendBytes,
        );
        if (!completer.isCompleted) completer.complete();
        await _closeConnection(conn);
        return;
      }

      _emitFileProgress(
        conn.id,
        fileName,
        fileSize,
        fileSize,
        1.0,
        0,
        0,
        'completed',
        fileDirection: ConnectionDirection.outgoing,
        filePath: filePath,
        batchCurrentIndex: batchIndex,
        batchTotalCount: batchCount,
        batchTotalSize: batchTotalSize,
        batchTotalBytesTransferred: batchTotalBytesTransferred + fileSize,
      );
      Logger.info(_tag, 'File send complete: $fileName');
      if (!completer.isCompleted) completer.complete();
    } catch (e, st) {
      // A deliberate pause/cancel destroyed the socket mid-stream; the
      // terminal status was already emitted — don't overwrite it with
      // 'failed'.
      if (conn._sendAborted) {
        conn._sendAborted = false;
        if (!completer.isCompleted) completer.complete();
        return;
      }
      Logger.error(_tag, 'File send failed for $sessionId', e, st);
      conn.sendingFile = false;
      _emitFileProgress(
        conn.id,
        conn._sendFileName ?? 'unknown',
        conn._sendFileSize,
        conn._sendBytes,
        conn._sendFileSize > 0 ? conn._sendBytes / conn._sendFileSize : 0.0,
        0,
        0,
        'failed',
        fileDirection: ConnectionDirection.outgoing,
        error: e.toString(),
        batchCurrentIndex: batchIndex,
        batchTotalCount: batchCount,
        batchTotalSize: batchTotalSize,
        batchTotalBytesTransferred:
            batchTotalBytesTransferred + conn._sendBytes,
      );
      if (!completer.isCompleted) completer.complete();
    }
  }

  @override
  Future<void> cancelFileTransfer(String sessionId) async {
    final conn = _connections[sessionId];
    if (conn == null) {
      Logger.warning(_tag, 'cancelFileTransfer: session not found: $sessionId');
      return;
    }

    if (conn.sendingFile) {
      await conn._sendSub?.cancel();
      conn._sendSub = null;
      conn._sendAborted = true;
      conn.sendingFile = false;
      _emitFileProgress(
        conn.id,
        conn._sendFileName ?? 'unknown',
        conn._sendFileSize,
        conn._sendBytes,
        conn._sendBytes / (conn._sendFileSize > 0 ? conn._sendFileSize : 1),
        0,
        0,
        'cancelled',
        fileDirection: ConnectionDirection.outgoing,
      );
      if (conn.sendCompleter != null && !conn.sendCompleter!.isCompleted) {
        conn.sendCompleter!.complete();
      }
    }

    if (conn.receivingFile) {
      await conn._fileSink?.close();
      conn._fileSink = null;
      conn.receivingFile = false;
      _emitFileProgress(
        conn.id,
        conn._recvFileName ?? 'unknown',
        conn._recvFileSize,
        conn._recvBytes,
        conn._recvBytes / (conn._recvFileSize > 0 ? conn._recvFileSize : 1),
        0,
        0,
        'cancelled',
        fileDirection: ConnectionDirection.incoming,
      );
      try {
        if (conn._outputFile != null && await conn._outputFile!.exists()) {
          await conn._outputFile!.delete();
          Logger.info(_tag, 'Deleted partial file: ${conn._outputFile!.path}');
        }
      } catch (e, st) {
        Logger.error(
          _tag,
          'Failed to delete partial file for ${conn.id}',
          e,
          st,
        );
      }
    }

    await _closeConnection(conn);
    Logger.info(_tag, 'Cancelled transfer for session: $sessionId');
  }

  @override
  Future<void> pauseFileTransfer(String sessionId) async {
    final conn = _connections[sessionId];
    if (conn == null || !conn.sendingFile) return;

    conn._sendAborted = true;
    conn.sendingFile = false;
    _emitFileProgress(
      conn.id,
      conn._sendFileName ?? 'unknown',
      conn._sendFileSize,
      conn._sendBytes,
      conn._sendFileSize > 0 ? conn._sendBytes / conn._sendFileSize : 0.0,
      0,
      0,
      'paused',
      fileDirection: ConnectionDirection.outgoing,
    );
    if (conn.sendCompleter != null && !conn.sendCompleter!.isCompleted) {
      conn.sendCompleter!.complete();
    }
    // Tear the socket down hard: the peer sees a disconnect and (with resume
    // negotiated) keeps its .part file, so resuming later only streams the
    // remainder. Cancel our listener first so no 'closed' event overwrites
    // the paused status.
    _cleanupConnectionResources(conn);
    try {
      conn.socket.destroy();
    } catch (_) {}
    _connections.remove(conn.id);
    Logger.info(_tag, 'Paused transfer for session: $sessionId');
  }

  @override
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  }) async {
    final conn = _connections[sessionId];
    if (conn == null) return;
    final json = {
      'type': 'clipboard',
      'format': 'text',
      'content': content,
      'origin': _localDeviceId,
    };
    conn.socket.add(utf8.encode('${jsonEncode(json)}\n'));
    await conn.socket.flush();
    Logger.info(_tag, 'Clipboard sync sent to $sessionId');
  }

  Future<void> _closeConnection(_PeerConnection conn) async {
    _cleanupConnectionResources(conn);
    try {
      conn.socket.close();
    } catch (e) {
      Logger.warning(_tag, 'Error closing socket for ${conn.id}', '$e');
    }
    _connections.remove(conn.id);
  }

  void _cleanupConnectionResources(_PeerConnection conn) {
    conn._pendingTimer?.cancel();
    conn._pendingTimer = null;
    conn._sendSub?.cancel();
    conn._sendSub = null;
    conn.subscription?.cancel();
    conn.subscription = null;
    // Release any send that's blocked waiting on the handshake or a resume
    // offset, so it fails fast instead of hanging on a dead connection.
    if (conn.acceptedCompleter != null &&
        !conn.acceptedCompleter!.isCompleted) {
      conn.acceptedCompleter!.complete(false);
    }
    if (conn.fileReadyCompleter != null &&
        !conn.fileReadyCompleter!.isCompleted) {
      conn.fileReadyCompleter!.complete(0);
    }
    if (conn._fileSink != null) {
      conn._fileSink!.close().catchError((e) {
        Logger.warning(_tag, 'Error closing file sink for ${conn.id}', '$e');
      });
      conn._fileSink = null;
    }
  }

  /// Writes a single newline-delimited JSON control message to the peer.
  void _sendLine(_PeerConnection conn, Map<String, dynamic> json) {
    try {
      conn.socket.add(utf8.encode('${jsonEncode(json)}\n'));
      conn.socket.flush();
    } catch (e) {
      Logger.warning(
        _tag,
        'Failed to send ${json['type']} to ${conn.id}',
        '$e',
      );
    }
  }

  /// Deterministic partial-file name for resume, keyed by the file's content
  /// hash when available so two different files with the same name don't share
  /// (and corrupt) a partial.
  String _partName(String fileName, String sha) {
    if (sha.isNotEmpty) {
      final tag = sha.length >= 16 ? sha.substring(0, 16) : sha;
      return '$fileName.$tag$_partSuffix';
    }
    return '$fileName$_partSuffix';
  }

  void _onDisconnected(_PeerConnection conn) {
    Logger.info(_tag, 'Connection disconnected: ${conn.id}');

    if (conn.receivingFile) {
      _emitFileProgress(
        conn.id,
        conn._recvFileName ?? 'unknown',
        conn._recvFileSize,
        conn._recvBytes,
        0,
        0,
        0,
        'failed',
        fileDirection: ConnectionDirection.incoming,
        error: 'Connection lost',
        batchCurrentIndex: conn._recvBatchIndex,
        batchTotalCount: conn._recvBatchCount,
        batchTotalSize: conn._recvBatchTotalSize,
        batchTotalBytesTransferred: conn._recvBatchTotalBytes,
      );
      // Keep the partial when resume is supported, so a reconnect can pick up
      // where it left off; only the legacy path deletes on an unexpected drop.
      if (conn.resumeSupported) {
        Logger.info(
          _tag,
          'Kept partial for resume after disconnect: '
          '${conn._outputFile?.path} (${conn._recvBytes}/${conn._recvFileSize})',
        );
      } else {
        // Close the sink BEFORE deleting: on Windows deleting a still-open
        // file fails, which used to leave a truncated file wearing the real
        // filename — indistinguishable from a good receive.
        final sink = conn._fileSink;
        conn._fileSink = null;
        final partial = conn._outputFile;
        unawaited(() async {
          try {
            await sink?.close();
          } catch (_) {}
          try {
            if (partial != null && await partial.exists()) {
              await partial.delete();
              Logger.info(
                _tag,
                'Deleted partial file after disconnect: ${partial.path}',
              );
            }
          } catch (e) {
            Logger.warning(
              _tag,
              'Failed to delete partial file after disconnect',
              '$e',
            );
          }
        }());
      }
    }

    if (conn.sendingFile) {
      conn._sendSub?.cancel();
      conn._sendSub = null;
      conn.sendingFile = false;
      _emitFileProgress(
        conn.id,
        conn._sendFileName ?? 'unknown',
        conn._sendFileSize,
        conn._sendBytes,
        0,
        0,
        0,
        'failed',
        fileDirection: ConnectionDirection.outgoing,
        error: 'Connection lost',
      );
      if (conn.sendCompleter != null && !conn.sendCompleter!.isCompleted) {
        conn.sendCompleter!.complete();
      }
    }

    _cleanupConnectionResources(conn);

    if (conn.status != ConnectionStatus.closed) {
      _emitConnectionEvent(
        conn.id,
        conn.peerName,
        conn.peerIp,
        conn.peerPort,
        ConnectionStatus.closed,
        conn.direction,
      );
    }
    _connections.remove(conn.id);
  }

  Future<String> _sha256OfFile(File file) async {
    final output = _DigestCapture();
    final input = sha256.startChunkedConversion(output);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return output.value!.toString();
  }

  /// Sanitizes a sender-supplied relative directory path for a folder send.
  /// Splits on both separators, drops any traversal/absolute segments, and
  /// re-sanitizes each segment with [_sanitizeFilename] so a malicious peer
  /// can't write outside the save directory. Returns a platform-joined path
  /// (no leading/trailing separator) or '' when nothing usable remains.
  String _sanitizeRelativePath(String raw) {
    if (raw.isEmpty) return '';
    final segments = raw
        .split(RegExp(r'[\\/]'))
        .where((s) => s.isNotEmpty && s != '.' && s != '..')
        .map(_sanitizeFilename) // never returns empty
        .toList();
    return segments.join(Platform.pathSeparator);
  }

  String _sanitizeFilename(String name) {
    var sanitized = name.replaceAll(RegExp(r'[\\/]'), '_');
    sanitized = sanitized.replaceAll('..', '_');
    sanitized = sanitized.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '');
    sanitized = sanitized.replaceAll(':', '_');
    sanitized = sanitized.trim();
    if (sanitized.isEmpty || sanitized == '.') sanitized = 'unnamed_file';
    if (sanitized.length > 255) sanitized = sanitized.substring(0, 255);
    return sanitized;
  }

  String _guessMimeType(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'pdf':
        return 'application/pdf';
      case 'txt':
        return 'text/plain';
      case 'mp4':
        return 'video/mp4';
      case 'zip':
        return 'application/zip';
      default:
        return 'application/octet-stream';
    }
  }

  void _emitConnectionEvent(
    String id,
    String peerName,
    String peerIp,
    int peerPort,
    ConnectionStatus status,
    ConnectionDirection direction, {
    String peerId = '',
  }) {
    _connectionController?.add(
      ConnectionEvent(
        sessionId: id,
        peerName: peerName,
        peerIp: peerIp,
        peerPort: peerPort,
        status: status,
        direction: direction,
        peerId: peerId,
      ),
    );
  }

  void _emitFileProgress(
    String sessionId,
    String fileName,
    int fileSize,
    int bytesTransferred,
    double progress,
    double speed,
    int etaSeconds,
    String status, {
    required ConnectionDirection fileDirection,
    String? error,
    String filePath = '',
    int batchCurrentIndex = 0,
    int batchTotalCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
  }) {
    _fileController?.add(
      FileTransferProgress(
        sessionId: sessionId,
        fileName: fileName,
        fileSize: fileSize,
        bytesTransferred: bytesTransferred,
        progress: progress,
        speed: speed,
        etaSeconds: etaSeconds,
        status: status,
        fileDirection: fileDirection,
        filePath: filePath,
        error: error,
        batchCurrentIndex: batchCurrentIndex,
        batchTotalCount: batchTotalCount,
        batchTotalSize: batchTotalSize,
        batchTotalBytesTransferred: batchTotalBytesTransferred,
      ),
    );
  }

  String _uniquePath(String dir, String filename) {
    // Use the platform separator so callers can extract the base name with
    // split(Platform.pathSeparator) — mixing '/' here on Windows produced a
    // path whose last segment included the parent directory.
    final sep = Platform.pathSeparator;
    var file = File('$dir$sep$filename');
    if (!file.existsSync()) return file.path;

    final dot = filename.lastIndexOf('.');
    final name = dot >= 0 ? filename.substring(0, dot) : filename;
    final ext = dot >= 0 ? filename.substring(dot) : '';

    int counter = 1;
    while (true) {
      file = File('$dir$sep${name}_$counter$ext');
      if (!file.existsSync()) return file.path;
      counter++;
    }
  }
}
