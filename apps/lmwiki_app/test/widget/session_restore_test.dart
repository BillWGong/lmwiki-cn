/// 冷启动会话恢复（AUTH-07）：先展示上次确认身份，再静默复验。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/features/community/official_session.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/memory_settings_store.dart';
import '../support/test_env.dart';
import '../support/ui.dart';

final OfficialAccountCache _cached = OfficialAccountCache(
  name: 'H_W',
  profileUrl: 'https://www.wikidot.com/user:info/h-w',
  avatarUrl: 'https://www.wikidot.com/avatar.php?userid=1',
  verifiedAt: DateTime.utc(2026, 12, 13, 8),
);

void main() {
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  testWidgets('冷启动立即显示缓存身份，超时后仍保留并提示重新验证', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = createTestEnvironment(
      index: <ArticleIndexEntry>[sampleEntry(slug: '/kang', title: 'KANG虚拟机')],
    );
    final store = MemorySettingsStore(
      AppSettings.defaults.copyWith(officialAccount: _cached),
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tapNav(tester, '我的');
    expect(find.text('H_W'), findsOneWidget);
    expect(find.text('上次确认的账号 · 正在验证'), findsOneWidget);
    expect(find.text('登录 Wikidot'), findsNothing);

    container
        .read(officialSessionProvider.notifier)
        .report(
          const SessionProbeResult(
            status: OfficialSessionStatus.unavailable,
            evidence: 'timeout',
            message: '验证超时',
          ),
        );
    await tester.pump();
    expect(find.text('H_W'), findsOneWidget);
    expect(find.text('暂时无法确认 · 上次确认的账号'), findsOneWidget);
    expect(find.text('重新验证会话'), findsOneWidget);
    expect(find.text('登录 Wikidot'), findsOneWidget);

    // 身份只来自本地缓存，未验证前不得显示为已登录。
    final state = container.read(officialSessionProvider);
    expect(state.status, OfficialSessionStatus.unavailable);
    expect(state.identityCached, isTrue);
    // 让头像加载的节流定时器在测试结束前收尾。
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('外部浏览器模式无法验证会话，仍提供登录入口', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = createTestEnvironment();
    final store = MemorySettingsStore(
      AppSettings.defaults.copyWith(
        officialAccount: _cached,
        webOpenMode: WebOpenMode.external,
      ),
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tapNav(tester, '我的');
    expect(find.text('H_W'), findsOneWidget);
    expect(find.text('登录 Wikidot'), findsOneWidget);
    // 外部浏览器不启动隐藏 WebView，也不得把缓存身份当作已验证。
    expect(container.read(officialSessionProvider).status,
        OfficialSessionStatus.unverified);
    expect(find.text('重新验证会话'), findsNothing);
  });

  testWidgets('官方页面确认登录后持久化公开身份', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final environment = createTestEnvironment();
    final store = MemorySettingsStore();
    final container = ProviderContainer(
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(environment),
        settingsStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LmWikiApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    container
        .read(officialSessionProvider.notifier)
        .report(
          SessionProbeResult.fromRaw(
            '{"state":"signed_in","name":"H_W",'
            '"profileUrl":"https://www.wikidot.com/user:info/h-w",'
            '"avatarUrl":"https://www.wikidot.com/avatar.php?userid=1",'
            '"evidence":"user-link"}',
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final saved = (await store.load()).officialAccount;
    expect(saved?.name, 'H_W');
    expect(saved?.profileUrl, contains('user:info/h-w'));
    expect(saved?.avatarUrl, contains('avatar.php'));
  });
}
