/// 应用内更新状态机（ADR 0033）。
///
/// 避免异步 Provider 状态竞争：控制器不在 build 中同步读取尚未加载完成的
/// 设置，而是在每次检查/下载前显式 `await settingsProvider.future`；
/// 并发触发（启动自动检查 + 手动检查 + 回前台）会合并，不重复请求。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import 'update_models.dart';
import 'update_platform.dart';
import 'update_service.dart';

/// 当前时间来源；测试可覆盖以验证 24 小时节流。
final updateClockProvider = Provider<DateTime Function()>(
  (Ref ref) => DateTime.now,
  name: 'updateClock',
);

final updatePlatformProvider = Provider<UpdatePlatform>(
  (Ref ref) => const MethodChannelUpdatePlatform(),
  name: 'updatePlatform',
);

final updateServiceProvider = Provider<UpdateService>((Ref ref) {
  final environment = ref.watch(appEnvironmentProvider);
  return UpdateService(
    backendUrl: environment.backendUrl,
    platform: ref.watch(updatePlatformProvider),
    dataDirectory: environment.dataDirectory,
    now: ref.watch(updateClockProvider),
  );
}, name: 'updateService');

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(
      UpdateController.new,
      name: 'update',
    );

class UpdateController extends Notifier<UpdateState> {
  static const Duration autoCheckInterval = Duration(hours: 24);

  bool _autoStarted = false;
  bool _checking = false;
  bool _downloading = false;
  DownloadCancelToken? _downloadToken;
  int? _promptedVersion;
  AppRuntimeInfo? _runtime;

  @override
  UpdateState build() {
    ref.onDispose(() {
      _downloadToken?.cancel();
    });
    return const UpdateState();
  }

  DateTime _now() => ref.read(updateClockProvider)().toUtc();

  Future<AppRuntimeInfo> _loadRuntime() async {
    final cached = _runtime;
    if (cached != null) return cached;
    final info = await ref.read(updatePlatformProvider).appInfo();
    _runtime = info;
    return info;
  }

  /// 应用启动后非阻塞调用：24 小时内最多自动检查一次。
  Future<void> autoCheck() async {
    if (_autoStarted) return;
    _autoStarted = true;
    try {
      final settings = await ref.read(settingsProvider.future);
      if (ref.read(appEnvironmentProvider).backendUrl == null) return;
      final runtime = await _loadRuntime();
      // 更新成功后清理旧安装包；不触碰数据库与设置。
      try {
        ref.read(updateServiceProvider).cleanupOldPackages(runtime.versionCode);
      } catch (_) {}
      final last = settings.lastUpdateCheckAt;
      if (last != null &&
          _now().difference(last.toUtc()) < autoCheckInterval) {
        return;
      }
      await _performCheck(manual: false);
    } catch (_) {
      // 自动检查失败保持静默，不打断阅读。
    }
  }

  /// 设置页「检查更新」：绕过 24 小时节流。
  Future<void> checkManually() => _performCheck(manual: true);

  Future<void> _performCheck({required bool manual}) async {
    if (_checking) return;
    if (_downloading) return;
    _checking = true;
    state = state.copyWith(
      phase: UpdatePhase.checking,
      autoPrompt: false,
      clearMessage: true,
      clearApkPath: true,
      progress: 0,
      receivedBytes: 0,
      totalBytes: 0,
    );
    try {
      // 显式等待设置加载完成，避免在异步设置就绪前读写默认值。
      final settings = await ref.read(settingsProvider.future);
      final runtime = await _loadRuntime();
      await ref
          .read(settingsProvider.notifier)
          .recordUpdateCheck(_now());
      final service = ref.read(updateServiceProvider);
      final result = await service.checkForUpdate(
        currentVersionCode: runtime.versionCode,
      );
      if (!ref.mounted) return;
      final release = result.release;
      final skipped =
          release != null &&
          settings.skippedUpdateVersionCode == release.versionCode;
      if (result.updateAvailable && release != null) {
        final autoPrompt =
            !manual &&
            !skipped &&
            _promptedVersion != release.versionCode;
        state = UpdateState(
          phase: UpdatePhase.available,
          release: release,
          autoPrompt: autoPrompt,
          skipped: skipped,
          currentVersionCode: runtime.versionCode,
        );
      } else {
        state = UpdateState(
          phase: UpdatePhase.upToDate,
          release: release,
          skipped: skipped,
          currentVersionCode: runtime.versionCode,
          message: result.reason == 'no_release'
              ? '暂未获取到新版本信息。'
              : '已是最新版本。',
        );
      }
    } on UpdateException catch (error) {
      if (!ref.mounted) return;
      if (manual) {
        state = state.copyWith(
          phase: UpdatePhase.error,
          message: error.message,
          autoPrompt: false,
          clearRelease: true,
          clearApkPath: true,
        );
      } else {
        state = state.copyWith(
          phase: UpdatePhase.idle,
          clearMessage: true,
          autoPrompt: false,
        );
      }
    } catch (_) {
      if (!ref.mounted) return;
      if (manual) {
        state = state.copyWith(
          phase: UpdatePhase.error,
          message: '暂时无法检查更新，请稍后重试。',
          autoPrompt: false,
          clearRelease: true,
          clearApkPath: true,
        );
      } else {
        state = state.copyWith(
          phase: UpdatePhase.idle,
          clearMessage: true,
          autoPrompt: false,
        );
      }
    } finally {
      _checking = false;
    }
  }

  /// 弹窗已展示：本次会话不再重复弹出同一版本。
  void markPrompted() {
    final release = state.release;
    if (release != null) _promptedVersion = release.versionCode;
    if (state.autoPrompt) {
      state = state.copyWith(autoPrompt: false);
    }
  }

  /// 稍后更新：仅关闭弹窗，不改变版本记录。
  void dismissPrompt() {
    markPrompted();
  }

  /// 跳过当前版本：不再自动弹窗提示该 versionCode。
  Future<void> skipCurrentVersion() async {
    final release = state.release;
    if (release == null) return;
    _promptedVersion = release.versionCode;
    try {
      await ref.read(settingsProvider.future);
      await ref
          .read(settingsProvider.notifier)
          .skipUpdateVersion(release.versionCode);
    } catch (_) {}
    if (!ref.mounted) return;
    state = state.copyWith(skipped: true, autoPrompt: false);
  }

  /// 恢复被跳过的版本提示。
  Future<void> restoreSkippedVersion() async {
    try {
      await ref.read(settingsProvider.future);
      await ref.read(settingsProvider.notifier).clearSkippedUpdateVersion();
    } catch (_) {}
    if (!ref.mounted) return;
    state = state.copyWith(skipped: false);
  }

  /// 下载并校验更新包；失败后可直接再次调用重试。
  Future<void> download() async {
    final release = state.release;
    if (release == null || _downloading) return;
    if (state.phase == UpdatePhase.installing) return;
    _downloading = true;
    final token = DownloadCancelToken();
    _downloadToken = token;
    state = state.copyWith(
      phase: UpdatePhase.downloading,
      progress: 0,
      receivedBytes: 0,
      totalBytes: release.apkSize,
      clearMessage: true,
      clearApkPath: true,
      autoPrompt: false,
    );
    try {
      final runtime = await _loadRuntime();
      if (!ref.mounted) return;
      final path = await ref
          .read(updateServiceProvider)
          .downloadAndVerify(
            manifest: release,
            runtime: runtime,
            cancelToken: token,
            onProgress: (int received, int total) {
              if (!ref.mounted) return;
              if (state.phase != UpdatePhase.downloading) return;
              state = state.copyWith(
                progress: total > 0 ? received / total : 0,
                receivedBytes: received,
                totalBytes: total,
              );
            },
            onVerifying: () {
              if (!ref.mounted) return;
              state = state.copyWith(phase: UpdatePhase.verifying);
            },
          );
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.readyToInstall,
        apkPath: path,
        progress: 1,
        receivedBytes: release.apkSize,
        totalBytes: release.apkSize,
        clearMessage: true,
        autoPrompt: false,
      );
    } on UpdateCancelled {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.available,
        progress: 0,
        receivedBytes: 0,
        totalBytes: 0,
        clearApkPath: true,
        message: '已取消下载。',
        autoPrompt: false,
      );
    } on UpdateException catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.error,
        progress: 0,
        receivedBytes: 0,
        totalBytes: 0,
        clearApkPath: true,
        message: error.message,
        autoPrompt: false,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.error,
        progress: 0,
        receivedBytes: 0,
        totalBytes: 0,
        clearApkPath: true,
        message: '下载失败，请稍后重试。',
        autoPrompt: false,
      );
    } finally {
      _downloading = false;
      if (identical(_downloadToken, token)) _downloadToken = null;
    }
  }

  /// 下载完成后重试（错误态回到下载流程）。
  Future<void> retryDownload() => download();

  void cancelDownload() {
    _downloadToken?.cancel();
  }

  /// 调起 Android 系统安装器；权限不足时先引导开启。
  Future<void> install() async {
    final release = state.release;
    final path = state.apkPath;
    if (release == null || path == null) return;
    if (state.phase == UpdatePhase.installing) return;
    final platform = ref.read(updatePlatformProvider);
    try {
      final allowed = await platform.canInstallPackages();
      if (!allowed) {
        if (!ref.mounted) return;
        state = state.copyWith(
          phase: UpdatePhase.installPermissionNeeded,
          message: '请允许本应用安装其他应用，返回后即可继续安装。',
          autoPrompt: false,
        );
        return;
      }
      final outcome = await platform.installApk(path);
      if (!ref.mounted) return;
      switch (outcome) {
        case InstallOutcome.started:
          state = state.copyWith(
            phase: UpdatePhase.installing,
            message: '请在系统安装界面确认更新。',
            autoPrompt: false,
          );
        case InstallOutcome.permissionRequired:
          state = state.copyWith(
            phase: UpdatePhase.installPermissionNeeded,
            message: '请允许本应用安装其他应用，返回后即可继续安装。',
            autoPrompt: false,
          );
        case InstallOutcome.failed:
          state = state.copyWith(
            phase: UpdatePhase.error,
            message: '无法打开系统安装界面，请稍后重试。',
            autoPrompt: false,
          );
      }
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.error,
        message: '无法打开系统安装界面，请稍后重试。',
        autoPrompt: false,
      );
    }
  }

  Future<void> openInstallPermissionSettings() async {
    await ref.read(updatePlatformProvider).openInstallPermissionSettings();
  }

  /// 从系统安装界面或设置返回前台时更新状态。
  ///
  /// 用户取消安装时回到「可安装」，保留已校验的安装包；安装成功后的新进程
  /// 会在启动时通过清理逻辑删除旧包。
  Future<void> handleAppResumed() async {
    final release = state.release;
    if (release == null) return;
    if (state.phase == UpdatePhase.installPermissionNeeded) {
      final allowed = await ref.read(updatePlatformProvider).canInstallPackages();
      if (!ref.mounted) return;
      if (allowed) {
        state = state.copyWith(
          phase: UpdatePhase.readyToInstall,
          message: '权限已开启，可以安装更新。',
        );
      }
      return;
    }
    if (state.phase != UpdatePhase.installing) return;
    _runtime = null;
    final runtime = await _loadRuntime();
    if (!ref.mounted) return;
    if (runtime.versionCode > release.versionCode) {
      try {
        ref.read(updateServiceProvider).cleanupOldPackages(runtime.versionCode);
      } catch (_) {}
      state = UpdateState(
        phase: UpdatePhase.upToDate,
        release: release,
        currentVersionCode: runtime.versionCode,
        message: '更新已完成。',
      );
      return;
    }
    state = state.copyWith(
      phase: UpdatePhase.readyToInstall,
      message: '安装已取消，可再次安装。',
      autoPrompt: false,
    );
  }
}
