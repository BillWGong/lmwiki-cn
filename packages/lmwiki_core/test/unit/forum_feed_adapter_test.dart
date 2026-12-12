/// 论坛 RSS 解析测试（P4-06）。
library;

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

void main() {
  const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>论坛</title>
<item>
  <title>求一部动画</title>
  <link>https://lostmedia.wikidot.com/forum/t-1/#post-2</link>
  <author>alice</author>
  <pubDate>Wed, 10 Dec 2026 12:30:00 +0800</pubDate>
  <description>&lt;p&gt;正文 &lt;strong&gt;摘要&lt;/strong&gt;&lt;/p&gt;</description>
</item>
<item>
  <title>无时间条目</title>
  <link>https://lostmedia.wikidot.com/forum/t-2/</link>
</item>
</channel></rss>''';

  test('解析标题、链接、作者、UTC 时间与纯文本摘要', () {
    final snapshot = const ForumFeedAdapter().parse(
      xml,
      baseUrl: Uri.parse('https://lostmedia.wikidot.com/feed/forum/posts.xml'),
      fetchedAt: DateTime.utc(2026, 12, 12),
    );
    expect(snapshot.items, hasLength(2));
    final first = snapshot.items.first;
    expect(first.title, '求一部动画');
    expect(first.author, 'alice');
    expect(first.publishedAt, DateTime.utc(2026, 12, 10, 4, 30));
    expect(first.summary, contains('正文 摘要'));
    expect(first.summary, isNot(contains('<strong>')));
    expect(snapshot.items.last.publishedAt, isNull);
  });

  test('非 RSS 内容抛结构变化错误', () {
    expect(
      () => const ForumFeedAdapter().parse(
        '<html><body>login</body></html>',
        baseUrl: Uri.parse('https://lostmedia.wikidot.com/'),
        fetchedAt: DateTime.utc(2026, 12, 12),
      ),
      throwsA(isA<UpstreamStructureChangedError>()),
    );
  });
}
