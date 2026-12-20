/// 我的：Wikidot 账号、阅读档案与个人向入口。
///
/// 账号状态只描述官方页面可确认的事实，不是 App 原生登录态；
/// 未验证时保留已有身份展示，不闪烁、不伪造登录。
/// 外观、阅读、隐私、更新等配置统一在「设置」中。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/settings_components.dart';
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
    final session = ref.watch(officialSessionProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final status = ref.watch(syncStatusProvider).value;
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
    Future<void> openAccountSettings() => openOfficialWeb(
      context,
      CommunityLinks.wikidotAccount(),
      title: 'Wikidot 账号设置',
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxxl),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: Text(
                '我的',
                style: context.text.title.copyWith(
                  fontSize: 28,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: _AccountHeader(
                session: session,
                externalBrowser: settings.webOpenMode != WebOpenMode.inApp,
                karmaLevel: ownProfile?.karmaLevel,
                onLogin: login,
                onVerify: verify,
                onAccountSettings: openAccountSettings,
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
            _ReadingLedger(status: status),
            SettingsSection(
              topSpacing: AppSpacing.xl,
              children: <Widget>[
                SettingsRow(
                  leading: Icons.edit_note,
                  title: '本地草稿',
                  onTap: () => context.push(AppRoutes.editorPage()),
                ),
                SettingsRow(
                  leading: Icons.settings_outlined,
                  title: '设置',
                  onTap: () => context.push(AppRoutes.settings),
                ),
                SettingsRow(
                  leading: Icons.help_outline,
                  title: '帮助与反馈',
                  onTap: () => context.push(AppRoutes.settingsCommunity),
                ),
                SettingsRow(
                  leading: Icons.info_outline,
                  title: '关于应用',
                  onTap: () => context.push(AppRoutes.settingsAbout),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 账号区：按未登录、确认中、已登录、网络异常与历史身份分别呈现。
class _AccountHeader extends StatelessWidget {
  const _AccountHeader({
    required this.session,
    required this.externalBrowser,
    required this.onLogin,
    required this.onVerify,
    required this.onAccountSettings,
    required this.onLogout,
    this.karmaLevel,
    this.onProfile,
  });

  final OfficialSessionState session;
  final bool externalBrowser;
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
    final usableIdentity = identity != null && identity.isUsable
        ? identity
        : null;
    final name = usableIdentity?.name;
    final situation = session.status;

    String title;
    String? statusText;
    var statusIsDanger = false;

    switch (situation) {
      case OfficialSessionStatus.signedIn:
        title = name ?? '已登录';
        statusText = name == null ? '账号身份待确认' : null;
      case OfficialSessionStatus.signedOut:
        title = '未登录 Wikidot';
        statusText = null;
      case OfficialSessionStatus.unverified:
        title = name ?? 'Wikidot 账号';
        if (name == null) {
          statusText = externalBrowser ? null : '正在确认登录状态…';
        } else {
          statusText = externalBrowser ? '上次确认的账号' : '上次确认的账号 · 正在验证';
        }
      case OfficialSessionStatus.unavailable:
        title = name ?? 'Wikidot 账号';
        statusText = name == null
            ? '暂时无法确认登录状态，网络或官方页面暂时不可用'
            : '暂时无法确认 · 上次确认的账号';
      case OfficialSessionStatus.expired:
        title = name ?? 'Wikidot 账号';
        statusText = name == null
            ? '登录已失效，请重新登录 Wikidot'
            : '登录已失效 · 请在官方页面重新登录';
        statusIsDanger = true;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (usableIdentity != null)
              UserAvatar(
                user: UserReference(
                  name: usableIdentity.name,
                  profileUrl: usableIdentity.profileUrl,
                  avatarUrl: usableIdentity.avatarUrl,
                  source: 'official_session',
                ),
                size: 62,
              )
            else
              Container(
                width: 62,
                height: 62,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person_outline,
                  size: 30,
                  color: colors.inkSecondary,
                ),
              ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: context.text.heading.copyWith(
                        fontSize: 21,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (statusText != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        statusText,
                        style: context.text.bodySmall.copyWith(
                          fontSize: 14,
                          height: 1.45,
                          color: statusIsDanger
                              ? colors.danger
                              : colors.inkSecondary,
                        ),
                      ),
                    ],
                    if (karmaLevel != null &&
                        karmaLevel!.trim().isNotEmpty &&
                        situation == OfficialSessionStatus.signedIn) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      KarmaBadge(level: karmaLevel!, compact: true),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        if (situation != OfficialSessionStatus.unverified ||
            externalBrowser) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (situation == OfficialSessionStatus.signedOut)
                FilledButton(
                  onPressed: onLogin,
                  child: const Text('登录 Wikidot'),
                ),
              if (situation == OfficialSessionStatus.unverified &&
                  externalBrowser)
                FilledButton(
                  onPressed: onLogin,
                  child: const Text('登录 Wikidot'),
                ),
              if (situation == OfficialSessionStatus.expired)
                FilledButton(
                  onPressed: onLogin,
                  child: const Text('重新登录 Wikidot'),
                ),
              if (situation == OfficialSessionStatus.unavailable)
                FilledButton(
                  onPressed: externalBrowser ? onLogin : onVerify,
                  child: Text(externalBrowser ? '登录 Wikidot' : '重试'),
                ),
              if (situation == OfficialSessionStatus.unavailable &&
                  !externalBrowser)
                TextButton(onPressed: onLogin, child: const Text('登录 Wikidot')),
              if (situation == OfficialSessionStatus.expired &&
                  !externalBrowser)
                TextButton(onPressed: onVerify, child: const Text('验证已有会话')),
              if (situation == OfficialSessionStatus.signedIn && onProfile != null)
                FilledButton(onPressed: onProfile, child: const Text('个人主页')),
              if (situation == OfficialSessionStatus.signedIn)
                OutlinedButton(
                  onPressed: onAccountSettings,
                  child: const Text('账号设置'),
                ),
              if (situation == OfficialSessionStatus.signedIn)
                TextButton(
                  onPressed: onLogout,
                  style: TextButton.styleFrom(foregroundColor: colors.danger),
                  child: const Text('退出登录'),
                ),
            ],
          ),
        ],
        if (situation == OfficialSessionStatus.signedOut) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            '在 Wikidot 官方页面登录，应用不会保存你的密码。',
            style: context.text.bodySmall.copyWith(
              fontSize: 13.5,
              height: 1.5,
              color: colors.inkSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

/// 阅读档案：以真实计数构成个人中心的主视觉，像一本打开的记录册。
class _ReadingLedger extends StatelessWidget {
  const _ReadingLedger({required this.status});

  final SyncStatus? status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bookmarks = status == null ? '—' : '${status!.bookmarks}';
    final history = status == null ? '—' : '${status!.history}';
    final documents = status == null ? '—' : '${status!.documents}';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Text(
              '阅读档案',
              style: context.text.bodySmall.copyWith(
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
                color: colors.inkSecondary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: _LedgerStat(
                      label: '收藏',
                      value: bookmarks,
                      unit: '条',
                      onTap: () => context.go(AppRoutes.bookmarks),
                    ),
                  ),
                  _LedgerRule(color: colors.line),
                  Expanded(
                    child: _LedgerStat(
                      label: '阅读历史',
                      value: history,
                      unit: '条',
                      onTap: () => context.go(AppRoutes.bookmarksTab('history')),
                    ),
                  ),
                  _LedgerRule(color: colors.line),
                  Expanded(
                    child: _LedgerStat(
                      label: '离线缓存',
                      value: documents,
                      unit: '条',
                      onTap: () => context.go(AppRoutes.bookmarksTab('cached')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerStat extends StatelessWidget {
  const _LedgerStat({
    required this.label,
    required this.value,
    required this.unit,
    required this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: '$label，$value $unit',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.sm,
            bottom: AppSpacing.sm,
            right: AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                value,
                style: context.text.body.copyWith(
                  fontFamily: AppFontFamilies.serif.first,
                  fontFamilyFallback: AppFontFamilies.serif,
                  fontSize: 32,
                  height: 1.1,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.3,
                  color: colors.ink,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                style: context.text.bodySmall.copyWith(
                  fontSize: 13.5,
                  height: 1.35,
                  color: colors.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LedgerRule extends StatelessWidget {
  const _LedgerRule({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Container(width: 1, color: color),
    );
  }
}

/// 退出登录必须由官方页面完成：不调用未公开的 AJAX 退出接口。
Future<void> _confirmLogout(BuildContext context) async {
  final confirmed = await showSettingsConfirm(
    context,
    title: '退出 Wikidot',
    message: '退出需要在官方账号页完成。打开账号页后点击退出入口，返回应用时会重新确认登录状态。',
    confirmLabel: '打开账号页',
  );
  if (!confirmed || !context.mounted) return;
  await openOfficialWeb(
    context,
    CommunityLinks.wikidotAccount(),
    title: '退出 Wikidot',
  );
}
