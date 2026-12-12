/// 收藏 / 历史 / 已缓存（P4-05）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/article_row.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import '../../navigation/routes.dart';
import '../article/article_controller.dart';
import 'library_controller.dart';

class BookmarksPage extends ConsumerStatefulWidget {
  const BookmarksPage({super.key, this.initialTab = 0});

  /// 0 收藏 / 1 历史 / 2 已缓存。
  final int initialTab;

  static int tabForName(String? name) => switch (name) {
    'history' => 1,
    'cached' => 2,
    _ => 0,
  };

  @override
  ConsumerState<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends ConsumerState<BookmarksPage> {
  late int _tab = widget.initialTab.clamp(0, 2);

  @override
  void didUpdateWidget(BookmarksPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialTab.clamp(0, 2);
    if (next != _tab) {
      setState(() => _tab = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('收藏与历史')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.sm,
            ),
            child: SegmentedButton<int>(
              segments: const <ButtonSegment<int>>[
                ButtonSegment<int>(value: 0, label: Text('收藏')),
                ButtonSegment<int>(value: 1, label: Text('历史')),
                ButtonSegment<int>(value: 2, label: Text('已缓存')),
              ],
              selected: <int>{_tab},
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              onSelectionChanged: (Set<int> value) =>
                  setState(() => _tab = value.first),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              1 => const _HistoryTab(),
              2 => const _CachedTab(),
              _ => const _BookmarksTab(),
            },
          ),
        ],
      ),
    );
  }
}

class _BookmarksTab extends ConsumerWidget {
  const _BookmarksTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(bookmarksProvider);
    return bookmarks.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => ErrorInline(
        error: error,
        onRetry: () => ref.invalidate(bookmarksProvider),
      ),
      data: (List<BookmarkView> items) {
        if (items.isEmpty) {
          return EmptyState(
            icon: Icons.star_border,
            title: '还没有收藏',
            hint: '在词条页点右上角的星标即可收藏。',
            actionLabel: '去探索',
            onAction: () => context.go(AppRoutes.explore),
          );
        }
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (BuildContext context, int index) {
            final item = items[index];
            final entry = item.entry;
            final title = entry?.title ?? item.bookmark.titleAtSave;
            final slug = entry?.slug ?? item.bookmark.slugAtSave;
            final restricted = entry?.tier.isBlocked ?? false;
            return ArticleRow(
              title: title,
              status: entry?.primaryStatus ?? MediaStatus.unknown,
              mediaType: entry?.mediaType ?? MediaType.unknown,
              tags: entry?.tags ?? const <String>[],
              extraBadges: restricted
                  ? <StatusVisual>[
                      StatusVisual(
                        label: '受限内容',
                        icon: Icons.shield_outlined,
                        color: context.colors.danger,
                      ),
                    ]
                  : const <StatusVisual>[],
              onTap: () => context.push(AppRoutes.article(slug)),
              trailing: IconButton(
                tooltip: '取消收藏',
                icon: Icon(Icons.star, size: 20, color: context.colors.accent),
                onPressed: () async {
                  try {
                    await ref.read(bookmarksProvider.notifier).toggle(slug);
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(userMessageFor(error))),
                    );
                  }
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    return history.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => ErrorInline(
        error: error,
        onRetry: () => ref.invalidate(historyProvider),
      ),
      data: (List<HistoryView> items) {
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.history,
            title: '还没有阅读记录',
            hint: '打开过的词条会按时间出现在这里。',
          );
        }
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (BuildContext context, int index) =>
              Divider(height: 1, color: context.colors.line),
          itemBuilder: (BuildContext context, int index) {
            final item = items[index];
            final indexEntry = item.index;
            final title = indexEntry?.title ?? '这个词条暂时不可用';
            final slug = indexEntry?.slug;
            if (slug == null) return const SizedBox.shrink();
            return ListTile(
              title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                _formatTime(item.entry.lastReadAt),
                style: context.text.micro.copyWith(
                  color: context.colors.inkTertiary,
                ),
              ),
              onTap: () => context.push(AppRoutes.article(slug)),
            );
          },
        );
      },
    );
  }

  static String _formatTime(DateTime? time) {
    if (time == null) return '阅读时间未知';
    final local = time.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}

class _CachedTab extends ConsumerWidget {
  const _CachedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cached = ref.watch(cachedArticlesProvider);
    return cached.when(
      loading: () => const SkeletonRows(rows: 3),
      error: (Object error, StackTrace stackTrace) => ErrorInline(
        error: error,
        onRetry: () => ref.invalidate(cachedArticlesProvider),
      ),
      data: (List<ArticleIndexEntry> items) {
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.download_outlined,
            title: '还没有离线词条',
            hint: '打开过的词条会自动保存在这里。',
          );
        }
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (BuildContext context, int index) {
            final entry = items[index];
            return ArticleRow(
              title: entry.title,
              status: entry.primaryStatus,
              mediaType: entry.mediaType,
              tags: entry.tags,
              onTap: () => context.push(AppRoutes.article(entry.slug)),
            );
          },
        );
      },
    );
  }
}
