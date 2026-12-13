/// 性能模式、设备能力与动效配置（Phase 5.4.2）。
///
/// 页面不得自行判断性能档位或硬编码动画开关；统一由 [MotionConfig] 决定。
/// 设备能力只来自 Android 公开 API，无法获取时按均衡档降级。
library;

/// 用户可选的性能模式。
enum PerformanceMode {
  smart('smart', '智能匹配', '根据设备与运行表现自动选择'),
  battery('battery', '省电模式', '减少或关闭非必要动效'),
  balanced('balanced', '均衡模式', '平衡视觉效果与功耗'),
  high('high', '高性能模式', '启用完整核心动效'),
  ultra('ultra', '极致模式', '启用设备可稳定运行的高级动效'),
  custom('custom', '自定义', '逐项手动配置');

  const PerformanceMode(this.wire, this.label, this.description);

  final String wire;
  final String label;
  final String description;

  static PerformanceMode fromWire(String? value) {
    for (final mode in values) {
      if (mode.wire == value) return mode;
    }
    return PerformanceMode.smart;
  }
}

/// 一次读取到的设备能力；未知字段为 null，不推断硬件结论。
final class DeviceProfile {
  const DeviceProfile({
    this.lowRam,
    this.totalMemoryMb,
    this.refreshRate,
    this.powerSaver,
    this.thermalStatus,
    this.available = false,
  });

  static const DeviceProfile unknown = DeviceProfile();

  /// Android `ActivityManager.isLowRamDevice`。
  final bool? lowRam;

  /// 设备总内存（MB），来自 `ActivityManager.MemoryInfo.totalMem`。
  final int? totalMemoryMb;

  /// 当前显示刷新率（Hz）。
  final double? refreshRate;

  /// 系统省电模式。
  final bool? powerSaver;

  /// Android 温控等级：0 无限制，数值越大越受限；不可得时为 null。
  final int? thermalStatus;

  /// 是否成功从平台读取到至少一项信息。
  final bool available;

  /// 当前设备是否处于受限状态（低内存、省电或明显温控）。
  bool get constrained =>
      lowRam == true ||
      (totalMemoryMb != null && totalMemoryMb! < 3072) ||
      powerSaver == true ||
      (thermalStatus ?? 0) >= 3;

  /// 是否有条件运行完整核心动效。
  bool get capable =>
      !constrained &&
      ((refreshRate ?? 60) >= 90 ||
          (totalMemoryMb ?? 0) >= 6144);

  factory DeviceProfile.fromMap(Map<String, Object?> map) {
    double? asDouble(Object? value) =>
        value is num ? value.toDouble() : null;
    int? asInt(Object? value) => value is num ? value.toInt() : null;
    final profile = DeviceProfile(
      lowRam: map['lowRam'] as bool?,
      totalMemoryMb: asInt(map['totalMemoryMb']),
      refreshRate: asDouble(map['refreshRate']),
      powerSaver: map['powerSaver'] as bool?,
      thermalStatus: asInt(map['thermalStatus']),
      available: true,
    );
    return profile;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'lowRam': lowRam,
    'totalMemoryMb': totalMemoryMb,
    'refreshRate': refreshRate,
    'powerSaver': powerSaver,
    'thermalStatus': thermalStatus,
  };
}

/// 动效开关集合。所有页面只读这一份配置。
final class MotionConfig {
  const MotionConfig({
    required this.pageTransitions,
    required this.sharedElements,
    required this.springAnimations,
    required this.listFade,
    required this.brandRefresh,
    required this.blurEffects,
    required this.microInteractions,
    required this.highRefreshRate,
  });

  /// 均衡档：核心转场与反馈开启，弹性/模糊/高刷关闭。
  static const MotionConfig balanced = MotionConfig(
    pageTransitions: true,
    sharedElements: true,
    springAnimations: false,
    listFade: true,
    brandRefresh: true,
    blurEffects: false,
    microInteractions: true,
    highRefreshRate: false,
  );

  /// 省电档：关闭非必要动效与模糊。
  static const MotionConfig battery = MotionConfig(
    pageTransitions: false,
    sharedElements: false,
    springAnimations: false,
    listFade: false,
    brandRefresh: false,
    blurEffects: false,
    microInteractions: false,
    highRefreshRate: false,
  );

  /// 高性能档：完整核心动效，保留高刷；模糊仍关闭。
  static const MotionConfig high = MotionConfig(
    pageTransitions: true,
    sharedElements: true,
    springAnimations: true,
    listFade: true,
    brandRefresh: true,
    blurEffects: false,
    microInteractions: true,
    highRefreshRate: true,
  );

  /// 极致档：全部开启。
  static const MotionConfig ultra = MotionConfig(
    pageTransitions: true,
    sharedElements: true,
    springAnimations: true,
    listFade: true,
    brandRefresh: true,
    blurEffects: true,
    microInteractions: true,
    highRefreshRate: true,
  );

  final bool pageTransitions;
  final bool sharedElements;
  final bool springAnimations;
  final bool listFade;
  final bool brandRefresh;
  final bool blurEffects;
  final bool microInteractions;
  final bool highRefreshRate;

  /// 智能模式最终落到哪一档。
  static PerformanceMode smartTier(DeviceProfile device) {
    if (!device.available) return PerformanceMode.balanced;
    if (device.constrained) return PerformanceMode.battery;
    if (device.capable) return PerformanceMode.high;
    return PerformanceMode.balanced;
  }

  /// 智能模式在持续掉帧时降一档；不会低于省电档。
  static PerformanceMode demote(PerformanceMode mode) => switch (mode) {
    PerformanceMode.high => PerformanceMode.balanced,
    PerformanceMode.balanced => PerformanceMode.battery,
    _ => mode,
  };

  static MotionConfig preset(
    PerformanceMode mode, {
    DeviceProfile device = DeviceProfile.unknown,
  }) => switch (mode) {
    PerformanceMode.battery => battery,
    PerformanceMode.high => high,
    PerformanceMode.ultra => ultra,
    PerformanceMode.custom || PerformanceMode.balanced
        => balanced,
    PerformanceMode.smart => preset(smartTier(device), device: device),
  };

  int get enabledCount => <bool>[
    pageTransitions,
    sharedElements,
    springAnimations,
    listFade,
    brandRefresh,
    blurEffects,
    microInteractions,
    highRefreshRate,
  ].where((bool value) => value).length;

  MotionConfig copyWith({
    bool? pageTransitions,
    bool? sharedElements,
    bool? springAnimations,
    bool? listFade,
    bool? brandRefresh,
    bool? blurEffects,
    bool? microInteractions,
    bool? highRefreshRate,
  }) => MotionConfig(
    pageTransitions: pageTransitions ?? this.pageTransitions,
    sharedElements: sharedElements ?? this.sharedElements,
    springAnimations: springAnimations ?? this.springAnimations,
    listFade: listFade ?? this.listFade,
    brandRefresh: brandRefresh ?? this.brandRefresh,
    blurEffects: blurEffects ?? this.blurEffects,
    microInteractions: microInteractions ?? this.microInteractions,
    highRefreshRate: highRefreshRate ?? this.highRefreshRate,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'pageTransitions': pageTransitions,
    'sharedElements': sharedElements,
    'springAnimations': springAnimations,
    'listFade': listFade,
    'brandRefresh': brandRefresh,
    'blurEffects': blurEffects,
    'microInteractions': microInteractions,
    'highRefreshRate': highRefreshRate,
  };

  static MotionConfig fromJson(Object? raw) {
    if (raw is! Map) return balanced;
    bool read(String key, bool fallback) {
      final value = raw[key];
      return value is bool ? value : fallback;
    }

    return MotionConfig(
      pageTransitions: read('pageTransitions', balanced.pageTransitions),
      sharedElements: read('sharedElements', balanced.sharedElements),
      springAnimations: read('springAnimations', balanced.springAnimations),
      listFade: read('listFade', balanced.listFade),
      brandRefresh: read('brandRefresh', balanced.brandRefresh),
      blurEffects: read('blurEffects', balanced.blurEffects),
      microInteractions: read('microInteractions', balanced.microInteractions),
      highRefreshRate: read('highRefreshRate', balanced.highRefreshRate),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MotionConfig &&
      other.pageTransitions == pageTransitions &&
      other.sharedElements == sharedElements &&
      other.springAnimations == springAnimations &&
      other.listFade == listFade &&
      other.brandRefresh == brandRefresh &&
      other.blurEffects == blurEffects &&
      other.microInteractions == microInteractions &&
      other.highRefreshRate == highRefreshRate;

  @override
  int get hashCode => Object.hash(
    pageTransitions,
    sharedElements,
    springAnimations,
    listFade,
    brandRefresh,
    blurEffects,
    microInteractions,
    highRefreshRate,
  );
}
