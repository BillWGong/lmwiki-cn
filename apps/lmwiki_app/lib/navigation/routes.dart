/// 路由路径与深链接校验。
///
/// 只接受白名单域名与站内路径；非法链接交给错误页（Phase 3 第 8 节）。
library;

import '../app/app_info.dart';

abstract final class AppRoutes {
  static const String home = '/home';
  static const String explore = '/explore';
  static const String activity = '/activity';
  static const String bookmarks = '/bookmarks';
  static const String me = '/me';
  static const String settings = '/settings';
  static const String settingsAbout = '/settings/about';
  static const String settingsAboutInfo = '/settings/about-info';
  static const String settingsUpdate = '/settings/update';
  static const String settingsStorage = '/settings/storage';
  static const String settingsDiagnostics = '/settings/diagnostics';
  static const String settingsNetworkDiagnostics =
      '/settings/network-diagnostics';
  static const String settingsPerformance = '/settings/performance';
  static const String settingsAppearance = '/settings/appearance';
  static const String settingsReading = '/settings/reading';
  static const String settingsWeb = '/settings/web';
  static const String settingsNetwork = '/settings/network';
  static const String settingsNotifications = '/settings/notifications';
  static const String settingsCommunity = '/settings/community';
  static const String settingsExperimental = '/settings/experimental';
  static const String settingsAdvanced = '/settings/advanced';
  static const String settingsPrivacy = '/settings/privacy';
  static const String settingsLegalPattern = '/settings/legal/:doc';

  static String legalDocument(String doc) => '/settings/legal/$doc';

  static const String articlePattern = '/article/:slug';

  /// 社区只读页（P5-01..P5-03）。
  static const String forum = '/forum';
  static const String forumCategoryPattern = '/forum/c/:id';
  static const String forumThreadPattern = '/forum/t/:id';
  static const String noticePattern = '/notice/:id';
  static const String userPattern = '/user/:name';
  static const String official = '/official';
  static const String editor = '/editor';

  /// 从首页搜索入口进入探索并聚焦输入框。
  static String exploreSearch() => '$explore?focus=1';

  static String article(String slug) {
    final cleaned = slug.startsWith('/') ? slug.substring(1) : slug;
    return '/article/$cleaned';
  }

  /// 用户资料页。
  ///
  /// `profileUrl` 与 `avatarUrl` 直接来自上游 DOM，不按用户名拼接。
  static String user({
    required String name,
    String? profileUrl,
    String? avatarUrl,
  }) {
    final query = <String>[
      if (profileUrl != null && profileUrl.isNotEmpty)
        'url=${Uri.encodeQueryComponent(profileUrl)}',
      if (avatarUrl != null && avatarUrl.isNotEmpty)
        'avatar=${Uri.encodeQueryComponent(avatarUrl)}',
    ];
    final path = '/user/${Uri.encodeComponent(name)}';
    return query.isEmpty ? path : '$path?${query.join('&')}';
  }

  static String forumCategory(int id, {int page = 1}) =>
      page <= 1 ? '/forum/c/$id' : '/forum/c/$id?page=$page';

  static String forumThread(int id, {int? postId}) =>
      postId == null ? '/forum/t/$id' : '/forum/t/$id?post=$postId';

  /// 全站通告：`id` 为 `notice:NN` 中的数字。
  static String notice(String id) => '/notice/$id';

  /// 官方协作容器（登录/编辑/回复/发新主题）。
  static String officialPage({required String url, required String title}) =>
      '$official?url=${Uri.encodeQueryComponent(url)}'
      '&title=${Uri.encodeQueryComponent(title)}';

  /// 本地编辑草稿（不依赖授权，不上传）。
  static String editorPage({String slug = 'draft', String title = ''}) =>
      '$editor?slug=${Uri.encodeQueryComponent(slug)}'
      '&title=${Uri.encodeQueryComponent(title)}';

  /// 动态页的指定分类：`created` / `edits` / `found` / `forum`。
  static String activityCategory(String category) =>
      '$activity?category=$category';

  /// 收藏页的指定分段：`bookmarks` / `history` / `cached`。
  static String bookmarksTab(String tab) => '$bookmarks?tab=$tab';
}

/// 深链接校验结果。
final class DeepLinkMatch {
  const DeepLinkMatch(this.location);

  final String location;
}

/// 校验并归一化外部传入的地址；无法识别时返回 null。
///
/// 允许的形式：
/// - 站内路径：`/home`、`/explore`、`/activity`、`/bookmarks`、`/settings…`
/// - 词条：`/article/<slug>`，slug 只允许字母、数字、`-`、`_`、`.`、百分号编码
/// - 完整 URL：`https://lostmedia.wikidot.com/article/<slug>` 等白名单域名
DeepLinkMatch? sanitizeDeepLink(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null) return null;

  if (uri.hasScheme) {
    if (uri.scheme == 'lmwiki') {
      final segments = uri.pathSegments;
      if (uri.host == 'article' &&
          segments.length == 1 &&
          _isValidSlug(segments.first)) {
        return DeepLinkMatch(AppRoutes.article(segments.first));
      }
      if (uri.host == 'notice' &&
          segments.length == 1 &&
          RegExp(r'^\d{1,12}$').hasMatch(segments.first)) {
        return DeepLinkMatch(AppRoutes.notice(segments.first));
      }
      return null;
    }
    if (uri.scheme != 'https') return null;
    if (!AppInfo.allowedHosts.contains(uri.host)) return null;
  } else if (value.startsWith('//')) {
    return null;
  }

  var path = uri.path;
  if (path.isEmpty) path = '/';
  if (!path.startsWith('/')) return null;
  if (path.contains('..')) return null;

  final query = _safeQuery(uri, allowPid: false);

  if (_tabPaths.contains(path)) {
    return DeepLinkMatch(query.isEmpty ? path : '$path?$query');
  }
  if (path == '/settings' || path.startsWith('/settings/')) {
    if (path.startsWith('/settings/legal/')) {
      final settingsSegments = uri.pathSegments;
      final doc = settingsSegments.length == 3 ? settingsSegments[2] : '';
      if (!_legalDocumentIds.contains(doc)) return null;
      return DeepLinkMatch(path);
    }
    if (path != '/settings' && !_settingsSubPaths.contains(path)) return null;
    return DeepLinkMatch(path);
  }
  if (_knownPaths.contains(path)) {
    return DeepLinkMatch(query.isEmpty ? path : '$path?$query');
  }

  final segments = uri.pathSegments;
  if (segments.length == 2 && segments.first == 'article') {
    final slug = segments.last;
    if (!_isValidSlug(slug)) return null;
    final articleQuery = _safeQuery(uri, allowPid: true);
    final location = AppRoutes.article(slug);
    return DeepLinkMatch(
      articleQuery.isEmpty ? location : '$location?$articleQuery',
    );
  }
  // 主站词条路径：`/<slug>` 只有一段时按词条处理。
  if (segments.length == 1 && uri.hasScheme && _isValidSlug(segments.first)) {
    return DeepLinkMatch(AppRoutes.article(segments.first));
  }
  // 论坛主题与板块：`/forum/t-<id>`、`/forum/c-<id>`。
  if (segments.length == 2 && segments.first == 'forum') {
    final thread = RegExp(r'^t-(\d{1,12})$').firstMatch(segments.last);
    if (thread != null) {
      return DeepLinkMatch('/forum/t/${thread.group(1)}');
    }
    final category = RegExp(r'^c-(\d{1,12})$').firstMatch(segments.last);
    if (category != null) {
      return DeepLinkMatch('/forum/c/${category.group(1)}');
    }
  }
  // 原生通告：`/notice:NN`。
  if (segments.length == 1) {
    final notice = RegExp(r'^notice:(\d{1,12})$').firstMatch(segments.first);
    if (notice != null) {
      return DeepLinkMatch(AppRoutes.notice(notice.group(1)!));
    }
  }
  return null;
}

const Set<String> _tabPaths = <String>{
  AppRoutes.home,
  AppRoutes.explore,
  AppRoutes.activity,
  AppRoutes.bookmarks,
  AppRoutes.me,
};

const Set<String> _knownPaths = <String>{'/', '/search', '/tag', '/dynamics'};

const Set<String> _settingsSubPaths = <String>{
  AppRoutes.settingsAbout,
  AppRoutes.settingsAboutInfo,
  AppRoutes.settingsUpdate,
  AppRoutes.settingsStorage,
  AppRoutes.settingsDiagnostics,
  AppRoutes.settingsNetworkDiagnostics,
  AppRoutes.settingsPerformance,
  AppRoutes.settingsAppearance,
  AppRoutes.settingsReading,
  AppRoutes.settingsWeb,
  AppRoutes.settingsNetwork,
  AppRoutes.settingsNotifications,
  AppRoutes.settingsCommunity,
  AppRoutes.settingsExperimental,
  AppRoutes.settingsAdvanced,
  AppRoutes.settingsPrivacy,
};

const Set<String> _legalDocumentIds = <String>{
  'app-license',
  'licensing',
  'third-party',
  'privacy',
  'content',
  'gpl',
};

final RegExp _slugPattern = RegExp(r'^[A-Za-z0-9._~%-]+$');

bool _isValidSlug(String slug) {
  if (slug.isEmpty || slug.length > 200) return false;
  if (slug == '.' || slug == '..') return false;
  return _slugPattern.hasMatch(slug);
}

/// 只保留白名单查询参数（目前只有 `q` 与 `pid`）。
String _safeQuery(Uri uri, {required bool allowPid}) {
  final parts = <String>[];
  final q = uri.queryParameters['q'];
  if (q != null && q.length <= 100) {
    parts.add('q=${Uri.encodeQueryComponent(q)}');
  }
  final pid = uri.queryParameters['pid'];
  if (allowPid && pid != null && RegExp(r'^\d{1,12}$').hasMatch(pid)) {
    parts.add('pid=$pid');
  }
  return parts.join('&');
}

/// 解析 `pid` 查询参数。
int? parsePageId(String? raw) {
  if (raw == null) return null;
  if (!RegExp(r'^\d{1,12}$').hasMatch(raw)) return null;
  return int.tryParse(raw);
}
