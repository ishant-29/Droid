import 'dart:async';
import 'dart:io';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/logger.dart';

const String _tag = 'LinkShare';

/// Tiny embedded HTTP server that exposes a picked set of files to plain web
/// browsers on the same network — for receiving devices that don't have the
/// app installed. Serves a styled index page at `/` and streams each file at
/// `/f/<index>`. LAN-only by nature (bound to the local interfaces, no
/// internet exposure) and stopped explicitly by the user.
class LinkShareServer {
  HttpServer? _server;
  List<String> _files = const [];

  bool get running => _server != null;
  int get port => _server?.port ?? 0;
  List<String> get files => List.unmodifiable(_files);

  /// Binds the server and remembers [filePaths]. Returns the port bound.
  /// Prefers [AppConstants.linkSharePort] (covered by the Windows firewall
  /// rule) and falls back to an ephemeral port when it's taken.
  Future<int> start(List<String> filePaths) async {
    await stop();
    _files = List.of(filePaths);
    try {
      _server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        AppConstants.linkSharePort,
      );
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(
      _handle,
      onError: (Object e) {
        Logger.warning(_tag, 'HTTP server error', '$e');
      },
    );
    Logger.info(
      _tag,
      'Link share up on port ${_server!.port} with ${_files.length} file(s)',
    );
    return _server!.port;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _files = const [];
    if (server != null) {
      await server.close(force: true);
      Logger.info(_tag, 'Link share stopped');
    }
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (request.method != 'GET') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
        await request.response.close();
        return;
      }

      if (path == '/' || path.isEmpty) {
        request.response.headers.contentType = ContentType.html;
        request.response.write(_indexHtml());
        await request.response.close();
        return;
      }

      final match = RegExp(r'^/f/(\d+)$').firstMatch(path);
      if (match != null) {
        final index = int.parse(match.group(1)!);
        if (index < 0 || index >= _files.length) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        final file = File(_files[index]);
        if (!await file.exists()) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        final name = _baseName(file.path);
        request.response.headers
          ..contentType = ContentType.binary
          ..set(
            'Content-Disposition',
            'attachment; filename="${Uri.encodeComponent(name)}"',
          );
        request.response.contentLength = await file.length();
        await request.response.addStream(file.openRead());
        await request.response.close();
        Logger.info(
          _tag,
          'Served $name to ${request.connectionInfo?.remoteAddress.address}',
        );
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } catch (e) {
      Logger.warning(_tag, 'Request failed', '$e');
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  String _baseName(String path) =>
      path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).last;

  String _fmtSize(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  String _escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  String _indexHtml() {
    final rows = StringBuffer();
    for (var i = 0; i < _files.length; i++) {
      final f = File(_files[i]);
      final name = _escape(_baseName(f.path));
      final size = f.existsSync() ? _fmtSize(f.lengthSync()) : '—';
      rows.write(
        '<a class="file" href="/f/$i" download>'
        '<span class="name">$name</span>'
        '<span class="size">$size</span>'
        '<span class="btn">Download</span>'
        '</a>',
      );
    }
    return '''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${AppConstants.appName} — Shared files</title>
<style>
  body { margin:0; font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;
         background:#0b1020; color:#e8ecf8; min-height:100vh; }
  .wrap { max-width:560px; margin:0 auto; padding:32px 18px; }
  h1 { font-size:22px; margin:0 0 4px; }
  h1 span { background:linear-gradient(90deg,#4f8cff,#38d9f5);
            -webkit-background-clip:text; background-clip:text; color:transparent; }
  p.sub { color:#8b93ad; font-size:13px; margin:0 0 24px; }
  .file { display:flex; align-items:center; gap:12px; padding:14px 16px;
          margin-bottom:10px; border-radius:14px; text-decoration:none;
          background:rgba(255,255,255,.05); border:1px solid rgba(255,255,255,.09);
          color:inherit; transition:background .15s; }
  .file:hover { background:rgba(255,255,255,.1); }
  .name { flex:1; font-size:14px; font-weight:600; word-break:break-all; }
  .size { color:#8b93ad; font-size:12px; font-family:ui-monospace,monospace; }
  .btn { font-size:12px; font-weight:700; color:#0b1020; padding:7px 14px;
         border-radius:999px; background:linear-gradient(90deg,#4f8cff,#38d9f5); }
  footer { margin-top:28px; color:#565e78; font-size:11.5px; text-align:center; }
</style>
</head>
<body>
<div class="wrap">
  <h1><span>${AppConstants.appName}</span> shared ${_files.length} file${_files.length == 1 ? '' : 's'}</h1>
  <p class="sub">Downloads go directly over your local network — nothing touches the internet.</p>
  $rows
  <footer>Served by ${AppConstants.appName} · closes when the sender stops sharing</footer>
</div>
</body>
</html>''';
  }
}
