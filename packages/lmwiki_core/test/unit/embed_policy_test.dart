/// 官方媒体嵌入地址解析与可用性判定。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

String _fixture(String name) =>
    File('test/fixtures/articles/$name.content.html').readAsStringSync();

ArticleDocument _parse(String html, {String slug = '/demo'}) {
  return const ArticleHtmlParser().parseFragment(
    html,
    url: Uri.parse('https://lostmedia.wikidot.com$slug'),
    meta: const PageMeta(title: '示例'),
  );
}

List<EmbedBlock> _embeds(ArticleDocument document) {
  final result = <EmbedBlock>[];
  void walk(List<ContentBlock> blocks) {
    for (final block in blocks) {
      if (block is EmbedBlock) result.add(block);
      walk(block.children);
    }
  }

  walk(document.blocks);
  return result;
}

void main() {
  group('EmbedPolicy.resolve', () {
    test('协议相对地址补成 HTTPS', () {
      final uri = EmbedPolicy.resolve(
        '//player.bilibili.com/player.html?bvid=BV1m3oZBJEu6',
      );
      expect(uri?.scheme, 'https');
      expect(uri?.host, 'player.bilibili.com');
    });

    test('相对地址按词条地址补全', () {
      final uri = EmbedPolicy.resolve(
        'player.html?bvid=BV1m3oZBJEu6',
        base: Uri.parse('https://lostmedia.wikidot.com/demo'),
      );
      expect(uri.toString(), startsWith('https://lostmedia.wikidot.com/'));
    });

    test('可执行协议与空地址一律拒绝', () {
      for (final raw in <String>['javascript:alert(1)', 'data:text/html,x', '']) {
        expect(EmbedPolicy.resolve(raw), isNull, reason: raw);
      }
    });
  });

  group('B 站播放器', () {
    test('从真实词条解析出可嵌入的播放器与原视频页', () {
      final document = _parse(_fixture('metro4'));
      final embeds = _embeds(document);
      expect(embeds, hasLength(3), reason: 'metro4 有三个 B 站视频');

      final first = embeds.first;
      expect(first.provider, 'bilibili');
      expect(first.mediaType, 'video');
      expect(first.videoId, 'BV1m3oZBJEu6');
      expect(first.bvid, 'BV1m3oZBJEu6');
      expect(first.page, '1');
      expect(first.availability, 'available');
      expect(first.aspectRatio, closeTo(16 / 9, 0.0001));
      expect(first.embedUrl, startsWith('https://player.bilibili.com/'));
      expect(first.embedUrl, contains('autoplay=0'));
      expect(
        first.canonicalUrl,
        'https://www.bilibili.com/video/BV1m3oZBJEu6',
      );
      // 原始写法保留，便于与上游对照。
      expect(first.src, startsWith('//player.bilibili.com/player.html?'));
    });

    test('分 P 与播放进度保留在原视频地址与播放器参数里', () {
      final resolved = EmbedPolicy.resolveEmbed(
        '//player.bilibili.com/player.html?bvid=BV1m3oZBJEu6&p=2&t=35',
      );
      expect(resolved.page, 2);
      expect(resolved.canonicalUrl?.query, 'p=2');
      expect(resolved.embedUrl?.queryParameters['p'], '2');
      expect(resolved.embedUrl?.queryParameters['t'], '35');
    });

    test('即使上游写了自动播放也会被强制关闭', () {
      final resolved = EmbedPolicy.resolveEmbed(
        '//player.bilibili.com/player.html?bvid=BV1m3oZBJEu6&autoplay=1',
      );
      expect(resolved.embedUrl?.queryParameters['autoplay'], '0');
    });

    test('缺少或伪造的视频 ID 只做外链，不生成播放器', () {
      final missing = EmbedPolicy.resolveEmbed(
        '//player.bilibili.com/player.html?bvid=BV1',
      );
      expect(missing.availability, 'linkOnly');
      expect(missing.embedUrl, isNull);
      expect(missing.canonicalUrl, isNull);

      final bank = EmbedPolicy.resolveEmbed(
        '//player.bilibili.com/player.html?bvid=BV1xx411c7mD',
      );
      expect(bank.availability, 'available');

      final aid = EmbedPolicy.resolveEmbed(
        '//player.bilibili.com/player.html?aid=170001',
      );
      expect(aid.videoId, 'av170001');
      expect(aid.canonicalUrl?.path, '/video/av170001');
    });
  });

  test('未知 iframe 只保留规范化后的安全外链', () {
    final document = _parse('''
<div id="page-content">
  <iframe src="//example.org/widget/player?x=1"></iframe>
</div>
''');
    final embed = _embeds(document).single;
    expect(embed.provider, 'unknown');
    expect(embed.availability, 'unsupported');
    expect(embed.embedUrl, isNull);
    expect(embed.canonicalUrl, 'https://example.org/widget/player?x=1');
  });

  test('音频组件不内嵌，只解析出可打开的地址', () {
    final document = _parse('''
<div id="page-content">
  <iframe src="https://lostmedia.cn/component/audio/?url=%2Ffiles%2Fa.mp3"></iframe>
</div>
''');
    final embed = _embeds(document).single;
    expect(embed.provider, 'audio');
    expect(embed.mediaType, 'audio');
    expect(embed.availability, 'linkOnly');
    expect(embed.embedUrl, isNull);
    expect(embed.canonicalUrl, 'https://lostmedia.cn/files/a.mp3');
  });

  test('播放器导航校验只允许官方播放器主机', () {
    expect(
      EmbedPolicy.isAllowedPlayerNavigation(
        Uri.parse('https://player.bilibili.com/player.html?bvid=BV1m3oZBJEu6'),
      ),
      isTrue,
    );
    // 移动端 UA 下官方播放器会自动跳到这个页面，必须允许，否则应用内白屏。
    expect(
      EmbedPolicy.isAllowedPlayerNavigation(
        Uri.parse(
          'https://www.bilibili.com/blackboard/webplayer/mbplayer.html?bvid=BV1m3oZBJEu6',
        ),
      ),
      isTrue,
    );
    expect(
      EmbedPolicy.isAllowedPlayerNavigation(
        Uri.parse('https://www.bilibili.com/video/BV1m3oZBJEu6'),
      ),
      isFalse,
    );
    expect(
      EmbedPolicy.isAllowedPlayerNavigation(
        Uri.parse('http://player.bilibili.com/player.html'),
      ),
      isFalse,
    );
    expect(
      EmbedPolicy.isAllowedPlayerNavigation(
        Uri.parse('https://evil.example/blackboard/x'),
      ),
      isFalse,
    );
  });
}
