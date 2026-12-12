/// 外部链接：先确认，再交给系统浏览器。
///
/// 站外内容不内嵌、不自动加载（`docs/CONTENT_POLICY.md`）。
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_spacing.dart';
import '../design_system/app_typography.dart';

/// 打开外部链接：先确认，再交给系统浏览器。
///
/// 站外内容不内嵌、不自动加载（`docs/CONTENT_POLICY.md`）。
Future<void> openExternalLink(BuildContext context, Uri uri) async {
  if (uri.scheme != 'https') return;
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: false,
    builder: (BuildContext sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('即将离开应用', style: sheetContext.text.heading),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '将在浏览器中打开以下地址：',
                style: sheetContext.text.bodySmall.copyWith(
                  color: sheetContext.colors.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SelectableText(uri.toString(), style: sheetContext.text.caption),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    child: const Text('打开'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  if (confirmed != true) return;
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('未能打开浏览器，请复制链接手动访问。')));
  }
}
