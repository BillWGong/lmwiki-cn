/// 外部链接：直接交给系统浏览器。
///
/// 站外内容不内嵌、不自动加载（`docs/CONTENT_POLICY.md`）；
/// 链接由用户主动点击，浏览器自身会显示真实地址，不再插入应用内确认层。
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// 打开外部链接。
Future<void> openExternalLink(BuildContext context, Uri uri) async {
  if (uri.scheme != 'https') return;
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('没有找到可打开这个链接的应用，可以复制链接后手动访问。')),
    );
  }
}
