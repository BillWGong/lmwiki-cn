/// 动态：最近创建 / 最近编辑 / 最新发现 / 论坛动态（P4-06、P4-13）。
///
/// 数据全部来自公开页面；不伪造状态变更历史，不做推送。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/link_launcher.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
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
      appBar: AppBar(
        title: const Text('动态'),
        actions: <Widget>[
          if (subscriptions.isNotEmpty && _tab == 0)
            IconButton(
              tooltip: _onlySubscribed ? '显示全部' : '仅看订阅标签',
              icon: Icon(
                _onlySubscribed ? Icons.filter_alt : Icons.filter_alt_outlined,
              ),
              onPressed: () =>
                  setState(() => _onlySubscribed = !_onlySubscribed),
            ),
          if (_tab == 3)
            TextButton(
              onPressed: () => context.push(AppRoutes.forum),
              child: const Text('浏览论坛'),
            ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.xs,
            ),
            child: SegmentedButton<int>(
              segments: const <ButtonSegment<int>>[
                ButtonSegment<int>(value: 0, label: Text('最近创建')),
                ButtonSegment<int>(value: 1, label: Text('最近编辑')),
                ButtonSegment<int>(value: 2, label: Text('最新发现')),
                ButtonSegment<int>(value: 3, label: Text('论坛动态')),
              ],
              selected: <int>{_tab},
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              onSelectionChanged: (Set<int> value) =>
                  setState(() => _tab = value.first),
            ),
          ),
          if (_tab != 3)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                AppSpacing.xs,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '本站暂不提供状态变化记录。',
                  style: context.text.micro.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
              ),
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
                  builder: (HomeSnapshot snapshot) => _createdRows(snapshot),
                ),
              },
            ),
          ),
        ],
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

class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.feed, required this.builder});

  final AsyncValue<HomeSnapshot?> feed;
  final Widget Function(HomeSnapshot snapshot) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return feed.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => ErrorInline(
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
      error: (Object error, StackTrace stackTrace) => ErrorInline(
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
          vertical: AppSpacing.md,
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
                    style: context.text.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
