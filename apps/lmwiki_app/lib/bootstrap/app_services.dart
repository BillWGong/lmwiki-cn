/// 应用级依赖容器：数据库、预算、调度器、同步协调器与仓库。
///
/// 生命周期由 [AppBootstrap] 统一管理：整个进程只有一份实例，
/// 页面不得各自创建数据库连接或调度器（Phase 3 第 5 节）。
library;

import 'package:lmwiki_core/lmwiki_core.dart';

import 'app_environment.dart';

final class AppServices {
  AppServices._({
    required this.environment,
    required this.database,
    required this.budget,
    required this.scheduler,
    required this.sync,
    required this.repository,
    required this.community,
    required this.openDuration,
  });

  final AppEnvironment environment;
  final LmWikiDatabase database;
  final RequestBudget budget;
  final RequestScheduler scheduler;
  final SyncCoordinator sync;
  final LmWikiRepository repository;

  /// 社区只读（论坛、成员列表、公开用户资料），只在内存缓存。
  final CommunityService community;

  /// 打开数据库（含迁移）耗时，用于启动性能记录。
  final Duration openDuration;

  bool _disposed = false;

  bool get isDisposed => _disposed;

  static Future<AppServices> create(AppEnvironment environment) async {
    final watch = Stopwatch()..start();
    await environment.ensureDirectories();
    final database = LmWikiDatabase.open(environment.databasePath);
    watch.stop();
    final budget = RequestBudget(
      database: database,
      dailyLimit: environment.dailyBudget,
    );
    final scheduler = RequestScheduler(
      transport: environment.createTransport(),
      budget: budget,
    );
    final sync = SyncCoordinator(
      database: database,
      scheduler: scheduler,
      baseUrl: environment.effectiveBaseUrl,
    );
    final repository = LmWikiRepositoryImpl(
      database: database,
      scheduler: scheduler,
      sync: sync,
      budget: budget,
    );
    final community = CommunityService(
      scheduler: scheduler,
      baseUrl: environment.effectiveBaseUrl,
    );
    return AppServices._(
      environment: environment,
      database: database,
      budget: budget,
      scheduler: scheduler,
      sync: sync,
      repository: repository,
      community: community,
      openDuration: watch.elapsed,
    );
  }

  /// 释放资源。重复调用安全。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    repository.close();
  }
}
