/// 初始化编排：单实例、失败可重试、重复调用幂等。
///
/// 顺序（Phase 3 第 5 节）：
/// 1. 解析应用私有目录并确保存在；
/// 2. 打开数据库并执行迁移；
/// 3. 建立预算账本、调度器、同步协调器与仓库；
/// 4. 交给 Riverpod 暴露的稳定接口。
library;

import 'app_environment.dart';
import 'app_services.dart';

abstract final class AppBootstrap {
  static AppServices? _services;
  static Future<AppServices>? _pending;
  static int _startCount = 0;

  /// 是否已成功启动。
  static bool get isStarted => _services != null && !_services!.isDisposed;

  /// 实际执行初始化的次数（诊断与测试用）。
  static int get startCount => _startCount;

  /// 幂等启动：并发调用共享同一个 Future，重复调用返回同一实例。
  static Future<AppServices> ensureStarted(AppEnvironment environment) {
    final existing = _services;
    if (existing != null && !existing.isDisposed) {
      return Future<AppServices>.value(existing);
    }
    final pending = _pending;
    if (pending != null) return pending;

    _startCount += 1;
    final future = AppServices.create(environment).then((AppServices services) {
      _services = services;
      return services;
    });
    _pending = future;
    // 失败时清空，允许下一次重试重新初始化。
    future.whenComplete(() {
      _pending = null;
    }).ignore();
    return future;
  }

  /// 释放全局实例（应用退出或测试清理）。
  static Future<void> shutdown() async {
    final services = _services;
    _services = null;
    _pending = null;
    services?.dispose();
  }
}
