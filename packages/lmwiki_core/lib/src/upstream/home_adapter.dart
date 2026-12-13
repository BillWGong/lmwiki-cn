/// 首页模块适配器（P4-01）。
///
/// 数据来源：站内首页 `GET /` 单次请求（`docs/PRODUCT_SPEC.md` 3.1）。
/// 结构以真实缓存 `research/.cache/raw` 中的首页为基准：
/// - 统计：`.start-grid-all-pages` / `-weekly-pages` / `-working-pages`
/// - 最新发现：`.found-month` 内的 `h2`（月份）+ `li`（日期、词条、参与者、原始措辞）
/// - 全站通告：`.found-grid-box` 内的标题链接、`time_<unix>`、`BY 作者`、摘要
/// - 最近创建：`.list-lm` 内 `span.article-link[style="/* tags */"]`
///
/// 模块缺失时返回空列表并记录到 [HomeSnapshot.missingModules]，由 UI 整块隐藏（HO-3）。
/// 只有缺少 `#page-content` 才视为结构变化并抛错。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../community/community_urls.dart';
import '../models/errors.dart';

/// 首页顶部统计。
final class HomeStats {
  const HomeStats({
    this.totalArticles,
    this.weeklyCreated,
    this.workingArticles,
  });

  final int? totalArticles;
  final int? weeklyCreated;
  final int? workingArticles;

  bool get isEmpty =>
      totalArticles == null && weeklyCreated == null && workingArticles == null;
}

/// 一条「最新发现」记录。
final class HomeFoundEntry {
  const HomeFoundEntry({
    required this.slug,
    required this.title,
    required this.url,
    this.monthLabel,
    this.dateLabel,
    this.actors = const <String>[],
    this.phrase = '',
  });

  final String slug;
  final String title;
  final String url;

  /// 站点自带的月份标题，如「2026年12月」。
  final String? monthLabel;

  /// 原始日期文案，如「12月5日」；不推断年份。
  final String? dateLabel;

  /// 发现参与者（按原文拆分，可能多个）。
  final List<String> actors;

  /// 原始措辞：`发现` / `发现了部分` / `发现了新线索`。
  final String phrase;
}

/// 首页出现的用户引用（为 Phase 5 的 UserReference 预留字段）。
///
/// 只有「最近的编辑」表格提供完整 `<a>` + 头像；发现记录与通告中的参与者是纯文本，
/// 因此 [userId] / [avatarUrl] / [profileUrl] 允许为空。
final class HomeUser {
  const HomeUser({
    required this.name,
    this.userId,
    this.profileUrl,
    this.avatarUrl,
    this.karmaUrl,
  });

  final String name;
  final int? userId;
  final String? profileUrl;
  final String? avatarUrl;
  final String? karmaUrl;
}

/// 一条「最近的编辑」记录。
final class HomeRecentEdit {
  const HomeRecentEdit({
    required this.slug,
    required this.title,
    required this.url,
    required this.editor,
    this.editedAt,
  });

  final String slug;
  final String title;
  final String url;
  final HomeUser editor;
  final DateTime? editedAt;
}

/// 一条全站通告。
final class HomeNotice {
  const HomeNotice({
    required this.title,
    required this.slug,
    required this.url,
    this.publishedAt,
    this.author,
    this.summary = '',
  });

  final String title;
  final String slug;
  final String url;
  final DateTime? publishedAt;
  final String? author;
  final String summary;
}

/// 最近创建条目（含标签，用于本地分级过滤）。
final class HomeRecentCreated {
  const HomeRecentCreated({
    required this.slug,
    required this.title,
    required this.url,
    this.tags = const <String>[],
  });

  final String slug;
  final String title;
  final String url;
  final List<String> tags;
}

/// 首页快照。
final class HomeSnapshot {
  const HomeSnapshot({
    required this.stats,
    required this.found,
    required this.notices,
    required this.recentCreated,
    required this.fetchedAt,
    required this.sourceUrl,
    this.recentEdits = const <HomeRecentEdit>[],
    this.missingModules = const <String>[],
  });

  final HomeStats stats;
  final List<HomeFoundEntry> found;
  final List<HomeNotice> notices;
  final List<HomeRecentCreated> recentCreated;
  final List<HomeRecentEdit> recentEdits;
  final DateTime fetchedAt;
  final String sourceUrl;
  final List<String> missingModules;

  bool get isEmpty =>
      stats.isEmpty &&
      found.isEmpty &&
      notices.isEmpty &&
      recentCreated.isEmpty &&
      recentEdits.isEmpty;
}

class HomeAdapter {
  const HomeAdapter();

  HomeSnapshot parse(String html,
      {required Uri baseUrl, required DateTime fetchedAt}) {
    final document = html_parser.parse(html);
    final content = document.querySelector('#page-content');
    if (content == null) {
      throw const UpstreamStructureChangedError('首页缺少 #page-content');
    }

    final missing = <String>[];
    final stats = _parseStats(content, missing);
    final found = _parseFound(content, baseUrl, missing);
    final notices = _parseNotices(content, baseUrl, missing);
    final recentCreated = _parseRecentCreated(content, baseUrl, missing);
    final recentEdits = _parseRecentEdits(content, baseUrl, missing);

    return HomeSnapshot(
      stats: stats,
      found: found,
      notices: notices,
      recentCreated: recentCreated,
      recentEdits: recentEdits,
      fetchedAt: fetchedAt,
      sourceUrl: baseUrl.toString(),
      missingModules: List<String>.unmodifiable(missing),
    );
  }

  HomeStats _parseStats(Element content, List<String> missing) {
    int? read(String className) {
      final element = content.querySelector('.$className');
      if (element == null) return null;
      final anchor = element.querySelector('a');
      final text = (anchor?.text ?? element.text).trim();
      return int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), ''));
    }

    final stats = HomeStats(
      totalArticles: read('start-grid-all-pages'),
      weeklyCreated: read('start-grid-weekly-pages'),
      workingArticles: read('start-grid-working-pages'),
    );
    if (stats.isEmpty) missing.add('stats');
    return stats;
  }

  List<HomeFoundEntry> _parseFound(
    Element content,
    Uri baseUrl,
    List<String> missing,
  ) {
    final containers = content.querySelectorAll('.found-month');
    if (containers.isEmpty) {
      missing.add('found');
      return const <HomeFoundEntry>[];
    }

    final entries = <HomeFoundEntry>[];
    for (final container in containers) {
      var monthLabel = _firstText(container, 'h2');
      for (final item in container.querySelectorAll('.list-pages-item')) {
        final heading = _firstText(item, 'h2');
        if (heading != null && heading.isNotEmpty) monthLabel = heading;
        for (final li in item.querySelectorAll('li')) {
          final anchor = li.querySelector('a[href^="/"]');
          final href = anchor?.attributes['href'];
          if (anchor == null || href == null) continue;
          final text = _normalize(li.text);
          final phrase = _phraseOf(text);
          entries.add(
            HomeFoundEntry(
              slug: href,
              title: anchor.text.trim(),
              url: baseUrl.resolve(href).toString(),
              monthLabel: monthLabel,
              dateLabel: _dateLabelOf(text),
              actors: _actorsOf(text, phrase),
              phrase: phrase,
            ),
          );
        }
      }
    }
    if (entries.isEmpty) missing.add('found');
    return List<HomeFoundEntry>.unmodifiable(_sortFoundNewestFirst(entries));
  }

  /// 原站 `.found-month` 按时间升序排列；首页焦点需要最新记录，因此按日期倒序。
  ///
  /// 只有月份标题提供年份时才做完整日期比较；缺年份、缺日期的记录不推断时间，
  /// 分别排在完整日期之后，并保持原站顺序。
  static List<HomeFoundEntry> _sortFoundNewestFirst(
    List<HomeFoundEntry> entries,
  ) {
    final indexed = entries.indexed.toList(growable: false);
    indexed.sort((a, b) {
      final byDate = _compareFoundKeys(
        _foundSortKey(b.$2),
        _foundSortKey(a.$2),
      );
      if (byDate != 0) return byDate;
      return a.$1.compareTo(b.$1);
    });
    return indexed.map((item) => item.$2).toList(growable: false);
  }

  static int _compareFoundKeys(_FoundSortKey a, _FoundSortKey b) {
    if (a.kind != b.kind) return a.kind.compareTo(b.kind);
    if (a.year != b.year) return a.year.compareTo(b.year);
    if (a.month != b.month) return a.month.compareTo(b.month);
    return a.day.compareTo(b.day);
  }

  static _FoundSortKey _foundSortKey(HomeFoundEntry entry) {
    final month = RegExp(r'(\d{4})\s*年\s*(\d{1,2})\s*月').firstMatch(
      entry.monthLabel ?? '',
    );
    final shortMonth = RegExp(r'(\d{1,2})\s*月').firstMatch(
      entry.monthLabel ?? '',
    );
    final date = RegExp(r'(\d{1,2})\s*月\s*(\d{1,2})\s*日').firstMatch(
      entry.dateLabel ?? '',
    );
    final dayOnly = RegExp(r'(\d{1,2})\s*日').firstMatch(
      entry.dateLabel ?? '',
    );

    final year = month == null ? null : int.tryParse(month.group(1)!);
    final monthNumber = date != null
        ? int.tryParse(date.group(1)!)
        : (month != null
            ? int.tryParse(month.group(2)!)
            : (shortMonth == null ? null : int.tryParse(shortMonth.group(1)!)));
    final day = date != null
        ? int.tryParse(date.group(2)!)
        : (dayOnly == null ? null : int.tryParse(dayOnly.group(1)!));

    if (monthNumber == null) return const _FoundSortKey.none();
    if (year != null) {
      return _FoundSortKey(2, year, monthNumber, day ?? 0);
    }
    return _FoundSortKey(1, 0, monthNumber, day ?? 0);
  }

  List<HomeNotice> _parseNotices(
    Element content,
    Uri baseUrl,
    List<String> missing,
  ) {
    final box = content.querySelector('.found-grid-box');
    if (box == null) {
      missing.add('notices');
      return const <HomeNotice>[];
    }
    final notices = <HomeNotice>[];
    for (final item in box.querySelectorAll('.list-pages-item')) {
      final anchor = item.querySelector('a[href^="/"]');
      final href = anchor?.attributes['href'];
      if (anchor == null || href == null) continue;
      final text = _normalize(item.text);
      notices.add(
        HomeNotice(
          title: anchor.text.trim(),
          slug: href,
          url: baseUrl.resolve(href).toString(),
          publishedAt: _timestampOf(item),
          author: _authorOf(text),
          summary: _summaryOf(item),
        ),
      );
    }
    if (notices.isEmpty) missing.add('notices');
    return List<HomeNotice>.unmodifiable(notices);
  }

  List<HomeRecentCreated> _parseRecentCreated(
    Element content,
    Uri baseUrl,
    List<String> missing,
  ) {
    final list = content.querySelector('.list-lm');
    if (list == null) {
      missing.add('recentCreated');
      return const <HomeRecentCreated>[];
    }
    final seen = <String>{};
    final items = <HomeRecentCreated>[];
    for (final span in list.querySelectorAll('span.article-link')) {
      final anchor = span.querySelector('a[href^="/"]');
      final href = anchor?.attributes['href'];
      if (anchor == null || href == null || !seen.add(href)) continue;
      items.add(
        HomeRecentCreated(
          slug: href,
          title: anchor.text.trim(),
          url: baseUrl.resolve(href).toString(),
          tags: _tagsOf(span.attributes['style']),
        ),
      );
    }
    if (items.isEmpty) missing.add('recentCreated');
    return List<HomeRecentCreated>.unmodifiable(items);
  }

  /// 「最近的编辑」表格：名称 / 修改时间 / 修改者（含头像与用户主页链接）。
  List<HomeRecentEdit> _parseRecentEdits(
    Element content,
    Uri baseUrl,
    List<String> missing,
  ) {
    for (final table in content.querySelectorAll('table.wiki-content-table')) {
      final headers = table
          .querySelectorAll('th')
          .map((Element cell) => _normalize(cell.text))
          .toList();
      if (!headers.contains('修改者')) continue;

      final seen = <String>{};
      final items = <HomeRecentEdit>[];
      for (final row in table.querySelectorAll('tr')) {
        final cells = row.children;
        if (cells.length < 3 || cells[0].localName != 'td') continue;
        final anchor = cells[0].querySelector('a[href^="/"]');
        final href = anchor?.attributes['href'];
        if (anchor == null || href == null || !seen.add(href)) continue;
        final userElement = cells[2].querySelector('.printuser') ?? cells[2];
        items.add(
          HomeRecentEdit(
            slug: href,
            title: anchor.text.trim(),
            url: baseUrl.resolve(href).toString(),
            editor: _userOf(userElement, baseUrl: baseUrl),
            editedAt: _timestampOf(cells[1]),
          ),
        );
      }
      if (items.isEmpty) {
        missing.add('recentEdits');
        return const <HomeRecentEdit>[];
      }
      return List<HomeRecentEdit>.unmodifiable(items);
    }
    missing.add('recentEdits');
    return const <HomeRecentEdit>[];
  }

  /// 从未加引号的头像结构中提取用户引用；字段缺失即留空。
  static HomeUser _userOf(Element element, {Uri? baseUrl}) {
    final image = element.querySelector('img[src*="avatar.php"]');
    final avatarUrl = image?.attributes['src'];
    final style = image?.attributes['style'] ?? '';
    final karmaMatch = RegExp(r'userkarma\.php\?u=(\d+)').firstMatch(style);
    final idMatch = avatarUrl == null
        ? null
        : RegExp(r'userid=(\d+)').firstMatch(avatarUrl);
    final onclick = element.querySelector('a[onclick]')?.attributes['onclick'];
    final onclickId = onclick == null
        ? null
        : RegExp(r'userInfo\((\d+)\)').firstMatch(onclick);
    final profile = element.querySelector('a[href*="user:info/"]');
    final name = _normalize(element.text);
    return HomeUser(
      name: name.isNotEmpty ? name : (image?.attributes['alt'] ?? '').trim(),
      userId: int.tryParse(idMatch?.group(1) ?? onclickId?.group(1) ?? ''),
      profileUrl: profile == null
          ? null
          : CommunityUrls.resolveProfile(
              profile.attributes['href'] ?? '',
              base: baseUrl,
            )?.toString(),
      avatarUrl: avatarUrl,
      karmaUrl: karmaMatch == null
          ? null
          : 'https://www.wikidot.com/userkarma.php?u=${karmaMatch.group(1)}',
    );
  }

  static String _normalize(String value) =>
      value.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static String? _firstText(Element root, String selector) {
    final element = root.querySelector(selector);
    if (element == null) return null;
    final text = _normalize(element.text);
    return text.isEmpty ? null : text;
  }

  static String _phraseOf(String text) {
    for (final phrase in const <String>['发现了新线索', '发现了部分', '发现']) {
      if (text.contains(phrase)) return phrase;
    }
    return '';
  }

  static String? _dateLabelOf(String text) {
    final match = RegExp(r'(\d{1,2}月\d{1,2}日)').firstMatch(text);
    return match?.group(1);
  }

  static List<String> _actorsOf(String text, String phrase) {
    if (phrase.isEmpty) return const <String>[];
    final start =
        RegExp(r'被\s*').firstMatch(text) ?? RegExp(r'由\s*').firstMatch(text);
    if (start == null) return const <String>[];
    final end = text.indexOf(phrase, start.end);
    if (end <= start.end) return const <String>[];
    final raw = text.substring(start.end, end).trim();
    if (raw.isEmpty) return const <String>[];
    return raw
        .split(RegExp(r'[、,，]|和'))
        .map((String name) => name.trim())
        .where((String name) => name.isNotEmpty)
        .toList(growable: false);
  }

  static DateTime? _timestampOf(Element root) {
    final element = root.querySelector('[class*="time_"]');
    final className = element?.attributes['class'] ?? '';
    final match = RegExp(r'time_(\d{9,12})').firstMatch(className);
    if (match == null) return null;
    final seconds = int.tryParse(match.group(1)!);
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  static String? _authorOf(String text) {
    final match = RegExp(r'BY\s+(\S+)', caseSensitive: false).firstMatch(text);
    final author = match?.group(1)?.trim();
    return author == null || author.isEmpty ? null : author;
  }

  static String _summaryOf(Element item) {
    final block = item.querySelector('.方框块') ?? item.querySelector('p');
    final text = block == null ? '' : _normalize(block.text);
    if (text.length <= 200) return text;
    return '${text.substring(0, 200)}…';
  }

  /// 解析 `style="/* cn 发现 音频 */"`。
  static List<String> _tagsOf(String? style) {
    if (style == null) return const <String>[];
    final match = RegExp(r'/\*\s*(.*?)\s*\*/').firstMatch(style);
    final raw = match?.group(1)?.trim() ?? '';
    if (raw.isEmpty) return const <String>[];
    return raw
        .split(RegExp(r'\s+'))
        .where((String tag) => tag.isNotEmpty)
        .toList(growable: false);
  }
}

/// 最新发现的排序键；[kind] 越大越精确、越靠前。
final class _FoundSortKey {
  const _FoundSortKey(this.kind, this.year, this.month, this.day);
  const _FoundSortKey.none()
      : kind = 0,
        year = 0,
        month = 0,
        day = 0;

  final int kind;
  final int year;
  final int month;
  final int day;
}
