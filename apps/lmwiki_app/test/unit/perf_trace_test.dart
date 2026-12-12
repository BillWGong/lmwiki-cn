/// 本地性能采样：累计、落盘与重启后续采。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/perf_trace.dart';

void main() {
  test('累计样本并写入 perf.json', () {
    final directory = Directory.systemTemp.createTempSync('lmwiki_perf');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/perf.json');
    final trace = PerfTrace(file);

    trace.record('bootstrap', const Duration(milliseconds: 120));
    trace.record('bootstrap', const Duration(milliseconds: 60));
    trace.record('search', const Duration(milliseconds: 30));
    trace.flush();

    final sample = trace.samples['bootstrap']!;
    expect(sample.count, 2);
    expect(sample.maxMicros, 120000);
    expect(sample.lastMicros, 60000);
    expect(sample.totalMicros, 180000);

    expect(file.existsSync(), isTrue);
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final samples = decoded['samples'] as Map<String, Object?>;
    final bootstrap = samples['bootstrap'] as Map<String, Object?>;
    expect(bootstrap['count'], 2);
    expect(bootstrap['avgMs'], 90.0);
    expect(bootstrap['maxMs'], 120.0);
  });

  test('重启后读取旧报告并继续累计', () {
    final directory = Directory.systemTemp.createTempSync('lmwiki_perf');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/perf.json');

    PerfTrace(file)
      ..record('search', const Duration(milliseconds: 40))
      ..flush();

    final restored = PerfTrace(file)..restore();
    expect(restored.samples['search']!.count, 1);
    restored.record('search', const Duration(milliseconds: 20));
    restored.flush();

    final again = PerfTrace(file)..restore();
    expect(again.samples['search']!.count, 2);
    expect(again.samples['search']!.maxMicros, 40000);
  });

  test('禁用时不落盘', () {
    final trace = PerfTrace.disabled()..record('x', Duration.zero);
    expect(trace.enabled, isFalse);
    expect(trace.samples['x']!.count, 1);
    trace.flush(); // 不抛错即通过
  });
}
