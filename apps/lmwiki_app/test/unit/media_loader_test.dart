/// 图片加载器：域名、协议与会话上限。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/article/media/media_loader.dart';

void main() {
  test('拒绝非原站图片地址且不发出请求', () async {
    final loader = MediaLoader();
    addTearDown(loader.close);

    for (final raw in <String>[
      'https://evil.example/a.png',
      'http://lostmedia.wdfiles.com/local--files/a.png',
      'https://lostmedia.wdfiles.com/other/a.png',
    ]) {
      await expectLater(
        loader.load(Uri.parse(raw)),
        throwsA(isA<MediaLoadError>()),
        reason: raw,
      );
    }
    expect(loader.requestCount, 0);
    expect(loader.cachedCount, 0);
  });

  test('会话上限用尽后直接报错，不再请求', () async {
    final loader = MediaLoader(sessionLimit: 0);
    addTearDown(loader.close);

    await expectLater(
      loader.load(
        Uri.parse('https://lostmedia.wdfiles.com/local--files/a.png'),
      ),
      throwsA(predicate((Object e) => e is MediaLoadError && !e.retryable)),
    );
    expect(loader.requestCount, 0);
  });

  test('关闭后拒绝新请求', () async {
    final loader = MediaLoader()..close();
    await expectLater(
      loader.load(
        Uri.parse('https://lostmedia.wdfiles.com/local--files/a.png'),
      ),
      throwsA(isA<MediaLoadError>()),
    );
  });
}
