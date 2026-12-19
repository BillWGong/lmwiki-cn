/// 同步与本地数据状态。
///
/// 数字全部来自 Repository 诊断快照，不伪造统计（`DESIGN_SYSTEM.md` 第 1 节）。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../app/app_errors.dart';
import '../bootstrap/app_providers.dart';

final syncStatusProvider =
    AsyncNotifierProvider<SyncStatusController, SyncStatus>(
      SyncStatusController.new,
      name: 'syncStatus',
      retry: (int retryCount, Object error) => null,
    );

final class SyncStatus {
  const SyncStatus({
    this.busy = false,
    this.articles = 0,
    this.documents = 0,
    this.bookmarks = 0,
    this.history = 0,
    this.budgetUsed = 0,
    this.budgetLimit = 120,
    this.lastSyncedAt,
    this.report,
    this.error,
  });

  final bool busy;
  final int articles;
  final int documents;
  final int bookmarks;
  final int history;
  final int budgetUsed;
  final int budgetLimit;
  final DateTime? lastSyncedAt;
  final SyncReport? report;
  final Object? error;

  /// 索引是否可用（空库或首次同步前为 false）。
  bool get hasIndex => articles > 0;

  /// 与核心层一致的索引新鲜期：超过 24 小时视为过期。
  static const Duration indexTtl = Duration(hours: 24);

  /// true 表示有已知的索引快照时间且已超过 24 小时。
  bool get indexStale {
    final at = lastSyncedAt;
    if (at == null) return false;
    return DateTime.now().toUtc().difference(at.toUtc()) > indexTtl;
  }

  SyncStatus copyWith({
    bool? busy,
    int? articles,
    int? documents,
    int? bookmarks,
    int? history,
    int? budgetUsed,
    int? budgetLimit,
    DateTime? lastSyncedAt,
    SyncReport? report,
    Object? error,
    bool clearError = false,
  }) {
    return SyncStatus(
      busy: busy ?? this.busy,
      articles: articles ?? this.articles,
      documents: documents ?? this.documents,
      bookmarks: bookmarks ?? this.bookmarks,
      history: history ?? this.history,
      budgetUsed: budgetUsed ?? this.budgetUsed,
      budgetLimit: budgetLimit ?? this.budgetLimit,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      report: report ?? this.report,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class SyncStatusController extends AsyncNotifier<SyncStatus> {
  bool _busy = false;

  @override
  Future<SyncStatus> build() async {
    final repository = await ref.watch(repositoryProvider.future);
    final status = readStatus(repository);
    if (status.articles == 0) {
      // 首次启动：等首帧结束再拉轻量索引，界面先可用（Phase 3 第 6 节）。
      unawaited(Future<void>(() => _run(repository, incremental: false)));
    } else if (status.indexStale) {
      // 索引过期：后台全量刷新目录，不阻塞界面，也不把本地零结果当全站不存在。
      unawaited(Future<void>(() => _run(repository, incremental: false)));
    }
    return status;
  }

  /// 手动同步（下拉刷新 / 「我的」页按钮）。
  Future<void> syncNow({bool incremental = false}) async {
    final status = state.value;
    final repository = await ref.read(repositoryProvider.future);
    if (status == null || !status.hasIndex) {
      await _run(repository, incremental: false);
      return;
    }
    await _run(repository, incremental: incremental);
  }

  /// 收藏、清缓存后刷新计数。
  Future<void> refreshCounters() async {
    final repository = await ref.read(repositoryProvider.future);
    if (!ref.mounted) return;
    final current = state.value;
    state = AsyncData<SyncStatus>(
      readStatus(repository)
          .copyWith(busy: current?.busy ?? false, report: current?.report),
    );
  }

  /// 按容量上限淘汰正文缓存，返回删除条数。
  Future<int> evictCache({required int maxDocuments}) async {
    final repository = await ref.read(repositoryProvider.future);
    final removed = repository.evictCache(maxDocuments: maxDocuments);
    await refreshCounters();
    return removed;
  }

  Future<void> _run(
    LmWikiRepository repository, {
    required bool incremental,
  }) async {
    if (_busy) return;
    _busy = true;
    if (ref.mounted) {
      state = AsyncData<SyncStatus>(
        readStatus(repository).copyWith(busy: true, clearError: true),
      );
    }
    try {
      final watch = Stopwatch()..start();
      final report = await repository.syncIndex(
        incremental: incremental,
        offline: false,
      );
      watch.stop();
      final trace = ref.read(perfTraceProvider);
      trace.record('sync', watch.elapsed);
      trace.flush(fsync: false);
      final network = ref.read(networkStatusProvider.notifier);
      if (report.succeeded > 0) {
        network.markOnline();
      } else if (report.errorCode == 'network_unavailable') {
        // 只有明确的断网才标记离线；超时、连接失败与 5xx 各自提示。
        network.markOffline();
      }
      if (ref.mounted) {
        state = AsyncData<SyncStatus>(
          readStatus(repository)
              .copyWith(report: report, busy: false, clearError: true),
        );
      }
    } catch (error) {
      if (isOfflineError(error)) {
        ref.read(networkStatusProvider.notifier).markOffline();
      }
      if (ref.mounted) {
        state = AsyncData<SyncStatus>(
          readStatus(repository).copyWith(busy: false, error: error),
        );
      }
    } finally {
      _busy = false;
    }
  }

  /// 从仓库诊断快照读取真实计数。
  static SyncStatus readStatus(LmWikiRepository repository) {
    final stats = repository.stats();
    int asInt(Object? value) =>
        value is int ? value : (value is num ? value.toInt() : 0);
    DateTime? asTime(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toLocal() : null;
    return SyncStatus(
      articles: asInt(stats['articles']),
      documents: asInt(stats['documents']),
      bookmarks: asInt(stats['bookmarks']),
      history: asInt(stats['history']),
      budgetUsed: asInt(stats['budgetUsed']),
      budgetLimit: asInt(stats['budgetLimit']),
      lastSyncedAt: asTime(stats['indexIndexedAt']),
    );
  }
}
