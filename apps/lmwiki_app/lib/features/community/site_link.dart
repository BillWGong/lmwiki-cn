/// 站内链接分发：词条、论坛、通告、特殊页面与外部网页。
///
/// 不能把所有站内路径都当日志词条：Wikidot 的 `notice:56`、`system:*`、
/// `forum:start` 等页面不在 `/all:all` 索引中，直接按词条打开会得到
/// 「没有该词条」。这里先按真实路径分类，再决定原生页面或官方网页。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/link_launcher.dart';
import '../../navigation/routes.dart';
import 'official_web_entry.dart';

/// 站内链接分类。
enum SiteLinkKind {
  article,
  thread,
  category,
  forum,
  notice,
  home,
  user,
  official,
  external,
  unsupported,
}

/// 一次分类结果；只保留路由需要的参数。
final class SiteLink {
  const SiteLink({
    required this.kind,
    required this.uri,
    this.postId,
  });

  final SiteLinkKind kind;
  final Uri uri;

  /// 论坛主题内的定位帖 id（`#post-123`）。
  final int? postId;

  String get path {
    final value = uri.path;
    return value.isEmpty ? '/' : value;
  }

  static SiteLink parse(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return SiteLink(kind: SiteLinkKind.unsupported, uri: _empty);
    }
    final lowered = value.toLowerCase();
    for (final blocked in const <String>[
      'javascript:',
      'data:',
      'file:',
      'blob:',
      'about:',
    ]) {
      if (lowered.startsWith(blocked)) {
        return SiteLink(kind: SiteLinkKind.unsupported, uri: _empty);
      }
    }
    final uri = Uri.tryParse(value);
    if (uri == null) {
      return SiteLink(kind: SiteLinkKind.unsupported, uri: _empty);
    }
    if (uri.userInfo.isNotEmpty) {
      return SiteLink(kind: SiteLinkKind.unsupported, uri: _empty);
    }
    final host = uri.host.toLowerCase();
    final siteHost = CommunityUrls.siteHost;
    final isSite = host == siteHost || host == 'www.$siteHost';
    final isWikidot = host == CommunityUrls.wikidotHost;

    if (uri.hasScheme && uri.scheme != 'https' && uri.scheme != 'http') {
      return SiteLink(kind: SiteLinkKind.unsupported, uri: _empty);
    }
    if (host.isNotEmpty && !isSite && !isWikidot) {
      if (!uri.hasScheme) {
        return SiteLink(kind: SiteLinkKind.unsupported, uri: _empty);
      }
      return SiteLink(kind: SiteLinkKind.external, uri: uri);
    }

    if (isWikidot) {
      if (uri.path.startsWith(CommunityUrls.profilePrefix)) {
        return SiteLink(kind: SiteLinkKind.user, uri: _https(uri));
      }
      return SiteLink(kind: SiteLinkKind.official, uri: _https(uri));
    }

    final path = uri.path.isEmpty ? '/' : uri.path;
    final trimmed = path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;

    if (trimmed == '/' || trimmed == '') {
      return SiteLink(kind: SiteLinkKind.home, uri: _https(uri));
    }
    final threadId = CommunityUrls.parseThreadPath(path);
    if (threadId != null) {
      return SiteLink(
        kind: SiteLinkKind.thread,
        uri: _https(uri),
        postId: _postIdOf(uri.fragment),
      );
    }
    final category = CommunityUrls.parseCategoryPath(path);
    if (category != null) {
      return SiteLink(kind: SiteLinkKind.category, uri: _https(uri));
    }
    if (trimmed == '/forum' || trimmed == '/forum/start') {
      return SiteLink(kind: SiteLinkKind.forum, uri: _https(uri));
    }
    final notice = RegExp(r'^/notice:(\d+)$').firstMatch(trimmed);
    if (notice != null) {
      return SiteLink(kind: SiteLinkKind.notice, uri: _https(uri));
    }
    if (_isSpecialPath(trimmed)) {
      return SiteLink(kind: SiteLinkKind.official, uri: _https(uri));
    }
    return SiteLink(kind: SiteLinkKind.article, uri: _https(uri));
  }

  static int? _postIdOf(String fragment) {
    final match = RegExp(r'^post-(\d+)$').firstMatch(fragment);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static Uri _https(Uri uri) {
    if (!uri.hasScheme) {
      return Uri.parse('https://${CommunityUrls.siteHost}').replace(
        path: uri.path,
        query: uri.hasQuery ? uri.query : null,
        fragment: uri.hasFragment ? uri.fragment : null,
      );
    }
    return uri.scheme == 'http' ? uri.replace(scheme: 'https') : uri;
  }

  static final Uri _empty = Uri.parse('https://invalid/');

  /// 由站点代码维护、不会出现在 `/all:all` 的页面。
  static bool _isSpecialPath(String path) {
    for (final prefix in const <String>[
      '/system:',
      '/admin:',
      '/nav:',
      '/search:',
      '/all:',
      '/list:',
      '/statistics:',
      '/forum:',
      '/guide:',
      '/deleted:',
      '/deleted-info:',
      '/local--files',
      '/local--code',
      '/local--theme',
      '/local--resized-images',
    ]) {
      if (path.startsWith(prefix)) return true;
    }
    return const <String>{
      '/start',
      '/guide',
      '/notice',
      '/most-recently-created',
      '/working',
      '/featured-archive',
      '/deleted-list',
      '/info',
      '/needed',
      '/new-article',
      '/for-search',
      '/group',
      '/meet-the-staff',
    }.contains(path);
  }
}

Future<void> openSitePath(BuildContext context, String href) async {
  final link = SiteLink.parse(href);
  switch (link.kind) {
    case SiteLinkKind.thread:
      final threadId = CommunityUrls.parseThreadPath(link.path);
      if (threadId == null) return;
      context.push(AppRoutes.forumThread(threadId, postId: link.postId));
    case SiteLinkKind.category:
      final category = CommunityUrls.parseCategoryPath(link.path);
      if (category == null) return;
      context.push(AppRoutes.forumCategory(category.id, page: category.page));
    case SiteLinkKind.forum:
      context.push(AppRoutes.forum);
    case SiteLinkKind.notice:
      final match = RegExp(r'^/notice:(\d+)$').firstMatch(link.path);
      if (match == null) return;
      context.push(AppRoutes.notice(match.group(1)!));
    case SiteLinkKind.home:
      context.go(AppRoutes.home);
    case SiteLinkKind.user:
      final name = Uri.decodeComponent(link.path.split('/').last);
      context.push(
        AppRoutes.user(name: name, profileUrl: link.uri.toString()),
      );
    case SiteLinkKind.official:
      await openOfficialWeb(context, link.uri, title: '官方页面');
    case SiteLinkKind.external:
      await openExternalLink(context, link.uri);
    case SiteLinkKind.article:
      await _openArticleCandidate(context, link);
    case SiteLinkKind.unsupported:
      return;
  }
}

/// 只有本地索引确认存在的路径才按词条打开；
/// 否则交给官方网页，避免把新页面 / 特殊页面误报为「没有该词条」。
Future<void> _openArticleCandidate(BuildContext context, SiteLink link) async {
  LmWikiRepository? repository;
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    repository = container.read(repositoryProvider).value;
  } catch (_) {
    repository = null;
  }
  final slug = link.path.startsWith('/') ? link.path : '/${link.path}';
  final pageId = int.tryParse(link.uri.queryParameters['pid'] ?? '');
  final canonical = repository?.canonicalSlug(slug: slug, pageId: pageId);
  if (canonical != null) {
    context.push(AppRoutes.article(canonical));
    return;
  }
  await openOfficialWeb(context, link.uri, title: '官方页面');
}
