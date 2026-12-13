/// 公开用户资料页（P5-03）。
///
/// 只展示社区协作需要的公开信息：用户名、官方头像、Wikidot 注册时间、
/// 加入本站时间、公开简介与可公开的贡献摘要。
/// 不展示真实姓名、网站、联系方式、位置、生日，也不写入数据库。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_detail_scaffold.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/states.dart';
import 'user_profile_controller.dart';
import 'widgets/karma_badge.dart';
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

    return AppDetailScaffold(
      title: '用户',
      actions: <Widget>[
        if (profileUrl != null && profileUrl!.isNotEmpty)
          IconButton(
            tooltip: '在官方页面查看',
            icon: const Icon(Icons.open_in_new, size: 20),
            onPressed: () => openExternalLink(context, Uri.parse(profileUrl!)),
          ),
      ],
      child: profile.when(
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
              '自 ${_formatDateTime(profile.joinedSiteAt!)}',
          ].join(' · ')
        : null;

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            18,
            AppSpacing.page,
            AppSpacing.lg,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              UserAvatar(user: ref, size: 84),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      ref.name,
                      style: context.text.title.copyWith(
                        fontSize: 24,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (profile.country != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.public,
                            size: 14,
                            color: context.colors.inkTertiary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              profile.country!,
                              style: context.text.caption.copyWith(
                                color: context.colors.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (memberLine != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        memberLine,
                        style: context.text.caption.copyWith(
                          color: context.colors.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const Hairline(indent: AppSpacing.page),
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
                    style: context.text.caption.copyWith(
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
            title: '关于',
            child: Text(
              profile.introduction!.trim(),
              style: context.text.bodySmall.copyWith(
                height: 1.75,
                color: context.colors.inkSecondary,
              ),
            ),
          ),
        if (profile.websiteUrl != null)
          _Section(
            title: '个人网站',
            child: _LinkRow(
              icon: Icons.link,
              label: profile.websiteLabel ?? profile.websiteUrl!,
              onTap: () =>
                  openExternalLink(context, Uri.parse(profile.websiteUrl!)),
            ),
          ),
        if (profile.registeredAt != null ||
            profile.joinedSiteAt != null ||
            profile.accountType != null ||
            profile.karmaLevel != null)
          _Section(
            title: '账户',
            child: Column(
              children: <Widget>[
                if (profile.accountType != null)
                  _InfoRow(
                    label: '账户类型',
                    value: _accountTypeLabel(profile.accountType!),
                  ),
                if (profile.karmaLevel != null)
                  _InfoRow(
                    label: 'Karma 等级',
                    value: KarmaBadge.labelOf(profile.karmaLevel!),
                    trailing: KarmaBadge(
                      level: profile.karmaLevel!,
                      compact: true,
                      showTitle: false,
                    ),
                  ),
                if (profile.registeredAt != null)
                  _InfoRow(
                    label: 'Wikidot 注册',
                    value: _formatDateTime(profile.registeredAt!),
                  ),
                if (profile.joinedSiteAt != null)
                  _InfoRow(
                    label: '加入本站',
                    value: _formatDateTime(profile.joinedSiteAt!),
                  ),
              ],
            ),
          ),
        if (profile.contributions.isNotEmpty)
          _Section(
            title: '公开词条',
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
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (ref.hasProfileLink)
                OutlinedButton.icon(
                  onPressed: () =>
                      openExternalLink(context, Uri.parse(ref.profileUrl!)),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('查看 Wikidot 主页'),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '资料来自用户在 Wikidot 公开主页的展示内容。',
                style: context.text.micro.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _accountTypeLabel(String raw) {
    final value = raw.trim().toLowerCase();
    return switch (value) {
      'free' => '免费账户',
      'pro' => 'Pro 账户',
      _ => raw.trim(),
    };
  }

  /// 官方 Karma 等级：none/low/medium/high/very high/guru。
  ///
  /// 等级图像由动态 `userkarma.php` 生成，项目规则不请求该地址；
  /// 展示层统一使用 [KarmaBadge]，不编造分格、数值或百分比。

  static String _formatDateTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: context.text.caption.copyWith(
                color: context.colors.inkTertiary,
              ),
            ),
          ),
          Expanded(
            child: trailing == null
                ? Text(value, style: context.text.caption)
                : Row(children: <Widget>[Flexible(child: trailing!)]),
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 16, color: context.colors.inkSecondary),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                label,
                style: context.text.bodySmall.copyWith(
                  color: context.colors.accent,
                ),
              ),
            ),
            Icon(
              Icons.open_in_new,
              size: 14,
              color: context.colors.inkTertiary,
            ),
          ],
        ),
      ),
    );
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
          Text(
            title,
            style: context.text.micro.copyWith(
              color: context.colors.inkSecondary,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
            ),
          ),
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
              size: 15,
              color: context.colors.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
