/// 持续掉帧监测：仅在「智能匹配」下单向降档，避免频繁来回切换。
///
/// 帧耗时来自 Flutter 引擎的 `FrameTiming`，不做启动基准测试，
/// 也不把帧率数字展示给普通用户。
library;

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bootstrap/app_providers.dart';
import 'motion_profile.dart';

class FrameHealthMonitor extends ConsumerStatefulWidget {
  const FrameHealthMonitor({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FrameHealthMonitor> createState() => _FrameHealthMonitorState();
}

class _FrameHealthMonitorState extends ConsumerState<FrameHealthMonitor> {
  /// 每累计这么多帧评估一次，避免单帧抖动触发降档。
  static const int _window = 180;
  static const double _slowRatioThreshold = 0.3;

  int _frames = 0;
  int _slowFrames = 0;
  double _refreshRate = 60;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyHighRefresh(ref.read(motionConfigProvider));
    });
  }

  void _applyHighRefresh(MotionConfig config) {
    unawaited(
      ref
          .read(deviceProfileReaderProvider)
          .setHighRefreshRate(config.highRefreshRate),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rate = View.of(context).display.refreshRate;
    if (rate > 0) _refreshRate = rate;
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!mounted) return;
    final settings = ref.read(settingsProvider).value;
    if (settings == null || settings.performanceMode != PerformanceMode.smart) {
      return;
    }
    final budgetMs = 1000 / _refreshRate;
    for (final timing in timings) {
      _frames += 1;
      if (timing.totalSpan.inMicroseconds / 1000 > budgetMs * 2) {
        _slowFrames += 1;
      }
    }
    if (_frames < _window) return;
    final ratio = _slowFrames / _frames;
    _frames = 0;
    _slowFrames = 0;
    if (ratio < _slowRatioThreshold) return;
    ref.read(smartDowngradeProvider.notifier).demote();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<MotionConfig>(motionConfigProvider, (
      MotionConfig? previous,
      MotionConfig next,
    ) {
      _applyHighRefresh(next);
    });
    return widget.child;
  }
}
