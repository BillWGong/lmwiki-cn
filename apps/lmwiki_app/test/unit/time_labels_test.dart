/// 论坛时间显示：今天/昨天/同年/跨年，按设备本地时区。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/time_labels.dart';

void main() {
  final now = DateTime(2026, 12, 13, 20, 0);

  test('今天与昨天显示时分', () {
    expect(
      formatForumTime(DateTime(2026, 12, 13, 18, 42), now: now),
      '今天 18:42',
    );
    expect(
      formatForumTime(DateTime(2026, 12, 12, 21, 36), now: now),
      '昨天 21:36',
    );
  });

  test('同年显示月日，跨年显示完整日期', () {
    expect(
      formatForumTime(DateTime(2026, 12, 10, 14, 25), now: now),
      '12月10日 14:25',
    );
    expect(
      formatForumTime(DateTime(2025, 12, 10, 14, 25), now: now),
      '2025年12月10日 14:25',
    );
  });

  test('未来时间不误判为昨天或今天', () {
    expect(
      formatForumTime(DateTime(2026, 12, 14, 9, 5), now: now),
      '12月14日 09:05',
    );
  });
}
