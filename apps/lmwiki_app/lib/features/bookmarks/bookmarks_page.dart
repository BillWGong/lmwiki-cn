/// 收藏：真实收藏记录，受限词条不展示。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/components/article_row.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import '../article/article_controller.dart';

class BookmarksPage extends ConsumerWidget {
  const BookmarksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(bookmarksProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('收藏')),
      body: bookmarks.when(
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
              return ArticleRow(
                title: title,
                status: entry?.primaryStatus ?? MediaStatus.unknown,
                mediaType: entry?.mediaType ?? MediaType.unknown,
                tags: entry?.tags ?? const <String>[],
                onTap: () => context.push(AppRoutes.article(slug)),
                trailing: IconButton(
                  tooltip: '取消收藏',
                  icon: Icon(
                    Icons.star,
                    size: 20,
                    color: context.colors.accent,
                  ),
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
      ),
    );
  }
}
