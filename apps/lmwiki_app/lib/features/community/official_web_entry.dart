/// B 层：官方网页操作入口（Chrome Custom Tabs / 系统浏览器）。
///
/// 规则（`docs/AUTH_SPEC.md` 1.2、`docs/FORUM_SPEC.md` 6.1）：
/// - 只打开 Wikidot 官方页面，并展示真实域名；
/// - 不读取 Cookie / 令牌、不注入脚本、不代填表单、不假设操作成功；
/// - 浏览器里的登录态不等于 App 已登录。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../core/web_browser.dart';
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
/// 用户选择外部浏览器时，无法读取其会话状态，界面会保留「无法确认」。
Future<bool?> openOfficialWeb(
  BuildContext context,
  Uri uri, {
  required String title,
}) async {
  if (!isOfficialWebUri(uri)) return null;
  final settings = _settingsOf(context);
  if (settings.webOpenMode == WebOpenMode.inApp) {
    return context.push<bool>(
      AppRoutes.officialPage(url: uri.toString(), title: title),
    );
  }
  final opened = await _openWithBrowser(context, uri, settings);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('没有找到可打开这个链接的浏览器。')),
    );
  }
  return null;
}

AppSettings _settingsOf(BuildContext context) {
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    return container.read(settingsProvider).value ?? AppSettings.defaults;
  } catch (_) {
    return AppSettings.defaults;
  }
}

/// 按设置交给 Custom Tabs 或外部浏览器；返回是否成功发起。
Future<bool> _openWithBrowser(
  BuildContext context,
  Uri uri,
  AppSettings settings,
) async {
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    final service = container.read(webBrowserServiceProvider);
    return settings.webOpenMode == WebOpenMode.customTabs
        ? await service.openCustomTab(uri, package: settings.webBrowserPackage)
        : await service.openExternal(uri, package: settings.webBrowserPackage);
  } catch (_) {
    return false;
  }
}

/// 官方会话检查使用的只读账号页。
///
/// 页面只用于显示登录状态；不提交表单、不读取 Cookie。
abstract final class OfficialSessionProbeUrl {
  static Uri get accountActivity =>
      Uri.parse('https://www.wikidot.com/account/activity');
}

/// 站内公开页面。
abstract final class CommunityLinks {
  /// 失传媒体中文维基在 Wikidot 的站点 ID（用于官方登录回跳）。
  static const int siteId = 4979479;

  static Uri siteRules() =>
      Uri.parse('https://lostmedia.wikidot.com/guide:site-rules');

  static Uri staff() =>
      Uri.parse('https://lostmedia.wikidot.com/meet-the-staff');

  static Uri forumNotifications() =>
      Uri.parse('https://lostmedia.wikidot.com/guide:notification');

  /// 官方登录表单直链。
  ///
  /// Wikidot 的 `/account` 与 `/account/settings` 在未登录时只是设置页说明，
  /// 真正的登录表单在官方 flow 里：
  /// `/default--flow/login__LoginPopupScreen?originSiteId=...`。
  /// 页面由 Wikidot 自己渲染与提交，客户端不注入、不代填、不读取凭据。
  static Uri wikidotLogin() => Uri.parse(
    'https://www.wikidot.com/default--flow/login__LoginPopupScreen'
    '?originSiteId=$siteId',
  );

  /// 官方创建账号表单（仍由 Wikidot 处理）。
  static Uri wikidotCreateAccount() => Uri.parse(
    'https://www.wikidot.com/default--flow/login__CreateAccountScreen'
    '?originSiteId=$siteId',
  );

  /// 登录后的官方账号设置；未登录时由 Wikidot 自己提供登录入口。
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
