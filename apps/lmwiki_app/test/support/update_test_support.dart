/// 应用内更新测试支持：本地 HTTPS 服务器、测试签名、伪造 APK 与平台桥。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/settings_store.dart';
import 'package:lmwiki_app/features/update/update_platform.dart';

/// 仅用于测试的自签名证书（CN=localhost），不是生产信任链。
const String testTlsCertificatePem = '''
-----BEGIN CERTIFICATE-----
MIIDBjCCAe6gAwIBAgIUShtXbPukJx6GPSYKTzN4QSWSaAYwDQYJKoZIhvcNAQEL
BQAwFDESMBAGA1UEAwwJbG9jYWxob3N0MCAXDTI2MTIxOTA3MTUyNFoYDzIxMjYx
MTI1MDcxNTI0WjAUMRIwEAYDVQQDDAlsb2NhbGhvc3QwggEiMA0GCSqGSIb3DQEB
AQUAA4IBDwAwggEKAoIBAQDfU8ea+ygf2z8zA0eOfxZ2F4w1vDHXTSuuixQRhdWN
UQcBVzLSls72G1uB7FDqr84vpg7fbTSI66XCVDnujAAdw7o0T06fzS8PuEvKSyIH
kzxuz1JftQnIcvGAjz2qk7NeSglM3U7+qp4wW/wVmgVfFDvuU50THEcHulKwiAow
x7H6luHLe7gD3roivz0OW24+yFTjqGZVUuLggFdi3471pef3mAia9EliF3wtki6Z
5WOOH18c0xWj+VjWYn9XnU6rzF3tcsXY3RfqdZZgCHEC8bSXDauElCQ8siY2uAQZ
ZLI/fYEANNvZmHNf7FXbs+RE0/Ggf4oIqU2eXTnRAcBbAgMBAAGjTjBMMB0GA1Ud
DgQWBBQYrtktZlP8TvqI9LVOnODqNTJGxDAPBgNVHRMBAf8EBTADAQH/MBoGA1Ud
EQQTMBGCCWxvY2FsaG9zdIcEfwAAATANBgkqhkiG9w0BAQsFAAOCAQEAEwjmRDTG
/uavjj5ukro9pTGRapMF4Xp6ANXSZogDH06m9cBHNQHpBGAh8oK3QQ8/KFaRsBeM
nlPcd91grsdZgs/pC/e8WgwJbTJHs68XSrh3ZQpNkIvbZ0QjbQ5RahPWLN61wlkD
aXnuwhkJH1Z78XhYRRWkw1Eh4vCv/pH/7QC59K5VNnzy1NlTwbZQJnz3M4eC6pvO
9FFmQS/EGYUHGnO/T0uzcqVxsbHtuykGUo8GhZlEZDcp194SME5kEd/lmUav6uXC
sJ3UcfjgurLLvi9VPnP/ZmBSjKuGeGcmevKpotmZsR5nQ0wkhUPYMdYvQoTxXdqh
6O3Mj7klkViI8Q==
-----END CERTIFICATE-----
''';

const String testTlsPrivateKeyPem = '''
-----BEGIN PRIVATE KEY-----
MIIEvAIBADANBgkqhkiG9w0BAQEFAASCBKYwggSiAgEAAoIBAQDfU8ea+ygf2z8z
A0eOfxZ2F4w1vDHXTSuuixQRhdWNUQcBVzLSls72G1uB7FDqr84vpg7fbTSI66XC
VDnujAAdw7o0T06fzS8PuEvKSyIHkzxuz1JftQnIcvGAjz2qk7NeSglM3U7+qp4w
W/wVmgVfFDvuU50THEcHulKwiAowx7H6luHLe7gD3roivz0OW24+yFTjqGZVUuLg
gFdi3471pef3mAia9EliF3wtki6Z5WOOH18c0xWj+VjWYn9XnU6rzF3tcsXY3Rfq
dZZgCHEC8bSXDauElCQ8siY2uAQZZLI/fYEANNvZmHNf7FXbs+RE0/Ggf4oIqU2e
XTnRAcBbAgMBAAECggEAAVJ5qA08m5OsuByY29scwu44wkiu8tteGtZv8/qa3Q9R
v0xI3L5P010uGYLQp9MKoXWWOPRojzb18ESXYzYo+gQiohSmHoQUdz9cE4KGXQ0e
GnnXvwFPYYRssZonf08IjNJbY70brp5L+XVR9L7IsVtpT2vnTimosf8EZk8n4EoL
iulGTGe4WHnshYxaoEG3ffDczp/ToghTONFOu6hplwXv+sADETOxSo3LXU1+yeHN
uCxh22eBnvHJe+f2CXFcY/Cwvaj8EBLXk3uSLxKdBwvJzdsr8iakwcfghSPSPK+S
o/TZ0xUHs+D/w4E2WQHHuOcyyGPJDFGVKz5HOpfgYQKBgQDvsjPKV4zTG+eBeFLf
upX/hDKiuDmt+Jp/TehMWvtaH6vYpeooFc5mlIKESwPLbSmVmQxhyJss1Cfc6EA0
he1rC7IfWua87TTuEtlKSbsrl4JFTEA0OWWcVA9gk0R4szhvtjkL+vYdfeQJ6tCS
zjKHo+Bj2pGH03vnlDafu2si1QKBgQDuhIyFMJ85OuwBl18Nv8BR7H7E+4JYIAwD
zvIST7aEYio5F597bja3GBUFrTSYXny6Lb/V4dWVYV0T4p+w0hWbglvGQju5DAyu
6AIgHbF+YvrABYpMMbh9EnG/sGwJvrXxCEiPdNieFp+Iy46p1f+PpE1+NbhGwfT+
kR0Nog4ObwKBgAHLuP2cGE8Al4RtzVklwbfvWp3DeZMnGKk5gTMJP3bWY+g0ngN8
3lYAaNXq5fVhNP2M7v3QjfERCddq2ghKtJOnu8bmXHIv6MSb2Yrn8IIMGYrBXn3F
rFA2hQL5N3scBKE5oUXItI1WAx5b5wIij1hazvSQj6SP3g7HGn2p3sydAoGAI3WD
Kn3a/fgbg/UMBZA/OC6vfftiGlXRU3Odm0lMegvZ+Rjg9cmhysCCx5BDZG+PnWIV
xedICGgsHTuwv+nLmo3btPK9zDnVXN9TCZFAhOiUHJ32PHOb2MQ4MuY4eY5noAi6
ONGHLqFwYDba47bTwngLqTq1RZeqI3pRVmiELHMCgYAhffLleY44t+vEjAPYwzKv
ti4d5NoA7+O9xgeRybFZNCXNbeKS23QkkIJutEfX8/eNcCVGqMlN52ddubzocI1u
OEzWYmDKI41vmjuQ2whHK0v2tI3CSycW6rlJSY8TOfYthemeiMkK54qIxY6DlVkp
+Jm1H83gE6129FR+p6e9HQ==
-----END PRIVATE KEY-----
''';

class LocalHttpsServer {
  HttpServer? _server;
  Future<void> Function(HttpRequest request)? _handler;

  bool get isRunning => _server != null;

  Uri get baseUrl => Uri.parse('https://127.0.0.1:${_server!.port}');

  Future<void> start(Future<void> Function(HttpRequest request) handler) async {
    _handler = handler;
    if (_server != null) return;
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(testTlsCertificatePem))
      ..usePrivateKeyBytes(utf8.encode(testTlsPrivateKeyPem));
    _server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
      shared: false,
    );
    _server!.listen((HttpRequest request) {
      unawaited(
        (_handler ?? (HttpRequest r) async {
              r.response.statusCode = 404;
              await r.response.close();
            })(request).catchError((Object _) async {
          try {
            request.response.statusCode = 500;
            await request.response.close();
          } catch (_) {}
        }),
      );
    });
  }

  HttpClient client() {
    return HttpClient()
      ..badCertificateCallback = (X509Certificate cert, String host, int port) =>
          host == '127.0.0.1' || host == 'localhost';
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }
}

class TestManifestSigner {
  TestManifestSigner({int seed = 7}) : _seed = List<int>.filled(32, seed);

  final List<int> _seed;

  Future<(String publicKeyBase64, Map<String, Object?> json)> sign({
    int versionCode = 2004,
    String versionName = '0.2.0',
    String channel = 'stable',
    String abi = 'arm64-v8a',
    String changelog = '### 更新内容\n- 性能与稳定性改进',
    String? apkUrl,
    int apkSize = 1024,
    String? sha256,
    int minVersionCode = 0,
    String? packageName = 'community.lmwiki.lmwiki_app',
    int? minSdk = 24,
    DateTime? publishedAt,
    String? publicKeyBase64Override,
  }) async {
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPairFromSeed(_seed);
    final publicKey = await keyPair.extractPublicKey();
    final published =
        (publishedAt ?? DateTime.utc(2026, 12, 19, 8)).toUtc();
    final fields = <String, Object?>{
      'version_name': versionName,
      'version_code': versionCode,
      'channel': channel,
      'abi': abi,
      'changelog': changelog,
      'apk_url': apkUrl ?? 'https://127.0.0.1:1/app.apk',
      'apk_size': apkSize,
      'sha256': sha256 ?? 'a' * 64,
      'min_version_code': minVersionCode,
      'package_name': packageName,
      'min_sdk': minSdk,
      'published_at': published.toIso8601String(),
      'signature_algorithm': 'ed25519',
      'signing_key_id': 'test-key',
    };
    final payload = utf8.encode(canonicalTestPayload(fields));
    final signature = await algorithm.sign(payload, keyPair: keyPair);
    fields['signature'] = base64Encode(signature.bytes);
    return (base64Encode(publicKey.bytes), fields);
  }
}

String canonicalTestPayload(Map<String, Object?> fields) {
  final changelog = fields['changelog'] as String;
  final digest = crypto.sha256.convert(utf8.encode(changelog)).toString();
  final published = DateTime.parse(fields['published_at'] as String).toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  final time =
      '${published.year.toString().padLeft(4, '0')}-${two(published.month)}-${two(published.day)}'
      'T${two(published.hour)}:${two(published.minute)}:${two(published.second)}Z';
  return <String>[
    'v1',
    'version_name=${fields['version_name']}',
    'version_code=${fields['version_code']}',
    'channel=${fields['channel']}',
    'abi=${fields['abi']}',
    'apk_url=${fields['apk_url']}',
    'apk_size=${fields['apk_size']}',
    'sha256=${fields['sha256']}',
    'min_version_code=${fields['min_version_code']}',
    'package_name=${fields['package_name'] ?? ''}',
    'published_at=$time',
    'changelog_sha256=$digest',
  ].join('\n');
}

Uint8List makeFakeApk({
  String abi = 'arm64-v8a',
  List<int> trailing = const <int>[],
}) {
  final archive = Archive()
    ..addFile(ArchiveFile.bytes('AndroidManifest.xml', utf8.encode('manifest')))
    ..addFile(
      ArchiveFile.bytes('lib/$abi/libflutter.so', utf8.encode('native-so')),
    )
    ..addFile(
      ArchiveFile.bytes('assets/flutter_assets/AssetManifest.bin', trailing),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String sha256Hex(List<int> bytes) =>
    crypto.sha256.convert(bytes).toString();

class FakeUpdatePlatform implements UpdatePlatform {
  FakeUpdatePlatform({
    this.packageName = 'community.lmwiki.lmwiki_app',
    this.versionName = '0.2.0',
    this.versionCode = 2005,
    this.abi = 'arm64-v8a',
    this.signerSha256 = 'signer-current',
  });

  String packageName;
  String versionName;
  int versionCode;
  String abi;
  String signerSha256;

  ApkArchiveInfo? apkInfo;
  bool canInstall = true;
  InstallOutcome outcome = InstallOutcome.started;
  int installCalls = 0;
  int openSettingsCalls = 0;

  @override
  Future<AppRuntimeInfo> appInfo() async => AppRuntimeInfo(
    packageName: packageName,
    versionName: versionName,
    versionCode: versionCode,
    supportedAbis: <String>[abi],
    signerSha256: signerSha256,
  );

  @override
  Future<ApkArchiveInfo?> inspectApk(String path) async => apkInfo;

  @override
  Future<bool> canInstallPackages() async => canInstall;

  @override
  Future<bool> openInstallPermissionSettings() async {
    openSettingsCalls += 1;
    return true;
  }

  @override
  Future<InstallOutcome> installApk(String path) async {
    installCalls += 1;
    return outcome;
  }
}

class FakeSettingsStore extends SettingsStore {
  FakeSettingsStore([AppSettings? initial])
    : memory = initial ?? AppSettings.defaults,
      super(File('unused-settings.json'));

  AppSettings memory;
  Completer<void>? gate;
  int saveCalls = 0;

  @override
  Future<AppSettings> load() async {
    final pending = gate;
    if (pending != null) await pending.future;
    return memory;
  }

  @override
  Future<void> save(AppSettings settings) async {
    saveCalls += 1;
    memory = settings;
  }
}

AppEnvironment testEnvironment(Directory dataDirectory, {Uri? backendUrl}) {
  return AppEnvironment(
    dataDirectory: dataDirectory,
    backendUrl: backendUrl,
    enableHomeModules: false,
  );
}
