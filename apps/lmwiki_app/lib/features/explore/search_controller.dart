/// 搜索状态：输入防抖、结果竞争防护、标签筛选。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../app/app_errors.dart';
import '../../bootstrap/app_providers.dart';

/// 输入防抖时长。
const Duration kSearchDebounce = Duration(milliseconds: 300);

final searchProvider =
    AsyncNotifierProvider.autoDispose<SearchController, SearchState>(
      SearchController.new,
      name: 'search',
      retry: (int retryCount, Object error) => null,
    );

final class SearchState {
  const SearchState({
    this.query = '',
    this.loading = false,
    this.results,
    this.error,
    this.tags = const <String>[],
  });

  /// 当前已提交（或正在等待）的查询词。
  final String query;
  final bool loading;
  final SearchResults? results;
  final Object? error;
  final List<String> tags;

  bool get isEmptyQuery => query.trim().isEmpty;

  SearchState copyWith({
    String? query,
    bool? loading,
    SearchResults? results,
    Object? error,
    List<String>? tags,
    bool clearError = false,
    bool clearResults = false,
  }) {
    return SearchState(
      query: query ?? this.query,
      loading: loading ?? this.loading,
      results: clearResults ? null : (results ?? this.results),
      error: clearError ? null : (error ?? this.error),
      tags: tags ?? this.tags,
    );
  }
}

class SearchController extends AsyncNotifier<SearchState> {
  Timer? _debounce;
  int _generation = 0;

  @override
  Future<SearchState> build() async {
    ref.onDispose(() {
      _debounce?.cancel();
      // 递增世代：已发出的结果不会再写回。
      _generation += 1;
    });
    return const SearchState();
  }

  /// 输入变化：防抖后查询。
  void onQueryChanged(String text) {
    _debounce?.cancel();
    final current = state.value ?? const SearchState();
    final empty = text.trim().isEmpty;
    if (empty) {
      if (current.tags.isNotEmpty) {
        _run(text);
        return;
      }
      _generation += 1;
      state = AsyncData<SearchState>(
        current.copyWith(
          query: text,
          loading: false,
          clearResults: true,
          clearError: true,
        ),
      );
      return;
    }
    state = AsyncData<SearchState>(current.copyWith(query: text));
    _debounce = Timer(kSearchDebounce, () => _run(text));
  }

  /// 键盘提交：立即查询，不再等待防抖。
  void submit(String text) {
    _debounce?.cancel();
    _run(text);
  }

  void toggleTag(String tag) {
    final current = state.value ?? const SearchState();
    final tags = <String>[...current.tags];
    if (tags.contains(tag)) {
      tags.remove(tag);
    } else {
      tags.add(tag);
    }
    state = AsyncData<SearchState>(current.copyWith(tags: tags));
    _run(current.query);
  }

  void clearTags() {
    final current = state.value ?? const SearchState();
    if (current.tags.isEmpty) return;
    state = AsyncData<SearchState>(current.copyWith(tags: const <String>[]));
    _run(current.query);
  }

  /// 一次写入多个筛选标签（筛选面板「完成」）。
  void setTags(List<String> tags) {
    final current = state.value ?? const SearchState();
    state = AsyncData<SearchState>(
      current.copyWith(tags: List<String>.unmodifiable(tags)),
    );
    _run(current.query);
  }

  /// 清空输入但保留已选筛选，避免用户丢失筛选条件。
  void clearQuery() {
    _debounce?.cancel();
    final current = state.value ?? const SearchState();
    if (current.tags.isEmpty) {
      _generation += 1;
      state = const AsyncData<SearchState>(SearchState());
      return;
    }
    _run('');
  }

  Future<void> _run(String text) async {
    final current = state.value ?? const SearchState();
    if (text.trim().isEmpty && current.tags.isEmpty) {
      state = AsyncData<SearchState>(
        current.copyWith(
          query: text,
          loading: false,
          clearResults: true,
          clearError: true,
        ),
      );
      return;
    }
    final generation = ++_generation;
    state = AsyncData<SearchState>(
      current.copyWith(query: text, loading: true, clearError: true),
    );
    try {
      final repository = await ref.read(repositoryProvider.future);
      final watch = Stopwatch()..start();
      final results = await repository.search(
        SearchQuery(text: text, tags: current.tags),
      );
      watch.stop();
      final trace = ref.read(perfTraceProvider);
      trace.record('search', watch.elapsed);
      trace.flush(fsync: false);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData<SearchState>(
        current.copyWith(
          query: text,
          loading: false,
          results: results,
          clearError: true,
        ),
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation) return;
      if (isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
      }
      state = AsyncData<SearchState>(
        current.copyWith(query: text, loading: false, error: error),
      );
    }
  }
}
