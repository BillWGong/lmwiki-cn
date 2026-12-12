/// 本地性能采样：启动、首帧、同步、搜索耗时。
///
/// 只写应用私有目录下的 `perf.json`，不联网、不上报（`docs/ARCHITECTURE.md` 第 10 节）。
/// 普通界面不展示这些数字，排查时用 `adb pull` 取出。
library;

import 'dart:convert';
import 'dart:io';

/// 一类耗时的累计统计。
final class PerfSample {
  PerfSample({
    required this.count,
    required this.totalMicros,
    required this.maxMicros,
    required this.lastMicros,
  });

  final int count;
  final int totalMicros;
  final int maxMicros;
  final int lastMicros;

  Map<String, Object?> toJson() => <String, Object?>{
    'count': count,
    'totalMs': _ms(totalMicros),
    'avgMs': _ms(totalMicros ~/ count),
    'maxMs': _ms(maxMicros),
    'lastMs': _ms(lastMicros),
  };

  static double _ms(int micros) =>
      double.parse((micros / 1000).toStringAsFixed(2));

  factory PerfSample.fromJson(Map<String, Object?> json) {
    int micros(Object? value) =>
        (((value as num?)?.toDouble() ?? 0) * 1000).round();
    return PerfSample(
      count: (json['count'] as num?)?.toInt() ?? 0,
      totalMicros: micros(json['totalMs']),
      maxMicros: micros(json['maxMs']),
      lastMicros: micros(json['lastMs']),
    );
  }
}

class PerfTrace {
  PerfTrace(this.file);

  /// 关闭采样（测试与纯逻辑场景）。
  PerfTrace.disabled() : file = null;

  /// 报告文件；为空表示不落盘。
  final File? file;

  final Map<String, PerfSample> _samples = <String, PerfSample>{};

  Map<String, PerfSample> get samples =>
      Map<String, PerfSample>.unmodifiable(_samples);

  bool get enabled => file != null;

  /// 记录一次耗时；同名样本累计平均与峰值。
  void record(String name, Duration duration) {
    final micros = duration.inMicroseconds;
    final previous = _samples[name];
    _samples[name] = PerfSample(
      count: (previous?.count ?? 0) + 1,
      totalMicros: (previous?.totalMicros ?? 0) + micros,
      maxMicros: micros > (previous?.maxMicros ?? 0)
          ? micros
          : (previous?.maxMicros ?? 0),
      lastMicros: micros,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
    'samples': <String, Object?>{
      for (final entry in _samples.entries) entry.key: entry.value.toJson(),
    },
  };

  /// 同步写入：调用点都在启动、搜索结束等低频率时刻，文件只有几百字节。
  ///
  /// [fsync] 为 false 时只写页缓存，避免在交互路径上等待磁盘。
  void flush({bool fsync = true}) {
    final target = file;
    if (target == null) return;
    try {
      target.parent.createSync(recursive: true);
      target.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(toJson()),
        flush: fsync,
      );
    } on FileSystemException {
      // 诊断信息写入失败不影响主流程。
    }
  }

  /// 读取已有报告（重启后继续累计）。
  void restore() {
    final target = file;
    if (target == null || !target.existsSync()) return;
    try {
      final decoded = jsonDecode(target.readAsStringSync());
      if (decoded is! Map<String, Object?>) return;
      final samples = decoded['samples'];
      if (samples is! Map<String, Object?>) return;
      for (final entry in samples.entries) {
        final value = entry.value;
        if (value is Map<String, Object?>) {
          _samples[entry.key] = PerfSample.fromJson(value);
        }
      }
    } on FormatException {
      // 报告损坏时忽略，下次重新累计。
    } on FileSystemException {
      // 读不到就当没有历史样本。
    }
  }
}
