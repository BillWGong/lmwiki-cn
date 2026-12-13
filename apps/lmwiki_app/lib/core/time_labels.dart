/// 社区时间显示：按设备本地时区格式化论坛帖子时间。
///
/// 上游优先使用 `time_<unix>` 的 Unix 时间戳；没有时间戳时才使用原文，
/// 因此这里只负责展示，不推断缺失时间。
library;

/// 今天 18:42 / 昨天 21:36 / 12月10日 14:25 / 2025年12月10日 14:25。
String formatForumTime(DateTime time, {DateTime? now}) {
  final local = time.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final date = DateTime(local.year, local.month, local.day);
  final today = DateTime(current.year, current.month, current.day);
  final days = today.difference(date).inDays;
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final clock = '$hour:$minute';
  if (days == 0) return '今天 $clock';
  if (days == 1) return '昨天 $clock';
  if (local.year == current.year) {
    return '${local.month}月${local.day}日 $clock';
  }
  return '${local.year}年${local.month}月${local.day}日 $clock';
}
