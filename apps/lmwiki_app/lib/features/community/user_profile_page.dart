/// 公开用户资料页（P5-03）。
///
/// 只展示社区协作需要的公开信息：用户名、官方头像、Wikidot 注册时间、
/// 加入本站时间、公开简介与可公开的贡献摘要。
/// 不展示真实姓名、网站、联系方式、位置、生日，也不写入数据库。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import 'user_profile_controller.dart';
import 'widgets/user_avatar.dart';

class UserProfilePage extends ConsumerWidget {
  const UserProfilePage({
    super.key,
    required this.name,
    this.profileUrl,
    this.avatarUrl,
  });

  final String name;
  final String? profileUrl;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (name: name, profileUrl: profileUrl, avatarUrl: avatarUrl);
    final profile = ref.watch(userProfileProvider(args));
    final offline = ref.watch(networkStatusProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
        title: const Text('用户'),
      ),
      body: profile.when(
        loading: () => const SkeletonRows(rows: 3),
        error: (Object error, StackTrace stackTrace) {
          final unwrapped = unwrapError(error);
          if (unwrapped is HttpStatusError && unwrapped.statusCode == 404) {
            return EmptyState(
              icon: Icons.person_off_outlined,
              title: '没有找到这个用户',
              hint: '该用户可能已改名或注销。',
              actionLabel: profileUrl == null ? null : '打开 Wikidot 主页',
              onAction: profileUrl == null
                  ? null
                  : () => openExternalLink(context, Uri.parse(profileUrl!)),
            );
          }
          return ErrorInline(
            error: error,
            onRetry: () => ref.read(userProfileProvider(args).notifier).retry(),
          );
        },
        data: (UserProfile data) =>
            _ProfileBody(profile: data, offline: offline),
      ),
    );
  }
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({required this.profile, this.offline = false});

  final UserProfile profile;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final ref = profile.ref;
    final memberLine = profile.isSiteMember == true
        ? <String>[
            '本站成员',
            if (profile.joinedSiteAt != null)
              '自 ${_formatDate(profile.joinedSiteAt!)}',
          ].join(' · ')
        : null;
    final registeredLine = profile.registeredAt == null
        ? null
        : 'Wikidot 注册于 ${_formatDate(profile.registeredAt!)}';

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.huge),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.xl,
            AppSpacing.page,
            AppSpacing.lg,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              UserAvatar(user: ref, size: 64),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      ref.name,
                      style: context.text.heading,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (memberLine != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        memberLine,
                        style: context.text.caption.copyWith(
                          color: context.colors.inkSecondary,
                        ),
                      ),
                    ],
                    if (registeredLine != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        registeredLine,
                        style: context.text.caption.copyWith(
                          color: context.colors.inkTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const Hairline(),
        if (offline)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              0,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.cloud_off,
                  size: 16,
                  color: context.colors.inkTertiary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    '当前离线，资料可能不是最新。',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (profile.introduction != null &&
            profile.introduction!.trim().isNotEmpty)
          _Section(
            title: '简介',
            child: Text(
              profile.introduction!.trim(),
              style: context.text.bodySmall.copyWith(height: 1.6),
            ),
          ),
        if (profile.contributions.isNotEmpty)
          _Section(
            title: '创建的词条（${profile.contributions.length}）',
            child: Column(
              children: <Widget>[
                for (final contribution in profile.contributions)
                  _ContributionRow(item: contribution),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.xl,
            AppSpacing.page,
            AppSpacing.sm,
          ),
          child: Text(
            '资料来自 Wikidot 公开页面，可能已过时。'
            '更新于 ${_formatDateTime(profile.fetchedAt)}。',
            style: context.text.micro.copyWith(
              color: context.colors.inkTertiary,
            ),
          ),
        ),
        if (ref.hasProfileLink)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    openExternalLink(context, Uri.parse(ref.profileUrl!)),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('查看 Wikidot 主页'),
              ),
            ),
          ),
      ],
    );
  }

  static String _formatDate(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  static String _formatDateTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.xl,
        AppSpacing.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: context.text.subheading),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

class _ContributionRow extends StatelessWidget {
  const _ContributionRow({required this.item});

  final UserContribution item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        final uri = Uri.tryParse(item.url);
        if (uri != null) openExternalLink(context, uri);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                item.title,
                style: context.text.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: context.colors.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
