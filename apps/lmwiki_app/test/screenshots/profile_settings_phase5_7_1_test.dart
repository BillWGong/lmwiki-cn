/// Phase 5.7.1「我的」与设置体系截图（仅本地生成）。
///
/// 运行：
/// `PROFILE_SHOTS=1 SHOT_SET=before flutter test test/screenshots/profile_settings_phase5_7_1_test.dart --update-goldens`
///
/// 输出到 `docs/screenshots/phase5_7_1/<SHOT_SET>/`；
/// 使用真实 Flutter 页面与离线夹具，不连接生产站点。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_bootstrap.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/motion_profile.dart';
import 'package:lmwiki_app/core/storage_usage.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/community/official_session.dart';
import 'package:lmwiki_app/features/update/update_controller.dart';
import 'package:lmwiki_app/features/update/update_models.dart';
import 'package:lmwiki_app/navigation/app_router.dart';
import 'package:lmwiki_app/navigation/routes.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../support/fake_media_loader.dart';
import '../support/memory_settings_store.dart';
import '../support/test_env.dart';

const OfficialIdentity _identity = OfficialIdentity(
  name: 'H_W',
  profileUrl: 'https://www.wikidot.com/user:info/h-w',
);

const OfficialSessionState _signedIn = OfficialSessionState(
  status: OfficialSessionStatus.signedIn,
  identity: _identity,
  evidence: 'account_page',
);

final String _fontDir = '${Platform.environment['HOME']}/development/noto-cjk';
const String _songti = '/System/Library/Fonts/Supplemental/Songti.ttc';
final String _materialIcons =
    '${Platform.environment['HOME']}/development/flutter-sdk/bin/cache/'
    'artifacts/material_fonts/MaterialIcons-Regular.otf';

Future<void> _loadFont(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<void> _loadFonts() async {
  await _loadFont('PingFang SC', '$_fontDir/NotoSansCJK-Regular.ttc');
  await _loadFont('Songti SC', _songti);
  await _loadFont('Noto Serif SC', '$_fontDir/NotoSansCJK-Regular.ttc');
  await _loadFont('SF Mono', '$_fontDir/NotoSansCJK-Regular.ttc');
  await _loadFont('MaterialIcons', _materialIcons);
}

class _ScreenshotMediaLoader extends FakeMediaLoader {
  @override
  Future<Uint8List> load(Uri url) {
    if (url.host == 'www.wikidot.com' && url.path == '/avatar.php') {
      return Future<Uint8List>.error(StateError('avatar placeholder'));
    }
    return super.load(url);
  }
}

class _StubSession extends OfficialSessionController {
  _StubSession(this.initial);

  final OfficialSessionState initial;

  @override
  OfficialSessionState build() => initial;

  @override
  void requestVerification() {}
}

class _AlwaysOnline extends NetworkStatusController {
  @override
  bool build() => false;

  @override
  void markOffline() {}

  @override
  void markOnline() {}
}

class _StubUpdate extends UpdateController {
  _StubUpdate(this.initial);

  final UpdateState initial;

  @override
  UpdateState build() => initial;

  @override
  Future<void> checkManually() async {}

  @override
  Future<void> download() async {}

  @override
  Future<void> retryDownload() async {}

  @override
  void cancelDownload() {}

  @override
  Future<void> install() async {}

  @override
  Future<void> openInstallPermissionSettings() async {}

  @override
  void dismissPrompt() {}

  @override
  Future<void> skipCurrentVersion() async {}

  @override
  Future<void> restoreSkippedVersion() async {}
}

AppEnvironment _environment() => createTestEnvironment(
  backendUrl: Uri.parse('https://updates.example'),
  index: <ArticleIndexEntry>[
    sampleEntry(slug: '/long', title: '失传的动画短片', tags: <String>['部分发现', '动画']),
    sampleEntry(slug: '/kang', title: 'KANG虚拟机', tags: <String>['发现', '应用']),
  ],
  documents: <ArticleDocument>[
    sampleDocument(slug: '/long', title: '失传的动画短片'),
  ],
);

/// 仅用于截图测试的模拟新版本；生产版本仍由 pubspec/AppInfo 决定，不代表已发布。
ReleaseManifest _release() => ReleaseManifest(
  versionName: '0.2.2',
  versionCode: 2007,
  channel: 'stable',
  changelog: '### 更新内容\n- 个人中心与设置界面调整\n- 问题修复与阅读体验改进',
  apkUrl: 'https://lmwikiapp.lz-s.cn/api/v1/releases/files/example.apk',
  apkSize: 24 * 1024 * 1024,
  sha256: 'a' * 64,
  abi: 'arm64-v8a',
  minVersionCode: 2004,
  publishedAt: DateTime.utc(2026, 12, 20, 8),
  signature: 'AAAA',
  packageName: 'community.lmwiki.lmwiki_app',
);

Future<void> _open(
  WidgetTester tester, {
  required String location,
  required String shotSet,
  required String name,
  ThemePreference theme = ThemePreference.light,
  OfficialSessionState? session,
  Size viewSize = const Size(1236, 2745),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = viewSize;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final dark = theme == ThemePreference.dark;
  final overrides = <Override>[
    appEnvironmentProvider.overrideWithValue(_environment()),
    settingsStoreProvider.overrideWithValue(
      MemorySettingsStore(AppSettings(theme: theme)),
    ),
    mediaLoaderProvider.overrideWithValue(_ScreenshotMediaLoader()),
    networkStatusProvider.overrideWith(_AlwaysOnline.new),
    storageUsageProvider.overrideWith(
      (Ref ref) async => const StorageUsage(
        databaseBytes: 1280 * 1024,
        articleCacheBytes: 24 * 1024 * 1024,
        draftBytes: 18 * 1024,
        settingsBytes: 32 * 1024,
        webViewBytes: 12 * 1024 * 1024,
        temporaryBytes: 3 * 1024 * 1024,
        otherBytes: 600 * 1024,
        totalBytes: 41 * 1024 * 1024,
      ),
    ),
    deviceProfileProvider.overrideWith(
      (Ref ref) async => const DeviceProfile(
        lowRam: false,
        totalMemoryMb: 8192,
        refreshRate: 120,
        powerSaver: false,
        available: true,
      ),
    ),
    updateControllerProvider.overrideWith(
      () => _StubUpdate(
        UpdateState(
          phase: UpdatePhase.available,
          release: _release(),
          currentVersionCode: 2005,
        ),
      ),
    ),
  ];
  if (session != null) {
    overrides.add(
      officialSessionProvider.overrideWith(() => _StubSession(session)),
    );
  }
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  if (location.startsWith('/settings/legal/')) {
    await tester.runAsync(() async {
      for (final asset in <String>[
        'assets/legal/BPL-1.0.txt',
        'assets/legal/GPL-3.0.txt',
        'assets/legal/LICENSING.md',
        'assets/legal/THIRD_PARTY_NOTICES.md',
        'assets/legal/PRIVACY_POLICY.md',
      ]) {
        await rootBundle.loadString(asset);
      }
    });
  }
  final router = buildAppRouter(initialLocation: location);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        routerConfig: router,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (BuildContext context, Widget? child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          );
        },
      ),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 120)),
  );
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../../../../docs/screenshots/phase5_7_1/$shotSet/$name.png'),
  );
}

void main() {
  final enabled = Platform.environment['PROFILE_SHOTS'] == '1';
  final shotSet = Platform.environment['SHOT_SET'] ?? 'after';
  setUpAll(() async {
    if (!enabled) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
    for (final asset in <String>[
      'assets/legal/BPL-1.0.txt',
      'assets/legal/GPL-3.0.txt',
      'assets/legal/LICENSING.md',
      'assets/legal/THIRD_PARTY_NOTICES.md',
      'assets/legal/PRIVACY_POLICY.md',
    ]) {
      await rootBundle.loadString(asset);
    }
  });
  setUp(() async => AppBootstrap.shutdown());
  tearDown(() async => AppBootstrap.shutdown());

  for (final theme in <ThemePreference>[
    ThemePreference.light,
    ThemePreference.dark,
  ]) {
    final suffix = theme == ThemePreference.dark ? 'dark' : 'light';
    testWidgets('个人中心-确认中-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.me,
        shotSet: shotSet,
        name: 'me_verifying_$suffix',
        theme: theme,
        session: OfficialSessionState.initial,
      );
    }, skip: !enabled);
    testWidgets('个人中心-未登录-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.me,
        shotSet: shotSet,
        name: 'me_signed_out_$suffix',
        theme: theme,
        session: const OfficialSessionState(
          status: OfficialSessionStatus.signedOut,
        ),
      );
    }, skip: !enabled);
    testWidgets('个人中心-已登录-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.me,
        shotSet: shotSet,
        name: 'me_signed_in_$suffix',
        theme: theme,
        session: _signedIn,
      );
    }, skip: !enabled);
    testWidgets('设置主页-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settings,
        shotSet: shotSet,
        name: 'settings_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('关于-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settingsAbout,
        shotSet: shotSet,
        name: 'about_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('隐私-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settingsPrivacy,
        shotSet: shotSet,
        name: 'privacy_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('更新-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settingsUpdate,
        shotSet: shotSet,
        name: 'update_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('诊断-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settingsDiagnostics,
        shotSet: shotSet,
        name: 'diagnostics_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('外观-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settingsAppearance,
        shotSet: shotSet,
        name: 'appearance_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('阅读-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.settingsReading,
        shotSet: shotSet,
        name: 'reading_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
    testWidgets('法律文本-软件许可-$suffix', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.legalDocument('app-license'),
        shotSet: shotSet,
        name: 'legal_license_$suffix',
        theme: theme,
      );
    }, skip: !enabled);
  }

  final extras = <({String name, String location, ThemePreference theme})>[
    (
      name: 'storage_light',
      location: AppRoutes.settingsStorage,
      theme: ThemePreference.light,
    ),
    (
      name: 'storage_dark',
      location: AppRoutes.settingsStorage,
      theme: ThemePreference.dark,
    ),
    (
      name: 'notifications_light',
      location: AppRoutes.settingsNotifications,
      theme: ThemePreference.light,
    ),
    (
      name: 'advanced_light',
      location: AppRoutes.settingsAdvanced,
      theme: ThemePreference.light,
    ),
    (
      name: 'performance_light',
      location: AppRoutes.settingsPerformance,
      theme: ThemePreference.light,
    ),
    (
      name: 'about_info_light',
      location: AppRoutes.settingsAboutInfo,
      theme: ThemePreference.light,
    ),
    (
      name: 'about_info_dark',
      location: AppRoutes.settingsAboutInfo,
      theme: ThemePreference.dark,
    ),
    (
      name: 'third_party_light',
      location: AppRoutes.legalDocument('third-party'),
      theme: ThemePreference.light,
    ),
    (
      name: 'privacy_policy_light',
      location: AppRoutes.legalDocument('privacy'),
      theme: ThemePreference.light,
    ),
    (
      name: 'content_license_light',
      location: AppRoutes.legalDocument('content'),
      theme: ThemePreference.light,
    ),
    (
      name: 'web_light',
      location: AppRoutes.settingsWeb,
      theme: ThemePreference.light,
    ),
    (
      name: 'network_sync_light',
      location: AppRoutes.settingsNetwork,
      theme: ThemePreference.light,
    ),
  ];
  for (final extra in extras) {
    testWidgets('补充-${extra.name}', (WidgetTester tester) async {
      await _open(
        tester,
        location: extra.location,
        shotSet: shotSet,
        name: extra.name,
        theme: extra.theme,
      );
    }, skip: !enabled);
  }

  final states = <
    ({String name, OfficialSessionState session})
  >[
    (
      name: 'me_restoring_light',
      session: const OfficialSessionState(
        status: OfficialSessionStatus.unverified,
        identity: _identity,
        identityCached: true,
      ),
    ),
    (
      name: 'me_unavailable_light',
      session: const OfficialSessionState(
        status: OfficialSessionStatus.unavailable,
      ),
    ),
    (
      name: 'me_unavailable_cached_light',
      session: const OfficialSessionState(
        status: OfficialSessionStatus.unavailable,
        identity: _identity,
        identityCached: true,
      ),
    ),
    (
      name: 'me_expired_light',
      session: const OfficialSessionState(
        status: OfficialSessionStatus.expired,
        identity: _identity,
        identityCached: true,
      ),
    ),
  ];
  for (final state in states) {
    testWidgets('账号状态-${state.name}', (WidgetTester tester) async {
      await _open(
        tester,
        location: AppRoutes.me,
        shotSet: shotSet,
        name: state.name,
        session: state.session,
      );
    }, skip: !enabled);
  }

  final narrowLarge = <
    ({
      String name,
      String location,
      ThemePreference theme,
      OfficialSessionState? session,
    })
  >[
    (
      name: 'me_signed_in_narrow_large',
      location: AppRoutes.me,
      theme: ThemePreference.light,
      session: _signedIn,
    ),
    (
      name: 'me_signed_out_narrow_large',
      location: AppRoutes.me,
      theme: ThemePreference.light,
      session: const OfficialSessionState(
        status: OfficialSessionStatus.signedOut,
      ),
    ),
    (
      name: 'settings_narrow_large',
      location: AppRoutes.settings,
      theme: ThemePreference.light,
      session: null,
    ),
    (
      name: 'settings_narrow_large_dark',
      location: AppRoutes.settings,
      theme: ThemePreference.dark,
      session: null,
    ),
    (
      name: 'about_narrow_large',
      location: AppRoutes.settingsAbout,
      theme: ThemePreference.light,
      session: null,
    ),
    (
      name: 'appearance_narrow_large',
      location: AppRoutes.settingsAppearance,
      theme: ThemePreference.light,
      session: null,
    ),
    (
      name: 'reading_narrow_large',
      location: AppRoutes.settingsReading,
      theme: ThemePreference.light,
      session: null,
    ),
    (
      name: 'privacy_narrow_large',
      location: AppRoutes.settingsPrivacy,
      theme: ThemePreference.light,
      session: null,
    ),
    (
      name: 'update_narrow_large',
      location: AppRoutes.settingsUpdate,
      theme: ThemePreference.light,
      session: null,
    ),
  ];
  for (final shot in narrowLarge) {
    testWidgets('窄屏大字体-${shot.name}', (WidgetTester tester) async {
      await _open(
        tester,
        location: shot.location,
        shotSet: shotSet,
        name: shot.name,
        theme: shot.theme,
        session: shot.session,
        viewSize: const Size(960, 1920),
        textScale: 1.35,
      );
    }, skip: !enabled);
  }

  final narrowLargeFull = <
    ({
      String name,
      String location,
      ThemePreference theme,
      Size viewSize,
      double textScale,
    })
  >[
    (
      name: 'settings_narrow_large_full',
      location: AppRoutes.settings,
      theme: ThemePreference.light,
      viewSize: const Size(960, 3600),
      textScale: 1.35,
    ),
    (
      name: 'settings_narrow_xlarge_full',
      location: AppRoutes.settings,
      theme: ThemePreference.light,
      viewSize: const Size(960, 4200),
      textScale: 1.5,
    ),
    (
      name: 'privacy_narrow_large_full',
      location: AppRoutes.settingsPrivacy,
      theme: ThemePreference.light,
      viewSize: const Size(960, 3000),
      textScale: 1.35,
    ),
  ];
  for (final shot in narrowLargeFull) {
    testWidgets('窄屏大字体-${shot.name}', (WidgetTester tester) async {
      await _open(
        tester,
        location: shot.location,
        shotSet: shotSet,
        name: shot.name,
        theme: shot.theme,
        viewSize: shot.viewSize,
        textScale: shot.textScale,
      );
    }, skip: !enabled);
  }
}
