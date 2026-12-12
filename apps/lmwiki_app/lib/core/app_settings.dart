/// 本地设置模型（`docs/TASKS.md` P3-05）。
///
/// 只保存用户偏好，不保存任何门禁开关：V1.0 不存在解锁通道。
library;

/// 外观主题偏好。
enum ThemePreference {
  system('system', '跟随系统'),
  light('light', '浅色'),
  dark('dark', '深色');

  const ThemePreference(this.wire, this.label);

  final String wire;
  final String label;

  static ThemePreference fromWire(String? value) {
    for (final preference in values) {
      if (preference.wire == value) return preference;
    }
    return ThemePreference.system;
  }
}

/// 正文字体偏好。
enum ReadingFont {
  serif('serif', '宋体（衬线）'),
  sans('sans', '黑体');

  const ReadingFont(this.wire, this.label);

  final String wire;
  final String label;

  static ReadingFont fromWire(String? value) {
    for (final font in values) {
      if (font.wire == value) return font;
    }
    return ReadingFont.serif;
  }
}

/// 正文字号档位（相对系统字号的倍率）。
enum ReadingScale {
  standard('standard', '标准', 1),
  large('large', '较大', 1.15),
  larger('larger', '特大', 1.3);

  const ReadingScale(this.wire, this.label, this.factor);

  final String wire;
  final String label;
  final double factor;

  static ReadingScale fromWire(String? value) {
    for (final scale in values) {
      if (scale.wire == value) return scale;
    }
    return ReadingScale.standard;
  }
}

/// 正文行距档位（P4-10）。
enum ReadingLineHeight {
  compact('compact', '紧凑', 1.45),
  standard('standard', '标准', 1.7),
  loose('loose', '宽松', 2.0);

  const ReadingLineHeight(this.wire, this.label, this.factor);

  final String wire;
  final String label;
  final double factor;

  static ReadingLineHeight fromWire(String? value) {
    for (final height in values) {
      if (height.wire == value) return height;
    }
    return ReadingLineHeight.standard;
  }
}

final class AppSettings {
  const AppSettings({
    this.theme = ThemePreference.system,
    this.readingFont = ReadingFont.serif,
    this.readingScale = ReadingScale.standard,
    this.readingLineHeight = ReadingLineHeight.standard,
    this.cacheLimit = 200,
    this.subscribedTags = const <String>[],
  });

  static const AppSettings defaults = AppSettings();

  final ThemePreference theme;
  final ReadingFont readingFont;
  final ReadingScale readingScale;
  final ReadingLineHeight readingLineHeight;

  /// 正文缓存条数上限，收藏词豁免。
  final int cacheLimit;

  /// 标签订阅（P4-13）：仅影响动态页筛选，不做推送。
  final List<String> subscribedTags;

  AppSettings copyWith({
    ThemePreference? theme,
    ReadingFont? readingFont,
    ReadingScale? readingScale,
    ReadingLineHeight? readingLineHeight,
    int? cacheLimit,
    List<String>? subscribedTags,
  }) {
    return AppSettings(
      theme: theme ?? this.theme,
      readingFont: readingFont ?? this.readingFont,
      readingScale: readingScale ?? this.readingScale,
      readingLineHeight: readingLineHeight ?? this.readingLineHeight,
      cacheLimit: cacheLimit ?? this.cacheLimit,
      subscribedTags: subscribedTags ?? this.subscribedTags,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'theme': theme.wire,
    'readingFont': readingFont.wire,
    'readingScale': readingScale.wire,
    'readingLineHeight': readingLineHeight.wire,
    'cacheLimit': cacheLimit,
    'subscribedTags': subscribedTags,
  };

  /// 容错解析：字段缺失或越界时退回默认值，不因一个坏字段丢弃全部设置。
  static AppSettings fromJson(Map<String, Object?> json) {
    final rawLimit = json['cacheLimit'];
    final limit = rawLimit is int && rawLimit >= 20 && rawLimit <= 2000
        ? rawLimit
        : defaults.cacheLimit;
    final rawTags = json['subscribedTags'];
    final tags = rawTags is List
        ? rawTags
              .whereType<String>()
              .map((String tag) => tag.trim())
              .where((String tag) => tag.isNotEmpty && tag.length <= 40)
              .take(50)
              .toList(growable: false)
        : const <String>[];
    return AppSettings(
      theme: ThemePreference.fromWire(json['theme'] as String?),
      readingFont: ReadingFont.fromWire(json['readingFont'] as String?),
      readingScale: ReadingScale.fromWire(json['readingScale'] as String?),
      readingLineHeight: ReadingLineHeight.fromWire(
        json['readingLineHeight'] as String?,
      ),
      cacheLimit: limit,
      subscribedTags: tags,
    );
  }
}
