/// 我的：账号入口、阅读与本地数据、偏好与社区入口。
///
/// 账号状态只描述可确认的事实：应用没有原生登录态，因此始终显示未登录，
/// 登录与账号管理交给 Wikidot 官方页面。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_info.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import '../../navigation/routes.dart';
import '../community/official_web_entry.dart';

class MePage extends StatelessWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: <Widget>[
            AppPageTitle(
              '我的',
              trailing: IconButton(
                tooltip: '设置',
                icon: const Icon(Icons.tune, size: 20),
                onPressed: () => context.push(AppRoutes.settings),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: Container(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: colors.accent, width: 2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: colors.surfaceAlt,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.person_outline,
                            size: 22,
                            color: colors.inkSecondary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '未登录',
                                style: context.text.subheading.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xxs),
                              Text(
                                '登录后可参与讨论与编辑',
                                style: context.text.micro.copyWith(
                                  color: colors.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton(
                      onPressed: () => openOfficialWeb(
                        context,
                        CommunityLinks.wikidotAccount(),
                        title: 'Wikidot 账号',
                      ),
                      child: const Text('登录 Wikidot'),
                    ),
                  ],
                ),
              ),
            ),
            const _GroupLabel('阅读'),
            _MenuRow(label: '收藏', onTap: () => context.go(AppRoutes.bookmarks)),
            _MenuRow(
              label: '阅读历史',
              onTap: () => context.go(AppRoutes.bookmarksTab('history')),
            ),
            _MenuRow(
              label: '离线缓存',
              onTap: () => context.go(AppRoutes.bookmarksTab('cached')),
            ),
            const _GroupLabel('偏好'),
            _MenuRow(
              label: '阅读设置',
              value: '字体 · 字号 · 行距',
              onTap: () => context.push(AppRoutes.settings),
            ),
            _MenuRow(
              label: '外观',
              value: '主题',
              onTap: () => context.push(AppRoutes.settings),
            ),
            const _GroupLabel('社区'),
            _MenuRow(
              label: '论坛与讨论',
              onTap: () => context.push(AppRoutes.forum),
            ),
            _MenuRow(
              label: 'Wikidot 账号与协作',
              onTap: () => openOfficialWeb(
                context,
                CommunityLinks.wikidotAccount(),
                title: 'Wikidot 账号',
              ),
            ),
            _MenuRow(
              label: '站规与联系站务',
              onTap: () =>
                  openExternalLink(context, CommunityLinks.siteRules()),
            ),
            const _GroupLabel('关于'),
            _MenuRow(
              label: '关于与授权',
              onTap: () => context.push(AppRoutes.settingsAbout),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.xxl,
                AppSpacing.page,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${AppInfo.name} ${AppInfo.version} · 非官方客户端',
                    style: context.text.micro.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '内容来自 Wikidot 公开页面，文本以 ${AppInfo.contentLicense} 授权',
                    style: context.text.micro.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        18,
        AppSpacing.page,
        AppSpacing.xs,
      ),
      child: Text(
        label,
        style: context.text.micro.copyWith(
          color: context.colors.inkSecondary,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.label, required this.onTap, this.value});

  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.line)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.row,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    style: context.text.caption.copyWith(fontSize: 13.5),
                  ),
                ),
                if (value != null)
                  Text(
                    value!,
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  Icons.chevron_right,
                  size: 15,
                  color: context.colors.inkTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
