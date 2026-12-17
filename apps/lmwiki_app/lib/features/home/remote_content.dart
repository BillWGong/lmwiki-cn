/// 首页远程内容：后台下发的公告条与首页 Banner。
///
/// - Banner 支持词条、论坛主题、通告与 https 外链跳转；
/// - 公告支持 once / daily / launch / always 四种展示方式；
/// - 所有失败都静默降级，不阻塞首页阅读。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_info.dart';
import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/link_launcher.dart';
import '../../core/remote_config.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_pressable.dart';
import '../../navigation/routes.dart';

/* ------------------------------ 首页 Banner ------------------------------ */

class RemoteBannersSection extends ConsumerStatefulWidget {
  const RemoteBannersSection({super.key});

  @override
  ConsumerState<RemoteBannersSection> createState() =>
      _RemoteBannersSectionState();
}

class _RemoteBannersSectionState extends ConsumerState<RemoteBannersSection> {
  PageController? _controller;
  int _index = 0;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners =
        ref.watch(remoteConfigProvider).value?.banners ??
        const <RemoteBanner>[];
    if (banners.isEmpty) return const SizedBox.shrink();
    final controller = _controller ??= PageController(
      viewportFraction: banners.length > 1 ? 0.92 : 1,
    );
    final current = _index.clamp(0, banners.length - 1);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 150,
            child: PageView.builder(
              controller: controller,
              padEnds: false,
              itemCount: banners.length,
              onPageChanged: (int value) => setState(() => _index = value),
              itemBuilder: (BuildContext context, int index) {
                final banner = banners[index];
                return Padding(
                  padding: EdgeInsets.only(
                    left: AppSpacing.page,
                    right: index == banners.length - 1 ? AppSpacing.page : 0,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: _BannerCard(
                      banner: banner,
                      onTap: () => openRemoteBanner(context, banner),
                    ),
                  ),
                );
              },
            ),
          ),
          if (banners.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (var i = 0; i < banners.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == current ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == current
                            ? context.colors.accent
                            : context.colors.line,
                        borderRadius: AppRadius.borderFull,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.banner, required this.onTap});

  final RemoteBanner banner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      borderRadius: AppRadius.borderNav,
      semanticLabel: '首页横幅：${banner.title}',
      child: ClipRRect(
        borderRadius: AppRadius.borderNav,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF0F766E), Color(0xFF101010)],
                ),
              ),
            ),
            Image.network(
              banner.imageUrl,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (BuildContext context, Object error, StackTrace? _) =>
                  const SizedBox.shrink(),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Color(0x00000000), Color(0xD9000000)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Text(
                banner.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.subheading.copyWith(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  shadows: const <Shadow>[
                    Shadow(color: Color(0x99000000), blurRadius: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 打开 Banner 目标：词条 / 论坛 / 通告 / 外部链接；格式非法时忽略。
Future<void> openRemoteBanner(
  BuildContext context,
  RemoteBanner banner,
) async {
  final raw = (banner.target ?? '').trim();
  switch (banner.targetType) {
    case 'article':
      var slug = raw;
      final uri = Uri.tryParse(raw);
      if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
        slug = uri.path;
      }
      if (slug.isEmpty) return;
      if (!slug.startsWith('/')) slug = '/$slug';
      if (slug == '/') return;
      context.push(AppRoutes.article(slug));
      return;
    case 'forum':
      final thread =
          RegExp(r'(?:t-|/t/)(\d{1,12})').firstMatch(raw) ??
          RegExp(r'^\d{1,12}$').firstMatch(raw);
      if (thread != null) {
        final id = int.tryParse(thread.group(1) ?? thread.group(0)!);
        if (id != null) context.push(AppRoutes.forumThread(id));
        return;
      }
      final category = RegExp(r'(?:c-|/c/)(\d{1,12})').firstMatch(raw);
      if (category != null) {
        final id = int.tryParse(category.group(1)!);
        if (id != null) context.push(AppRoutes.forumCategory(id));
        return;
      }
      if (raw.isEmpty || raw.contains('/forum')) {
        context.push(AppRoutes.forum);
      }
      return;
    case 'notice':
      final match = RegExp(r'(\d{1,12})').firstMatch(raw);
      if (match != null) context.push(AppRoutes.notice(match.group(1)!));
      return;
    case 'external':
      final uri = Uri.tryParse(raw);
      if (uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty) {
        await openExternalLink(context, uri);
      }
      return;
  }
}

/* ------------------------------- 首页公告 ------------------------------- */

class HomeAnnouncementsSection extends ConsumerStatefulWidget {
  const HomeAnnouncementsSection({super.key});

  @override
  ConsumerState<HomeAnnouncementsSection> createState() =>
      _HomeAnnouncementsSectionState();
}

class _HomeAnnouncementsSectionState
    extends ConsumerState<HomeAnnouncementsSection> {
  final Set<int> _sessionDismissed = <int>{};
  bool _autoShown = false;
  bool _dialogOpen = false;

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(remoteConfigProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final announcements = snapshot?.announcements ?? const <RemoteAnnouncement>[];
    if (snapshot == null || settings == null || announcements.isEmpty) {
      return const SizedBox.shrink();
    }

    _maybeAutoShow(announcements, settings);

    final visible = _visibleAnnouncements(announcements, settings);
    if (visible.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final announcement in visible) ...<Widget>[
              _AnnouncementBar(
                announcement: announcement,
                onTap: () => _showAnnouncement(announcement),
                onDismiss: () => _markSeen(announcement),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }

  bool _isDismissed(RemoteAnnouncement announcement, AppSettings settings) {
    if (_sessionDismissed.contains(announcement.id)) return true;
    switch (announcement.frequency) {
      case 'once':
        return settings.seenAnnouncementIds.contains(announcement.id);
      case 'daily':
        return settings.announcementDailySeen['${announcement.id}'] ==
            localDayKey(DateTime.now());
      default:
        return false;
    }
  }

  List<RemoteAnnouncement> _visibleAnnouncements(
    List<RemoteAnnouncement> announcements,
    AppSettings settings,
  ) {
    final list = announcements
        .where(
          (RemoteAnnouncement item) =>
              matchesAppVersion(item, version: AppInfo.version) &&
              !_isDismissed(item, settings),
        )
        .toList(growable: false);
    list.sort(_compareAnnouncements);
    return list.take(5).toList(growable: false);
  }

  int _compareAnnouncements(RemoteAnnouncement a, RemoteAnnouncement b) {
    const priority = <String, int>{
      'urgent': 0,
      'maintenance': 1,
      'update': 2,
      'notice': 3,
    };
    final left = priority[a.kind] ?? 3;
    final right = priority[b.kind] ?? 3;
    if (left != right) return left.compareTo(right);
    return b.id.compareTo(a.id);
  }

  void _maybeAutoShow(
    List<RemoteAnnouncement> announcements,
    AppSettings settings,
  ) {
    if (_autoShown || _dialogOpen || !settings.hasAnalyticsConsent) return;
    final candidate = announcements
        .where(
          (RemoteAnnouncement item) =>
              item.frequency != 'always' &&
              matchesAppVersion(item, version: AppInfo.version) &&
              !_isDismissed(item, settings),
        )
        .toList(growable: false)
      ..sort(_compareAnnouncements);
    _autoShown = true;
    final chosen = candidate.isEmpty ? null : candidate.first;
    if (chosen == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showAnnouncement(chosen);
    });
  }

  Future<void> _showAnnouncement(RemoteAnnouncement announcement) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => _AnnouncementDialog(
        announcement: announcement,
      ),
    );
    _dialogOpen = false;
    await _markSeen(announcement);
  }

  Future<void> _markSeen(RemoteAnnouncement announcement) async {
    if (mounted) {
      setState(() => _sessionDismissed.add(announcement.id));
    }
    try {
      if (announcement.frequency == 'once') {
        await ref
            .read(settingsProvider.notifier)
            .markAnnouncementOnceSeen(announcement.id);
      } else if (announcement.frequency == 'daily') {
        await ref
            .read(settingsProvider.notifier)
            .markAnnouncementDailySeen(
              announcement.id,
              localDayKey(DateTime.now()),
            );
      }
    } catch (_) {
      // 本地设置写入失败时仅隐藏本次会话，下次启动再提示。
    }
  }
}

class _AnnouncementBar extends StatelessWidget {
  const _AnnouncementBar({
    required this.announcement,
    required this.onTap,
    required this.onDismiss,
  });

  final RemoteAnnouncement announcement;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = _kindColor(context, announcement.kind);
    final body = announcement.body.trim();
    return AppPressable(
      onTap: onTap,
      borderRadius: AppRadius.borderNav,
      semanticLabel: '公告：${announcement.title}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.line),
          borderRadius: AppRadius.borderNav,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withAlpha(24),
                borderRadius: AppRadius.borderInput,
              ),
              child: Icon(
                _kindIcon(announcement.kind),
                size: 18,
                color: color,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    announcement.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                  if (body.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.micro.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: '关闭公告',
              onPressed: onDismiss,
              icon: Icon(Icons.close, size: 16, color: colors.inkTertiary),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementDialog extends StatelessWidget {
  const _AnnouncementDialog({required this.announcement});

  final RemoteAnnouncement announcement;

  @override
  Widget build(BuildContext context) {
    final color = _kindColor(context, announcement.kind);
    final body = announcement.body.trim();
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(_kindIcon(announcement.kind), size: 20, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              announcement.title,
              style: context.text.subheading.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                _kindLabel(announcement.kind),
                style: context.text.micro.copyWith(color: color),
              ),
              if (body.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  body,
                  style: context.text.bodySmall.copyWith(
                    color: context.colors.inkSecondary,
                    height: 1.75,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('知道了'),
        ),
      ],
    );
  }
}

IconData _kindIcon(String kind) {
  return switch (kind) {
    'urgent' => Icons.error_outline,
    'maintenance' => Icons.build_outlined,
    'update' => Icons.system_update_alt_outlined,
    _ => Icons.campaign_outlined,
  };
}

Color _kindColor(BuildContext context, String kind) {
  final colors = context.colors;
  return switch (kind) {
    'urgent' => colors.danger,
    'maintenance' => colors.warning,
    'update' => colors.accent,
    _ => colors.info,
  };
}

String _kindLabel(String kind) {
  return switch (kind) {
    'urgent' => '紧急消息',
    'maintenance' => '维护通知',
    'update' => '更新提示',
    _ => '普通通知',
  };
}
