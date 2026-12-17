/// 社区只读解析测试（P5-01/P5-02/P5-03）。
///
/// 夹具为 2026-12-12 匿名只读抓取的真实页面，不联网。
/// 覆盖：论坛首页、板块分页、主题帖子、成员列表、公开用户主页、词条讨论入口。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

const String _dir = '../../research/fixtures/community';
const CommunityHtmlParser _parser = CommunityHtmlParser();
final Uri _site = Uri.parse('https://lostmedia.wikidot.com/');

String _read(String name) => File('$_dir/$name').readAsStringSync();

/// 粗略提取块内文本，用于断言父子帖正文没有互相包含。
String _blockText(ContentBlock block) => switch (block) {
      ParagraphBlock(:final inlines) ||
      HeadingBlock(:final inlines) =>
        inlines.map(_inlineText).join(),
      ListBlock(:final items) => items
          .map((ListItem item) => item.inlines.map(_inlineText).join())
          .join('\n'),
      QuoteBlock(:final blocks) => blocks.map(_blockText).join('\n'),
      _ => '',
    };

String _inlineText(InlineContent inline) => switch (inline) {
      TextInline(:final text) => text,
      LinkInline(:final text) => text,
      UserInline(:final name) => name,
      ImageInline(:final alt) => alt,
      _ => '',
    };

void main() {
  group('论坛首页', () {
    late ForumIndex index;

    setUpAll(() {
      index = _parser.parseForumIndex(
        _read('forum_start.html'),
        baseUrl: _site,
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
    });

    test('按站点分区保留板块顺序', () {
      expect(index.groups.length, greaterThanOrEqualTo(3));
      expect(index.groups.first.title, '站点交流');
      expect(
        index.groups.map((ForumGroup group) => group.title),
        containsAll(<String>['站点交流', '失传媒体', '其他']),
      );
    });

    test('板块字段来自真实页面', () {
      final category = index.groups
          .expand((ForumGroup group) => group.categories)
          .firstWhere((ForumCategory item) => item.id == 8005749);
      expect(category.title, '代码及维基使用求助');
      expect(category.threadCount, 45);
      expect(category.postCount, 131);
      expect(category.description, contains('语法、代码问题'));
      expect(category.lastPostBy?.name, 'H_W');
      expect(category.lastPostBy?.hasProfileLink, isTrue);
      expect(category.lastPostBy?.avatarUrl, contains('avatar.php'));
      expect(category.lastPostBy?.userId, 8108397);
      expect(category.lastPostAt, isNotNull);
    });

    test('论坛首页模型可 JSON 往返', () {
      final restored = ForumIndex.fromJson(index.toJson());
      expect(restored.groups.length, index.groups.length);
      expect(restored.groups.first.categories.first.title,
          index.groups.first.categories.first.title);
    });
  });

  group('板块页', () {
    late ForumCategoryPage page;

    setUpAll(() {
      page = _parser.parseCategory(
        _read('forum_category.html'),
        url: Uri.parse('https://lostmedia.wikidot.com/forum/c-8005749/'),
        expectedId: 8005749,
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
    });

    test('分页与站点一致（page 1 of 3）', () {
      expect(page.pageIndex, 1);
      expect(page.totalPages, 3);
      expect(page.threads, hasLength(20));
    });

    test('主题行包含发起人、帖数与最近回复', () {
      final first = page.threads.first;
      expect(first.id, 18342767);
      expect(first.title, 'Wikit搜索的问题');
      expect(first.postCount, 3);
      expect(first.startedBy?.name, 'Thyj_w');
      expect(first.startedBy?.hasProfileLink, isTrue);
      expect(first.lastPostBy?.name, 'H_W');
      expect(first.lastPostUrl, contains('#post-9074727'));
      expect(first.summary, '搜索结果显示是镜像链接');
      expect(first.pinned, isFalse);
    });

    test('板块标题、描述与计数来自页面', () {
      expect(page.category.id, 8005749);
      expect(page.category.title, '代码及维基使用求助');
      expect(page.category.threadCount, 45);
      expect(page.category.postCount, 131);
      expect(page.category.description, contains('语法、代码问题'));
    });
  });

  group('主题页', () {
    late ForumThread thread;

    setUpAll(() {
      thread = _parser.parseThread(
        _read('forum_thread.html'),
        url: Uri.parse('https://lostmedia.wikidot.com/forum/t-18342767/wikit'),
        expectedId: 18342767,
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
    });

    test('全部帖子在静态 HTML 中返回，无分页', () {
      expect(thread.posts, hasLength(3));
      expect(thread.postCount, 3);
      expect(thread.posts.map((ForumPost post) => post.id),
          <int>[9074532, 9074637, 9074727]);
    });

    test('帖子作者、时间、标题与正文块', () {
      final first = thread.posts.first;
      expect(first.author?.name, 'Thyj_w');
      expect(first.author?.userId, 9539967);
      expect(first.author?.hasProfileLink, isTrue);
      expect(first.createdAt, DateTime.utc(2026, 9, 21, 18, 36, 38));
      expect(first.title, 'Wikit搜索的问题');
      expect(first.blocks, isNotEmpty);
      expect(first.permalink, '/forum/t-18342767/wikit#post-9074532');
      expect(first.children, isEmpty);
    });

    test('主题信息与分类面包屑', () {
      expect(thread.title, 'Wikit搜索的问题');
      expect(thread.categoryId, 8005749);
      expect(thread.categoryTitle, contains('代码及维基使用求助'));
      expect(thread.startedBy?.name, 'Thyj_w');
      expect(thread.summary, '搜索结果显示是镜像链接');
    });
  });

  group('零评论主题页', () {
    test('存在主题容器但没有帖子时返回空列表，不抛结构变化错误', () {
      final thread = _parser.parseThread(
        _read('forum_thread_empty.html'),
        url: Uri.parse(
          'https://lostmedia.wikidot.com/forum/t-18558537/johnnykiddthepirates',
        ),
        expectedId: 18558537,
        fetchedAt: DateTime.utc(2026, 12, 13),
      );
      expect(thread.posts, isEmpty);
      expect(thread.postCount, 0);
      expect(thread.title, contains('Johnny Kidd'));
      expect(thread.sourceUrl, contains('/forum/t-18558537'));
    });
  });

  group('嵌套回复', () {
    late ForumThread thread;

    setUpAll(() {
      thread = _parser.parseThread(
        _read('forum_thread_long.html'),
        url: Uri.parse('https://lostmedia.wikidot.com/forum/t-18348085/'),
        expectedId: 18348085,
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
    });

    test('21 条帖子全部保留，嵌套回复不丢失', () {
      expect(thread.posts, hasLength(6));
      expect(thread.postCount, 21);
      final ids = <int>[];
      void walk(List<ForumPost> posts) {
        for (final post in posts) {
          ids.add(post.id);
          walk(post.children);
        }
      }

      walk(thread.posts);
      expect(ids.toSet(), hasLength(21));
      expect(ids, hasLength(21));
    });

    test('父子关系与层级来自真实 DOM', () {
      final parent =
          thread.posts.firstWhere((ForumPost post) => post.id == 9268702);
      expect(parent.parentId, isNull);
      expect(parent.depth, 0);
      expect(parent.children.map((ForumPost child) => child.id), <int>[
        9268969,
        9269093,
        9269112,
        9269340,
        9270544,
        9270638,
        9270761,
      ]);
      expect(
        parent.children.every((ForumPost child) => child.parentId == 9268702),
        isTrue,
      );
      expect(
        parent.children.every((ForumPost child) => child.depth == 1),
        isTrue,
      );
      expect(parent.children.first.author?.name, isNotEmpty);
      expect(parent.children.first.blocks, isNotEmpty);
    });

    test('父帖正文不包含子帖正文', () {
      final parent =
          thread.posts.firstWhere((ForumPost post) => post.id == 9268702);
      final parentText = parent.blocks.map(_blockText).join('\n');
      final childText = parent.children.first.blocks.map(_blockText).join('\n');
      expect(parentText, isNot(contains(childText)));
      expect(parentText.trim(), isNotEmpty);
    });
  });

  group('成员列表与用户主页', () {
    test('成员第一页给出加入本站时间', () {
      final members = _parser.parseMembers(
        _read('members.html'),
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
      expect(members.members.length, greaterThanOrEqualTo(100));
      final hw =
          members.members.firstWhere((UserReference ref) => ref.name == 'H_W');
      expect(hw.userId, 8108397);
      expect(hw.avatarUrl, contains('avatar.php'));
      expect(members.joinedAt['h_w'], DateTime.utc(2024, 4, 27, 5, 20, 57));
    });

    test('用户主页读取公开字段，不读取真实姓名与联系方式', () {
      final url = Uri.parse('https://www.wikidot.com/user:info/h-w');
      final profile = _parser.parseUserProfile(
        _read('user_info.html'),
        url: url,
        requestedName: 'H_W',
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
      expect(profile.ref.name, 'H_W');
      expect(profile.ref.userId, 8108397);
      expect(profile.ref.avatarUrl, contains('avatar.php'));
      expect(profile.registeredAt, DateTime.utc(2022, 6, 28, 4, 9, 36));
      expect(profile.introduction, isNull);
      expect(profile.websiteUrl, 'https://example.com');
      expect(profile.websiteLabel, 'example.com');
      expect(profile.accountType, 'free');
      expect(profile.karmaLevel, 'guru');
      expect(profile.country, isNull);

      final json = profile.toJson().toString();
      expect(json, isNot(contains('示例姓名')), reason: 'Real name 不进入模型');
      expect(profile.toJson()['websiteUrl'], 'https://example.com');

      final restored = UserProfile.fromJson(profile.toJson());
      expect(restored.ref.name, 'H_W');
      expect(restored.registeredAt, profile.registeredAt);
      expect(restored.websiteUrl, profile.websiteUrl);
      expect(restored.karmaLevel, 'guru');
    });
  });

  group('词条讨论入口与正文用户引用', () {
    test('解析 #discuss-button 的主题地址与讨论数', () {
      final html = _read('article_with_discussion.html');
      final doc = const ArticleHtmlParser().parsePage(
        html,
        url: Uri.parse('https://lostmedia.wikidot.com/phigros'),
        fetchedAt: DateTime.utc(2026, 12, 12),
      );
      expect(doc.discussionUrl, contains('/forum/t-18557015'));
      expect(doc.discussionCount, 3);
      expect(doc.metadata.createdByRef?.name, 'qiyuanjiyan');
      expect(doc.metadata.createdByRef?.hasProfileLink, isTrue);
      expect(doc.metadata.createdByRef?.avatarUrl, contains('avatar.php'));
      expect(doc.metadata.createdBy, 'qiyuanjiyan');
      expect(doc.metadata.lastEditedByRef?.name, 'qiyuanjiyan');
    });

    test('零评论词条仍给出真实讨论地址，计数为 0', () {
      final doc = const ArticleHtmlParser().parsePage(
        _read('article_no_discussion.html'),
        url: Uri.parse(
          'https://lostmedia.wikidot.com/johnnykiddthepirates',
        ),
        fetchedAt: DateTime.utc(2026, 12, 13),
      );
      expect(doc.discussionUrl, contains('/forum/t-18558537'));
      expect(doc.discussionCount, 0);
    });

    test('正文 printuser 保留主页与头像，不只是纯文本', () {
      final html = '''
        <div id="page-content"><p>感谢
        <span class="printuser avatarhover"><a href="https://www.wikidot.com/user:info/h-w"><img class="small" src="https://www.wikidot.com/avatar.php?userid=8108397&amp;size=small&amp;v=abc" alt="H_W"/></a><a href="https://www.wikidot.com/user:info/h-w">H_W</a></span>
        的帮助。</p></div>
      ''';
      final doc = const ArticleHtmlParser().parsePage(
        html,
        url: Uri.parse('https://lostmedia.wikidot.com/demo'),
      );
      final paragraph = doc.blocks.whereType<ParagraphBlock>().first;
      final user = paragraph.inlines.whereType<UserInline>().first;
      expect(user.name, 'H_W');
      expect(user.profileUrl, 'https://www.wikidot.com/user:info/h-w');
      expect(user.avatarUrl, contains('avatar.php'));
      expect(user.userId, 8108397);
    });

    test('没有主页链接的用户名保持纯文本，不拼接地址', () {
      final html =
          '<div id="page-content"><p><span class="printuser">匿名用户</span></p></div>';
      final doc = const ArticleHtmlParser().parsePage(
        html,
        url: Uri.parse('https://lostmedia.wikidot.com/demo'),
      );
      final user = doc.blocks
          .whereType<ParagraphBlock>()
          .first
          .inlines
          .whereType<UserInline>()
          .first;
      expect(user.name, '匿名用户');
      expect(user.profileUrl, isNull);
      expect(user.hasProfileLink, isFalse);
    });
  });

  group('地址白名单', () {
    test('只接受官方用户主页路径', () {
      expect(
        CommunityUrls.resolveProfile('https://www.wikidot.com/user:info/h-w'),
        isNotNull,
      );
      expect(
        CommunityUrls.resolveProfile('http://www.wikidot.com/user:info/h-w'),
        isNotNull,
      );
      expect(
        CommunityUrls.resolveProfile('https://evil.example/user:info/h-w'),
        isNull,
      );
      expect(
        CommunityUrls.resolveProfile('https://www.wikidot.com/doc:api'),
        isNull,
      );
      expect(
        CommunityUrls.resolveProfile('javascript:alert(1)'),
        isNull,
      );
    });

    test('论坛路径按 id 解析，拒绝任意路径', () {
      expect(
        CommunityUrls.parseCategoryPath('/forum/c-8005749/p/2'),
        (id: 8005749, page: 2),
      );
      expect(
          CommunityUrls.parseThreadPath('/forum/t-18342767/wikit'), 18342767);
      expect(CommunityUrls.parseThreadPath('/forum:start'), isNull);
      expect(
        CommunityUrls.resolveSite('https://lostmedia.wikidot.com/forum/start'),
        isNotNull,
      );
      expect(
        CommunityUrls.resolveSite(
          'https://lostmedia.wikidot.com/admin:manage',
        ),
        isNull,
      );
      expect(
        CommunityUrls.resolveSite('https://evil.example/forum/start'),
        isNull,
      );
    });
  });
}
