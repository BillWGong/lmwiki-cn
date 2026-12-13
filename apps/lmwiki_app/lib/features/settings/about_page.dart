/// 关于：应用身份、非官方声明、来源与授权。
library;

import 'package:flutter/material.dart';

import '../../app/app_info.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppDetailScaffold(
      title: '关于',
      fallbackLocation: '/me',
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.lg,
        ),
        children: <Widget>[
          Text(AppInfo.name, style: context.text.title),
          const SizedBox(height: AppSpacing.xs),
          Text(
            AppInfo.tagline,
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '版本 ${AppInfo.version} · ${AppInfo.buildLabel}',
            style: context.text.caption.copyWith(color: colors.inkTertiary),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text('非官方声明', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            AppInfo.unofficialNotice,
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text('开发者', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${AppInfo.developer} · 独立社区项目',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text('内容来源', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '词条与讨论来自「${AppInfo.sourceName}」公开页面。',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  openExternalLink(context, Uri.parse(AppInfo.sourceUrl)),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('访问原文站点'),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text('内容授权', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '词条正文以 ${AppInfo.contentLicense} 授权。',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            AppInfo.licenseNote,
            style: context.text.caption.copyWith(color: colors.inkTertiary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openExternalLink(
                context,
                Uri.parse(AppInfo.contentLicenseUrl),
              ),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('查看授权条款'),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text('隐私', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            AppInfo.privacyNote,
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.huge),
        ],
      ),
    );
  }
}
