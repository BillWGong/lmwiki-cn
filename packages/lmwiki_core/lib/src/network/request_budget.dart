/// 持久化请求预算。
///
/// 规则见 `docs/SYNC_SPEC.md` 5.1 与 `docs/adr/0009`：UTC 日期、跨重启延续、
/// 时钟回拨不重置、发出前原子扣减、失败不退还。
library;

import '../database/lmwiki_database.dart';
import '../models/errors.dart';
import 'clock.dart';

class RequestBudget {
  RequestBudget({
    required LmWikiDatabase database,
    Clock clock = const SystemClock(),
    int? dailyLimit = 120,
  })  : _db = database,
        _clock = clock,
        _dailyLimit = dailyLimit;

  final LmWikiDatabase _db;
  final Clock _clock;
  int? _dailyLimit;

  static const String _lastDayKey = 'budget_last_day';

  /// 每日总量上限；null 表示用户已关闭客户端自设的总量限制。
  ///
  /// 关闭后仍会记录真实请求次数，并保留调度器的间隔、并发、合并、
  /// 退避与 429 / Retry-After 处理（`SYNC_SPEC` 5.1）。
  int? get dailyLimit => _dailyLimit;

  bool get enabled => _dailyLimit != null && _dailyLimit! > 0;

  /// 运行时切换每日总量限制，不清空当日账本。
  void setDailyLimit(int? limit) {
    _dailyLimit = limit;
  }

  /// 当前账本日期（UTC）。若设备时间回拨，沿用已见的最大日期。
  String get currentDay {
    final today = formatDay(_clock.now());
    final last = _db.getSyncState(_lastDayKey);
    if (last != null && today.compareTo(last) < 0) return last;
    if (last != today) {
      _db.setSyncState(_lastDayKey, today);
    }
    return today;
  }

  int get used => _db.budgetUsed(currentDay);

  int get remaining {
    final limit = _dailyLimit;
    if (limit == null || limit <= 0) return 1 << 30;
    return limit - used;
  }

  /// 记录并扣减一次预算；达到上限则抛 [BudgetExhaustedError]。
  ///
  /// 关闭每日总量限制时不拒绝请求，但仍写入真实计数供诊断与重新开启使用。
  void consume() {
    final day = currentDay;
    final limit = _dailyLimit;
    if (limit == null || limit <= 0) {
      _db.recordBudgetUse(day);
      return;
    }
    final within = _db.consumeBudget(day, limit);
    if (!within) {
      throw BudgetExhaustedError(day, limit);
    }
  }

  /// 格式化 UTC 日期为 `yyyy-MM-dd`。
  static String formatDay(DateTime time) {
    final utc = time.toUtc();
    final month = utc.month.toString().padLeft(2, '0');
    final day = utc.day.toString().padLeft(2, '0');
    return '${utc.year}-$month-$day';
  }
}
