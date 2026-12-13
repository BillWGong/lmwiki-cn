/// 外部链接：直接交给系统浏览器。
///
/// 站外内容不内嵌、不自动加载（`docs/CONTENT_POLICY.md`）；
/// 链接由用户主动点击，浏览器自身会显示真实地址，不再插入应用内确认层。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bootstrap/app_providers.dart';
import 'app_settings.dart';
import 'web_browser.dart';

/// 打开外部链接。
///
/// - 内置浏览器模式下，站外链接仍交给系统浏览器（不把网页嵌入 App）；
/// - 选择「浏览器内嵌窗口」或「外部浏览器」时，按设置与指定包名打开。
Future<void> openExternalLink(BuildContext context, Uri uri) async {
  if (uri.scheme != 'https') return;
  var launched = false;
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    final settings = container.read(settingsProvider).value ?? AppSettings.defaults;
    if (settings.webOpenMode != WebOpenMode.inApp) {
      final service = container.read(webBrowserServiceProvider);
      launched = settings.webOpenMode == WebOpenMode.customTabs
          ? await service.openCustomTab(uri, package: settings.webBrowserPackage)
          : await service.openExternal(uri, package: settings.webBrowserPackage);
    }
  } catch (_) {
    // 没有 ProviderScope（测试）或平台通道不可用时退回系统默认浏览器。
  }
  if (!launched) {
    launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('没有找到可打开这个链接的应用，可以复制链接后手动访问。')),
    );
  }
}
