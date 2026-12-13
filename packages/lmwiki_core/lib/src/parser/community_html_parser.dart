/// 社区只读页面的 HTML 解析：论坛、成员列表、公开用户主页。
///
/// 依据真实页面结构（2026-12-12 匿名只读抓取，夹具在
/// `research/fixtures/community/`）：
/// - 论坛首页：`.forum-group` + 分类表格；
/// - 板块页：`.forum-category-box`、`.pager`、主题表格，20 主题/页；
/// - 主题页：`#thread-container-posts` 内全部帖子（本站当前为平铺，无分页）；
/// - 成员列表：`.member table`，第一页 106 人，分页为站点内部 AJAX；
/// - 用户主页：`.profile-title`、`dl.profile-box` 的「Wikidot user since」。
///
/// 安全边界：不执行脚本、不读取真实姓名/网站/联系方式，只解析公开字段。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../media/media_policy.dart';
import '../models/community.dart';
import '../models/errors.dart';
import 'article_html_parser.dart';
import 'html_dom.dart';
import 'user_reference_dom.dart';

/// 成员列表一页的解析结果。
final class MembersPage {
  MembersPage({
    required List<UserReference> members,
    required Map<String, DateTime> joinedAt,
    required DateTime fetchedAt,
  })  : members = List<UserReference>.unmodifiable(members),
        joinedAt = Map<String, DateTime>.unmodifiable(joinedAt),
        fetchedAt = fetchedAt.toUtc();

  final List<UserReference> members;

  /// 用户名小写 → 加入本站时间。
  final Map<String, DateTime> joinedAt;
  final DateTime fetchedAt;
}

/// 社区页面解析器。
final class CommunityHtmlParser {
  const CommunityHtmlParser();

  /// 论坛首页 → 分区与板块。
  ForumIndex parseForumIndex(
    String html, {
    required Uri baseUrl,
    required DateTime fetchedAt,
  }) {
    final document = html_parser.parse(html);
    final root = document.querySelector('#page-content');
    if (root == null) {
      throw const ParseFailureError(message: '论坛首页缺少 #page-content');
    }
    final groups = <ForumGroup>[];
    for (final group in allByClass(root, 'forum-group')) {
      final head = firstByClass(group, 'head');
      final title = textOf(head?.querySelector('.title') ?? head ?? group);
      final categories = <ForumCategory>[];
      for (final row in group.querySelectorAll('tr')) {
        if (row.classes.contains('head')) continue;
        final nameCell = firstByClass(row, 'name');
        final titleAnchor = nameCell?.querySelector('.title a');
        final href = titleAnchor?.attributes['href'];
        if (href == null) continue;
        final parsed = CommunityUrlsShim.category(href);
        if (parsed == null) continue;
        categories.add(
          ForumCategory(
            id: parsed,
            slug: _pathOf(href),
            title: textOf(titleAnchor!),
            description:
                textOf(firstByClass(nameCell!, 'description') ?? nameCell),
            threadCount: _intOf(firstByClass(row, 'threads')),
            postCount: _intOf(firstByClass(row, 'posts')),
            lastPostAt: _timeOf(firstByClass(row, 'last')),
            lastPostBy: _userOf(firstByClass(row, 'last'), 'forum_last_post'),
            group: title,
          ),
        );
      }
      if (categories.isNotEmpty) {
        groups.add(ForumGroup(title: title, categories: categories));
      }
    }
    if (groups.isEmpty) {
      throw const UpstreamStructureChangedError('论坛首页没有解析到板块');
    }
    return ForumIndex(groups: groups, fetchedAt: fetchedAt);
  }

  /// 板块页 → 主题列表与分页。
  ForumCategoryPage parseCategory(
    String html, {
    required Uri url,
    required int expectedId,
    required DateTime fetchedAt,
  }) {
    final document = html_parser.parse(html);
    final root = document.querySelector('#page-content');
    if (root == null) {
      throw const ParseFailureError(message: '板块页缺少 #page-content');
    }
    final box = firstByClass(root, 'forum-category-box');
    if (box == null) {
      throw const UpstreamStructureChangedError(
          '板块页结构变化（缺少 forum-category-box）');
    }
    final title = textOf(document.querySelector('#page-title') ?? box);
    final statistics = firstByClass(box, 'description-block');
    final description = _descriptionOf(statistics);
    final statisticsText = statistics == null ? '' : textOf(statistics);

    final threads = <ForumThreadSummary>[];
    for (final row in box.querySelectorAll('tr')) {
      if (row.classes.contains('head')) continue;
      final nameCell = firstByClass(row, 'name');
      final link = nameCell?.querySelector('.title a');
      final href = link?.attributes['href'];
      if (href == null) continue;
      final threadId = CommunityUrlsShim.thread(href);
      if (threadId == null) continue;
      final titleText = textOf(link!).trim();
      final lastCell = firstByClass(row, 'last');
      threads.add(
        ForumThreadSummary(
          id: threadId,
          slug: _pathOf(href),
          categoryId: expectedId,
          title: titleText,
          pinned: titleText.startsWith('置顶'),
          startedAt: _timeOf(firstByClass(row, 'started')),
          startedBy:
              _userOf(firstByClass(row, 'started'), 'forum_thread_started'),
          postCount: _intOf(firstByClass(row, 'posts')),
          lastPostAt: _timeOf(lastCell),
          lastPostBy: _userOf(lastCell, 'forum_last_post'),
          summary: textOf(firstByClass(nameCell!, 'description') ?? nameCell),
          lastPostUrl:
              lastCell?.querySelector('a[href*="#post-"]')?.attributes['href'],
        ),
      );
    }
    if (threads.isEmpty) {
      throw const UpstreamStructureChangedError('板块页没有解析到主题');
    }

    final pager = _pagerOf(box) ?? _pagerOf(root);
    return ForumCategoryPage(
      category: ForumCategory(
        id: expectedId,
        slug: url.path,
        title: title,
        description: description,
        threadCount: _statInt(statisticsText, '主题帖数'),
        postCount: _statInt(statisticsText, '文章数'),
      ),
      threads: threads,
      pageIndex: pager?.page ?? 1,
      totalPages: pager?.total ?? 1,
      fetchedAt: fetchedAt,
    );
  }

  /// 主题页 → 全部帖子。本站主题页没有分页控件，帖子在静态 HTML 中一次返回。
  ForumThread parseThread(
    String html, {
    required Uri url,
    required int expectedId,
    required DateTime fetchedAt,
  }) {
    final document = html_parser.parse(html);
    final root = document.querySelector('#page-content');
    if (root == null) {
      throw const ParseFailureError(message: '主题页缺少 #page-content');
    }
    final box = firstByClass(root, 'forum-thread-box');
    if (box == null) {
      throw const UpstreamStructureChangedError('主题页结构变化（缺少 forum-thread-box）');
    }
    final title = textOf(document.querySelector('#page-title') ?? box);
    final description = firstByClass(box, 'description-block');
    final categoryAnchor = box.querySelector('a[href*="/forum/c-"]');
    final categoryHref = categoryAnchor?.attributes['href'];
    final categoryId =
        categoryHref == null ? null : CommunityUrlsShim.category(categoryHref);

    final container = box.querySelector('#thread-container-posts') ??
        firstByClass(box, 'thread-container');
    final permalinkTemplate =
        document.querySelector('#post-options-permalink-template')?.text.trim();
    final posts = <ForumPost>[];
    final seenPostIds = <int>{};
    if (container != null) {
      for (final child in _directPostContainers(container)) {
        final post = _parsePostContainer(
          child,
          threadId: expectedId,
          depth: 0,
          permalinkTemplate: permalinkTemplate,
          seenPostIds: seenPostIds,
        );
        if (post != null) posts.add(post);
      }
    }
    // 主题已存在但还没有帖子是正常状态，不是结构变化：
    // 返回空列表由界面显示「暂无讨论」，仍保留真实主题地址。
    // 只有缺少整个主题容器时才视为上游结构异常。
    return ForumThread(
      id: expectedId,
      slug: url.path,
      categoryId: categoryId,
      categoryTitle: categoryAnchor == null ? null : textOf(categoryAnchor),
      title: title,
      summary: _directText(description),
      startedAt: _timeOf(description),
      startedBy: _userOf(description, 'forum_thread_started'),
      posts: posts,
      sourceUrl: url.toString(),
      fetchedAt: fetchedAt,
    );
  }

  /// 成员列表第一页。
  MembersPage parseMembers(
    String html, {
    required DateTime fetchedAt,
  }) {
    final document = html_parser.parse(html);
    final root = document.querySelector('#page-content');
    if (root == null) {
      throw const ParseFailureError(message: '成员列表缺少 #page-content');
    }
    final members = <UserReference>[];
    final joinedAt = <String, DateTime>{};
    for (final row in root.querySelectorAll('.member tr')) {
      final span = row.querySelector('.printuser');
      if (span == null) continue;
      final ref = userReferenceFromElement(
        span,
        source: 'members_module',
        baseUrl: null,
      );
      if (ref == null) continue;
      members.add(ref);
      final time = _timeOf(row);
      if (time != null) joinedAt[ref.name.toLowerCase()] = time;
    }
    if (members.isEmpty) {
      throw const UpstreamStructureChangedError('成员列表没有解析到成员');
    }
    return MembersPage(
      members: members,
      joinedAt: joinedAt,
      fetchedAt: fetchedAt,
    );
  }

  /// 公开用户主页。
  ///
  /// 只读取：用户名、头像、Wikidot 注册时间、加入本站时间（另见成员列表）、
  /// 公开介绍、国家/地区、个人网站、账户类型与 Karma 等级。
  /// **不读取** Real name、联系方式、精确位置、生日等字段，也不做推断。
  UserProfile parseUserProfile(
    String html, {
    required Uri url,
    required String requestedName,
    required DateTime fetchedAt,
  }) {
    final document = html_parser.parse(html);
    final root = document.querySelector('#page-content');
    if (root == null) {
      throw const ParseFailureError(message: '用户主页缺少 #page-content');
    }
    final titleElement = document.querySelector('.profile-title');
    final rawName = titleElement == null ? '' : textOf(titleElement).trim();
    final name = rawName.isEmpty ? requestedName : rawName;

    final avatarImg = titleElement?.querySelector("img[src*='avatar.php']") ??
        root.querySelector("img[src*='avatar.php']");
    final avatarSrc = avatarImg?.attributes['src'];
    final profileRef = UserReference(
      name: name,
      userId: _userIdOf(avatarSrc),
      profileUrl: url.toString(),
      avatarUrl: avatarSrc == null
          ? null
          : MediaPolicy.resolve(avatarSrc, base: url)?.toString(),
      avatarKind:
          avatarSrc == null ? UserAvatarKind.missing : UserAvatarKind.unknown,
      source: 'user_info',
    );

    DateTime? registeredAt;
    String? introduction;
    String? country;
    String? websiteLabel;
    String? websiteUrl;
    String? accountType;
    String? karmaLevel;
    for (final dl in root.querySelectorAll('dl')) {
      final terms =
          dl.children.where((Element e) => e.localName == 'dt').toList();
      for (final dt in terms) {
        final label = textOf(dt).toLowerCase();
        final dd = dt.nextElementSibling;
        if (dd == null) continue;
        if (label.contains('wikidot user since')) {
          registeredAt = _timeOf(dd);
        } else if (label == 'about:' ||
            label == 'biography:' ||
            label == 'introduction:' ||
            label == '简介：' ||
            label == '简介:') {
          final text = textOf(dd).trim();
          if (text.isNotEmpty) introduction = text;
        } else if (label == 'country:' || label == 'country / region:') {
          final text = textOf(dd).trim();
          if (text.isNotEmpty && text.length <= 80) country = text;
        } else if (label == 'website:') {
          final link = dd.querySelector('a[href]');
          final href = link?.attributes['href'];
          final safe = _safeWebsite(href, base: url);
          if (safe != null) {
            websiteUrl = safe;
            websiteLabel = textOf(link!).trim().isEmpty
                ? safe
                : textOf(link).trim();
          }
        } else if (label == 'account type:') {
          final text = _directText(dd);
          if (text.isNotEmpty && text.length <= 40) {
            accountType = text.toLowerCase();
          }
        } else if (label == 'karma level:') {
          // `guru <img …> (<a>what is this?</a>)`：只取图片前的等级文本。
          final text = _leadingText(dd);
          if (text.isNotEmpty && text.length <= 40) karmaLevel = text;
        }
        // 其余字段（Real name / 联系方式 / 位置 / 生日等）一律不读取。
      }
    }

    return UserProfile(
      ref: profileRef,
      registeredAt: registeredAt,
      introduction: introduction,
      country: country,
      websiteLabel: websiteLabel,
      websiteUrl: websiteUrl,
      accountType: accountType,
      karmaLevel: karmaLevel,
      fetchedAt: fetchedAt,
      provenance: <String, String>{
        'name': 'user_info',
        if (registeredAt != null) 'registeredAt': 'user_info',
        if (introduction != null) 'introduction': 'user_info',
        if (country != null) 'country': 'user_info',
        if (websiteUrl != null) 'websiteUrl': 'user_info',
        if (accountType != null) 'accountType': 'user_info',
        if (karmaLevel != null) 'karmaLevel': 'user_info',
        if (profileRef.avatarUrl != null) 'avatarUrl': 'user_info',
      },
    );
  }

  /// 只接受 https、无用户信息且不超过 300 字符的公开网站。
  static String? _safeWebsite(String? raw, {required Uri base}) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return null;
    final resolved = uri.hasScheme ? uri : base.resolveUri(uri);
    if (resolved.scheme != 'https') return null;
    if (resolved.host.isEmpty || resolved.userInfo.isNotEmpty) return null;
    final value = resolved.toString();
    return value.length <= 300 ? value : null;
  }

  /// 主题容器下「最外层」的帖子容器。
  ///
  /// 真实主题页的回复容器既可能直接嵌在父 `.post-container` 里，
  /// 也可能位于 `.post .content` 内部；不能只看直接子节点，也不能把所有
  /// 后代都当作顶层帖，否则会重复或漏帖。
  static List<Element> _directPostContainers(Element root) {
    final result = <Element>[];
    for (final element in root.querySelectorAll('.post-container')) {
      Element? parent = element.parent;
      var nestedInPost = false;
      while (parent != null && parent != root) {
        if (parent.classes.contains('post-container')) {
          nestedInPost = true;
          break;
        }
        parent = parent.parent;
      }
      if (!nestedInPost) result.add(element);
    }
    return result;
  }

  ForumPost? _parsePostContainer(
    Element container, {
    required int threadId,
    required int depth,
    String? permalinkTemplate,
    int? parentId,
    Set<int>? seenPostIds,
  }) {
    final post = firstByClass(container, 'post') ?? container;
    final idMatch = RegExp(r'(?:fpc|post)-(\d+)').firstMatch(
      '${container.id} ${post.id}',
    );
    final id = int.tryParse(idMatch?.group(1) ?? '') ?? 0;
    // 上游偶发重复容器（滚动加载残留）时只保留第一份，避免同一帖子出现两次。
    if (id > 0 && seenPostIds != null && !seenPostIds.add(id)) return null;
    final head = firstByClass(post, 'head');
    final content = firstByClass(post, 'content') ?? post;
    final nested = _directPostContainers(container);

    // 先克隆并移除嵌套帖子，避免它们的正文同时进入父帖块与子帖块。
    final contentClone = content.clone(true);
    for (final nestedElement
        in contentClone.querySelectorAll('.post-container')) {
      nestedElement.remove();
    }
    final blocks = const ArticleHtmlParser().parseContentBlocks(
      contentClone.innerHtml,
      baseUrl: null,
    );
    final children = <ForumPost>[];
    for (final child in nested) {
      final parsed = _parsePostContainer(
        child,
        threadId: threadId,
        depth: depth + 1,
        permalinkTemplate: permalinkTemplate,
        parentId: id == 0 ? null : id,
        seenPostIds: seenPostIds,
      );
      if (parsed != null) children.add(parsed);
    }

    final titleElement = head?.querySelector('.title');
    return ForumPost(
      id: id,
      threadId: threadId,
      parentId: parentId,
      depth: depth,
      author: _userOf(head, 'post_author'),
      createdAt: _timeOf(head),
      title: titleElement == null ? '' : textOf(titleElement),
      blocks: blocks,
      permalink: _permalinkOf(permalinkTemplate, id),
      children: children,
    );
  }

  static String? _permalinkOf(String? template, int postId) {
    if (template == null || template.isEmpty || postId == 0) return null;
    return '$template$postId';
  }

  static int? _userIdOf(String? avatarSrc) {
    if (avatarSrc == null) return null;
    final uri = Uri.tryParse(avatarSrc);
    return int.tryParse(uri?.queryParameters['userid'] ?? '');
  }

  static ({int page, int total})? _pagerOf(Element root) {
    final pager = firstByClass(root, 'pager');
    if (pager == null) {
      // `pager` 可能是根节点自身。
      if (!root.classes.contains('pager')) return null;
    }
    final pagerNo = firstByClass(pager ?? root, 'pager-no');
    final text = textOf(pagerNo ?? pager ?? root);
    final match = RegExp(r'page\s+(\d+)\s+of\s+(\d+)(?!\d)').firstMatch(text);
    if (match == null) return null;
    return (
      page: int.tryParse(match.group(1)!) ?? 1,
      total: int.tryParse(match.group(2)!) ?? 1,
    );
  }

  static int _statInt(String text, String label) {
    final match = RegExp('$label[:：]\\s*(\\d+)').firstMatch(text);
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static int _intOf(Element? element) {
    if (element == null) return 0;
    return int.tryParse(textOf(element).replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
  }

  static UserReference? _userOf(Element? root, String source) {
    if (root == null) return null;
    final span = root.classes.contains('printuser')
        ? root
        : root.querySelector('.printuser');
    if (span == null) return null;
    return userReferenceFromElement(span, source: source);
  }

  /// `.odate time_<unix>` 或 `21 Sep 2026 18:36`。
  static DateTime? _timeOf(Element? root) {
    if (root == null) return null;
    final odate =
        root.classes.contains('odate') ? root : root.querySelector('.odate');
    if (odate == null) return null;
    for (final className in odate.classes) {
      final match = RegExp(r'^time_(\d+)$').firstMatch(className);
      if (match != null) {
        final seconds = int.tryParse(match.group(1)!);
        if (seconds != null) {
          return DateTime.fromMillisecondsSinceEpoch(
            seconds * 1000,
            isUtc: true,
          );
        }
      }
    }
    return parseWikidotTime(textOf(odate));
  }

  /// 元素开头连续文本节点（遇到第一个子元素即停止）。
  ///
  /// 用于 `Karma level: guru <img> (<a>…</a>)` 这类混排，避免把说明链接算进等级。
  static String _leadingText(Element element) {
    final buffer = StringBuffer();
    for (final node in element.nodes) {
      if (node is! Text) break;
      buffer.write(node.data);
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// 主题摘要：只取描述块的直接文本节点，跳过「摘要:」标签与统计元素。
  static String _directText(Element? element) {
    if (element == null) return '';
    final buffer = StringBuffer();
    for (final node in element.nodes) {
      if (node is! Text) continue;
      final value = node.data.trim();
      if (value.isEmpty) continue;
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(value);
    }
    return buffer.toString().trim();
  }

  /// 板块描述：去掉统计、RSS 与排序等站点注入文本，只保留说明。
  static String _descriptionOf(Element? element) {
    if (element == null) return '';
    final clone = element.clone(true);
    for (final injected in clone.querySelectorAll('.statistics, .rss-icon')) {
      injected.remove();
    }
    var text = textOf(clone, separator: ' ');
    text = text.replaceFirst(RegExp(r'RSS:.*$', dotAll: true), '');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String? _pathOf(String href) {
    final uri = Uri.tryParse(href);
    return uri?.path;
  }
}

/// 只做路径识别的轻量封装，避免解析器依赖完整地址校验。
abstract final class CommunityUrlsShim {
  static int? category(String href) {
    final uri = Uri.tryParse(href);
    final match = RegExp(r'^/forum/c-(\d+)').firstMatch(uri?.path ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? thread(String href) {
    final uri = Uri.tryParse(href);
    final match = RegExp(r'^/forum/t-(\d+)').firstMatch(uri?.path ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}
