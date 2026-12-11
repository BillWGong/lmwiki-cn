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
    this.dailyLimit = 120,
  })  : _db = database,
        _clock = clock;

  final LmWikiDatabase _db;
  final Clock _clock;
  final int dailyLimit;

  static const String _lastDayKey = 'budget_last_day';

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

  int get remaining => dailyLimit - used;

  /// 扣减一次预算；超出则抛 [BudgetExhaustedError]。
  void consume() {
    final day = currentDay;
    final within = _db.consumeBudget(day, dailyLimit);
    if (!within) {
      throw BudgetExhaustedError(day, dailyLimit);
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
