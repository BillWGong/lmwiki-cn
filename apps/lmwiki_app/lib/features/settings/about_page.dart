/// 关于：产品信息与项目、许可入口。
///
/// 顶部只保留应用标识、名称、版本与非官方客户端定位；
/// 完整声明与内容来源在独立的二级页面展示。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_info.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/archive_mark.dart';
import '../../design_system/components/settings_components.dart';
import '../../navigation/routes.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SettingsScaffold(
      title: '关于应用',
      fallbackLocation: AppRoutes.me,
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: <Widget>[
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Column(
              children: <Widget>[
                const ArchiveMark(size: 54),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  AppInfo.name,
                  style: context.text.title.copyWith(
                    fontSize: 26,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '版本 ${AppInfo.version}',
                  style: context.text.bodySmall.copyWith(
                    fontSize: 14,
                    height: 1.4,
                    color: colors.inkSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  AppInfo.tagline,
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall.copyWith(
                    fontSize: 15,
                    height: 1.55,
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          SettingsSection(
            title: '项目',
            children: <Widget>[
              SettingsRow(
                leading: Icons.public,
                title: '项目主页',
                external: true,
                onTap: () => openExternalLink(
                  context,
                  Uri.parse(AppInfo.projectHomepageUrl),
                ),
              ),
              SettingsRow(
                leading: Icons.code,
                title: 'GitHub 仓库',
                external: true,
                onTap: () =>
                    openExternalLink(context, Uri.parse(AppInfo.repositoryUrl)),
              ),
              const SettingsRow(
                leading: Icons.person_outline,
                title: '开发者',
                value: AppInfo.developer,
                showChevron: false,
              ),
            ],
          ),
          SettingsSection(
            title: '许可证与声明',
            children: <Widget>[
              SettingsRow(
                leading: Icons.description_outlined,
                title: '软件许可证',
                subtitle: AppInfo.applicationLicenseName,
                onTap: () => context.push(
                  AppRoutes.legalDocument('app-license'),
                ),
              ),
              SettingsRow(
                leading: Icons.fact_check_outlined,
                title: '第三方许可证',
                onTap: () => context.push(
                  AppRoutes.legalDocument('third-party'),
                ),
              ),
              SettingsRow(
                leading: Icons.menu_book_outlined,
                title: '内容授权',
                value: AppInfo.contentLicense,
                onTap: () => context.push(
                  AppRoutes.legalDocument('content'),
                ),
              ),
              SettingsRow(
                leading: Icons.privacy_tip_outlined,
                title: '隐私政策',
                onTap: () => context.push(
                  AppRoutes.legalDocument('privacy'),
                ),
              ),
              SettingsRow(
                leading: Icons.policy_outlined,
                title: '非官方声明与内容来源',
                onTap: () => context.push(AppRoutes.settingsAboutInfo),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 完整非官方声明与内容来源：保留必要法律信息，但不堆在关于首页。
class AboutInfoPage extends StatelessWidget {
  const AboutInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsScaffold(
      title: '非官方声明与内容来源',
      fallbackLocation: AppRoutes.settingsAbout,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.lg,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        children: <Widget>[
          _InfoBlock(
            title: '非官方声明',
            body:
                'LMWiki CN 是独立开发的第三方客户端，与 Wikidot 及失传媒体中文维基站务无隶属关系，'
                '也未获得官方客户端身份或品牌授权。',
          ),
          const SizedBox(height: AppSpacing.xxl),
          _InfoBlock(
            title: '内容来源',
            body:
                '词条正文、标题、标签与公开讨论来自 lostmedia.wikidot.com 的公开页面；'
                '正文以 ${AppInfo.contentLicense} 授权，媒体授权以原文页面为准。',
          ),
        ],
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: context.text.bodySmall.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: colors.inkSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          body,
          style: context.text.bodySmall.copyWith(
            fontSize: 15,
            height: 1.7,
            color: colors.ink,
          ),
        ),
      ],
    );
  }
}
