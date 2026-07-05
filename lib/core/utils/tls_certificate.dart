import 'dart:convert';
import 'dart:io';
import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:path_provider/path_provider.dart';
import 'logger.dart';

const String _tag = 'TlsCert';

/// Manages TLS certificates for the secure P2P transfer server.
///
/// On first launch, generates a self-signed certificate using the `dart:io`
/// built-in facilities, caches it to disk, and reuses it on subsequent runs.
/// Falls back to plain TCP (no TLS) if certificate generation fails entirely.
class TlsCertificate {
  static SecurityContext? _serverCtx;
  static SecurityContext? _clientCtx;
  static bool _initialized = false;
  static bool _usePlainTcp = false;

  /// Whether TLS is unavailable and we should fall back to plain TCP.
  static bool get usePlainTcp => _usePlainTcp;

  /// Initialise once — tries to load or create a self-signed cert.
  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final dir = await getApplicationDocumentsDirectory();
      final certFile = File('${dir.path}/droid_cert.pem');
      final keyFile = File('${dir.path}/droid_key.pem');

      if (await certFile.exists() && await keyFile.exists()) {
        // Load existing cert / key
        final certBytes = await certFile.readAsBytes();
        final keyBytes = await keyFile.readAsBytes();

        try {
          _serverCtx = SecurityContext()
            ..useCertificateChainBytes(certBytes)
            ..usePrivateKeyBytes(keyBytes);
          _clientCtx = SecurityContext()
            ..setTrustedCertificatesBytes(certBytes);
          _computeFingerprint(certBytes);
          Logger.info(_tag, 'Loaded existing TLS certificate from disk');
          return;
        } catch (e) {
          Logger.warning(_tag, 'Existing cert invalid, regenerating', '$e');
          await certFile.delete().catchError((_) => certFile);
          await keyFile.delete().catchError((_) => keyFile);
        }
      }

      // Generate new self-signed certificate via openssl if available,
      // otherwise fall back to plain TCP.
      final generated = await _generateCertificate(certFile, keyFile);
      if (generated) {
        final certBytes = await certFile.readAsBytes();
        final keyBytes = await keyFile.readAsBytes();
        _serverCtx = SecurityContext()
          ..useCertificateChainBytes(certBytes)
          ..usePrivateKeyBytes(keyBytes);
        _clientCtx = SecurityContext()..setTrustedCertificatesBytes(certBytes);
        _computeFingerprint(certBytes);
        Logger.info(_tag, 'Generated new TLS certificate');
      } else {
        Logger.warning(_tag, 'Could not generate cert, using plain TCP');
        _usePlainTcp = true;
      }
    } catch (e, st) {
      Logger.error(_tag, 'TLS init failed, using plain TCP', e, st);
      _usePlainTcp = true;
    }
  }

  /// Generate a unique self-signed certificate for THIS device.
  ///
  /// Pure-Dart generation (basic_utils/pointycastle) runs first because it
  /// works on every platform — Android and iOS have no `openssl` binary, and
  /// they previously silently fell back to plain TCP. `openssl` remains as a
  /// secondary path. NEVER fall back to a baked-in key pair: a private key
  /// shipped inside the app binary is public knowledge, so it gives the
  /// *appearance* of TLS with none of its guarantees.
  static Future<bool> _generateCertificate(File certFile, File keyFile) async {
    try {
      final pair = CryptoUtils.generateRSAKeyPair();
      final priv = pair.privateKey as RSAPrivateKey;
      final pub = pair.publicKey as RSAPublicKey;
      final csr = X509Utils.generateRsaCsrPem({'CN': 'droid'}, priv, pub);
      final certPem = X509Utils.generateSelfSignedCertificate(
        priv,
        csr,
        3650,
        serialNumber: DateTime.now().millisecondsSinceEpoch.toString(),
      );
      final keyPem = CryptoUtils.encodeRSAPrivateKeyToPem(priv);

      // Prove the pair actually loads before persisting it.
      SecurityContext()
        ..useCertificateChainBytes(utf8.encode(certPem))
        ..usePrivateKeyBytes(utf8.encode(keyPem));

      await certFile.writeAsString(certPem);
      await keyFile.writeAsString(keyPem);
      Logger.info(_tag, 'Generated per-device certificate (pure Dart)');
      return true;
    } catch (e, st) {
      Logger.warning(
        _tag,
        'Dart cert generation failed, trying openssl',
        '$e\n$st',
      );
    }

    try {
      final result = await Process.run('openssl', [
        'req',
        '-x509',
        '-newkey',
        'rsa:2048',
        '-keyout',
        keyFile.path,
        '-out',
        certFile.path,
        '-days',
        '3650',
        '-nodes',
        '-subj',
        '/CN=droid',
      ]);
      if (result.exitCode == 0 &&
          await certFile.exists() &&
          await keyFile.exists()) {
        return true;
      }
      Logger.warning(_tag, 'openssl failed: ${result.stderr}');
    } catch (e) {
      Logger.warning(_tag, 'openssl not available: $e');
    }

    return false;
  }

  /// SHA-256 fingerprint (lowercase hex) of this device's certificate DER,
  /// or '' when TLS is unavailable. Peers pin this on first trusted contact.
  static String get localFingerprint => _localFingerprint;
  static String _localFingerprint = '';

  static void _computeFingerprint(List<int> certPemBytes) {
    try {
      final pem = utf8.decode(certPemBytes);
      final body = pem
          .replaceAll(RegExp(r'-----(BEGIN|END) CERTIFICATE-----'), '')
          .replaceAll(RegExp(r'\s'), '');
      final der = base64.decode(body);
      _localFingerprint = crypto.sha256.convert(der).toString();
    } catch (_) {
      _localFingerprint = '';
    }
  }

  static Future<SecurityContext> createServerContext() async {
    await _ensureInitialized();
    if (_serverCtx != null) return _serverCtx!;
    throw StateError('TLS not available');
  }

  static Future<SecurityContext> createClientContext() async {
    await _ensureInitialized();
    if (_clientCtx != null) return _clientCtx!;
    throw StateError('TLS not available');
  }
}
