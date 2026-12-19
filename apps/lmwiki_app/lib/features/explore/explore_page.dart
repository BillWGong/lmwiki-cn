/// 探索：真实词条搜索（标题、标签、已缓存正文）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';
import '../../core/app_settings.dart';
import '../../core/sync_status.dart';
import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../design_system/app_spacing.dart';
import '../../design_system/app_typography.dart';
import '../../design_system/components/article_row.dart';
import '../../design_system/components/badges.dart';
import '../../design_system/components/app_pressable.dart';
import '../../design_system/components/foundation.dart';
import '../../design_system/components/search_field.dart';
import '../../design_system/components/states.dart';
import '../../design_system/status_visual.dart';
import '../../navigation/routes.dart';
import 'browse_controller.dart';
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
  BrowseRequest? _browse;

  /// 已经为哪个查询做过一次后台索引刷新，避免失败后无限重试。
  String? _autoRefreshKey;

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

  void _submit(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    setState(() => _browse = null);
    ref.read(settingsProvider.notifier).recordSearch(trimmed);
    ref.read(searchProvider.notifier).submit(trimmed);
  }

  /// 更新词条目录后自动重跑当前查询，避免用户停留在旧索引的零结果上。
  Future<void> _refreshIndexAndSearch() async {
    await ref.read(syncStatusProvider.notifier).syncNow(incremental: false);
    if (!mounted) return;
    final state = ref.read(searchProvider).value;
    if (state == null) return;
    if (state.query.trim().isEmpty && state.tags.isEmpty) return;
    ref.read(searchProvider.notifier).submit(state.query);
  }

  /// 索引过期且当前查询零结果：后台刷新一次目录，完成后自动重搜。
  void _maybeAutoRefresh(SearchState state, SyncStatus? status) {
    final results = state.results;
    if (results == null || results.hits.isNotEmpty || !results.indexStale) {
      return;
    }
    if (status == null || status.busy) return;
    final key = '${state.query}\u0000${state.tags.join('\u0000')}';
    if (_autoRefreshKey == key) return;
    _autoRefreshKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_refreshIndexAndSearch());
    });
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(searchProvider);
    final status = ref.watch(syncStatusProvider).value;
    final hasIndex = status?.hasIndex ?? false;
    final searchValue = search.value;
    if (searchValue != null) _maybeAutoRefresh(searchValue, status);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const AppPageTitle('探索'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppSearchField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: widget.initialFocus,
                onChanged: (String value) {
                  setState(() => _browse = null);
                  ref.read(searchProvider.notifier).onQueryChanged(value);
                },
                onSubmitted: _submit,
                onClear: () {
                  setState(() => _browse = null);
                  ref.read(searchProvider.notifier).clearQuery();
                },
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
                  : _browse != null
                  ? _BrowseResults(
                      request: _browse!,
                      onClear: () => setState(() => _browse = null),
                    )
                  : search.when(
                      loading: () => const SkeletonRows(rows: 3),
                      error: (Object error, StackTrace stackTrace) =>
                          ErrorInline(error: error),
                      data: (SearchState state) =>
                          state.isEmptyQuery && state.tags.isEmpty
                          ? _BrowseHome(
                              onSearch: _submit,
                              onBrowse: (BrowseRequest request) =>
                                  setState(() => _browse = request),
                            )
                          : _Results(
                              state: state,
                              refreshing: status?.busy ?? false,
                              onRefreshIndex: () =>
                                  unawaited(_refreshIndexAndSearch()),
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
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: 6,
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
        height: 32,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.borderFull,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              borderRadius: AppRadius.borderFull,
              border: Border.all(color: selected ? colors.ink : colors.line),
              color: selected ? colors.ink : Colors.transparent,
            ),
            child: Text(
              label,
              style: context.text.micro.copyWith(
                fontSize: 11.5,
                color: selected ? colors.paper : colors.inkSecondary,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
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

class _BrowseHome extends ConsumerWidget {
  const _BrowseHome({required this.onSearch, required this.onBrowse});

  final ValueChanged<String> onSearch;
  final ValueChanged<BrowseRequest> onBrowse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final facets = ref.watch(browseFacetsProvider);
    final recent = settings.recentSearches;
    final subscribed = settings.subscribedTags;
    return ListView(
      key: const PageStorageKey<String>('explore-browse'),
      padding: const EdgeInsets.only(
        top: AppSpacing.sm,
        bottom: AppSpacing.xxl,
      ),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: const _RandomArchiveCard(),
        ),
        if (recent.isNotEmpty) ...<Widget>[
          _BrowseSectionHeader(
            title: '最近搜索',
            trailing: TextButton(
              onPressed: () =>
                  ref.read(settingsProvider.notifier).clearRecentSearches(),
              child: const Text('清除'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final query in recent)
                  _BrowseChip(
                    key: ValueKey<String>('browse-recent-$query'),
                    label: query,
                    icon: Icons.history,
                    onTap: () => onSearch(query),
                  ),
              ],
            ),
          ),
        ],
        if (subscribed.isNotEmpty) ...<Widget>[
          const _BrowseSectionHeader(title: '已订阅标签'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final tag in subscribed)
                  _BrowseChip(
                    key: ValueKey<String>('browse-subscribed-$tag'),
                    label: tag,
                    icon: Icons.bookmark_border,
                    onTap: () =>
                        onBrowse((mediaType: null, status: null, tag: tag)),
                  ),
              ],
            ),
          ),
        ],
        facets.when(
          loading: () => const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xl),
            child: SkeletonRows(rows: 2),
          ),
          error: (Object error, StackTrace stackTrace) =>
              const SizedBox.shrink(),
          data: (BrowseFacets value) {
            if (value.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (value.mediaTypeCounts.isNotEmpty) ...<Widget>[
                  const _BrowseSectionHeader(title: '按媒体类型'),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: AppSpacing.sm,
                      crossAxisSpacing: AppSpacing.sm,
                      childAspectRatio: 3.1,
                      children: <Widget>[
                        for (final type in MediaType.values)
                          if (type != MediaType.unknown &&
                              (value.mediaTypeCounts[type] ?? 0) > 0)
                            _MediaTile(
                              key: ValueKey<String>(
                                'browse-media-${type.wire}',
                              ),
                              label: type.label,
                              count: value.mediaTypeCounts[type] ?? 0,
                              icon: StatusVisual.mediaTypeIcon(type),
                              onTap: () => onBrowse((
                                mediaType: type,
                                status: null,
                                tag: null,
                              )),
                            ),
                      ],
                    ),
                  ),
                ],
                if (value.statusCounts.isNotEmpty) ...<Widget>[
                  const _BrowseSectionHeader(title: '按发现状态'),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: <Widget>[
                        for (final status in MediaStatus.values)
                          if (status != MediaStatus.unknown &&
                              (value.statusCounts[status] ?? 0) > 0)
                            _BrowseChip(
                              key: ValueKey<String>(
                                'browse-status-${status.wire}',
                              ),
                              label:
                                  StatusVisual.ofMediaStatus(
                                    status,
                                    context.colors,
                                  )?.label ??
                                  '未知',
                              count: value.statusCounts[status],
                              icon: StatusVisual.ofMediaStatus(
                                status,
                                context.colors,
                              )?.icon,
                              onTap: () => onBrowse((
                                mediaType: null,
                                status: status,
                                tag: null,
                              )),
                            ),
                      ],
                    ),
                  ),
                ],
                if (value.decadeTags.isNotEmpty) ...<Widget>[
                  const _BrowseSectionHeader(title: '按年代标签'),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                    ),
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: <Widget>[
                        for (final entry in value.decadeTags.entries)
                          _BrowseChip(
                            key: ValueKey<String>('browse-decade-${entry.key}'),
                            label: entry.key,
                            count: entry.value,
                            icon: Icons.calendar_month_outlined,
                            onTap: () => onBrowse((
                              mediaType: null,
                              status: null,
                              tag: entry.key,
                            )),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _BrowseSectionHeader extends StatelessWidget {
  const _BrowseSectionHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.xl,
        AppSpacing.page,
        AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: context.text.micro.copyWith(
                color: context.colors.inkSecondary,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.8,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 媒体类型入口：双列网格，图标、名称与真实数量。
class _MediaTile extends StatelessWidget {
  const _MediaTile({
    super.key,
    required this.label,
    required this.count,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: '$label，$count 个词条',
      excludeSemantics: true,
      child: AppPressable(
        onTap: onTap,
        borderRadius: AppRadius.borderM,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border.all(color: colors.line),
            borderRadius: AppRadius.borderM,
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 18, color: colors.inkSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: context.text.micro.copyWith(color: colors.inkTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrowseChip extends StatelessWidget {
  const _BrowseChip({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.count,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: count == null ? label : '$label，$count 条',
      excludeSemantics: true,
      child: AppPressable(
        onTap: onTap,
        borderRadius: AppRadius.borderFull,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: AppRadius.borderFull,
            border: Border.all(color: colors.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 14, color: colors.inkSecondary),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: context.text.micro.copyWith(
                  fontSize: 11.5,
                  color: colors.inkSecondary,
                ),
              ),
              if (count != null) ...<Widget>[
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: context.text.mono.copyWith(
                    fontSize: 10,
                    color: colors.inkTertiary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RandomArchiveCard extends ConsumerWidget {
  const _RandomArchiveCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return AppPressable(
      semanticLabel: '随机档案，从本机词条中随机打开一篇',
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final repository = await ref.read(repositoryProvider.future);
        final entry = repository.randomArticle();
        if (entry == null || !context.mounted) return;
        context.push(AppRoutes.article(entry.slug));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.shuffle, size: 18, color: colors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '随机档案',
                    style: context.text.display.copyWith(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '从本机词条里随便翻一页',
                    style: context.text.micro.copyWith(
                      color: colors.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_outward, size: 17, color: colors.inkTertiary),
          ],
        ),
      ),
    );
  }
}

class _BrowseResults extends ConsumerWidget {
  const _BrowseResults({required this.request, required this.onClear});

  final BrowseRequest request;
  final VoidCallback onClear;

  String get _label {
    final type = request.mediaType;
    if (type != null) return '媒体 · ${type.label}';
    final status = request.status;
    if (status != null) {
      final visual = StatusVisual.ofMediaStatus(status, AppColors.light);
      return '状态 · ${visual?.label ?? '未知'}';
    }
    return '标签 · ${request.tag}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(browseResultsProvider(request));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.sm,
            AppSpacing.page,
            0,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _label,
                  style: context.text.subheading.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              TextButton(onPressed: onClear, child: const Text('清除')),
            ],
          ),
        ),
        Expanded(
          child: results.when(
            loading: () => const SkeletonRows(rows: 3),
            error: (Object error, StackTrace stackTrace) => ErrorInline(
              error: error,
              onRetry: () => ref.invalidate(browseResultsProvider(request)),
            ),
            data: (List<ArticleIndexEntry> entries) {
              if (entries.isEmpty) {
                return const EmptyState(
                  icon: Icons.category_outlined,
                  title: '这个分类下暂时没有词条',
                  hint: '可以切换分类，或直接搜索标题与标签。',
                );
              }
              return ListView.builder(
                key: PageStorageKey<String>('explore-browse-$_label'),
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                itemCount: entries.length + 1,
                itemBuilder: (BuildContext context, int index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.page,
                        AppSpacing.xs,
                        AppSpacing.page,
                        AppSpacing.sm,
                      ),
                      child: Text(
                        '本地索引中的 ${entries.length} 条',
                        style: context.text.micro.copyWith(
                          color: context.colors.inkTertiary,
                        ),
                      ),
                    );
                  }
                  final entry = entries[index - 1];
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
          ),
        ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.state,
    required this.onOpen,
    required this.onRetry,
    required this.onRefreshIndex,
    required this.refreshing,
  });

  final SearchState state;
  final ValueChanged<SearchHit> onOpen;
  final VoidCallback onRetry;
  final VoidCallback onRefreshIndex;
  final bool refreshing;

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
      final filtered = state.tags.isNotEmpty;
      final String hint;
      if (refreshing) {
        hint = '正在更新本地词条目录，稍后会自动重新搜索。';
      } else if (filtered) {
        hint = results.indexStale
            ? '当前筛选下没有结果；本地词条目录已超过一天未更新，可以更新后再试。'
            : '当前筛选下没有结果，可以取消标签再试。';
      } else if (results.indexStale) {
        hint = '本地词条目录已超过一天未更新，可能还没收录新词条。更新后再搜一次。';
      } else {
        hint = '这里只检索本机已同步的词条目录；可以试试更短的标题词，或更新词条目录。';
      }
      return EmptyState(
        icon: Icons.search_off,
        title: '本地索引中没有匹配的词条',
        hint: hint,
        actionLabel: refreshing ? null : '更新词条目录',
        onAction: refreshing ? null : onRefreshIndex,
      );
    }
    final restrictedCount =
        results.hits.where((SearchHit hit) => hit.restricted).length;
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
                if (restrictedCount > 0) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '其中 $restrictedCount 条为受限内容，仅展示标题与标签，不含正文。',
                    style: context.text.micro.copyWith(
                      color: context.colors.inkTertiary,
                    ),
                  ),
                ],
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
                if (results.indexStale) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '本地词条目录已超过一天未更新。',
                          style: context.text.micro.copyWith(
                            color: context.colors.inkTertiary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: refreshing ? null : onRefreshIndex,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(refreshing ? '正在更新…' : '更新'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        }
        final hit = results.hits[index - 1];
        final mapping = const TagMapper().map(hit.tags);
        final snippet = hit.restricted ? null : hit.snippet?.trim();
        return ArticleRow(
          title: hit.title,
          highlight: state.query,
          status: mapping.primaryStatus,
          mediaType: mapping.mediaType,
          tags: hit.tags,
          extraBadges: hit.restricted
              ? <StatusVisual>[
                  StatusVisual(
                    label: '受限内容',
                    icon: Icons.shield_outlined,
                    color: context.colors.danger,
                  ),
                ]
              : const <StatusVisual>[],
          // 正文开头往往复述标题，重复的摘要不展示。
          snippet:
              snippet == null ||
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
