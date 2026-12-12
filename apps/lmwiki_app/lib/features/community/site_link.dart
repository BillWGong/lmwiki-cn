/// 站内链接分发：词条、论坛板块、论坛主题。
///
/// 通告、正文与动态里的链接都可能指向这三类页面；统一在这里判断，
/// 避免把 `/forum/t-…` 当作词条打开（Phase 5.1 通告无法点击的根因之一）。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../core/link_launcher.dart';
import '../../navigation/routes.dart';

void openSitePath(BuildContext context, String href) {
  final value = href.trim();
  if (value.isEmpty) return;
  final uri = Uri.tryParse(value);
  final path = uri?.path ?? value;

  final threadId = CommunityUrls.parseThreadPath(path);
  if (threadId != null) {
    context.push(AppRoutes.forumThread(threadId));
    return;
  }
  final category = CommunityUrls.parseCategoryPath(path);
  if (category != null) {
    context.push(AppRoutes.forumCategory(category.id, page: category.page));
    return;
  }

  if (path == '/forum' || path == '/forum/start') {
    context.push(AppRoutes.forum);
    return;
  }

  if (uri != null && uri.hasScheme) {
    if (uri.scheme != 'https') return;
    final host = uri.host;
    if (host != CommunityUrls.siteHost &&
        host != 'www.${CommunityUrls.siteHost}') {
      openExternalLink(context, uri);
      return;
    }
  }

  if (path.startsWith('/')) {
    context.push(AppRoutes.article(path));
  }
}
