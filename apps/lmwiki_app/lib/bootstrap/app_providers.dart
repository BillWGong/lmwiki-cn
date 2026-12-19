/// Riverpod 依赖图：初始化、设置、仓库与同步状态。
///
/// 约定（`docs/ARCHITECTURE.md` 第 7 节）：
/// - widget 不直接调用 repository，必须经 provider；
/// - 每个页面一个 Notifier；
/// - 数据库 / 调度器 / 仓库均为应用级单例，由 [AppBootstrap] 持有。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:path/path.dart' as p;

import '../core/analytics.dart';
import '../core/app_settings.dart';
import '../core/remote_config.dart';
import '../core/device_profile_reader.dart';
import '../core/motion_profile.dart';
import '../core/perf_trace.dart';
import '../core/settings_store.dart';
import '../core/storage_usage.dart';
import '../features/article/media/media_loader.dart';
import '../features/editor/local_draft_store.dart';
import 'app_bootstrap.dart';
import 'app_environment.dart';
import 'app_services.dart';

/// 运行环境：必须在 `ProviderScope.overrides` 中提供。
final appEnvironmentProvider = Provider<AppEnvironment>(
  (Ref ref) => throw StateError('appEnvironmentProvider 未配置'),
  name: 'appEnvironment',
);

final settingsStoreProvider = Provider<SettingsStore>(
  (Ref ref) =>
      SettingsStore(File(ref.watch(appEnvironmentProvider).settingsPath)),
  name: 'settingsStore',
);

/// 正文图片加载器：独立于词条请求预算，有并发与数量上限（ADR 0017）。
final mediaLoaderProvider = Provider<MediaLoader>((Ref ref) {
  final loader = MediaLoader();
  ref.onDispose(loader.close);
  return loader;
}, name: 'mediaLoader');

/// 本地性能采样；报告写在应用私有目录，不上报。
final perfTraceProvider = Provider<PerfTrace>((Ref ref) {
  final environment = ref.watch(appEnvironmentProvider);
  return PerfTrace(File(p.join(environment.dataDirectory.path, 'perf.json')))
    ..restore();
}, name: 'perfTrace');

final settingsProvider = AsyncNotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
  name: 'settings',
  retry: (int retryCount, Object error) => null,
);

/// 使用统计上报器；未同意、已关闭或未配置后台地址时为 null。
///
/// 只监听「是否生效」与设备标识，避免改主题等设置时重建上报器。
final analyticsReporterProvider = Provider<AnalyticsReporter?>((Ref ref) {
  final environment = ref.watch(appEnvironmentProvider);
  final state = ref.watch(
    settingsProvider.select((AsyncValue<AppSettings> value) {
      final settings = value.value ?? AppSettings.defaults;
      return (settings.analyticsActive, settings.analyticsDeviceId);
    }),
  );
  final endpoint = environment.backendUrl;
  final deviceId = state.$2;
  if (endpoint == null || !state.$1 || deviceId == null) return null;
  final reporter = AnalyticsReporter(
    endpoint: endpoint,
    installationId: deviceId,
  );
  ref.onDispose(reporter.dispose);
  return reporter;
}, name: 'analyticsReporter');

/// 远程公告、首页 Banner 与远程配置；失败保持静默，不影响本地阅读。
final remoteConfigProvider =
    AsyncNotifierProvider<RemoteConfigController, RemoteConfigSnapshot?>(
      RemoteConfigController.new,
      name: 'remoteConfig',
      retry: (int retryCount, Object error) => null,
    );

class RemoteConfigController extends AsyncNotifier<RemoteConfigSnapshot?> {
  DateTime? _fetchedAt;

  @override
  Future<RemoteConfigSnapshot?> build() => _load();

  /// 回到前台或下拉刷新时拉取；非强制请求 30 分钟内不重复请求。
  Future<void> refresh({bool force = false}) async {
    final last = _fetchedAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 30)) {
      return;
    }
    final next = await _load();
    if (!ref.mounted) return;
    if (next != null) {
      state = AsyncData<RemoteConfigSnapshot?>(next);
    }
  }

  Future<RemoteConfigSnapshot?> _load() async {
    final endpoint = ref.read(appEnvironmentProvider).backendUrl;
    if (endpoint == null) return null;
    final snapshot = await fetchRemoteConfig(endpoint);
    if (snapshot != null) _fetchedAt = DateTime.now();
    return snapshot;
  }
}

/// 设备能力读取入口；测试可覆盖为固定结果。
final deviceProfileReaderProvider = Provider<DeviceProfileReader>(
  (Ref ref) => const DeviceProfileReader(),
  name: 'deviceProfileReader',
);

/// 只读取一次设备能力，不运行基准测试、不读取硬件标识。
final deviceProfileProvider = FutureProvider<DeviceProfile>(
  (Ref ref) => ref.watch(deviceProfileReaderProvider).read(),
  name: 'deviceProfile',
  retry: (int retryCount, Object error) => null,
);

/// 智能模式因持续掉帧降档的次数：单向、最多两级、10 分钟冷却。
final smartDowngradeProvider =
    NotifierProvider<SmartDowngradeController, int>(
      SmartDowngradeController.new,
      name: 'smartDowngrade',
    );

class SmartDowngradeController extends Notifier<int> {
  DateTime? _last;

  @override
  int build() => 0;

  /// 是否允许再降一档，避免档位频繁来回切换。
  bool get canDemote {
    if (state >= 2) return false;
    final last = _last;
    return last == null ||
        DateTime.now().difference(last) >= const Duration(minutes: 10);
  }

  void demote() {
    if (!canDemote) return;
    state += 1;
    _last = DateTime.now();
  }
}

/// 实际生效的性能档位；智能模式可能因持续掉帧降档。
final effectivePerformanceModeProvider = Provider<PerformanceMode>((Ref ref) {
  final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
  if (settings.performanceMode != PerformanceMode.smart) {
    return settings.performanceMode;
  }
  final device =
      ref.watch(deviceProfileProvider).value ?? DeviceProfile.unknown;
  var mode = MotionConfig.smartTier(device);
  final steps = ref.watch(smartDowngradeProvider);
  for (var index = 0; index < steps; index++) {
    mode = MotionConfig.demote(mode);
  }
  return mode;
});

/// 全局动效配置；页面不得再自行判断档位。
final motionConfigProvider = Provider<MotionConfig>((Ref ref) {
  final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
  if (settings.performanceMode == PerformanceMode.custom) {
    return settings.customMotion;
  }
  return MotionConfig.preset(ref.watch(effectivePerformanceModeProvider));
}, name: 'motionConfig');

final bootstrapProvider =
    AsyncNotifierProvider<BootstrapController, AppServices>(
      BootstrapController.new,
      name: 'bootstrap',
      retry: (int retryCount, Object error) => null,
    );

/// 初始化完成后的仓库入口；未完成时保持 loading。
final repositoryProvider = FutureProvider<LmWikiRepository>(
  (Ref ref) async {
    final services = await ref.watch(bootstrapProvider.future);
    return services.repository;
  },
  name: 'repository',
  retry: (int retryCount, Object error) => null,
);

/// 本地编辑草稿（JSON 文件，不上传、不进 SQLite）。
final localDraftStoreProvider = Provider<LocalDraftStore>((Ref ref) {
  final environment = ref.watch(appEnvironmentProvider);
  return LocalDraftStore(
    File(p.join(environment.dataDirectory.path, 'edit_drafts.json')),
  );
}, name: 'localDraftStore');

/// 应用可测量的存储占用；只读目录大小，不改动数据。
final storageUsageProvider = FutureProvider<StorageUsage>((Ref ref) async {
  final environment = ref.watch(appEnvironmentProvider);
  final repository = await ref.watch(repositoryProvider.future);
  final rawCache = repository.stats()['cacheBytes'];
  final cacheBytes = rawCache is num ? rawCache.toInt() : 0;
  return readStorageUsage(
    dataDirectory: environment.dataDirectory,
    databasePath: environment.databasePath,
    articleCacheBytes: cacheBytes,
  );
}, name: 'storageUsage', retry: (int retryCount, Object error) => null);

/// 社区只读服务（论坛、成员列表、公开用户资料）；只在内存缓存。
final communityProvider = FutureProvider<CommunityService>(
  (Ref ref) async {
    final services = await ref.watch(bootstrapProvider.future);
    return services.community;
  },
  name: 'community',
  retry: (int retryCount, Object error) => null,
);

/// 网络可用性（由实际请求结果驱动，不做主动探测）。
final networkStatusProvider = NotifierProvider<NetworkStatusController, bool>(
  NetworkStatusController.new,
  name: 'networkStatus',
);

class NetworkStatusController extends Notifier<bool> {
  @override
  bool build() => false;

  void markOffline() {
    if (!state) state = true;
  }

  void markOnline() {
    if (state) state = false;
  }
}

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final settings = await ref.watch(settingsStoreProvider).load();
    // 设置先于页面加载完成时，立即把预算开关应用到运行中的账本。
    unawaited(_applyBudget(settings));
    return settings;
  }

  Future<void> setTheme(ThemePreference theme) =>
      _update((AppSettings s) => s.copyWith(theme: theme));

  Future<void> setReadingFont(ReadingFont font) =>
      _update((AppSettings s) => s.copyWith(readingFont: font));

  Future<void> setReadingScale(ReadingScale scale) =>
      _update((AppSettings s) => s.copyWith(readingScale: scale));

  Future<void> setReadingLineHeight(ReadingLineHeight height) =>
      _update((AppSettings s) => s.copyWith(readingLineHeight: height));

  Future<void> setCacheLimit(int limit) =>
      _update((AppSettings s) => s.copyWith(cacheLimit: limit));

  Future<void> setSubscribedTags(List<String> tags) =>
      _update((AppSettings s) => s.copyWith(subscribedTags: tags));

  /// 每日请求总量限制。关闭后仍保留频率、并发与 429 保护，不清空账本。
  Future<void> setDailyBudgetEnabled(bool enabled) async {
    await _update((AppSettings s) => s.copyWith(dailyBudgetEnabled: enabled));
    final current = state.value;
    if (current != null) await _applyBudget(current);
  }

  Future<void> setWebOpenMode(WebOpenMode mode) =>
      _update((AppSettings s) => s.copyWith(webOpenMode: mode));

  /// 指定浏览器包名；null 表示跟随系统默认。
  Future<void> setWebBrowserPackage(String? package) => _update(
    (AppSettings s) => package == null
        ? s.copyWith(clearWebBrowserPackage: true)
        : s.copyWith(webBrowserPackage: package),
  );

  Future<void> setPerformanceMode(PerformanceMode mode) =>
      _update((AppSettings s) => s.copyWith(performanceMode: mode));

  Future<void> setCustomMotion(MotionConfig config) =>
      _update((AppSettings s) => s.copyWith(customMotion: config));

  /// 恢复默认：智能匹配 + 均衡档自定义项。
  Future<void> resetMotionSettings() => _update(
    (AppSettings s) => s.copyWith(
      performanceMode: PerformanceMode.smart,
      customMotion: MotionConfig.balanced,
    ),
  );

  Future<void> setLandscapeEnabled(bool enabled) =>
      _update((AppSettings s) => s.copyWith(landscapeEnabled: enabled));

  /// 记录上次确认的官方账号公开身份；不写入任何凭据。
  Future<void> rememberOfficialAccount(OfficialAccountCache account) =>
      _update((AppSettings s) {
        final current = s.officialAccount;
        if (current != null &&
            current.name == account.name &&
            current.profileUrl == account.profileUrl &&
            current.avatarUrl == account.avatarUrl) {
          return s;
        }
        return s.copyWith(officialAccount: account);
      });

  /// 记录一次搜索词；去重并保留最近 6 条，只写本机设置文件。
  Future<void> recordSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return Future<void>.value();
    return _update((AppSettings s) => s.withRecentSearch(trimmed));
  }

  /// 记录隐私政策同意结果；拒绝统计时保持「仅阅读」。
  Future<void> acceptPrivacyConsent({required bool analytics}) => _update(
    (AppSettings s) => s.copyWith(
      analyticsConsentVersion: AppSettings.privacyVersion,
      analyticsEnabled: analytics,
      analyticsDeviceId: s.analyticsDeviceId ?? generateAnalyticsDeviceId(),
    ),
  );

  /// 开启或关闭使用统计；开启时补齐同意版本与匿名标识。
  Future<void> setAnalyticsEnabled(bool enabled) => _update(
    (AppSettings s) => s.copyWith(
      analyticsEnabled: enabled,
      analyticsConsentVersion: enabled
          ? AppSettings.privacyVersion
          : s.analyticsConsentVersion,
      analyticsDeviceId: enabled
          ? (s.analyticsDeviceId ?? generateAnalyticsDeviceId())
          : s.analyticsDeviceId,
    ),
  );

  /// 重置匿名标识；旧标识对应的历史事件仍按保留期自动删除。
  Future<void> resetAnalyticsDeviceId() => _update(
    (AppSettings s) => s.copyWith(analyticsDeviceId: generateAnalyticsDeviceId()),
  );

  /// 记录「仅一次」公告已展示（只保留最近 100 条）。
  Future<void> markAnnouncementOnceSeen(int id) => _update((AppSettings s) {
    if (s.seenAnnouncementIds.contains(id)) return s;
    final next = <int>[...s.seenAnnouncementIds, id];
    while (next.length > 100) {
      next.removeAt(0);
    }
    return s.copyWith(seenAnnouncementIds: next);
  });

  /// 记录「每日一次」公告在 [day] 已展示（本地日期键 `YYYY-MM-DD`）。
  Future<void> markAnnouncementDailySeen(int id, String day) =>
      _update((AppSettings s) {
        if (s.announcementDailySeen['$id'] == day) return s;
        final next = <String, String>{
          ...s.announcementDailySeen,
          '$id': day,
        };
        while (next.length > 100) {
          next.remove(next.keys.first);
        }
        return s.copyWith(announcementDailySeen: next);
      });

  Future<void> clearRecentSearches() =>
      _update((AppSettings s) => s.copyWith(recentSearches: const <String>[]));

  /// 记录一次更新检查时间（用于 24 小时自动检查节流）。
  Future<void> recordUpdateCheck(DateTime at) => _update(
    (AppSettings s) => s.copyWith(lastUpdateCheckAt: at.toUtc()),
  );

  /// 跳过指定 versionCode 的自动更新提示。
  Future<void> skipUpdateVersion(int versionCode) => _update(
    (AppSettings s) => s.copyWith(skippedUpdateVersionCode: versionCode),
  );

  /// 恢复被跳过的版本提示。
  Future<void> clearSkippedUpdateVersion() => _update(
    (AppSettings s) => s.copyWith(clearSkippedUpdateVersionCode: true),
  );

  Future<void> _applyBudget(AppSettings settings) async {
    try {
      final services = await ref.read(bootstrapProvider.future);
      services.budget.setDailyLimit(
        settings.dailyBudgetEnabled ? services.environment.dailyBudget : null,
      );
    } catch (_) {
      // 初始化失败时由页面重试；预算默认值与 environment 一致。
    }
  }

  Future<void> _update(AppSettings Function(AppSettings) transform) async {
    final current = state.value ?? AppSettings.defaults;
    final next = transform(current);
    state = AsyncData<AppSettings>(next);
    try {
      await ref.read(settingsStoreProvider).save(next);
    } catch (error, stackTrace) {
      // 立即生效但持久化失败：回退到旧值，避免「看起来保存了」。
      state = AsyncData<AppSettings>(current);
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}

class BootstrapController extends AsyncNotifier<AppServices> {
  @override
  Future<AppServices> build() async {
    final environment = ref.watch(appEnvironmentProvider);
    final watch = Stopwatch()..start();
    final services = await AppBootstrap.ensureStarted(environment);
    _record(watch);
    return services;
  }

  /// 初始化失败后的手动重试。
  Future<void> retry() async {
    state = const AsyncLoading<AppServices>();
    final watch = Stopwatch()..start();
    state = await AsyncValue.guard(() async {
      final environment = ref.read(appEnvironmentProvider);
      await AppBootstrap.shutdown();
      return AppBootstrap.ensureStarted(environment);
    });
    _record(watch);
  }

  void _record(Stopwatch watch) {
    watch.stop();
    final trace = ref.read(perfTraceProvider);
    trace.record('bootstrap', watch.elapsed);
    trace.flush();
  }
}
