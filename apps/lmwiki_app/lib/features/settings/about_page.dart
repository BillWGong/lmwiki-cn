/// 关于：应用身份、非官方声明、来源与授权。
library;

import 'package:flutter/material.dart';

import '../../app/app_info.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.xl,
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
          const Hairline(),
          const SizedBox(height: AppSpacing.lg),
          Text('非官方声明', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            AppInfo.unofficialNotice,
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
          const SizedBox(height: AppSpacing.xxl),
          Text('技术说明', style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '正文以原生组件渲染，不加载网页脚本，也不自动下载图片与音视频。'
            '数据保存在本机，可随时清理。',
            style: context.text.bodySmall.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.huge),
        ],
      ),
    );
  }
}
