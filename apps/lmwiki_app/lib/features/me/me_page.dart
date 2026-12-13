/// 我的：官方账号会话、阅读与本地数据、偏好与社区入口。
///
/// 账号状态只描述官方页面可确认的事实，不是 App 原生登录态；
/// 未确认、网络失败与已退出分别呈现，不伪造登录。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_info.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import '../../navigation/routes.dart';
import '../community/official_session.dart';
import '../community/official_web_entry.dart';
import '../community/user_profile_controller.dart';
import '../community/widgets/karma_badge.dart';
import '../community/widgets/user_avatar.dart';

class MePage extends ConsumerWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final session = ref.watch(officialSessionProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    void verify() {
      ref.read(officialSessionProvider.notifier).requestVerification();
      ref.read(sessionProbeRequestProvider.notifier).request();
    }

    final identity = session.identity;
    final ownProfile =
        session.isSignedIn &&
            identity != null &&
            identity.profileUrl != null &&
            identity.profileUrl!.isNotEmpty
        ? ref
              .watch(
                userProfileProvider((
                  name: identity.name,
                  profileUrl: identity.profileUrl,
                  avatarUrl: identity.avatarUrl,
                )),
              )
              .value
        : null;
    Future<void> login() => openOfficialWeb(
      context,
      CommunityLinks.wikidotLogin(),
      title: 'Wikidot 登录',
    );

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
              child: _AccountCard(
                session: session,
                settings: settings,
                karmaLevel: ownProfile?.karmaLevel,
                onLogin: login,
                onVerify: verify,
                onAccountSettings: () => openOfficialWeb(
                  context,
                  CommunityLinks.wikidotAccount(),
                  title: 'Wikidot 账号设置',
                ),
                onLogout: () => _confirmLogout(context),
                onProfile: session.identity?.profileUrl == null
                    ? null
                    : () => context.push(
                        AppRoutes.user(
                          name: session.identity!.name,
                          profileUrl: session.identity!.profileUrl,
                          avatarUrl: session.identity!.avatarUrl,
                        ),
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
              label: 'Wikidot 账号设置',
              onTap: () => openOfficialWeb(
                context,
                CommunityLinks.wikidotAccount(),
                title: 'Wikidot 账号设置',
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

/// 官方账号卡片：状态、身份与官方入口分开，不伪造原生登录。
class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.session,
    required this.settings,
    required this.onLogin,
    required this.onVerify,
    required this.onAccountSettings,
    required this.onLogout,
    this.karmaLevel,
    this.onProfile,
  });

  final OfficialSessionState session;
  final AppSettings settings;
  final String? karmaLevel;
  final VoidCallback onLogin;
  final VoidCallback onVerify;
  final VoidCallback onAccountSettings;
  final VoidCallback onLogout;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final identity = session.identity;
    final identityName = identity?.isUsable == true ? identity!.name : null;
    final signedIn = session.isSignedIn;
    final title = switch (session.status) {
      OfficialSessionStatus.signedIn => identityName ?? '已登录',
      OfficialSessionStatus.signedOut => '未登录',
      OfficialSessionStatus.expired => identityName ?? '官方会话已结束',
      OfficialSessionStatus.unavailable => identityName ?? '暂时无法确认',
      OfficialSessionStatus.unverified => identityName ?? '正在确认官方会话…',
    };
    final subtitle = switch (session.status) {
      OfficialSessionStatus.signedIn =>
        identityName == null ? '已登录 · 身份待确认' : 'Wikidot 账号',
      OfficialSessionStatus.signedOut => '登录后可参与讨论与编辑',
      OfficialSessionStatus.expired =>
        identityName == null ? '会话已失效，需要重新登录 Wikidot' : '官方会话已结束 · 上次确认的账号',
      OfficialSessionStatus.unavailable =>
        identityName == null
            ? session.message ?? '网络或官方页面暂时不可用，稍后重试'
            : '暂时无法确认 · 上次确认的账号',
      OfficialSessionStatus.unverified =>
        identityName == null ? '通过官方账号页确认当前登录状态' : '上次确认的账号 · 正在验证',
    };
    final externalBrowser = settings.webOpenMode != WebOpenMode.inApp;

    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.md),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: colors.accent, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (identity != null && identity.isUsable)
                UserAvatar(
                  user: UserReference(
                    name: identity.name,
                    profileUrl: identity.profileUrl,
                    avatarUrl: identity.avatarUrl,
                    source: 'official_session',
                  ),
                  size: 46,
                )
              else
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
                      title,
                      style: context.text.subheading.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitle,
                      style: context.text.micro.copyWith(
                        color: session.status == OfficialSessionStatus.expired
                            ? colors.danger
                            : colors.inkSecondary,
                      ),
                    ),
                    if (karmaLevel != null &&
                        karmaLevel!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      KarmaBadge(level: karmaLevel!, compact: true),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (session.status == OfficialSessionStatus.signedOut)
                FilledButton(
                  onPressed: onLogin,
                  child: const Text('登录 Wikidot'),
                ),
              if (session.status == OfficialSessionStatus.unverified &&
                  (identityName == null || externalBrowser))
                FilledButton(
                  onPressed: onLogin,
                  child: const Text('登录 Wikidot'),
                ),
              if (session.status == OfficialSessionStatus.expired)
                FilledButton(
                  onPressed: onLogin,
                  child: const Text('重新登录 Wikidot'),
                ),
              if (session.status == OfficialSessionStatus.unavailable)
                FilledButton(
                  onPressed: externalBrowser ? onLogin : onVerify,
                  child: Text(
                    externalBrowser ? '登录 Wikidot' : '重新验证会话',
                  ),
                ),
              if (session.status == OfficialSessionStatus.unavailable &&
                  !externalBrowser)
                TextButton(onPressed: onLogin, child: const Text('登录 Wikidot')),
              if (session.status == OfficialSessionStatus.expired &&
                  !externalBrowser)
                TextButton(onPressed: onVerify, child: const Text('验证已有会话')),
              if (signedIn && onProfile != null)
                FilledButton(onPressed: onProfile, child: const Text('个人主页')),
              if (signedIn)
                OutlinedButton(
                  onPressed: onAccountSettings,
                  child: const Text('账号设置'),
                ),
              if (signedIn)
                TextButton(
                  onPressed: onLogout,
                  style: TextButton.styleFrom(foregroundColor: colors.danger),
                  child: const Text('退出登录'),
                ),
            ],
          ),
          if (externalBrowser) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.info_outline, size: 14, color: colors.inkTertiary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    '当前使用外部浏览器打开官方页面，App 无法读取其会话；'
                    '切回内置浏览器后可验证。',
                    style: context.text.micro.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 退出登录必须由官方页面完成：不调用未公开的 AJAX 退出接口。
Future<void> _confirmLogout(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('退出 Wikidot'),
      content: const Text(
        '退出需要在官方账号页完成。打开账号页后点击退出入口，'
        '返回应用时会重新确认会话状态。',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('打开账号页'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await openOfficialWeb(
    context,
    CommunityLinks.wikidotAccount(),
    title: '退出 Wikidot',
  );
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
