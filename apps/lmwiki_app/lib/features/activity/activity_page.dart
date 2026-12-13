/// 动态：最近创建 / 最近编辑 / 最新发现 / 论坛动态（P4-06、P4-13）。
///
/// 数据全部来自公开页面；不伪造状态变更历史，不做推送。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../app/app_errors.dart';
import '../../core/link_launcher.dart';
import '../../core/tag_labels.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/app_pressable.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/motion_entrance.dart';
import '../../design_system/components/segmented_tabs.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import '../../navigation/routes.dart';
import '../community/forum_controllers.dart';
import '../community/forum_pages.dart';
import '../community/widgets/user_avatar.dart';
import '../home/home_controller.dart';
import 'forum_feed_controller.dart';

/// 订阅标签筛选：空订阅表示不过滤；任一所选标签命中即保留。
List<HomeRecentCreated> filterCreatedBySubscriptions(
  List<HomeRecentCreated> items,
  List<String> subscribedTags,
) {
  if (subscribedTags.isEmpty) return items;
  return items
      .where(
        (HomeRecentCreated item) =>
            item.tags.any((String tag) => subscribedTags.contains(tag)),
      )
      .toList(growable: false);
}

class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({super.key, this.initialTab = 0});

  /// 0 最近创建 / 1 最近编辑 / 2 最新发现 / 3 论坛动态。
  final int initialTab;

  /// 首页「更多」等入口携带的分类。
  static int tabForCategory(String? category) => switch (category) {
    'created' => 0,
    'edits' => 1,
    'found' => 2,
    'forum' => 3,
    _ => 0,
  };

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  bool _onlySubscribed = false;
  int _segment = 0;
  late int _tab = widget.initialTab.clamp(0, 3);

  @override
  void didUpdateWidget(ActivityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialTab.clamp(0, 3);
    if (next != _tab) {
      setState(() => _tab = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subscriptions =
        ref.watch(settingsProvider).value?.subscribedTags ?? const <String>[];
    final home = ref.watch(homeFeedProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const AppPageTitle('社区'),
            AppSegmentedTabs<int>(
              values: const <int>[0, 1],
              labels: const <String>['动态', '论坛'],
              selected: _segment,
              onChanged: (int value) => setState(() => _segment = value),
            ),
            if (_segment == 0) ...<Widget>[
              const _CommunityPulse(),
              _DynamicFilters(
                tab: _tab,
                showSubscribed: subscriptions.isNotEmpty,
                onlySubscribed: _onlySubscribed,
                onTabChanged: (int value) => setState(() => _tab = value),
                onToggleSubscribed: () =>
                    setState(() => _onlySubscribed = !_onlySubscribed),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: context.colors.accent,
                  onRefresh: () async {
                    await ref.read(homeFeedProvider.notifier).refresh();
                    if (_tab == 3) {
                      await ref.read(forumFeedProvider.notifier).refresh();
                    }
                  },
                  child: switch (_tab) {
                    1 => MotionEntrance(
                      key: const ValueKey<String>('activity-edits'),
                      child: _HomeTab(feed: home, builder: _editRows),
                    ),
                    2 => MotionEntrance(
                      key: const ValueKey<String>('activity-found'),
                      child: _HomeTab(feed: home, builder: _foundRows),
                    ),
                    3 => const _ForumTab(),
                    _ => MotionEntrance(
                      key: const ValueKey<String>('activity-created'),
                      child: _HomeTab(
                        feed: home,
                        builder: (HomeSnapshot snapshot) =>
                            _createdRows(snapshot),
                      ),
                    ),
                  },
                ),
              ),
            ] else
              const Expanded(
                child: ForumHomeBody(
                  padding: EdgeInsets.only(bottom: AppSpacing.xxl),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _createdRows(HomeSnapshot snapshot) {
    final subscriptions =
        ref.read(settingsProvider).value?.subscribedTags ?? const <String>[];
    final items = _onlySubscribed
        ? filterCreatedBySubscriptions(snapshot.recentCreated, subscriptions)
        : snapshot.recentCreated;
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: '没有匹配的新建记录',
        hint: '关闭标签筛选或调整订阅标签。',
      );
    }
    return ListView.builder(
      key: const PageStorageKey<String>('activity-created'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final item = items[index];
        final labels = officialTagLabels(item.tags);
        final type = const TagMapper().map(item.tags).mediaType;
        return _ActivityRow(
          title: item.title,
          meta: <String>['新建', if (labels.isNotEmpty) labels.join(' · ')].join(
            ' · ',
          ),
          leading: _EventGlyph(icon: StatusVisual.mediaTypeIcon(type)),
          onTap: () => context.push(AppRoutes.article(item.slug)),
        );
      },
    );
  }

  Widget _editRows(HomeSnapshot snapshot) {
    return ListView.builder(
      key: const PageStorageKey<String>('activity-edits'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      itemCount: snapshot.recentEdits.length,
      itemBuilder: (BuildContext context, int index) {
        final item = snapshot.recentEdits[index];
        return _ActivityRow(
          title: item.title,
          meta: <String>[
            '编辑',
            if (item.editor.name.isNotEmpty) item.editor.name,
            if (item.editedAt != null) _formatTime(item.editedAt!),
          ].join(' · '),
          leading: UserAvatar(
            user: UserReference(
              name: item.editor.name,
              userId: item.editor.userId,
              profileUrl: item.editor.profileUrl,
              avatarUrl: item.editor.avatarUrl,
              source: 'home_recent_edits',
            ),
            size: 26,
          ),
          onTap: () => context.push(AppRoutes.article(item.slug)),
        );
      },
    );
  }

  Widget _foundRows(HomeSnapshot snapshot) {
    return ListView.builder(
      key: const PageStorageKey<String>('activity-found'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      itemCount: snapshot.found.length,
      itemBuilder: (BuildContext context, int index) {
        final item = snapshot.found[index];
        final phrase = item.phrase.isEmpty ? '发现' : item.phrase;
        return _ActivityRow(
          title: item.title,
          meta: <String>[
            if (item.actors.isNotEmpty) '由 ${item.actors.join('、')} $phrase',
          ].join(' · '),
          leading: _FoundGlyph(phrase: phrase),
          trailing: item.dateLabel == null
              ? null
              : Text(
                  item.dateLabel!,
                  style: context.text.mono.copyWith(
                    fontSize: 10.5,
                    color: context.colors.inkTertiary,
                  ),
                ),
          onTap: () => context.push(AppRoutes.article(item.slug)),
        );
      },
    );
  }

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

class _DynamicFilters extends StatelessWidget {
  const _DynamicFilters({
    required this.tab,
    required this.showSubscribed,
    required this.onlySubscribed,
    required this.onTabChanged,
    required this.onToggleSubscribed,
  });

  final int tab;
  final bool showSubscribed;
  final bool onlySubscribed;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onToggleSubscribed;

  static const List<String> _labels = <String>['最近创建', '最近编辑', '最新发现', '论坛动态'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: 6,
        ),
        children: <Widget>[
          for (var index = 0; index < _labels.length; index++)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _ActivityChip(
                label: _labels[index],
                selected: tab == index,
                onTap: () => onTabChanged(index),
              ),
            ),
          if (showSubscribed && tab == 0)
            _ActivityChip(
              label: onlySubscribed ? '仅订阅' : '订阅标签',
              selected: onlySubscribed,
              icon: Icons.filter_alt_outlined,
              onTap: onToggleSubscribed,
            ),
        ],
      ),
    );
  }
}

class _ActivityChip extends StatelessWidget {
  const _ActivityChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderFull,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: selected ? colors.ink : Colors.transparent,
            border: Border.all(color: selected ? colors.ink : colors.line),
            borderRadius: AppRadius.borderFull,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? colors.paper : colors.inkSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              Text(
                label,
                style: context.text.micro.copyWith(
                  fontSize: 11.5,
                  color: selected ? colors.paper : colors.inkSecondary,
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.feed, required this.builder});

  final AsyncValue<HomeSnapshot?> feed;
  final Widget Function(HomeSnapshot snapshot) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return feed.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => isBudgetExhausted(error)
          ? EmptyState(
              icon: Icons.hourglass_disabled_outlined,
              title: '今日请求已达上限',
              hint: '已缓存的词条仍可在收藏与历史中阅读。',
              actionLabel: '网络设置',
              onAction: () => context.push(AppRoutes.settings),
            )
          : ErrorInline(
              error: error,
              onRetry: () => ref.invalidate(homeFeedProvider),
            ),
      data: (HomeSnapshot? snapshot) {
        if (snapshot == null) {
          return const EmptyState(
            icon: Icons.cloud_off,
            title: '暂时没有动态',
            hint: '联网后下拉刷新即可。',
          );
        }
        return builder(snapshot);
      },
    );
  }
}

class _ForumTab extends ConsumerWidget {
  const _ForumTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 只有切到论坛分段才发起 RSS 请求，避免进入动态页就多一次上游请求。
    final feed = ref.watch(forumFeedProvider);
    return feed.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => isBudgetExhausted(error)
          ? EmptyState(
              icon: Icons.hourglass_disabled_outlined,
              title: '今日请求已达上限',
              hint: '论坛动态需要联网，明天再试；已缓存的词条仍可阅读。',
              actionLabel: '网络设置',
              onAction: () => context.push(AppRoutes.settings),
            )
          : ErrorInline(
              error: error,
              onRetry: () => ref.invalidate(forumFeedProvider),
            ),
      data: (ForumFeedSnapshot? snapshot) {
        if (snapshot == null) {
          return const EmptyState(
            icon: Icons.forum_outlined,
            title: '论坛动态暂不可用',
            hint: '论坛内容需要联网查看。',
          );
        }
        return ListView.builder(
          key: const PageStorageKey<String>('activity-forum'),
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          itemCount: snapshot.items.length,
          itemBuilder: (BuildContext context, int index) {
            final item = snapshot.items[index];
            final author = item.author;
            return _ActivityRow(
              title: item.title,
              meta: <String>[
                '讨论',
                ?author,
                if (item.replyCount > 1) '近期 ${item.replyCount} 条',
              ].join(' · '),
              subtitle: item.summary,
              leading: author == null
                  ? const _EventGlyph(icon: Icons.forum_outlined)
                  : UserAvatar(
                      user: UserReference(
                        name: author,
                        source: 'forum_feed',
                      ),
                      size: 26,
                    ),
              trailing: item.publishedAt == null
                  ? null
                  : Text(
                      _formatTime(item.publishedAt!),
                      style: context.text.mono.copyWith(
                        fontSize: 10.5,
                        color: context.colors.inkTertiary,
                      ),
                    ),
              onTap: () {
                if (item.threadId != null) {
                  context.push(
                    AppRoutes.forumThread(
                      item.threadId!,
                      postId: item.postId,
                    ),
                  );
                  return;
                }
                final uri = Uri.tryParse(item.url);
                if (uri != null) openExternalLink(context, uri);
              },
            );
          },
        );
      },
    );
  }

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$month-$day';
  }
}

class _CommunityPulse extends ConsumerWidget {
  const _CommunityPulse();

  /// 进入动态页时读取一次论坛首页快照（内存缓存 5 分钟），
  /// 只用于展示「正在讨论」；不预取板块与主题正文。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forum = ref.watch(forumIndexProvider);
    return forum.when(
      loading: () => const SizedBox.shrink(),
      error: (Object error, StackTrace stackTrace) => const SizedBox.shrink(),
      data: (ForumIndex index) {
        final categories =
            <ForumCategory>[
                for (final group in index.groups) ...group.categories,
              ].where((ForumCategory c) => c.lastPostBy != null).toList()
              ..sort((ForumCategory a, ForumCategory b) {
                final left = a.lastPostAt;
                final right = b.lastPostAt;
                if (left == null && right == null) return 0;
                if (left == null) return 1;
                if (right == null) return -1;
                return right.compareTo(left);
              });
        if (categories.isEmpty) return const SizedBox.shrink();
        final colors = context.colors;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            0,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '正在讨论',
                      style: context.text.micro.copyWith(
                        color: colors.accent,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const Spacer(),
                    AppPressable(
                      onTap: () => context.push(AppRoutes.forum),
                      semanticLabel: '查看全部论坛板块',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              '全部板块',
                              style: context.text.micro.copyWith(
                                color: colors.inkSecondary,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 14,
                              color: colors.inkTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final category in categories.take(2))
                  _PulseRow(category: category),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PulseRow extends StatelessWidget {
  const _PulseRow({required this.category});

  final ForumCategory category;

  @override
  Widget build(BuildContext context) {
    final user = category.lastPostBy!;
    final time = category.lastPostAt;
    return AppPressable(
      onTap: () => context.push(AppRoutes.forumCategory(category.id)),
      semanticLabel: '${category.title}，${user.name} 最近回复',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: <Widget>[
            UserAvatar(user: user, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    category.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    <String>[
                      user.name,
                      if (time != null) _formatPulseTime(time),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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

  static String _formatPulseTime(DateTime time) {
    final local = time.toLocal();
    return '${local.month}月${local.day}日 '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

class _FoundGlyph extends StatelessWidget {
  const _FoundGlyph({required this.phrase});

  final String phrase;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (IconData icon, Color color) = switch (phrase) {
      final String value when value.contains('部分') => (
        Icons.contrast,
        colors.warning,
      ),
      final String value when value.contains('来源') => (
        Icons.link,
        colors.info,
      ),
      final String value when value.contains('线索') => (
        Icons.search,
        colors.warning,
      ),
      final String value when value.contains('不存在') => (
        Icons.block,
        colors.unknown,
      ),
      _ => (Icons.check_circle_outline, colors.success),
    };
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 15, color: color),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.title,
    required this.meta,
    required this.onTap,
    this.leading,
    this.trailing,
    this.subtitle = '',
  });

  final String title;
  final String meta;
  final VoidCallback onTap;
  final String subtitle;

  /// 事件类型图示；没有头像的动态使用它建立视觉节奏。
  final Widget? leading;

  /// 右侧日期等次要信息，形成可扫读的时间列。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: title,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.row,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: context.text.bodySmall.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (meta.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      meta,
                      style: context.text.micro.copyWith(
                        color: context.colors.inkTertiary,
                      ),
                    ),
                  ],
                  if (subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.micro.copyWith(
                        color: context.colors.inkSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: AppSpacing.sm),
              Padding(padding: const EdgeInsets.only(top: 3), child: trailing!),
            ],
          ],
        ),
      ),
    );
  }
}

class _EventGlyph extends StatelessWidget {
  const _EventGlyph({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: 15,
        color: colors.inkSecondary,
      ),
    );
  }
}
