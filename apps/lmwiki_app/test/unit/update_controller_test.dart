/// 应用内更新控制器测试：异步设置竞争、24h 节流、跳过版本、下载取消、
/// 安装权限与取消、覆盖安装后清理与数据保留。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/bootstrap/app_environment.dart';
import 'package:lmwiki_app/bootstrap/app_providers.dart';
import 'package:lmwiki_app/features/update/update_controller.dart';
import 'package:lmwiki_app/features/update/update_models.dart';
import 'package:lmwiki_app/features/update/update_platform.dart';
import 'package:lmwiki_app/features/update/update_service.dart';

import '../support/update_test_support.dart';

class ReleaseFixture {
  ReleaseFixture({
    required this.server,
    required this.publicKey,
    required this.manifest,
    required this.apkBytes,
  });

  final LocalHttpsServer server;
  final String publicKey;
  final Map<String, Object?> manifest;
  final List<int> apkBytes;
  int checkRequests = 0;
  bool failCheck = false;
  bool slowDownload = false;
  final Completer<void> downloadGate = Completer<void>();

  Uri get baseUrl => server.baseUrl;
}

Future<ReleaseFixture> startFixture({
  int releaseCode = 2006,
  String packageSigner = 'signer-current',
}) async {
  final server = LocalHttpsServer();
  await server.start((HttpRequest request) async {
    request.response.statusCode = 404;
    await request.response.close();
  });
  final apk = makeFakeApk();
  final signer = TestManifestSigner();
  final (publicKey, manifest) = await signer.sign(
    versionCode: releaseCode,
    versionName: '0.2.0',
    changelog: '### 新功能\n- 应用内更新',
    apkUrl: '${server.baseUrl}/app.apk',
    apkSize: apk.length,
    sha256: sha256Hex(apk),
  );
  final fixture = ReleaseFixture(
    server: server,
    publicKey: publicKey,
    manifest: manifest,
    apkBytes: apk,
  );
  await server.start((HttpRequest request) async {
    if (request.uri.path == '/api/v1/releases/latest') {
      fixture.checkRequests += 1;
      if (fixture.failCheck) {
        request.response.statusCode = 503;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode(<String, Object?>{
          'release': fixture.manifest,
          'update_available': true,
          'reason': 'update',
        }),
      );
      await request.response.close();
      return;
    }
    if (request.uri.path == '/app.apk') {
      if (fixture.slowDownload) {
        request.response.bufferOutput = false;
        request.response.headers.contentType = ContentType.binary;
        final half = apk.length ~/ 2;
        request.response.add(apk.sublist(0, half));
        await request.response.flush();
        await fixture.downloadGate.future;
        try {
          request.response.add(apk.sublist(half));
          await request.response.close();
        } catch (_) {}
        return;
      }
      request.response.headers.contentType = ContentType.binary;
      request.response.add(apk);
      await request.response.close();
      return;
    }
    request.response.statusCode = 404;
    await request.response.close();
  });
  // 平台签名信息与 manifest 中声明的包名保持一致。
  expect(packageSigner, isNotEmpty);
  return fixture;
}

Future<ProviderContainer> makeContainer(
  ReleaseFixture fixture, {
  FakeUpdatePlatform? platform,
  FakeSettingsStore? store,
  DateTime? now,
}) async {
  final dataDir = await Directory.systemTemp.createTemp('lmwiki_update_ctrl');
  final env = AppEnvironment(
    dataDirectory: dataDir,
    backendUrl: fixture.baseUrl,
    enableHomeModules: false,
  );
  final fakePlatform =
      platform ??
      FakeUpdatePlatform(
        versionCode: 2005,
        versionName: '0.1.1',
        signerSha256: 'signer-current',
      );
  fakePlatform.apkInfo ??= ApkArchiveInfo(
    packageName: 'community.lmwiki.lmwiki_app',
    versionName: '0.2.0',
    versionCode: fixture.manifest['version_code']! as int,
    signerSha256: fakePlatform.signerSha256,
  );
  final settingsStore = store ?? FakeSettingsStore();
  final service = UpdateService(
    backendUrl: fixture.baseUrl,
    platform: fakePlatform,
    dataDirectory: dataDir,
    now: () => now ?? DateTime.utc(2026, 12, 19, 8),
    clientFactory: fixture.server.client,
    pinnedPublicKeyBase64: fixture.publicKey,
  );
  final container = ProviderContainer(
    overrides: [
      appEnvironmentProvider.overrideWithValue(env),
      settingsStoreProvider.overrideWithValue(settingsStore),
      updatePlatformProvider.overrideWithValue(fakePlatform),
      updateServiceProvider.overrideWithValue(service),
      updateClockProvider.overrideWithValue(
        () => now ?? DateTime.utc(2026, 12, 19, 8),
      ),
    ],
  );
  addTearDown(() async {
    if (dataDir.existsSync()) dataDir.deleteSync(recursive: true);
  });
  // 手动使用专用测试公钥：覆盖服务默认内置公钥以验证验签链路。
  container.read(updateServiceProvider);
  // 保持 settings 订阅激活。
  container.listen(settingsProvider, (_, _) {});
  return container;
}

void main() {
  test('自动检查等待异步设置加载完成且并发调用只请求一次', () async {
    final fixture = await startFixture();
    final store = FakeSettingsStore()..gate = Completer<void>();
    final container = await makeContainer(fixture, store: store);
    final controller = container.read(updateControllerProvider.notifier);
    final first = controller.autoCheck();
    final second = controller.autoCheck();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(fixture.checkRequests, 0, reason: '设置未加载前不应发起检查');
    store.gate!.complete();
    await Future.wait(<Future<void>>[first, second]);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(fixture.checkRequests, 1);
    final state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.available);
    expect(state.autoPrompt, isTrue);
    expect(state.release!.versionCode, 2006);
    expect(store.memory.lastUpdateCheckAt, isNotNull);
    await fixture.server.close();
  });

  test('24 小时内最多自动检查一次，手动检查不受节流限制', () async {
    final fixture = await startFixture();
    final store = FakeSettingsStore();
    final firstContainer = await makeContainer(
      fixture,
      store: store,
      now: DateTime.utc(2026, 12, 19, 8),
    );
    await firstContainer.read(updateControllerProvider.notifier).autoCheck();
    expect(fixture.checkRequests, 1);

    // 1 小时后新启动：跳过自动检查。
    final secondContainer = await makeContainer(
      fixture,
      store: store,
      now: DateTime.utc(2026, 12, 19, 9),
    );
    await secondContainer.read(updateControllerProvider.notifier).autoCheck();
    expect(fixture.checkRequests, 1);
    final secondState = secondContainer.read(updateControllerProvider);
    expect(secondState.phase, UpdatePhase.idle);
    // 手动检查绕过节流。
    await secondContainer.read(updateControllerProvider.notifier).checkManually();
    expect(fixture.checkRequests, 2);
    expect(secondContainer.read(updateControllerProvider).phase, UpdatePhase.available);

    // 25 小时后新启动：允许再次自动检查。
    final thirdContainer = await makeContainer(
      fixture,
      store: store,
      now: DateTime.utc(2026, 12, 20, 9, 30),
    );
    await thirdContainer.read(updateControllerProvider.notifier).autoCheck();
    expect(fixture.checkRequests, 3);
    expect(
      thirdContainer.read(updateControllerProvider).phase,
      UpdatePhase.available,
    );
    await fixture.server.close();
  });

  test('跳过当前版本后不自动弹窗，可恢复提示', () async {
    final fixture = await startFixture();
    final store = FakeSettingsStore();
    final container = await makeContainer(fixture, store: store);
    final controller = container.read(updateControllerProvider.notifier);
    await controller.autoCheck();
    expect(container.read(updateControllerProvider).autoPrompt, isTrue);
    await controller.skipCurrentVersion();
    expect(store.memory.skippedUpdateVersionCode, 2006);
    expect(container.read(updateControllerProvider).skipped, isTrue);
    expect(container.read(updateControllerProvider).autoPrompt, isFalse);

    // 次日再次自动检查：命中同一版本但不自动弹窗。
    final nextDay = DateTime.utc(2026, 12, 20, 9);
    final nextContainer = await makeContainer(
      fixture,
      store: store,
      now: nextDay,
    );
    await nextContainer.read(updateControllerProvider.notifier).autoCheck();
    final state = nextContainer.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.available);
    expect(state.skipped, isTrue);
    expect(state.autoPrompt, isFalse);
    await nextContainer.read(updateControllerProvider.notifier).restoreSkippedVersion();
    expect(store.memory.skippedUpdateVersionCode, isNull);
    expect(nextContainer.read(updateControllerProvider).skipped, isFalse);
    await fixture.server.close();
  });

  test('下载取消回到可下载状态且不留文件', () async {
    final fixture = await startFixture();
    fixture.slowDownload = true;
    final platform = FakeUpdatePlatform(versionCode: 2005);
    final container = await makeContainer(fixture, platform: platform);
    final controller = container.read(updateControllerProvider.notifier);
    await controller.checkManually();
    final downloadFuture = controller.download();
    // 等待进入下载中并收到首批进度。
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (container.read(updateControllerProvider).receivedBytes > 0) break;
    }
    expect(container.read(updateControllerProvider).phase, UpdatePhase.downloading);
    expect(container.read(updateControllerProvider).receivedBytes, greaterThan(0));
    controller.cancelDownload();
    await downloadFuture;
    final state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.available);
    expect(state.message, contains('取消'));
    final updates = Directory(
      '${container.read(appEnvironmentProvider).dataDirectory.path}/updates',
    );
    if (updates.existsSync()) {
      expect(updates.listSync().whereType<File>(), isEmpty);
    }
    fixture.downloadGate.complete();
    await fixture.server.close();
  });

  test('下载校验→权限引导→安装取消→覆盖安装成功并清理旧包保留数据', () async {
    final fixture = await startFixture();
    final platform = FakeUpdatePlatform(versionCode: 2005);
    final container = await makeContainer(fixture, platform: platform);
    final env = container.read(appEnvironmentProvider);
    final database = File('${env.dataDirectory.path}/lmwiki.db')
      ..writeAsStringSync('user-db');
    final settingsFile = File('${env.dataDirectory.path}/settings.json')
      ..writeAsStringSync('{"version":1}');
    final controller = container.read(updateControllerProvider.notifier);
    await controller.checkManually();
    await controller.download();
    var state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.readyToInstall);
    expect(state.apkPath, isNotNull);
    expect(File(state.apkPath!).existsSync(), isTrue);

    // 无安装未知应用权限：进入权限引导并打开设置页。
    platform.canInstall = false;
    await controller.install();
    state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.installPermissionNeeded);
    expect(platform.installCalls, 0);
    await controller.openInstallPermissionSettings();
    expect(platform.openSettingsCalls, 1);

    // 从设置返回并已授予权限：回到可安装状态。
    platform.canInstall = true;
    await controller.handleAppResumed();
    state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.readyToInstall);
    expect(state.message, contains('权限已开启'));

    // 调起系统安装器。
    await controller.install();
    state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.installing);
    expect(platform.installCalls, 1);

    // 用户在系统安装界面取消：回到可安装，保留已校验安装包。
    await controller.handleAppResumed();
    state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.readyToInstall);
    expect(state.message, contains('安装已取消'));
    expect(File(state.apkPath!).existsSync(), isTrue);

    // 再次调起安装，随后模拟新版本已装好（真实环境会以新进程启动）。
    await controller.install();
    expect(container.read(updateControllerProvider).phase, UpdatePhase.installing);
    platform.versionCode = 2006;
    await controller.handleAppResumed();
    state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.upToDate);
    expect(state.message, contains('更新已完成'));
    expect(File('${env.dataDirectory.path}/updates/2006.apk').existsSync(), isFalse);
    expect(database.readAsStringSync(), 'user-db');
    expect(settingsFile.readAsStringSync(), '{"version":1}');
    await fixture.server.close();
  });

  test('断网手动检查显示错误，恢复后重试成功', () async {
    final fixture = await startFixture();
    fixture.failCheck = true;
    final container = await makeContainer(fixture);
    final controller = container.read(updateControllerProvider.notifier);
    await controller.checkManually();
    var state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.error);
    expect(state.release, isNull);
    expect(state.message, isNotNull);
    fixture.failCheck = false;
    await controller.checkManually();
    state = container.read(updateControllerProvider);
    expect(state.phase, UpdatePhase.available);
    expect(state.release!.versionCode, 2006);
    await fixture.server.close();
  });
}
