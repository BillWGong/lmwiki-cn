/// 真实网络媒体集成测试（默认跳过）。
///
/// 运行：
/// `LM_MEDIA_NETWORK=1 flutter test test/integration/media_network_test.dart`
///
/// 只请求 1 张真实附件，用于验证：地址解析 → HTTPS 传输 → 响应校验 → 解码。
/// 开发机所在网络对 `lostmedia.wdfiles.com` 会直接重置连接，因此该用例默认跳过；
/// 请在能够访问附件 CDN 的网络环境中运行，不要反复重试。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/article/media/media_loader.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

const String _fixtureUrl =
    'https://lostmedia.wdfiles.com/local--files/kang-xu-ni-ji/kang-icon.png';

void main() {
  final enabled = Platform.environment['LM_MEDIA_NETWORK'] == '1';

  test('真实附件地址可解析、下载并解码', () async {
    // 测试框架默认拦截 HTTP；这里恢复真实网络。
    HttpOverrides.global = null;

    final resolved = MediaPolicy.resolve(_fixtureUrl);
    expect(resolved, isNotNull);
    expect(resolved!.scheme, 'https');

    final loader = MediaLoader();
    addTearDown(loader.close);
    final bytes = await loader.load(resolved);

    expect(bytes.length, greaterThan(1000), reason: '应取得真实图片字节');
    expect(loader.successCount, 1);

    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, greaterThan(0));
    expect(frame.image.height, greaterThan(0));
    codec.dispose();
  }, skip: !enabled);

  test('协议相对地址解析到同一张图片', () async {
    HttpOverrides.global = null;

    final resolved = MediaPolicy.resolve(
      '//lostmedia.wdfiles.com/local--files/kang-xu-ni-ji/kang-icon.png',
    );
    expect(resolved?.toString(), _fixtureUrl);
  }, skip: !enabled);
}
