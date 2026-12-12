/// 探索：真实词条搜索（标题、标签、已缓存正文）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/article_row.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/search_field.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import 'search_controller.dart';

class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialQuery ?? '',
  );
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery;
    if (initial != null && initial.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(searchProvider.notifier).submit(initial);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(searchProvider);
    final status = ref.watch(syncStatusProvider).value;
    final hasIndex = status?.hasIndex ?? false;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.page,
        title: AppSearchField(
          controller: _controller,
          focusNode: _focusNode,
          onChanged: (String value) =>
              ref.read(searchProvider.notifier).onQueryChanged(value),
          onSubmitted: (String value) =>
              ref.read(searchProvider.notifier).submit(value),
          onClear: () => ref.read(searchProvider.notifier).clear(),
        ),
      ),
      body: Column(
        children: <Widget>[
          const _QuickFilters(),
          Expanded(
            child: !hasIndex
                ? EmptyState(
                    icon: Icons.sync_disabled,
                    title: '搜索需要先建立本地索引',
                    hint: '回到首页完成一次同步后即可搜索全部词条标题与标签。',
                    actionLabel: '回到首页',
                    onAction: () => context.go(AppRoutes.home),
                  )
                : search.when(
                    loading: () => const SkeletonRows(rows: 3),
                    error: (Object error, StackTrace stackTrace) =>
                        ErrorInline(error: error),
                    data: (SearchState state) => _Results(
                      state: state,
                      onOpen: (SearchHit hit) =>
                          context.push(AppRoutes.article(hit.slug)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _QuickFilters extends ConsumerWidget {
  const _QuickFilters();

  static const List<String> tags = <String>['丢失', '部分发现', '音频', '游戏'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(searchProvider).value;
    final selected = state?.tags ?? const <String>[];
    return Container(
      height: 44,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colors.line)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.sm,
        ),
        children: <Widget>[
          for (final tag in tags)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _FilterChip(
                label: tag,
                selected: selected.contains(tag),
                onTap: () => ref.read(searchProvider.notifier).toggleTag(tag),
              ),
            ),
          _FilterChip(
            label: '更多筛选',
            selected: false,
            onTap: () async {
              final picked = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _MoreFiltersSheet(selected: selected),
              );
              if (picked != null) {
                ref.read(searchProvider.notifier).toggleTag(picked);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: '筛选 $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderS,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.borderS,
            border: Border.all(color: selected ? colors.accent : colors.line),
            color: selected ? colors.accentSoft : Colors.transparent,
          ),
          child: Text(
            label,
            style: context.text.caption.copyWith(
              color: selected ? colors.accent : colors.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreFiltersSheet extends StatelessWidget {
  const _MoreFiltersSheet({required this.selected});

  final List<String> selected;

  static const Map<String, List<String>> groups = <String, List<String>>{
    '寻回状态': <String>['丢失', '部分发现', '发现', '存在性待定', '不存在'],
    '媒体类型': <String>[
      '音频',
      '动画',
      '电影',
      '剧集',
      '视频',
      '漫画',
      '图像',
      '游戏',
      '应用',
      '文本',
    ],
    '维护标记': <String>['起草中', '需更新', '需改进', '缺少来源', '待处理'],
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('按标签筛选', style: context.text.heading),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final entry in groups.entries) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        entry.key,
                        style: context.text.caption.copyWith(
                          color: context.colors.inkTertiary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: <Widget>[
                          for (final tag in entry.value)
                            _FilterChip(
                              label: tag,
                              selected: selected.contains(tag),
                              onTap: () => Navigator.of(context).pop(tag),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.state, required this.onOpen});

  final SearchState state;
  final ValueChanged<SearchHit> onOpen;

  @override
  Widget build(BuildContext context) {
    if (state.error != null) {
      return ErrorInline(error: state.error!);
    }
    if (state.isEmptyQuery) {
      return const EmptyState(
        icon: Icons.search,
        title: '搜索全部词条',
        hint: '输入标题或标签；已缓存的词条也会匹配正文。',
      );
    }
    if (state.loading && state.results == null) {
      return const SkeletonRows(rows: 3);
    }
    final results = state.results;
    if (results == null) return const SizedBox.shrink();
    if (results.hits.isEmpty) {
      return EmptyState(
        icon: Icons.search_off,
        title: '没有匹配的词条',
        hint: state.tags.isEmpty
            ? '试试标题里的两个字，或换成站内使用的标签。'
            : '当前标签筛选下没有结果，可以取消标签再试。',
      );
    }
    return ListView.builder(
      itemCount: results.hits.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '找到 ${results.hits.length} 条'
                  '${results.truncated ? '（仅显示前 ${results.hits.length} 条）' : ''}',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
                if (results.bodyScopeOnly) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '匹配包含已缓存正文；未缓存的词条只匹配标题与标签。',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
                if (results.broadQuery) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '结果较多，输入更多字词可以更精确。',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
              ],
            ),
          );
        }
        final hit = results.hits[index - 1];
        final mapping = const TagMapper().map(hit.tags);
        return ArticleRow(
          title: hit.title,
          status: mapping.primaryStatus,
          mediaType: mapping.mediaType,
          tags: hit.tags,
          snippet: hit.snippet,
          onTap: () => onOpen(hit),
          trailing: hit.layer == SearchLayer.bodyFts
              ? const TagBadge(label: '正文命中')
              : null,
        );
      },
    );
  }
}
