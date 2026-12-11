/// 可注入时钟与休眠器，保证调度逻辑可测试。
library;

/// 时钟接口。所有持久化时间均为 UTC。
abstract interface class Clock {
  DateTime now();
}

/// 系统时钟。
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}

/// 休眠器（测试可替换为推进虚拟时间的实现）。
abstract interface class Sleeper {
  Future<void> sleep(Duration duration);
}

/// 真实休眠。
class RealSleeper implements Sleeper {
  const RealSleeper();

  @override
  Future<void> sleep(Duration duration) => Future<void>.delayed(duration);
}
