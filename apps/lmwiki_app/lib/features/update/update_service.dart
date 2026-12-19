/// 应用内更新服务：公开版本检查、清单验签、流式下载与安装包校验（ADR 0033）。
///
/// 安全边界：
/// - 只访问 HTTPS 更新地址，不关闭 TLS 校验，不携带安装标识或统计信息；
/// - 清单必须通过内置 Ed25519 公钥验签；
/// - 下载后校验大小、SHA-256、ABI、包名、versionCode 与签名证书兼容性；
/// - 不执行安装包内任何代码，只调用 Android 系统安装流程。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

import '../../app/app_info.dart';
import 'update_models.dart';
import 'update_platform.dart';

final class DownloadCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final copy = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in copy) {
      try {
        listener();
      } catch (_) {}
    }
  }
}

final class _DigestSink implements Sink<crypto.Digest> {
  crypto.Digest? value;

  @override
  void add(crypto.Digest data) {
    value = data;
  }

  @override
  void close() {}
}

final class UpdateService {
  UpdateService({
    required this.backendUrl,
    required this.platform,
    required this.dataDirectory,
    DateTime Function()? now,
    HttpClient Function()? clientFactory,
    this.pinnedPublicKeyBase64,
  }) : _now = now ?? DateTime.now,
       _clientFactory = clientFactory ?? HttpClient.new;

  final Uri? backendUrl;
  final UpdatePlatform platform;
  final Directory dataDirectory;
  final DateTime Function() _now;
  final HttpClient Function() _clientFactory;

  /// 测试用固定公钥；生产为空时使用内置公钥 `AppInfo.releasePublicKey`。
  final String? pinnedPublicKeyBase64;

  static const Duration requestTimeout = Duration(seconds: 10);
  static const Duration streamTimeout = Duration(seconds: 30);
  static const int _maxReleasesBody = 256 * 1024;

  DateTime get now => _now().toUtc();

  Uri? _releaseUri({
    required String channel,
    required String abi,
    required int versionCode,
  }) {
    final base = backendUrl;
    if (base == null ||
        base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty) {
      return null;
    }
    final prefix =
        base.path.isEmpty || base.path.endsWith('/') ? base.path : '${base.path}/';
    return base.replace(
      path: '${prefix}api/v1/releases/latest',
      queryParameters: <String, String>{
        'channel': channel,
        'abi': abi,
        'version_code': versionCode.toString(),
      },
    );
  }

  /// 检查更新：不携带任何设备标识，不依赖统计授权。
  Future<UpdateCheckResult> checkForUpdate({
    required int currentVersionCode,
    String channel = 'stable',
    String abi = 'arm64-v8a',
    String? publicKeyBase64,
  }) async {
    final uri = _releaseUri(
      channel: channel,
      abi: abi,
      versionCode: currentVersionCode,
    );
    if (uri == null) {
      throw const UpdateException('当前版本未配置更新服务，可前往官网查看新版本。');
    }
    final client = _clientFactory()..connectionTimeout = requestTimeout;
    try {
      final request = await client.getUrl(uri).timeout(requestTimeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // 明确不带设备标识、Cookie 或统计信息。
      final response = await request.close().timeout(requestTimeout);
      final bytes = <int>[];
      await for (final chunk in response.timeout(requestTimeout)) {
        bytes.addAll(chunk);
        if (bytes.length > _maxReleasesBody) {
          throw const UpdateException('更新服务返回内容异常，请稍后重试。');
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const UpdateException('暂时无法检查更新，请稍后重试。');
      }
      Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(bytes));
      } on FormatException {
        throw const UpdateException('更新服务返回内容异常，请稍后重试。');
      }
      if (decoded is! Map) {
        throw const UpdateException('更新服务返回内容异常，请稍后重试。');
      }
      final rawRelease = decoded['release'];
      if (rawRelease == null) {
        return UpdateCheckResult(
          updateAvailable: false,
          reason: decoded['reason'] is String
              ? decoded['reason']! as String
              : 'no_release',
        );
      }
      final manifest = ReleaseManifest.fromJson(rawRelease);
      if (manifest == null) {
        throw const UpdateException('更新信息格式不正确，已忽略这次结果。');
      }
      final verified = await verifyManifestSignature(
        manifest,
        publicKeyBase64: publicKeyBase64 ?? pinnedPublicKeyBase64,
      );
      if (!verified) {
        throw const UpdateException(
          '更新信息未通过签名校验，已忽略这次结果。',
          retryable: false,
        );
      }
      // 不信任服务端单方面判断：客户端再次按 versionCode 拒绝降级。
      final available =
          decoded['update_available'] == true &&
          manifest.versionCode > currentVersionCode;
      return UpdateCheckResult(
        release: manifest,
        updateAvailable: available,
        reason: available ? 'update' : 'up_to_date',
      );
    } on UpdateException {
      rethrow;
    } on TimeoutException {
      throw const UpdateException('检查更新超时，请检查网络后重试。');
    } on SocketException {
      throw const UpdateException('当前无法连接更新服务，请检查网络后重试。');
    } on HandshakeException {
      throw const UpdateException('更新服务连接不安全，已停止检查。', retryable: false);
    } on HttpException {
      throw const UpdateException('暂时无法检查更新，请稍后重试。');
    } finally {
      client.close(force: true);
    }
  }

  /// 验证清单签名：使用内置 Ed25519 公钥，覆盖全部清单字段。
  Future<bool> verifyManifestSignature(
    ReleaseManifest manifest, {
    String? publicKeyBase64,
  }) async {
    try {
      final publicBytes = base64Decode(
        publicKeyBase64 ?? AppInfo.releasePublicKey,
      );
      final signatureBytes = base64Decode(manifest.signature);
      if (publicBytes.length != 32 || signatureBytes.length != 64) return false;
      final algorithm = Ed25519();
      final signature = Signature(
        signatureBytes,
        publicKey: SimplePublicKey(publicBytes, type: KeyPairType.ed25519),
      );
      return await algorithm.verify(
        manifest.canonicalPayloadBytes,
        signature: signature,
      );
    } catch (_) {
      return false;
    }
  }

  Directory get updatesDirectory =>
      Directory('${dataDirectory.path}${Platform.pathSeparator}updates');

  /// 下载并完成全部校验，返回可安装的 APK 路径。
  ///
  /// 失败或取消时删除未完成的临时文件与不可信文件。
  Future<String> downloadAndVerify({
    required ReleaseManifest manifest,
    required AppRuntimeInfo runtime,
    required void Function(int received, int total) onProgress,
    DownloadCancelToken? cancelToken,
    void Function()? onVerifying,
  }) async {
    if (!manifest.apkUrl.startsWith('https://')) {
      throw const UpdateException('更新地址不安全，已停止下载。', retryable: false);
    }
    if (!runtime.supportedAbis.contains(manifest.abi)) {
      throw const UpdateException('这个更新包不适用于当前设备。', retryable: false);
    }
    final directory = updatesDirectory;
    if (!directory.existsSync()) directory.createSync(recursive: true);
    final separator = Platform.pathSeparator;
    final partFile = File('${directory.path}$separator${manifest.versionCode}.apk.part');
    final finalFile = File('${directory.path}$separator${manifest.versionCode}.apk');
    if (finalFile.existsSync()) finalFile.deleteSync();
    if (partFile.existsSync()) partFile.deleteSync();
    try {
      await _streamToFile(
        manifest: manifest,
        target: partFile,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      onVerifying?.call();
      if (partFile.lengthSync() != manifest.apkSize) {
        throw const UpdateException('安装包大小与预期不一致，请重新下载。');
      }
      final digest = await _sha256OfFile(partFile);
      if (cancelToken?.isCancelled ?? false) {
        throw const UpdateCancelled();
      }
      if (digest != manifest.sha256) {
        throw const UpdateException('安装包校验失败，文件可能已损坏，请重新下载。');
      }
      await _verifyApkContents(
        apkPath: partFile.path,
        manifest: manifest,
        runtime: runtime,
      );
      if (partFile.existsSync()) {
        partFile.renameSync(finalFile.path);
      }
      return finalFile.path;
    } catch (_) {
      for (final file in <File>[partFile, finalFile]) {
        if (file.existsSync()) {
          try {
            file.deleteSync();
          } catch (_) {
            // 清理失败不影响错误上报。
          }
        }
      }
      rethrow;
    }
  }

  Future<void> _streamToFile({
    required ReleaseManifest manifest,
    required File target,
    required void Function(int received, int total) onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    final uri = Uri.parse(manifest.apkUrl);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const UpdateException('更新地址不安全，已停止下载。', retryable: false);
    }
    final client = _clientFactory()..connectionTimeout = requestTimeout;
    IOSink? sink;
    try {
      var current = uri;
      HttpClientResponse? response;
      for (var hop = 0; hop <= 3; hop++) {
        if (cancelToken?.isCancelled ?? false) throw const UpdateCancelled();
        final request = await client.getUrl(current).timeout(requestTimeout);
        request.followRedirects = false;
        final candidate = await request.close().timeout(requestTimeout);
        if (const <int>{301, 302, 303, 307, 308}.contains(candidate.statusCode)) {
          final location = candidate.headers.value(HttpHeaders.locationHeader);
          await candidate.drain<void>();
          if (location == null || hop == 3) {
            throw const UpdateException('下载地址跳转异常，请稍后重试。');
          }
          final next = current.resolve(location);
          if (next.scheme != 'https' || next.host.isEmpty || next.userInfo.isNotEmpty) {
            throw const UpdateException('下载地址不安全，已停止下载。', retryable: false);
          }
          current = next;
          continue;
        }
        response = candidate;
        break;
      }
      if (response == null) {
        throw const UpdateException('下载失败，请稍后重试。');
      }
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw const UpdateException('下载失败，请稍后重试。');
      }
      sink = target.openWrite();
      final hashSink = _DigestSink();
      final hash = crypto.sha256.startChunkedConversion(hashSink);
      var received = 0;
      final done = Completer<void>();
      late StreamSubscription<List<int>> subscription;
      void onCancelRequested() {
        if (!done.isCompleted) {
          done.completeError(const UpdateCancelled());
        }
        unawaited(subscription.cancel());
      }

      subscription = response.listen(
        (List<int> chunk) {
          if (done.isCompleted) return;
          if (cancelToken?.isCancelled ?? false) {
            onCancelRequested();
            return;
          }
          received += chunk.length;
          if (received > manifest.apkSize) {
            if (!done.isCompleted) {
              done.completeError(
                const UpdateException('安装包大小与预期不一致，请重新下载。'),
              );
            }
            unawaited(subscription.cancel());
            return;
          }
          sink!.add(chunk);
          hash.add(chunk);
          onProgress(received, manifest.apkSize);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!done.isCompleted) done.completeError(error, stackTrace);
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
      cancelToken?.addListener(onCancelRequested);
      try {
        await done.future.timeout(streamTimeout);
      } finally {
        cancelToken?.removeListener(onCancelRequested);
        await subscription.cancel();
      }
      await sink.flush();
      await sink.close();
      sink = null;
      hash.close();
      if (hashSink.value == null) {
        throw const UpdateException('下载未完成，请重试。');
      }
    } on UpdateException {
      rethrow;
    } on UpdateCancelled {
      rethrow;
    } on TimeoutException {
      throw const UpdateException('下载超时，请检查网络后重试。');
    } on SocketException {
      throw const UpdateException('下载中断，请检查网络后重试。');
    } on HandshakeException {
      throw const UpdateException('下载连接不安全，已停止。', retryable: false);
    } on HttpException {
      throw const UpdateException('下载中断，请重试。');
    } finally {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      client.close(force: true);
    }
  }

  Future<String> _sha256OfFile(File file) async {
    final digestSink = _DigestSink();
    final hash = crypto.sha256.startChunkedConversion(digestSink);
    await for (final chunk in file.openRead()) {
      hash.add(chunk);
    }
    hash.close();
    return digestSink.value.toString();
  }

  Future<void> _verifyApkContents({
    required String apkPath,
    required ReleaseManifest manifest,
    required AppRuntimeInfo runtime,
  }) async {
    // 1) ABI：APK 必须包含清单声明的架构原生库。
    final bytes = File(apkPath).readAsBytesSync();
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: false);
    } catch (_) {
      throw const UpdateException('安装包无法读取，请重新下载。');
    }
    final hasAbi = archive.files.any(
      (ArchiveFile file) =>
          file.name.startsWith('lib/${manifest.abi}/') &&
          file.name.endsWith('.so'),
    );
    if (!hasAbi) {
      throw const UpdateException('安装包与声明的设备架构不一致，已停止安装。', retryable: false);
    }
    // 2) 原生归档元数据：包名、versionCode、签名证书兼容性。
    final archiveInfo = await platform.inspectApk(apkPath);
    if (archiveInfo == null) {
      throw const UpdateException('安装包信息无法读取，请重新下载。');
    }
    if (archiveInfo.packageName != runtime.packageName) {
      throw const UpdateException('安装包不属于当前应用，已停止安装。', retryable: false);
    }
    if (manifest.packageName != null &&
        archiveInfo.packageName != manifest.packageName) {
      throw const UpdateException('安装包与更新信息不一致，已停止安装。', retryable: false);
    }
    if (archiveInfo.versionCode != manifest.versionCode) {
      throw const UpdateException('安装包版本与更新信息不一致，已停止安装。', retryable: false);
    }
    if (archiveInfo.versionCode <= runtime.versionCode) {
      throw const UpdateException('不能通过更新安装更低或相同版本。', retryable: false);
    }
    if (runtime.signerSha256.isEmpty ||
        archiveInfo.signerSha256.isEmpty ||
        runtime.signerSha256.toLowerCase() !=
            archiveInfo.signerSha256.toLowerCase()) {
      throw const UpdateException('安装包签名与当前版本不兼容，无法覆盖安装。', retryable: false);
    }
  }

  /// 更新成功后清理旧安装包与残留临时文件；绝不触碰数据库与设置。
  int cleanupOldPackages(int currentVersionCode) {
    final directory = updatesDirectory;
    if (!directory.existsSync()) return 0;
    var removed = 0;
    for (final entity in directory.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name.endsWith('.part')) {
        try {
          entity.deleteSync();
          removed += 1;
        } catch (_) {}
        continue;
      }
      final match = RegExp(r'^(\d+)\.apk$').firstMatch(name);
      if (match == null) continue;
      final code = int.tryParse(match.group(1)!);
      if (code != null && code <= currentVersionCode) {
        try {
          entity.deleteSync();
          removed += 1;
        } catch (_) {}
      }
    }
    return removed;
  }
}
