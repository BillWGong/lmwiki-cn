/// 首页远程 Banner 与公告展示。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/remote_config.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/home/remote_content.dart';

import '../support/memory_settings_store.dart';

class _FakeRemoteConfigController extends RemoteConfigController {
  _FakeRemoteConfigController(this.snapshot);

  final RemoteConfigSnapshot? snapshot;

  @override
  Future<RemoteConfigSnapshot?> build() async => snapshot;

  @override
  Future<void> refresh({bool force = false}) async {}
}

RemoteConfigSnapshot _snapshot({
  List<RemoteBanner> banners = const <RemoteBanner>[],
  List<RemoteAnnouncement> announcements = const <RemoteAnnouncement>[],
}) {
  return RemoteConfigSnapshot(
    banners: banners,
    announcements: announcements,
    config: const <String, Object?>{},
    fetchedAt: DateTime.utc(2026, 12, 17),
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required RemoteConfigSnapshot snapshot,
  AppSettings settings = const AppSettings(
    analyticsConsentVersion: AppSettings.privacyVersion,
    analyticsEnabled: true,
    analyticsDeviceId: '0123456789abcdef0123456789abcdef',
  ),
}) async {
  final store = MemorySettingsStore(settings);
  final container = ProviderContainer(
    overrides: <Override>[
      settingsStoreProvider.overrideWithValue(store),
      remoteConfigProvider.overrideWith(
        () => _FakeRemoteConfigController(snapshot),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                RemoteBannersSection(),
                HomeAnnouncementsSection(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return container;
}

void main() {
  testWidgets('Banner 与一次性公告弹窗展示，关闭后记录已读', (WidgetTester tester) async {
    final container = await _pump(
      tester,
      snapshot: _snapshot(
        banners: const <RemoteBanner>[
          RemoteBanner(
            id: 1,
            title: '0.1.0 正式版发布',
            imageUrl: 'https://example.com/banner.png',
            targetType: 'external',
            target: 'https://lmwiki.lz-s.cn/',
          ),
        ],
        announcements: const <RemoteAnnouncement>[
          RemoteAnnouncement(
            id: 42,
            title: '测试公告',
            body: '这是公告正文。',
            kind: 'update',
            frequency: 'once',
          ),
        ],
      ),
    );

    expect(find.text('0.1.0 正式版发布'), findsOneWidget);
    // 一次性公告自动弹窗。
    expect(find.text('测试公告'), findsWidgets);
    expect(find.text('这是公告正文。'), findsWidgets);
    expect(find.text('知道了'), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    expect(find.text('知道了'), findsNothing);
    final settings = container.read(settingsProvider).value!;
    expect(settings.seenAnnouncementIds, contains(42));
    // 已读后公告条隐藏，Banner 保留。
    expect(find.text('测试公告'), findsNothing);
    expect(find.text('0.1.0 正式版发布'), findsOneWidget);
  });

  testWidgets('常驻公告只显示公告条，不自动弹窗', (WidgetTester tester) async {
    await _pump(
      tester,
      snapshot: _snapshot(
        announcements: const <RemoteAnnouncement>[
          RemoteAnnouncement(
            id: 7,
            title: '欢迎来到 LMWiki CN',
            body: '阅读无需登录。',
            kind: 'notice',
            frequency: 'always',
          ),
        ],
      ),
    );

    expect(find.text('欢迎来到 LMWiki CN'), findsOneWidget);
    expect(find.text('知道了'), findsNothing);

    await tester.tap(find.text('欢迎来到 LMWiki CN'));
    await tester.pumpAndSettle();
    expect(find.text('知道了'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('欢迎来到 LMWiki CN'), findsNothing);
  });

  testWidgets('版本范围不匹配的公告不展示', (WidgetTester tester) async {
    await _pump(
      tester,
      snapshot: _snapshot(
        announcements: const <RemoteAnnouncement>[
          RemoteAnnouncement(
            id: 9,
            title: '未来版本公告',
            body: '',
            kind: 'notice',
            frequency: 'always',
            minVersion: '0.3.0',
          ),
        ],
      ),
    );

    expect(find.text('未来版本公告'), findsNothing);
    expect(find.text('知道了'), findsNothing);
  });
}
