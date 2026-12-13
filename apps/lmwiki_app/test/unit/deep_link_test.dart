/// 深链接白名单与路由参数校验。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/navigation/routes.dart';

void main() {
  group('站内路径', () {
    test('五个入口都被接受', () {
      for (final path in <String>[
        '/home',
        '/explore',
        '/activity',
        '/bookmarks',
        '/settings',
      ]) {
        expect(sanitizeDeepLink(path)?.location, path);
      }
    });

    test('设置子页被接受，未知子页被拒绝', () {
      expect(sanitizeDeepLink('/settings/about')?.location, '/settings/about');
      expect(
        sanitizeDeepLink('/settings/storage')?.location,
        '/settings/storage',
      );
      expect(sanitizeDeepLink('/settings/secret'), isNull);
    });

    test('词条路径校验 slug 字符集', () {
      expect(sanitizeDeepLink('/article/kang')?.location, '/article/kang');
      expect(
        sanitizeDeepLink('/article/kang_v2')?.location,
        '/article/kang_v2',
      );
      expect(sanitizeDeepLink('/article/../../etc/passwd'), isNull);
      expect(sanitizeDeepLink('/article/a b'), isNull);
      expect(sanitizeDeepLink('/article/'), isNull);
    });

    test('查询参数只保留 q 与合法的 pid', () {
      expect(sanitizeDeepLink('/explore?q=KANG')?.location, '/explore?q=KANG');
      expect(
        sanitizeDeepLink('/article/kang?pid=123')?.location,
        '/article/kang?pid=123',
      );
      expect(
        sanitizeDeepLink('/explore?q=a&pid=99&token=secret')?.location,
        '/explore?q=a',
      );
      expect(parsePageId('123'), 123);
      expect(parsePageId('12a'), isNull);
      expect(parsePageId(null), isNull);
    });
  });

  group('完整地址', () {
    test('白名单域名的词条地址被接受', () {
      expect(
        sanitizeDeepLink('https://lostmedia.wikidot.com/kang')?.location,
        '/article/kang',
      );
      expect(
        sanitizeDeepLink('https://lostmediawiki.cn/kang')?.location,
        '/article/kang',
      );
    });

    test('站内 article 路径被接受', () {
      expect(
        sanitizeDeepLink('https://lostmedia.wikidot.com/article/kang')
            ?.location,
        '/article/kang',
      );
    });

    test('论坛、通告与应用内链接被接受', () {
      expect(
        sanitizeDeepLink('https://lostmedia.wikidot.com/forum/t-123')?.location,
        '/forum/t/123',
      );
      expect(
        sanitizeDeepLink('https://lostmedia.wikidot.com/forum/c-4')?.location,
        '/forum/c/4',
      );
      expect(
        sanitizeDeepLink('https://lostmedia.wikidot.com/notice:42')?.location,
        '/notice/42',
      );
      expect(
        sanitizeDeepLink('lmwiki://article/kang')?.location,
        '/article/kang',
      );
      expect(sanitizeDeepLink('lmwiki://notice/42')?.location, '/notice/42');
      expect(sanitizeDeepLink('lmwiki://user/kang'), isNull);
      expect(sanitizeDeepLink('lmwiki://article/a%20b'), isNull);
    });

    test('非白名单域名被拒绝', () {
      expect(sanitizeDeepLink('https://example.com/kang'), isNull);
      expect(sanitizeDeepLink('https://evil.wikidot.com/kang'), isNull);
    });

    test('非 HTTPS 与危险协议被拒绝', () {
      expect(sanitizeDeepLink('http://lostmedia.wikidot.com/kang'), isNull);
      expect(sanitizeDeepLink('javascript:alert(1)'), isNull);
      expect(sanitizeDeepLink('file:///etc/passwd'), isNull);
      expect(sanitizeDeepLink('//evil.com/kang'), isNull);
    });
  });

  group('畸形输入', () {
    test('空字符串与纯空白被拒绝', () {
      expect(sanitizeDeepLink(''), isNull);
      expect(sanitizeDeepLink('   '), isNull);
    });

    test('未知顶层路径被拒绝', () {
      expect(sanitizeDeepLink('/admin'), isNull);
      expect(sanitizeDeepLink('/a/b/c'), isNull);
    });
  });
}
