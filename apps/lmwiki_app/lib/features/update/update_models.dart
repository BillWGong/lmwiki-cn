/// 应用内更新：版本清单、更新状态与错误（ADR 0033）。
///
/// 清单由自有后台公开接口下发，使用 Ed25519 独立签名验证；校验失败时
/// 不展示更新，也不下载任何文件。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../../app/app_info.dart';

/// 更新流程阶段。
enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  installPermissionNeeded,
  installing,
  error,
}

final class ReleaseManifest {
  const ReleaseManifest({
    required this.versionName,
    required this.versionCode,
    required this.channel,
    required this.changelog,
    required this.apkUrl,
    required this.apkSize,
    required this.sha256,
    required this.abi,
    required this.minVersionCode,
    required this.publishedAt,
    required this.signature,
    this.packageName,
    this.minSdk,
    this.signingKeyId,
  });

  final String versionName;
  final int versionCode;
  final String channel;
  final String changelog;
  final String apkUrl;
  final int apkSize;
  final String sha256;
  final String abi;
  final int minVersionCode;
  final String? packageName;
  final int? minSdk;
  final DateTime publishedAt;
  final String signature;
  final String? signingKeyId;

  /// 与服务器 `canonical_manifest_payload` 逐字节一致。
  List<int> get canonicalPayloadBytes {
    final changelogDigest = crypto.sha256
        .convert(utf8.encode(changelog))
        .toString();
    final text = <String>[
      'v1',
      'version_name=$versionName',
      'version_code=$versionCode',
      'channel=$channel',
      'abi=$abi',
      'apk_url=$apkUrl',
      'apk_size=$apkSize',
      'sha256=$sha256',
      'min_version_code=$minVersionCode',
      'package_name=${packageName ?? ''}',
      'published_at=${_canonicalTime(publishedAt)}',
      'changelog_sha256=$changelogDigest',
    ].join('\n');
    return utf8.encode(text);
  }

  /// 严格解析公开接口返回的单条清单；任一字段非法时返回 null。
  static ReleaseManifest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final versionName = raw['version_name'];
    final versionCode = raw['version_code'];
    final channel = raw['channel'];
    final changelog = raw['changelog'];
    final apkUrl = raw['apk_url'];
    final apkSize = raw['apk_size'];
    final sha256 = raw['sha256'];
    final abi = raw['abi'];
    final minVersionCode = raw['min_version_code'];
    final publishedAtRaw = raw['published_at'];
    final signature = raw['signature'];
    final packageName = raw['package_name'];
    final minSdk = raw['min_sdk'];
    final signingKeyId = raw['signing_key_id'];
    final algorithm = raw['signature_algorithm'];
    if (versionName is! String ||
        !RegExp(r'^[0-9A-Za-z][0-9A-Za-z._+-]{0,39}$').hasMatch(versionName)) {
      return null;
    }
    if (versionCode is! int || versionCode <= 0) return null;
    if (channel != 'stable' && channel != 'beta') return null;
    if (changelog is! String || changelog.length > 8000) return null;
    if (apkUrl is! String || !_isHttpsUrl(apkUrl)) return null;
    if (apkSize is! int || apkSize <= 0 || apkSize > 250 * 1024 * 1024) {
      return null;
    }
    if (sha256 is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) {
      return null;
    }
    if (abi is! String || !RegExp(r'^[a-z0-9][a-z0-9_-]{1,31}$').hasMatch(abi)) {
      return null;
    }
    if (minVersionCode is! int || minVersionCode < 0) return null;
    if (publishedAtRaw is! String) return null;
    final publishedAt = DateTime.tryParse(publishedAtRaw);
    if (publishedAt == null) return null;
    if (signature is! String || signature.isEmpty || signature.length > 200) {
      return null;
    }
    if (algorithm != null && algorithm != 'ed25519') return null;
    if (packageName != null && packageName is! String) return null;
    if (minSdk != null && minSdk is! int) return null;
    if (signingKeyId != null && signingKeyId is! String) return null;
    try {
      if (base64Decode(signature).length != 64) return null;
    } on FormatException {
      return null;
    }
    final publishedUtc = publishedAt.toUtc();
    return ReleaseManifest(
      versionName: versionName,
      versionCode: versionCode,
      channel: channel as String,
      changelog: changelog,
      apkUrl: apkUrl,
      apkSize: apkSize,
      sha256: sha256,
      abi: abi,
      minVersionCode: minVersionCode,
      packageName: packageName as String?,
      minSdk: minSdk,
      publishedAt: publishedUtc,
      signature: signature,
      signingKeyId: signingKeyId as String?,
    );
  }

  String get formattedSize {
    final mb = apkSize / (1024 * 1024);
    return '${mb.toStringAsFixed(2)} MB';
  }
}

String _canonicalTime(DateTime value) {
  final utc = value.toUtc();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-${two(utc.day)}'
      'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
}

bool _isHttpsUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

final class UpdateCheckResult {
  const UpdateCheckResult({
    this.release,
    required this.updateAvailable,
    this.reason,
  });

  final ReleaseManifest? release;
  final bool updateAvailable;
  final String? reason;
}

final class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.release,
    this.progress = 0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.message,
    this.apkPath,
    this.autoPrompt = false,
    this.skipped = false,
    this.currentVersionCode = AppInfo.versionCode,
  });

  final UpdatePhase phase;
  final ReleaseManifest? release;

  /// 0..1；未知总大小时为 0。
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final String? message;
  final String? apkPath;

  /// 是否由自动检查触发并需要弹窗提示。
  final bool autoPrompt;
  final bool skipped;
  final int currentVersionCode;

  bool get isBusy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.verifying;

  UpdateState copyWith({
    UpdatePhase? phase,
    ReleaseManifest? release,
    bool clearRelease = false,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    String? message,
    bool clearMessage = false,
    String? apkPath,
    bool clearApkPath = false,
    bool? autoPrompt,
    bool? skipped,
    int? currentVersionCode,
  }) {
    return UpdateState(
      phase: phase ?? this.phase,
      release: clearRelease ? null : (release ?? this.release),
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      message: clearMessage ? null : (message ?? this.message),
      apkPath: clearApkPath ? null : (apkPath ?? this.apkPath),
      autoPrompt: autoPrompt ?? this.autoPrompt,
      skipped: skipped ?? this.skipped,
      currentVersionCode: currentVersionCode ?? this.currentVersionCode,
    );
  }
}

/// 更新相关错误的用户可读说明；普通界面不展示技术栈或异常类型。
final class UpdateException implements Exception {
  const UpdateException(this.message, {this.retryable = true});

  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

final class UpdateCancelled implements Exception {
  const UpdateCancelled();
}
