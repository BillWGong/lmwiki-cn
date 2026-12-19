/// 应用内更新的 Android 原生桥（ADR 0033）。
///
/// 只暴露读取当前安装信息、检查 APK 归档信息、查询/打开「安装未知应用」
/// 权限与调起系统安装器。不执行 APK 内代码，不做静默安装或 Root 绕过，
/// 不读取或修改应用数据库与用户文件。
library;

import 'package:flutter/services.dart';

import '../../app/app_info.dart';

const MethodChannel _channel = MethodChannel(
  'community.lmwiki.lmwiki_app/update',
);

final class AppRuntimeInfo {
  const AppRuntimeInfo({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.supportedAbis,
    required this.signerSha256,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final List<String> supportedAbis;
  final String signerSha256;
}

final class ApkArchiveInfo {
  const ApkArchiveInfo({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.signerSha256,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final String signerSha256;
}

enum InstallOutcome { started, permissionRequired, failed }

abstract interface class UpdatePlatform {
  Future<AppRuntimeInfo> appInfo();

  /// 解析下载完成的 APK 元数据与签名证书；文件损坏或无法解析时返回 null。
  Future<ApkArchiveInfo?> inspectApk(String path);

  Future<bool> canInstallPackages();

  Future<bool> openInstallPermissionSettings();

  Future<InstallOutcome> installApk(String path);
}

final class MethodChannelUpdatePlatform implements UpdatePlatform {
  const MethodChannelUpdatePlatform();

  @override
  Future<AppRuntimeInfo> appInfo() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('appInfo');
      if (raw != null) {
        final packageName = raw['packageName'];
        final versionName = raw['versionName'];
        final versionCode = raw['versionCode'];
        final abis = raw['supportedAbis'];
        final signer = raw['signerSha256'];
        if (packageName is String &&
            versionName is String &&
            versionCode is int &&
            signer is String) {
          return AppRuntimeInfo(
            packageName: packageName,
            versionName: versionName,
            versionCode: versionCode,
            supportedAbis: abis is List
                ? abis.whereType<String>().toList(growable: false)
                : const <String>[],
            signerSha256: signer,
          );
        }
      }
    } on MissingPluginException {
      // 非 Android 平台（开发机）走兜底。
    } on PlatformException {
      // 系统读取失败时退回构建常量，更新流程仍可提示但不自动安装。
    }
    return const AppRuntimeInfo(
      packageName: 'community.lmwiki.lmwiki_app',
      versionName: AppInfo.version,
      versionCode: AppInfo.versionCode,
      supportedAbis: <String>['arm64-v8a'],
      signerSha256: '',
    );
  }

  @override
  Future<ApkArchiveInfo?> inspectApk(String path) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'inspectApk',
        <String, Object?>{'path': path},
      );
      if (raw == null) return null;
      final packageName = raw['packageName'];
      final versionName = raw['versionName'];
      final versionCode = raw['versionCode'];
      final signer = raw['signerSha256'];
      if (packageName is String &&
          versionName is String &&
          versionCode is int &&
          signer is String) {
        return ApkArchiveInfo(
          packageName: packageName,
          versionName: versionName,
          versionCode: versionCode,
          signerSha256: signer,
        );
      }
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    return null;
  }

  @override
  Future<bool> canInstallPackages() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openInstallSettings') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<InstallOutcome> installApk(String path) async {
    try {
      final status = await _channel.invokeMethod<String>(
        'installApk',
        <String, Object?>{'path': path},
      );
      return switch (status) {
        'started' => InstallOutcome.started,
        'permission_required' => InstallOutcome.permissionRequired,
        _ => InstallOutcome.failed,
      };
    } on MissingPluginException {
      return InstallOutcome.failed;
    } on PlatformException {
      return InstallOutcome.failed;
    }
  }
}
