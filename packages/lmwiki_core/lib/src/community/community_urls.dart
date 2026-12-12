/// 社区只读地址校验。
///
/// 域名白名单在传输层（`allowedHosts`）之外再做一次路径校验：
/// - `www.wikidot.com` 只允许 `/user:info/*` 与 `/avatar.php`；
/// - 主站只允许论坛与成员列表相关路径；
/// - 词条、首页等既有请求不经过本文件。
///
/// 这样即使调用方传入恶意地址，也不会因为放宽 `www.wikidot.com` 而读取任意页面。
library;

/// 论坛首页。
const String communityForumPath = '/forum/start';

/// 成员列表（仅第一页，分页为站点内部 AJAX，不实现深翻）。
const String communityMembersPath = '/system:members';

abstract final class CommunityUrls {
  static const String siteHost = 'lostmedia.wikidot.com';
  static const String wikidotHost = 'www.wikidot.com';
  static const String profilePrefix = '/user:info/';

  /// 论坛路径白名单：首页、板块、板块分页、主题。
  static final RegExp _forumPattern = RegExp(
    r'^/forum/(?:start|c-(\d+)(?:/p/(\d+))?|t-(\d+)(?:/[^/]*)?)/?$',
  );
  static final RegExp _forumStartPattern = RegExp(r'^/forum/start/?$');
  static final RegExp _membersPattern = RegExp(r'^/system:members/?$');
  static final RegExp _profilePattern = RegExp(r'^/user:info/[^/]+$');

  /// 校验并补全用户主页地址；不符合规则时返回 null。
  static Uri? resolveProfile(String raw, {Uri? base}) {
    final uri = _resolveHttps(raw, base: base);
    if (uri == null) return null;
    if (uri.host != wikidotHost) return null;
    if (!_profilePattern.hasMatch(uri.path)) return null;
    return uri;
  }

  /// 校验并补全论坛 / 成员列表地址；不符合规则时返回 null。
  static Uri? resolveSite(String raw, {Uri? base}) {
    final uri = _resolveHttps(raw, base: base);
    if (uri == null) return null;
    if (uri.host != siteHost && uri.host != 'www.$siteHost') return null;
    if (isForumPath(uri.path) || isMembersPath(uri.path)) return uri;
    return null;
  }

  static bool isForumPath(String path) =>
      _forumStartPattern.hasMatch(path) || _forumPattern.hasMatch(path);

  static bool isMembersPath(String path) => _membersPattern.hasMatch(path);

  /// 由板块 id 构造地址；id 必须来自已解析的页面，不接受任意字符串。
  static Uri categoryUrl(Uri base, int id, {int page = 1}) {
    final root = _siteRoot(base);
    final suffix = page <= 1 ? '' : '/p/$page';
    return root.replace(path: '/forum/c-$id$suffix');
  }

  /// 由主题 id 构造地址。
  static Uri threadUrl(Uri base, int id) =>
      _siteRoot(base).replace(path: '/forum/t-$id');

  static Uri forumIndexUrl(Uri base) =>
      _siteRoot(base).replace(path: communityForumPath);

  static Uri membersUrl(Uri base) =>
      _siteRoot(base).replace(path: communityMembersPath);

  /// 板块 / 主题地址中的 id；无法识别时返回 null。
  static ({int id, int page})? parseCategoryPath(String path) {
    final match = RegExp(r'^/forum/c-(\d+)(?:/p/(\d+))?/?$').firstMatch(path);
    if (match == null) return null;
    return (
      id: int.tryParse(match.group(1)!) ?? 0,
      page: int.tryParse(match.group(2) ?? '1') ?? 1,
    );
  }

  static int? parseThreadPath(String path) {
    final match = RegExp(r'^/forum/t-(\d+)(?:/[^/]*)?/?$').firstMatch(path);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static Uri _siteRoot(Uri base) => base.replace(
        path: '/',
        query: null,
        fragment: null,
      );

  static Uri? _resolveHttps(String raw, {Uri? base}) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final lowered = value.toLowerCase();
    for (final blocked in const <String>[
      'javascript:',
      'data:',
      'file:',
      'blob:',
      'about:',
    ]) {
      if (lowered.startsWith(blocked)) return null;
    }
    var candidate = value;
    if (candidate.startsWith('//')) candidate = 'https:$candidate';
    var uri = Uri.tryParse(candidate);
    if (uri == null) return null;
    if (!uri.hasScheme) {
      if (base == null) return null;
      uri = base.resolve(candidate);
    }
    if (uri.scheme == 'http') uri = uri.replace(scheme: 'https');
    if (uri.scheme != 'https') return null;
    if (uri.userInfo.isNotEmpty) return null;
    return uri;
  }
}
