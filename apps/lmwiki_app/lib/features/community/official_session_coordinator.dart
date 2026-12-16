/// 官方会话根级协调：冷启动恢复身份、静默复验、结果持久化。
///
/// 隐藏 WebView 不挂在「我的」页面里：页面重建或列表滚动不得中断验证。
/// 只保存公开用户名/头像/主页与确认时间，不接触 Cookie 或令牌。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import 'official_session.dart';
import 'session_probe.dart';

class OfficialSessionCoordinator extends ConsumerStatefulWidget {
  const OfficialSessionCoordinator({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OfficialSessionCoordinator> createState() =>
      _OfficialSessionCoordinatorState();
}

class _OfficialSessionCoordinatorState
    extends ConsumerState<OfficialSessionCoordinator> {
  String? _reportedUser;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final settings = ref.read(settingsProvider).value;
      if (settings != null) _restore(settings);
    });
  }

  void _restore(AppSettings settings) {
    final cached = settings.officialAccount;
    if (cached == null || !cached.isUsable) return;
    final session = ref.read(officialSessionProvider);
    if (session.identity != null) return;
    if (session.status != OfficialSessionStatus.unverified &&
        session.status != OfficialSessionStatus.unavailable) {
      return;
    }
    ref
        .read(officialSessionProvider.notifier)
        .restore(
          identity: OfficialIdentity(
            name: cached.name,
            profileUrl: cached.profileUrl,
            avatarUrl: cached.avatarUrl,
          ),
          verifiedAt: cached.verifiedAt,
        );
  }

  void _remember(OfficialSessionState session) {
    final identity = session.identity;
    if (!session.isSignedIn || identity == null || !identity.isUsable) return;
    if (_reportedUser != identity.name) {
      final reporter = ref.read(analyticsReporterProvider);
      if (reporter != null) {
        _reportedUser = identity.name;
        // 只上报公开用户名，用于后台的登录用户统计（ADR 0031）。
        reporter.track('session_signed_in', username: identity.name);
      }
    }
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .rememberOfficialAccount(
            OfficialAccountCache(
              name: identity.name,
              profileUrl: identity.profileUrl,
              avatarUrl: identity.avatarUrl,
              verifiedAt: session.checkedAt ?? DateTime.now().toUtc(),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (
      AsyncValue<AppSettings>? previous,
      AsyncValue<AppSettings> next,
    ) {
      final settings = next.value;
      if (settings == null) return;
      _restore(settings);
      final before = previous?.value;
      if (before != null &&
          before.webOpenMode != WebOpenMode.inApp &&
          settings.webOpenMode == WebOpenMode.inApp) {
        final session = ref.read(officialSessionProvider);
        if (!session.isSignedIn) {
          ref.read(officialSessionProvider.notifier).requestVerification();
          ref.read(sessionProbeRequestProvider.notifier).request();
        }
      }
    });
    ref.listen<OfficialSessionState>(officialSessionProvider, (
      OfficialSessionState? previous,
      OfficialSessionState next,
    ) {
      _remember(next);
    });

    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.value ?? AppSettings.defaults;
    final session = ref.watch(officialSessionProvider);
    final environment = ref.watch(appEnvironmentProvider);
    final generation = ref.watch(sessionProbeRequestProvider);
    final canProbe =
        environment.transportFactory == null &&
        !settingsAsync.isLoading &&
        settings.webOpenMode == WebOpenMode.inApp &&
        session.status == OfficialSessionStatus.unverified;
    return Stack(
      children: <Widget>[
        widget.child,
        if (canProbe)
          Positioned(
            left: 0,
            top: 0,
            child: SizedBox(
              width: 1,
              height: 1,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: SessionProbe(
                    key: ValueKey<String>('session-probe-$generation'),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
