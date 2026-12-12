/// B 层：官方网页操作入口（Chrome Custom Tabs / 系统浏览器）。
///
/// 规则（`docs/AUTH_SPEC.md` 1.2、`docs/FORUM_SPEC.md` 6.1）：
/// - 只打开 Wikidot 官方页面，并展示真实域名；
/// - 不读取 Cookie / 令牌、不注入脚本、不代填表单、不假设操作成功；
/// - 浏览器里的登录态不等于 App 已登录。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../navigation/routes.dart';

const Set<String> _officialHosts = <String>{
  'lostmedia.wikidot.com',
  'www.lostmedia.wikidot.com',
  'www.wikidot.com',
};

/// 是否为允许在官方协作容器中打开的主页面。
bool isOfficialWebUri(Uri uri) =>
    uri.scheme == 'https' &&
    _officialHosts.contains(uri.host.toLowerCase()) &&
    uri.userInfo.isEmpty;

/// 在受控 WebView 中打开官方页面。
///
/// 只接受官方 HTTPS 地址；不合法时返回 null，不打开任何页面。
Future<bool?> openOfficialWeb(
  BuildContext context,
  Uri uri, {
  required String title,
}) {
  if (!isOfficialWebUri(uri)) return Future<bool?>.value(null);
  return context.push<bool>(
    AppRoutes.officialPage(url: uri.toString(), title: title),
  );
}

/// 站内公开页面。
abstract final class CommunityLinks {
  static Uri siteRules() =>
      Uri.parse('https://lostmedia.wikidot.com/guide:site-rules');

  static Uri staff() =>
      Uri.parse('https://lostmedia.wikidot.com/meet-the-staff');

  static Uri forumNotifications() =>
      Uri.parse('https://lostmedia.wikidot.com/guide:notification');

  static Uri wikidotAccount() =>
      Uri.parse('https://www.wikidot.com/account/settings');

  static Uri newThread(int categoryId) =>
      Uri.parse('https://lostmedia.wikidot.com/forum:new-thread/c/$categoryId');
}

/// 打开官方页面前的说明与确认。
Future<void> openOfficialPage(
  BuildContext context,
  Uri uri, {
  required String action,
}) async {
  if (uri.scheme != 'https' || !_officialHosts.contains(uri.host)) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('将离开应用'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '$action将在 Wikidot 官方页面完成。',
            style: dialogContext.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            uri.host,
            style: dialogContext.text.caption.copyWith(
              color: dialogContext.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '浏览器中的登录状态不会同步到本应用。',
            style: dialogContext.text.micro.copyWith(
              color: dialogContext.colors.inkTertiary,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('在浏览器中继续'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await openExternalLink(context, uri);
}
