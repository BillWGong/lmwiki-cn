/// 探索：真实词条搜索（标题、标签、已缓存正文）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/article_row.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/search_field.dart';
import '../../design_system/components/states.dart';
import '../../navigation/routes.dart';
import 'search_controller.dart';

class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key, this.initialQuery, this.initialFocus = false});

  final String? initialQuery;
  final bool initialFocus;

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
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const AppPageTitle('探索'),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.page,
              ),
              child: AppSearchField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: widget.initialFocus,
                onChanged: (String value) =>
                    ref.read(searchProvider.notifier).onQueryChanged(value),
                onSubmitted: (String value) =>
                    ref.read(searchProvider.notifier).submit(value),
                onClear: () => ref.read(searchProvider.notifier).clearQuery(),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            const _QuickFilters(),
            Expanded(
              child: !hasIndex
                  ? EmptyState(
                      icon: Icons.sync_disabled,
                      title: '同步后即可搜索',
                      hint: '同步一次词条目录后，就能按标题与标签查找词条。',
                      actionLabel: '回到首页',
                      onAction: () => context.go(AppRoutes.home),
                    )
                  : search.when(
                      loading: () => const SkeletonRows(rows: 3),
                      error: (Object error, StackTrace stackTrace) =>
                          ErrorInline(error: error),
                      data: (SearchState state) => _Results(
                        state: state,
                        onRetry: () => ref
                            .read(searchProvider.notifier)
                            .submit(state.query),
                        onOpen: (SearchHit hit) =>
                            context.push(AppRoutes.article(hit.slug)),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickFilters extends ConsumerWidget {
  const _QuickFilters();

  static const List<String> tags = <String>['丢失', '部分发现', '音频', '游戏'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(searchProvider).value?.tags ?? const <String>[];
    final unselectedQuick = tags.where((String tag) => !selected.contains(tag));
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.xs,
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: _FilterChip(
              label: '更多筛选',
              selected: false,
              onTap: () async {
                final picked = await showModalBottomSheet<List<String>>(
                  context: context,
                  isScrollControlled: true,
                  sheetAnimationStyle: AnimationStyle(
                    duration: AppMotion.resolve(context, AppMotion.drawer),
                    reverseDuration: AppMotion.resolve(context, AppMotion.fast),
                  ),
                  builder: (_) => _MoreFiltersSheet(selected: selected),
                );
                if (picked != null) {
                  ref.read(searchProvider.notifier).setTags(picked);
                }
              },
            ),
          ),
          for (final tag in selected)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _FilterChip(
                label: tag,
                selected: true,
                onTap: () => ref.read(searchProvider.notifier).toggleTag(tag),
              ),
            ),
          if (selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _FilterChip(
                label: '清除筛选',
                selected: false,
                onTap: () => ref.read(searchProvider.notifier).clearTags(),
              ),
            ),
          for (final tag in unselectedQuick)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _FilterChip(
                label: tag,
                selected: false,
                onTap: () => ref.read(searchProvider.notifier).toggleTag(tag),
              ),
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
      child: SizedBox(
        height: 36,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.borderM,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: AppRadius.borderM,
              border: Border.all(color: selected ? colors.ink : colors.line),
              color: selected ? colors.ink : Colors.transparent,
            ),
            child: Text(
              label,
              style: context.text.caption.copyWith(
                color: selected ? colors.paper : colors.inkSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreFiltersSheet extends StatefulWidget {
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
    '页面状态': <String>['起草中', '需更新', '需改进', '缺少来源', '待处理'],
  };

  @override
  State<_MoreFiltersSheet> createState() => _MoreFiltersSheetState();
}

class _MoreFiltersSheetState extends State<_MoreFiltersSheet> {
  late final Set<String> _selected = <String>{...widget.selected};

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('筛选标签', style: context.text.heading),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '同一类可多选；不同类之间需要同时满足。',
              style: context.text.caption.copyWith(
                color: context.colors.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final entry
                        in _MoreFiltersSheet.groups.entries) ...<Widget>[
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
                              selected: _selected.contains(tag),
                              onTap: () => setState(() {
                                if (!_selected.remove(tag)) {
                                  _selected.add(tag);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (_selected.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(_selected.clear),
                    child: const Text('清除'),
                  ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop(_selected.toList()),
                  child: const Text('完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.state,
    required this.onOpen,
    required this.onRetry,
  });

  final SearchState state;
  final ValueChanged<SearchHit> onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.error != null) {
      return ErrorInline(error: state.error!, onRetry: onRetry);
    }
    if (state.isEmptyQuery && state.tags.isEmpty) {
      return const EmptyState(
        icon: Icons.search,
        title: '搜索词条',
        hint: '输入标题、标签或正文关键词。',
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
        hint: state.tags.isEmpty ? '试试更短的标题词，或换一个标签。' : '当前筛选下没有结果，可以取消标签再试。',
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
                  '找到 ${results.hits.length} 条',
                  style: context.text.caption.copyWith(
                    color: context.colors.inkTertiary,
                  ),
                ),
                if (results.truncated) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '仅显示前 ${results.hits.length} 条',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
                if (results.bodyScopeOnly) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '正文搜索仅覆盖已读过的词条。',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
                if (results.broadQuery) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '结果较多，可以多输入几个字。',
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
        final snippet = hit.snippet?.trim();
        return ArticleRow(
          title: hit.title,
          status: mapping.primaryStatus,
          mediaType: mapping.mediaType,
          tags: hit.tags,
          // 正文开头往往复述标题，重复的摘要不展示。
          snippet: snippet == null ||
                  snippet.isEmpty ||
                  hit.title.contains(snippet) ||
                  snippet.contains(hit.title)
              ? null
              : snippet,
          onTap: () => onOpen(hit),
          trailing: hit.layer == SearchLayer.bodyFts
              ? const TagBadge(label: '正文匹配')
              : null,
        );
      },
    );
  }
}
