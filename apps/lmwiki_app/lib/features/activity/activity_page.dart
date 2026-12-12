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
import '../home/home_controller.dart';
import 'forum_feed_controller.dart';

class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({super.key});

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  bool _onlySubscribed = false;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final subscriptions =
        ref.watch(settingsProvider).value?.subscribedTags ??
        const <String>[];
    final home = ref.watch(homeFeedProvider);
    final forum = ref.watch(forumFeedProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('动态'),
        actions: <Widget>[
          if (subscriptions.isNotEmpty)
            IconButton(
              tooltip: _onlySubscribed ? '显示全部' : '仅看订阅标签',
              icon: Icon(
                _onlySubscribed ? Icons.filter_alt : Icons.filter_alt_outlined,
              ),
              onPressed: () =>
                  setState(() => _onlySubscribed = !_onlySubscribed),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<int>(
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 0, label: Text('最近创建')),
                  ButtonSegment<int>(value: 1, label: Text('最近编辑')),
                  ButtonSegment<int>(value: 2, label: Text('最新发现')),
                  ButtonSegment<int>(value: 3, label: Text('论坛动态')),
                ],
                selected: <int>{_tab},
                showSelectedIcon: false,
                onSelectionChanged: (Set<int> value) =>
                    setState(() => _tab = value.first),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await ref.read(homeFeedProvider.notifier).refresh();
                await ref.read(forumFeedProvider.notifier).refresh();
              },
              child: switch (_tab) {
                1 => _HomeTab(feed: home, builder: _editRows),
                2 => _HomeTab(feed: home, builder: _foundRows),
                3 => _ForumTab(feed: forum),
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
    var items = snapshot.recentCreated;
    if (_onlySubscribed) {
      final subscriptions =
          ref.read(settingsProvider).value?.subscribedTags ??
          const <String>[];
      items = items
          .where((HomeRecentCreated item) => item.tags.any(subscriptions.contains))
          .toList(growable: false);
    }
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
          meta: <String>[
            if (item.editedAt != null) _formatTime(item.editedAt!),
            item.editor.name,
          ].join(' · '),
          leading: _Avatar(initial: _initialOf(item.editor.name)),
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
        return _ActivityRow(
          title: item.title,
          meta: <String>[
            if (item.dateLabel != null) item.dateLabel!,
            if (item.actors.isNotEmpty) '由 ${item.actors.join('、')}',
            if (item.phrase.isNotEmpty) item.phrase,
          ].join(' · '),
          onTap: () => context.push(AppRoutes.article(item.slug)),
        );
      },
    );
  }

  static String _initialOf(String name) =>
      name.isEmpty ? '?' : String.fromCharCode(name.runes.first);

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.feed, required this.builder});

  final AsyncValue<HomeSnapshot?> feed;
  final Widget Function(HomeSnapshot snapshot) builder;

  @override
  Widget build(BuildContext context) {
    return feed.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => ErrorInline(error: error),
      data: (HomeSnapshot? snapshot) {
        if (snapshot == null) {
          return const EmptyState(
            icon: Icons.cloud_off,
            title: '暂时没有动态',
            hint: '联网后下拉刷新，或先在首页完成一次同步。',
          );
        }
        return builder(snapshot);
      },
    );
  }
}

class _ForumTab extends StatelessWidget {
  const _ForumTab({required this.feed});

  final AsyncValue<ForumFeedSnapshot?> feed;

  @override
  Widget build(BuildContext context) {
    return feed.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => ErrorInline(error: error),
      data: (ForumFeedSnapshot? snapshot) {
        if (snapshot == null) {
          return const EmptyState(
            icon: Icons.forum_outlined,
            title: '论坛动态暂不可用',
            hint: '论坛只在联网时读取，不做离线缓存。',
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
    this.leading,
  });

  final String title;
  final String meta;
  final VoidCallback onTap;
  final Widget? leading;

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
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: AppSpacing.sm),
            ],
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 14,
      backgroundColor: context.colors.surfaceAlt,
      child: Text(
        initial,
        style: context.text.micro.copyWith(color: context.colors.inkSecondary),
      ),
    );
  }
}
