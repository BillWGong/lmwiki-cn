/// 应用内更新界面测试：更新弹窗、更新日志安全渲染与「检查更新」页面。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app_info.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/design_system/app_theme.dart';
import 'package:lmwiki_app/features/update/update_controller.dart';
import 'package:lmwiki_app/features/update/update_models.dart';
import 'package:lmwiki_app/features/update/update_page.dart';
import 'package:lmwiki_app/features/update/update_ui.dart';

import '../support/update_test_support.dart';

class StubUpdateController extends UpdateController {
  StubUpdateController(this.initial);

  final UpdateState initial;
  int downloadCalls = 0;
  int retryCalls = 0;
  int cancelCalls = 0;
  int installCalls = 0;
  int permissionSettingsCalls = 0;
  int dismissCalls = 0;
  int skipCalls = 0;
  int restoreCalls = 0;

  @override
  UpdateState build() => initial;

  @override
  Future<void> download() async {
    downloadCalls += 1;
  }

  @override
  Future<void> retryDownload() async {
    retryCalls += 1;
  }

  @override
  void cancelDownload() {
    cancelCalls += 1;
  }

  @override
  Future<void> install() async {
    installCalls += 1;
  }

  @override
  Future<void> openInstallPermissionSettings() async {
    permissionSettingsCalls += 1;
  }

  @override
  void dismissPrompt() {
    dismissCalls += 1;
  }

  @override
  Future<void> skipCurrentVersion() async {
    skipCalls += 1;
  }

  @override
  Future<void> restoreSkippedVersion() async {
    restoreCalls += 1;
  }
}

ReleaseManifest _manifest({String changelog = '### 更新内容\n- **搜索** 更快\n- 修复问题'}) {
  return ReleaseManifest(
    versionName: '0.2.0',
    versionCode: 2006,
    channel: 'stable',
    changelog: changelog,
    apkUrl: 'https://updates.example/app.apk',
    apkSize: 23 * 1024 * 1024,
    sha256: 'a' * 64,
    abi: 'arm64-v8a',
    minVersionCode: 0,
    publishedAt: DateTime.utc(2026, 12, 20, 8),
    signature: 'AAAA',
    packageName: 'community.lmwiki.lmwiki_app',
  );
}

Future<StubUpdateController> pumpDialog(
  WidgetTester tester,
  UpdateState state,
) async {
  late StubUpdateController controller;
  final override = updateControllerProvider.overrideWith(() {
    controller = StubUpdateController(state);
    return controller;
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[override],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const UpdateDialog(),
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('OPEN'));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  final release = _manifest();

  testWidgets('有更新弹窗展示版本、日志与稍后/跳过/立即下载', (WidgetTester tester) async {
    final controller = await pumpDialog(
      tester,
      UpdateState(
        phase: UpdatePhase.available,
        release: release,
        currentVersionCode: 2005,
      ),
    );
    expect(find.textContaining('发现新版本 0.2.0'), findsOneWidget);
    expect(find.textContaining('2006'), findsNothing);
    expect(find.textContaining('搜索'), findsOneWidget);
    expect(find.textContaining('更快'), findsOneWidget);
    expect(find.text('立即下载'), findsOneWidget);
    expect(find.text('跳过当前版本'), findsOneWidget);
    expect(find.text('稍后更新'), findsOneWidget);

    await tester.tap(find.text('立即下载'));
    await tester.pump();
    expect(controller.downloadCalls, 1);

    await tester.tap(find.text('跳过当前版本'));
    await tester.pumpAndSettle();
    expect(controller.skipCalls, 1);
    expect(find.byType(Dialog), findsNothing);

    // 重新打开，验证稍后更新关闭弹窗。
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('稍后更新'));
    await tester.pumpAndSettle();
    expect(controller.dismissCalls, 1);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('下载中弹窗显示进度与取消', (WidgetTester tester) async {
    final controller = await pumpDialog(
      tester,
      UpdateState(
        phase: UpdatePhase.downloading,
        release: release,
        progress: 0.42,
        receivedBytes: 10 * 1024 * 1024,
        totalBytes: 23 * 1024 * 1024,
        currentVersionCode: 2005,
      ),
    );
    expect(find.text('正在下载更新'), findsOneWidget);
    expect(find.textContaining('42%'), findsOneWidget);
    expect(find.text('取消下载'), findsOneWidget);
    await tester.tap(find.text('取消下载'));
    await tester.pump();
    expect(controller.cancelCalls, 1);
  });

  testWidgets('校验失败后可重试', (WidgetTester tester) async {
    final controller = await pumpDialog(
      tester,
      UpdateState(
        phase: UpdatePhase.error,
        release: release,
        message: '安装包校验失败，文件可能已损坏，请重新下载。',
        currentVersionCode: 2005,
      ),
    );
    expect(find.textContaining('校验失败'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(controller.retryCalls, 1);
  });

  testWidgets('安装权限引导可跳转设置', (WidgetTester tester) async {
    final controller = await pumpDialog(
      tester,
      UpdateState(
        phase: UpdatePhase.installPermissionNeeded,
        release: release,
        message: '请允许安装',
        currentVersionCode: 2005,
      ),
    );
    expect(find.text('需要安装权限'), findsOneWidget);
    await tester.tap(find.text('前往开启'));
    await tester.pump();
    expect(controller.permissionSettingsCalls, 1);
  });

  testWidgets('下载完成后可安装更新', (WidgetTester tester) async {
    final controller = await pumpDialog(
      tester,
      UpdateState(
        phase: UpdatePhase.readyToInstall,
        release: release,
        apkPath: '/tmp/2006.apk',
        currentVersionCode: 2005,
      ),
    );
    expect(find.text('准备安装更新'), findsOneWidget);
    expect(find.textContaining('不会清除收藏'), findsOneWidget);
    await tester.tap(find.text('安装更新'));
    await tester.pump();
    expect(controller.installCalls, 1);
  });

  testWidgets('更新日志按纯文本 Markdown 渲染，不解析 HTML', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: ReleaseNotesView(
            text: '# 标题\n- **加粗** 与 `code`\n> 引用\n<script>alert(1)</script>',
          ),
        ),
      ),
    );
    expect(find.text('标题'), findsOneWidget);
    expect(find.textContaining('加粗'), findsOneWidget);
    expect(find.textContaining('引用'), findsOneWidget);
    expect(find.textContaining('<script>alert(1)</script>'), findsOneWidget);
  });

  testWidgets('检查更新页展示当前版本、隐私说明与手动检查', (WidgetTester tester) async {
    final directory = Directory.systemTemp.createTempSync('lmwiki_update_page');
    addTearDown(() => directory.deleteSync(recursive: true));
    late StubUpdateController controller;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(
            AppEnvironment(
              dataDirectory: directory,
              backendUrl: null,
              enableHomeModules: false,
            ),
          ),
          settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
          updateControllerProvider.overrideWith(() {
            controller = StubUpdateController(
              const UpdateState(phase: UpdatePhase.idle, currentVersionCode: 2005),
            );
            return controller;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const UpdatePage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('检查更新'), findsWidgets);
    expect(find.text('当前版本 ${AppInfo.version}'), findsOneWidget);
    expect(find.textContaining('不携带安装标识'), findsOneWidget);
    expect(find.textContaining('不会静默安装'), findsOneWidget);
  });

  testWidgets('检查更新页在有新版本时展示日志与下载按钮', (WidgetTester tester) async {
    final directory = Directory.systemTemp.createTempSync('lmwiki_update_page2');
    addTearDown(() => directory.deleteSync(recursive: true));
    late StubUpdateController controller;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appEnvironmentProvider.overrideWithValue(
            AppEnvironment(
              dataDirectory: directory,
              backendUrl: Uri.parse('https://updates.example'),
              enableHomeModules: false,
            ),
          ),
          settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
          updateControllerProvider.overrideWith(() {
            controller = StubUpdateController(
              UpdateState(
                phase: UpdatePhase.available,
                release: release,
                currentVersionCode: 2005,
              ),
            );
            return controller;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const UpdatePage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('新版本 0.2.0'), findsOneWidget);
    expect(find.textContaining('搜索'), findsOneWidget);
    await tester.tap(find.text('立即下载'));
    await tester.pump();
    expect(controller.downloadCalls, 1);
    await tester.tap(find.text('跳过当前版本'));
    await tester.pump();
    expect(controller.skipCalls, 1);
  });
}
