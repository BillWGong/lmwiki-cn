/// 应用根组件与生命周期协调。
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bootstrap/app_providers.dart';
import '../core/app_settings.dart';
import '../core/frame_health.dart';
import '../core/orientation_policy.dart';
import '../core/sync_status.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_theme.dart';
import '../features/community/official_session_coordinator.dart';
import '../navigation/app_router.dart';
import 'app_info.dart';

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
        child: OrientationPolicy(
          child: OfficialSessionCoordinator(
            child: LifecycleSync(
              child: FrameHealthMonitor(
                child: child ?? const SizedBox.shrink(),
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
    // 后台增量：不阻塞界面，失败只体现在同步状态里。
    ref.read(syncStatusProvider.notifier).syncNow(incremental: true);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
