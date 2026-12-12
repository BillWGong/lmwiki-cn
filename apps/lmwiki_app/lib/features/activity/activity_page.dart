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
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/segmented_tabs.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import '../community/forum_pages.dart';
import '../community/widgets/user_mention.dart';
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
                  onRefresh: () async {
                    await ref.read(homeFeedProvider.notifier).refresh();
                    if (_tab == 3) {
                      await ref.read(forumFeedProvider.notifier).refresh();
                    }
                  },
                  child: switch (_tab) {
                    1 => _HomeTab(feed: home, builder: _editRows),
                    2 => _HomeTab(feed: home, builder: _foundRows),
                    3 => const _ForumTab(),
                    _ => _HomeTab(
                      feed: home,
                      builder: (HomeSnapshot snapshot) =>
                          _createdRows(snapshot),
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
        return _ActivityRow(
          title: item.title,
          meta: item.tags.take(3).join(' · '),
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
          meta: item.editedAt == null ? '' : _formatTime(item.editedAt!),
          footer: UserMention(
            user: UserReference(
              name: item.editor.name,
              userId: item.editor.userId,
              profileUrl: item.editor.profileUrl,
              avatarUrl: item.editor.avatarUrl,
              source: 'home_recent_edits',
            ),
            avatarSize: 18,
            style: context.text.micro,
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
            if (item.dateLabel != null) item.dateLabel!,
            if (item.actors.isNotEmpty) '由 ${item.actors.join('、')} $phrase',
          ].join(' · '),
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
      height: 42,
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
          height: 30,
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
          ? const EmptyState(
              icon: Icons.hourglass_disabled_outlined,
              title: '今日请求已达上限',
              hint: '已缓存的词条仍可在收藏与历史中阅读。',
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
          ? const EmptyState(
              icon: Icons.hourglass_disabled_outlined,
              title: '今日请求已达上限',
              hint: '论坛动态需要联网，明天再试；已缓存的词条仍可阅读。',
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
            return _ActivityRow(
              title: item.title,
              meta: <String>[
                if (item.publishedAt != null) _formatTime(item.publishedAt!),
                if (item.author != null) item.author!,
              ].join(' · '),
              onTap: () {
                final uri = Uri.tryParse(item.url);
                final threadId = uri == null
                    ? null
                    : CommunityUrls.parseThreadPath(uri.path);
                if (threadId != null) {
                  context.push(AppRoutes.forumThread(threadId));
                  return;
                }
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

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.title,
    required this.meta,
    required this.onTap,
    this.footer,
  });

  final String title;
  final String meta;
  final VoidCallback onTap;

  /// 作者等可点击的身份信息，放在标题下方。
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.row,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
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
                  if (footer != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    footer!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
