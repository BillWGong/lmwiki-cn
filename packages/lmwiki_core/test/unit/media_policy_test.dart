/// 媒体地址策略与长图/图片解析。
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

void main() {
  group('MediaPolicy.resolve', () {
    const base = _Base();

    test('绝对地址保持不变', () {
      final uri = MediaPolicy.resolve(
        'https://lostmedia.wdfiles.com/local--files/a/b.png',
        base: base.uri,
      );
      expect(uri.toString(), 'https://lostmedia.wdfiles.com/local--files/a/b.png');
    });

    test('协议相对地址补成 HTTPS', () {
      final uri = MediaPolicy.resolve(
        '//lostmedia.wdfiles.com/local--files/a/b.png',
        base: base.uri,
      );
      expect(uri?.scheme, 'https');
      expect(uri?.host, 'lostmedia.wdfiles.com');
    });

    test('相对路径按词条地址补全', () {
      final uri = MediaPolicy.resolve(
        'local--files/a/b.png',
        base: base.uri,
      );
      expect(uri.toString(), 'https://lostmedia.wikidot.com/local--files/a/b.png');
    });

    test('明文 HTTP 升级为 HTTPS', () {
      final uri = MediaPolicy.resolve(
        'http://lostmedia.wdfiles.com/local--files/a/b.png',
        base: base.uri,
      );
      expect(uri?.scheme, 'https');
    });

    test('可执行协议与站外域名一律拒绝', () {
      for (final raw in <String>[
        'javascript:alert(1)',
        'data:image/png;base64,AAAA',
        'file:///etc/passwd',
        'https://evil.example/x.png',
        'https://lostmedia.wdfiles.com/other/x.png',
        '',
      ]) {
        expect(MediaPolicy.resolve(raw, base: base.uri), isNull, reason: raw);
      }
    });

    test('官方头像接口可用，同域其他路径不可用', () {
      expect(
        MediaPolicy.isAllowed(
          Uri.parse('https://www.wikidot.com/avatar.php?userid=1'),
        ),
        isTrue,
      );
      expect(
        MediaPolicy.isAllowed(Uri.parse('https://www.wikidot.com/user:info/x')),
        isFalse,
      );
    });

    test('头像接口可跳转到官方 CDN，其他跨域重定向仍被拒绝', () {
      final avatar = Uri.parse('https://www.wikidot.com/avatar.php?userid=1');
      expect(
        MediaPolicy.isAllowedRedirect(
          avatar,
          Uri.parse('https://d2qhngyckgiutd.cloudfront.net/abc'),
        ),
        isTrue,
      );
      expect(
        MediaPolicy.isAllowedRedirect(
          avatar,
          Uri.parse('https://evil.example/abc'),
        ),
        isFalse,
      );
      expect(
        MediaPolicy.isAllowedRedirect(
          Uri.parse(
            'https://lostmedia.wdfiles.com/local--files/a/b.png',
          ),
          Uri.parse('https://d2qhngyckgiutd.cloudfront.net/abc'),
        ),
        isFalse,
      );
    });
  });

  group('长图组件', () {
    test('按 DOM 结构识别长图并保留说明与展开入口', () {
      final document = _parse(_fixture('kang-xu-ni-ji'));
      final images = <ImageBlock>[];
      void walk(List<ContentBlock> blocks) {
        for (final block in blocks) {
          if (block is ImageBlock) images.add(block);
          walk(block.children);
        }
      }

      walk(document.blocks);
      final longImages =
          images.where((ImageBlock b) => b.gate?.kind == 'long').toList();
      expect(longImages, hasLength(2), reason: 'kang 词条有两张长图');

      final first = longImages.first;
      expect(first.gate?.title, '图片过长');
      expect(first.gate?.revealLabel, '点击展开长图');
      expect(first.gate?.message, contains('本图因过长而影响排版'));
      expect(first.src, startsWith('https://lostmedia.wdfiles.com/'));
      expect(first.fullSrc, isNull, reason: '站点没有为长图提供灯箱链接');
      expect(
        ArticleBodyPlainText.of(first.caption).trim(),
        'arebz.co的域名停放页面',
      );
    });

    test('内容警告按结构与提示文字分类', () {
      final document = _parse('''
<div id="page-content">
<div class="scp-image-block block-right" style="width:300px;">
  <div class="image-block-warn">
    <div class="image-block-warn-text">成人内容</div>
    <div class="image-block-warn-text-main">本图包含成人内容，默认隐藏。</div>
    <div class="collapsible-block">
      <div class="collapsible-block-folded">
        <a class="collapsible-block-link" href="javascript:;">点击显示</a>
      </div>
      <div class="collapsible-block-unfolded" style="display:none">
        <div class="collapsible-block-content">
          <img src="/local--files/demo/a.jpg" alt="警告图"/>
        </div>
      </div>
    </div>
  </div>
  <div class="scp-image-caption"><p>警告图说明</p></div>
</div>
</div>
''');
      final image = document.blocks.whereType<ImageBlock>().single;
      expect(image.gate?.kind, 'adult');
      expect(image.gate?.revealLabel, '点击显示');
      expect(
        image.src,
        'https://lostmedia.wikidot.com/local--files/demo/a.jpg',
      );
      expect(image.float, 'right');
    });

    test('图库相对缩略图与全图地址都能补全', () {
      final document = _parse('''
<div id="page-content">
<div class="gallery-box">
  <div class="foldable-list-container">
    <a href="javascript:;">展开全部</a>
  </div>
  <div class="gallery-item">
    <a href="https://lostmedia.wdfiles.com/local--files/demo/big.png">
      <img src="local--files/demo/thumb.png" alt="图一"/>
    </a>
  </div>
</div>
</div>
''', slug: '/demo');
      final gallery = document.blocks.whereType<GalleryBlock>().single;
      expect(gallery.collapseLabel, '展开全部');
      expect(
        gallery.images.single.src,
        'https://lostmedia.wikidot.com/local--files/demo/thumb.png',
      );
      expect(
        gallery.images.single.fullSrc,
        'https://lostmedia.wdfiles.com/local--files/demo/big.png',
      );
    });
  });

  test('ImageGateKind 未知值退回内容警告', () {
    expect(ImageGateKind.fromWire('long'), ImageGateKind.long);
    expect(ImageGateKind.fromWire('adult'), ImageGateKind.adult);
    expect(ImageGateKind.fromWire(null), ImageGateKind.warning);
    expect(ImageGateKind.fromWire('nonsense'), ImageGateKind.warning);
  });
}

final class _Base {
  const _Base();

  Uri get uri => Uri.parse('https://lostmedia.wikidot.com/demo');
}

/// 行内纯文本，仅测试用。
abstract final class ArticleBodyPlainText {
  static String of(List<InlineContent> inlines) {
    final buffer = StringBuffer();
    for (final inline in inlines) {
      switch (inline) {
        case TextInline():
          buffer.write(inline.text);
        case LinkInline():
          buffer.write(inline.text);
        case UserInline():
          buffer.write(inline.name);
        case ImageInline():
          buffer.write(inline.alt);
        case FootnoteRefInline():
          break;
      }
    }
    return buffer.toString();
  }
}
