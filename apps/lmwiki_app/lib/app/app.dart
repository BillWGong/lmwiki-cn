/// 应用根组件与生命周期协调。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bootstrap/app_providers.dart';
import '../core/analytics.dart';
import '../core/app_settings.dart';
import '../core/frame_health.dart';
import '../core/orientation_policy.dart';
import '../core/sync_status.dart';
import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_spacing.dart';
import '../design_system/app_theme.dart';
import '../design_system/app_typography.dart';
import '../features/community/official_session_coordinator.dart';
import '../features/update/update_ui.dart';
import '../navigation/app_router.dart';
import 'app_info.dart';

/// 根导航 Key：供启动更新弹窗在全局导航器上展示。
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class LmWikiApp extends ConsumerWidget {
  const LmWikiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final motion = ref.watch(motionConfigProvider);
    final serif = settings.readingFont == ReadingFont.serif;
    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      routerConfig: router,
      theme: AppTheme.light(serifBody: serif),
      darkTheme: AppTheme.dark(serifBody: serif),
      themeMode: switch (settings.theme) {
        ThemePreference.system => ThemeMode.system,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
      },
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (BuildContext context, Widget? child) => AppMotionScope(
        config: motion,
        child: AnalyticsGate(
          child: OrientationPolicy(
            child: OfficialSessionCoordinator(
              child: LifecycleSync(
                child: FrameHealthMonitor(
                  child: UpdatePromptHost(
                    navigatorKey: appNavigatorKey,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 使用统计与隐私同意：首次启动在界面上方显示选择，未同意不上报。
class AnalyticsGate extends ConsumerStatefulWidget {
  const AnalyticsGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AnalyticsGate> createState() => _AnalyticsGateState();
}

class _AnalyticsGateState extends ConsumerState<AnalyticsGate>
    with WidgetsBindingObserver {
  bool _launchReported = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(ref.read(analyticsReporterProvider)?.flush());
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final reporter = ref.read(analyticsReporterProvider);
    if (reporter != null) {
      reporter.track('app_foreground');
      unawaited(reporter.flush());
    }
    unawaited(ref.read(remoteConfigProvider.notifier).refresh());
  }

  /// 首次拿到可用上报器时上报启动事件。
  ///
  /// 不能写在设置变更回调里直接读取上报器：设置刚加载完成时依赖它的
  /// Provider 尚未重算，读到的是 null（真机上导致从未上报）。
  void _scheduleLaunch(AnalyticsReporter reporter) {
    if (_launchReported) return;
    _launchReported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      reporter.track('app_open');
      unawaited(reporter.flush());
    });
  }

  @override
  Widget build(BuildContext context) {
    final reporter = ref.watch(analyticsReporterProvider);
    if (reporter != null) _scheduleLaunch(reporter);
    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.value;
    final environment = ref.watch(appEnvironmentProvider);
    final needsConsent =
        environment.backendUrl != null &&
        settings != null &&
        !settings.hasAnalyticsConsent;
    return Stack(
      children: <Widget>[
        widget.child,
        if (needsConsent) const Positioned.fill(child: _PrivacyConsentOverlay()),
      ],
    );
  }
}

class _PrivacyConsentOverlay extends ConsumerWidget {
  const _PrivacyConsentOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> decide(bool analytics) async {
      try {
        await ref
            .read(settingsProvider.notifier)
            .acceptPrivacyConsent(analytics: analytics);
      } catch (_) {
        // 设置写入失败时保持未同意状态，下次启动重新征询。
      }
    }

    return Material(
      color: const Color(0xD9000000),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 460),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.nav),
              ),
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('隐私与统计', style: context.text.heading),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '为了解功能使用情况，应用会在你同意后上报：启动与回到前台的次数、'
                    '打开的词条标识、应用版本与系统平台。',
                    style: context.text.caption.copyWith(
                      color: context.colors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '如果在应用内登录了 Wikidot 账号，还会记录公开用户名，'
                    '用于统计登录用户。不会上传正文、搜索词、Cookie、凭据或广告标识。',
                    style: context.text.caption.copyWith(
                      color: context.colors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '可随时在「设置 → 隐私与统计」关闭统计或重置匿名标识。',
                    style: context.text.caption.copyWith(
                      color: context.colors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => decide(true),
                      child: const Text('同意并继续'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => decide(false),
                      child: const Text('仅阅读，不参与统计'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 前后台切换：回到前台时按间隔触发一次增量同步。
class LifecycleSync extends ConsumerStatefulWidget {
  const LifecycleSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LifecycleSync> createState() => _LifecycleSyncState();
}

class _LifecycleSyncState extends ConsumerState<LifecycleSync>
    with WidgetsBindingObserver {
  static const Duration _interval = Duration(hours: 6);
  DateTime? _lastAttempt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      // 进程可能随时被系统回收，进后台时把性能样本落盘。
      ref.read(perfTraceProvider).flush(fsync: false);
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final now = DateTime.now();
    final last = _lastAttempt;
    if (last != null && now.difference(last) < _interval) return;
    final status = ref.read(syncStatusProvider).value;
    if (status == null || !status.hasIndex || status.busy) return;
    _lastAttempt = now;
    // 索引过期（>24h）时做全量目录刷新，否则走 sitemap 增量；均不阻塞界面。
    final stale = status.indexStale;
    ref.read(syncStatusProvider.notifier).syncNow(incremental: !stale);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
