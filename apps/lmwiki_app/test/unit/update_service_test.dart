/// 应用内更新服务测试：HTTPS 检查、清单验签、下载/取消/中断、校验与清理。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/update/update_models.dart';
import 'package:lmwiki_app/features/update/update_platform.dart';
import 'package:lmwiki_app/features/update/update_service.dart';

import '../support/update_test_support.dart';

void main() {
  late Directory tempDir;
  late LocalHttpsServer server;
  late Uri serverBase;
  late FakeUpdatePlatform platform;
  late TestManifestSigner signer;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('lmwiki_update_service');
    server = LocalHttpsServer();
    await server.start((HttpRequest request) async {
      request.response.statusCode = 404;
      await request.response.close();
    });
    serverBase = server.baseUrl;
    signer = TestManifestSigner();
    platform = FakeUpdatePlatform(versionCode: 2004, versionName: '0.1.1');
  });

  tearDown(() async {
    await server.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  UpdateService createService({Uri? backendUrl}) => UpdateService(
    backendUrl: backendUrl ?? serverBase,
    platform: platform,
    dataDirectory: tempDir,
    clientFactory: server.client,
  );

  test('清单解析、规范化签名验证与篡改拒绝', () async {
    final (publicKey, json) = await signer.sign();
    final manifest = ReleaseManifest.fromJson(json);
    expect(manifest, isNotNull);
    final service = UpdateService(
      backendUrl: serverBase,
      platform: platform,
      dataDirectory: tempDir,
    );
    expect(
      await service.verifyManifestSignature(
        manifest!,
        publicKeyBase64: publicKey,
      ),
      isTrue,
    );
    // 篡改日志/版本/下载地址均验签失败。
    final changedChangelog = ReleaseManifest.fromJson(
      <String, Object?>{...json, 'changelog': '被篡改的日志'},
    )!;
    expect(
      await service.verifyManifestSignature(
        changedChangelog,
        publicKeyBase64: publicKey,
      ),
      isFalse,
    );
    final changedCode = ReleaseManifest.fromJson(
      <String, Object?>{...json, 'version_code': 9999},
    )!;
    expect(
      await service.verifyManifestSignature(
        changedCode,
        publicKeyBase64: publicKey,
      ),
      isFalse,
    );
    final wrongKey = await TestManifestSigner(seed: 9).sign();
    expect(
      await service.verifyManifestSignature(
        manifest,
        publicKeyBase64: wrongKey.$1,
      ),
      isFalse,
    );
    // 非 HTTPS 下载地址与非法字段被拒绝。
    expect(
      ReleaseManifest.fromJson(
        <String, Object?>{...json, 'apk_url': 'http://example.com/a.apk'},
      ),
      isNull,
    );
    expect(
      ReleaseManifest.fromJson(
        <String, Object?>{...json, 'sha256': 'xyz'},
      ),
      isNull,
    );
    expect(
      ReleaseManifest.fromJson(
        <String, Object?>{...json, 'channel': 'nightly'},
      ),
      isNull,
    );
    expect(
      ReleaseManifest.fromJson(
        <String, Object?>{...json, 'signature': 'AAAA'},
      ),
      isNull,
    );
  });

  test('检查更新：不带安装标识、无更新、拒绝降级、无效签名与断网', () async {
    late String lastQuery;
    late HttpHeaders lastHeaders;
    var mode = 'normal';
    late String publicKey;
    late Map<String, Object?> signed;
    (publicKey, signed) = await signer.sign(versionCode: 2005);
    final downgradeSigner = TestManifestSigner();
    final (key2, downgraded) = await downgradeSigner.sign(versionCode: 2004);
    await server.start((HttpRequest request) async {
      lastQuery = request.uri.query;
      lastHeaders = request.headers;
      request.response.headers.contentType = ContentType.json;
      if (mode == 'tampered') {
        request.response.write(
          jsonEncode(<String, Object?>{
            'release': <String, Object?>{...signed, 'version_code': 2006},
            'update_available': true,
            'reason': 'update',
          }),
        );
      } else if (mode == 'none') {
        request.response.write(
          jsonEncode(<String, Object?>{
            'release': null,
            'update_available': false,
            'reason': 'no_release',
          }),
        );
      } else if (mode == 'downgrade') {
        request.response.write(
          jsonEncode(<String, Object?>{
            'release': downgraded,
            'update_available': true,
            'reason': 'update',
          }),
        );
      } else {
        request.response.write(
          jsonEncode(<String, Object?>{
            'release': signed,
            'update_available': true,
            'reason': 'update',
          }),
        );
      }
      await request.response.close();
    });
    final service = createService();
    final result = await service.checkForUpdate(
      currentVersionCode: 2004,
      publicKeyBase64: publicKey,
    );
    expect(result.updateAvailable, isTrue);
    expect(result.release!.versionCode, 2005);
    expect(lastQuery, contains('version_code=2004'));
    expect(lastQuery, contains('abi=arm64-v8a'));
    expect(lastQuery, contains('channel=stable'));
    expect(lastQuery, isNot(contains('install')));
    expect(lastHeaders.value(HttpHeaders.authorizationHeader), isNull);
    expect(lastHeaders.value(HttpHeaders.cookieHeader), isNull);

    // 服务端声称有更新，但 versionCode 不高于当前：客户端拒绝降级。
    mode = 'downgrade';
    publicKey = key2;
    final sameVersion = await service.checkForUpdate(
      currentVersionCode: 2004,
      publicKeyBase64: publicKey,
    );
    expect(sameVersion.updateAvailable, isFalse);

    // 签名字段被改动：拒绝并给出不可重试错误。
    mode = 'tampered';
    publicKey = (await signer.sign()).$1;
    await expectLater(
      () => service.checkForUpdate(
        currentVersionCode: 2004,
        publicKeyBase64: publicKey,
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.retryable,
          'retryable',
          isFalse,
        ),
      ),
    );

    // 无发布版本。
    mode = 'none';
    final none = await service.checkForUpdate(
      currentVersionCode: 2004,
      publicKeyBase64: (await signer.sign()).$1,
    );
    expect(none.updateAvailable, isFalse);
    expect(none.release, isNull);

    // 断网/连接失败：使用已关闭的本地端口。
    final offlineKey = (await signer.sign()).$1;
    await server.close();
    await expectLater(
      () => createService(backendUrl: serverBase).checkForUpdate(
        currentVersionCode: 2004,
        publicKeyBase64: offlineKey,
      ),
      throwsA(isA<UpdateException>()),
    );
  });

  test('拒绝未配置或非 HTTPS 更新服务', () async {
    final service = UpdateService(
      backendUrl: null,
      platform: platform,
      dataDirectory: tempDir,
      clientFactory: server.client,
    );
    await expectLater(
      () => service.checkForUpdate(currentVersionCode: 2004),
      throwsA(isA<UpdateException>()),
    );
    final insecure = UpdateService(
      backendUrl: Uri.parse('http://127.0.0.1:8080/'),
      platform: platform,
      dataDirectory: tempDir,
      clientFactory: server.client,
    );
    await expectLater(
      () => insecure.checkForUpdate(currentVersionCode: 2004),
      throwsA(isA<UpdateException>()),
    );
  });

  Future<(ReleaseManifest, List<int>)> signedApkManifest({
    String? apkUrl,
    int? apkSize,
    String? sha256,
    String abi = 'arm64-v8a',
    int versionCode = 2005,
    List<int>? apkBytes,
    String publicKeyOverride = '',
  }) async {
    if (!server.isRunning) {
      await server.start((HttpRequest request) async {
        request.response.statusCode = 404;
        await request.response.close();
      });
    }
    final bytes = apkBytes ?? makeFakeApk();
    final (pub, json) = await signer.sign(
      versionCode: versionCode,
      versionName: '0.2.0',
      abi: abi,
      apkUrl: apkUrl ?? '${server.baseUrl}/app.apk',
      apkSize: apkSize ?? bytes.length,
      sha256: sha256 ?? sha256Hex(bytes),
    );
    final manifest = ReleaseManifest.fromJson(json)!;
    platform.apkInfo = ApkArchiveInfo(
      packageName: 'community.lmwiki.lmwiki_app',
      versionName: '0.2.0',
      versionCode: versionCode,
      signerSha256: platform.signerSha256,
    );
    // 让后续测试可以使用同一公钥验证（调用方只关心下载校验）。
    expect(pub, isNotEmpty);
    return (manifest, bytes);
  }

  test('下载成功：进度、保存路径与校验通过', () async {
    final apk = makeFakeApk();
    final (manifest, bytes) = await signedApkManifest(apkBytes: apk);
    await server.start((HttpRequest request) async {
      request.response.headers.contentType = ContentType.binary;
      request.response.add(bytes);
      await request.response.close();
    });
    final progress = <int>[];
    final path = await createService().downloadAndVerify(
      manifest: manifest,
      runtime: await platform.appInfo(),
      onProgress: (int received, int total) {
        expect(total, bytes.length);
        progress.add(received);
      },
    );
    expect(File(path).existsSync(), isTrue);
    expect(File(path).readAsBytesSync(), bytes);
    expect(progress, isNotEmpty);
    expect(progress.last, bytes.length);
    expect(path.endsWith('2005.apk'), isTrue);
  });

  test('取消下载：清理临时文件并抛出取消', () async {
    final runtime = await platform.appInfo();
    final apk = makeFakeApk();
    final (manifest, bytes) = await signedApkManifest(apkBytes: apk);
    final firstChunk = Completer<void>();
    final release = Completer<void>();
    await server.start((HttpRequest request) async {
      request.response.bufferOutput = false;
      request.response.headers.contentType = ContentType.binary;
      final half = bytes.sublist(0, bytes.length ~/ 2);
      request.response.add(half);
      await request.response.flush();
      firstChunk.complete();
      await release.future;
      try {
        request.response.add(bytes.sublist(bytes.length ~/ 2));
        await request.response.close();
      } catch (_) {}
    });
    final token = DownloadCancelToken();
    final future = createService().downloadAndVerify(
      manifest: manifest,
      runtime: runtime,
      cancelToken: token,
      onProgress: (int received, int total) {
        token.cancel();
      },
    );
    await expectLater(future, throwsA(isA<UpdateCancelled>()));
    release.complete();
    await firstChunk.future;
    final updates = Directory('${tempDir.path}/updates');
    expect(
      updates.existsSync()
          ? updates.listSync().whereType<File>().toList()
          : <File>[],
      isEmpty,
    );
  });

  test('下载中断：连接提前关闭报错且不留文件', () async {
    final runtime = await platform.appInfo();
    final apk = makeFakeApk();
    final (manifest, bytes) = await signedApkManifest(apkBytes: apk);
    await server.start((HttpRequest request) async {
      request.response.bufferOutput = false;
      request.response.headers.contentType = ContentType.binary;
      request.response.contentLength = bytes.length;
      request.response.add(bytes.sublist(0, 10));
      try {
        await request.response.flush();
        await request.response.close();
      } catch (_) {
        // 故意提前关闭连接以模拟下载中断。
      }
    });
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: manifest,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(isA<UpdateException>()),
    );
    final updates = Directory('${tempDir.path}/updates');
    if (updates.existsSync()) {
      expect(updates.listSync().whereType<File>(), isEmpty);
    }
  });

  test('哈希不匹配与大小不匹配被拒绝并清理', () async {
    final runtime = await platform.appInfo();
    final apk = makeFakeApk();
    final (badHash, bytes) = await signedApkManifest(
      apkBytes: apk,
      sha256: 'b' * 64,
    );
    await server.start((HttpRequest request) async {
      request.response.add(bytes);
      await request.response.close();
    });
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: badHash,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('校验失败'),
        ),
      ),
    );

    final (badSize, bytes2) = await signedApkManifest(
      apkBytes: apk,
      apkSize: apk.length - 10,
    );
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: badSize,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(isA<UpdateException>()),
    );
    expect(File('${tempDir.path}/updates/2005.apk').existsSync(), isFalse);
    expect(File('${tempDir.path}/updates/2005.apk.part').existsSync(), isFalse);
  });

  test('错误 ABI：设备不匹配、APK 内缺少声明架构均拒绝', () async {
    final runtime = await platform.appInfo();
    final (wrongDeviceAbi, _) = await signedApkManifest(abi: 'armeabi-v7a');
    await server.start((HttpRequest request) async {
      request.response.statusCode = 500;
      await request.response.close();
    });
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: wrongDeviceAbi,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(isA<UpdateException>()),
    );

    final apkWithoutAbi = makeFakeApk(abi: 'x86_64');
    final (wrongArchiveAbi, bytes) = await signedApkManifest(
      apkBytes: apkWithoutAbi,
    );
    await server.start((HttpRequest request) async {
      request.response.add(bytes);
      await request.response.close();
    });
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: wrongArchiveAbi,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('架构'),
        ),
      ),
    );
  });

  test('错误包名、错误版本、版本降级与错误签名均拒绝', () async {
    final apk = makeFakeApk();
    final (manifest, bytes) = await signedApkManifest(apkBytes: apk);
    await server.start((HttpRequest request) async {
      request.response.add(bytes);
      await request.response.close();
    });
    final runtime = await platform.appInfo();

    platform.apkInfo = ApkArchiveInfo(
      packageName: 'com.evil.app',
      versionName: '0.2.0',
      versionCode: 2005,
      signerSha256: platform.signerSha256,
    );
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: manifest,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('不属于当前应用'),
        ),
      ),
    );

    platform.apkInfo = ApkArchiveInfo(
      packageName: 'community.lmwiki.lmwiki_app',
      versionName: '0.2.0',
      versionCode: 2006,
      signerSha256: platform.signerSha256,
    );
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: manifest,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('版本与更新信息不一致'),
        ),
      ),
    );

    platform.apkInfo = ApkArchiveInfo(
      packageName: 'community.lmwiki.lmwiki_app',
      versionName: '0.2.0',
      versionCode: 2005,
      signerSha256: 'different-signer',
    );
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: manifest,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('签名'),
        ),
      ),
    );

    // 版本降级：目标 versionCode 不高于当前安装版本。
    platform.apkInfo = ApkArchiveInfo(
      packageName: 'community.lmwiki.lmwiki_app',
      versionName: '0.2.0',
      versionCode: 2005,
      signerSha256: platform.signerSha256,
    );
    final downgradeRuntime = AppRuntimeInfo(
      packageName: 'community.lmwiki.lmwiki_app',
      versionName: '0.2.0',
      versionCode: 2006,
      supportedAbis: const <String>['arm64-v8a'],
      signerSha256: platform.signerSha256,
    );
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: manifest,
        runtime: downgradeRuntime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('更低或相同版本'),
        ),
      ),
    );
  });

  test('下载地址跳转到非 HTTPS 被拒绝', () async {
    final runtime = await platform.appInfo();
    final apk = makeFakeApk();
    final (manifest, _) = await signedApkManifest(apkBytes: apk);
    await server.start((HttpRequest request) async {
      request.response.statusCode = 302;
      request.response.headers.set(
        HttpHeaders.locationHeader,
        'http://insecure.example/app.apk',
      );
      await request.response.close();
    });
    await expectLater(
      () => createService().downloadAndVerify(
        manifest: manifest,
        runtime: runtime,
        onProgress: (_, _) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (UpdateException e) => e.message,
          'message',
          contains('不安全'),
        ),
      ),
    );
  });

  test('更新成功后清理旧安装包且不触碰数据与设置', () async {
    await server.start((HttpRequest request) async {
      request.response.statusCode = 404;
      await request.response.close();
    });
    final updates = Directory('${tempDir.path}/updates')..createSync();
    File('${updates.path}/2003.apk').writeAsStringSync('old');
    File('${updates.path}/2005.apk').writeAsStringSync('current');
    File('${updates.path}/2006.apk').writeAsStringSync('newer');
    File('${updates.path}/2004.apk.part').writeAsStringSync('partial');
    final database = File('${tempDir.path}/lmwiki.db')
      ..writeAsStringSync('sqlite-data');
    final settings = File('${tempDir.path}/settings.json')
      ..writeAsStringSync('{"version":1}');
    final removed = createService().cleanupOldPackages(2005);
    expect(removed, 3);
    expect(File('${updates.path}/2003.apk').existsSync(), isFalse);
    expect(File('${updates.path}/2005.apk').existsSync(), isFalse);
    expect(File('${updates.path}/2004.apk.part').existsSync(), isFalse);
    expect(File('${updates.path}/2006.apk').existsSync(), isTrue);
    expect(database.readAsStringSync(), 'sqlite-data');
    expect(settings.readAsStringSync(), '{"version":1}');
  });
}
