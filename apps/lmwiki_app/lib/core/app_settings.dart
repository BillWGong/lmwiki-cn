/// 本地设置模型（`docs/TASKS.md` P3-05）。
///
/// 只保存用户偏好，不保存任何门禁开关：V1.0 不存在解锁通道。
library;

import 'motion_profile.dart';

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
  serif('serif', '宋体'),
  sans('sans', '黑体');

  const ReadingFont(this.wire, this.label);

  final String wire;
  final String label;

  static ReadingFont fromWire(String? value) {
    for (final font in values) {
      if (font.wire == value) return font;
    }
    return ReadingFont.sans;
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
  compact('compact', '紧凑', 1.5),
  standard('standard', '标准', 1.75),
  loose('loose', '宽松', 2.05);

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

/// 网页打开方式（Phase 5.3）。
///
/// 只影响普通站外网页与官方协作页的承载方式；
/// B 站官方播放器仍走独立受控 WebView（ADR 0018）。
enum WebOpenMode {
  inApp('in_app', '内置浏览器'),
  customTabs('custom_tabs', '浏览器内嵌窗口'),
  external('external', '外部浏览器');

  const WebOpenMode(this.wire, this.label);

  final String wire;
  final String label;

  static WebOpenMode fromWire(String? value) {
    for (final mode in values) {
      if (mode.wire == value) return mode;
    }
    return WebOpenMode.inApp;
  }
}

/// 上次确认的官方账号公开身份。
///
/// 只保存用户名、官方主页与头像地址及确认时间；不保存 Cookie、令牌、
/// 密码或任何其他账号资料。用于冷启动立即恢复展示，随后静默复验。
final class OfficialAccountCache {
  const OfficialAccountCache({
    required this.name,
    required this.verifiedAt,
    this.profileUrl,
    this.avatarUrl,
  });

  final String name;
  final DateTime verifiedAt;
  final String? profileUrl;
  final String? avatarUrl;

  bool get isUsable => name.trim().isNotEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'profileUrl': profileUrl,
    'avatarUrl': avatarUrl,
    'verifiedAt': verifiedAt.toUtc().toIso8601String(),
  };

  static OfficialAccountCache? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'] is String ? (raw['name']! as String).trim() : '';
    if (name.isEmpty || name.length > 100) return null;
    final verifiedAt = raw['verifiedAt'] is String
        ? DateTime.tryParse(raw['verifiedAt']! as String)
        : null;
    if (verifiedAt == null) return null;
    String? https(Object? value) {
      final text = value is String ? value.trim() : '';
      if (text.isEmpty) return null;
      final uri = Uri.tryParse(text);
      return uri != null && uri.scheme == 'https' && uri.userInfo.isEmpty
          ? text
          : null;
    }

    return OfficialAccountCache(
      name: name,
      verifiedAt: verifiedAt.toUtc(),
      profileUrl: https(raw['profileUrl']),
      avatarUrl: https(raw['avatarUrl']),
    );
  }
}

final class AppSettings {
  const AppSettings({
    this.theme = ThemePreference.system,
    this.readingFont = ReadingFont.sans,
    this.readingScale = ReadingScale.standard,
    this.readingLineHeight = ReadingLineHeight.standard,
    this.cacheLimit = 200,
    this.subscribedTags = const <String>[],
    this.recentSearches = const <String>[],
    this.dailyBudgetEnabled = true,
    this.webOpenMode = WebOpenMode.inApp,
    this.webBrowserPackage,
    this.performanceMode = PerformanceMode.smart,
    this.customMotion = MotionConfig.balanced,
    this.landscapeEnabled = false,
    this.officialAccount,
    this.analyticsConsentVersion = 0,
    this.analyticsEnabled = true,
    this.analyticsDeviceId,
    this.seenAnnouncementIds = const <int>[],
    this.announcementDailySeen = const <String, String>{},
    this.lastUpdateCheckAt,
    this.skippedUpdateVersionCode,
  });

  static const AppSettings defaults = AppSettings();

  /// 当前隐私说明版本。提升版本后会在下次启动重新征询同意。
  static const int privacyVersion = 1;

  final ThemePreference theme;
  final ReadingFont readingFont;
  final ReadingScale readingScale;
  final ReadingLineHeight readingLineHeight;

  /// 正文缓存条数上限，收藏词豁免。
  final int cacheLimit;

  /// 标签订阅（P4-13）：仅影响动态页筛选，不做推送。
  final List<String> subscribedTags;

  /// 最近搜索词（最多 6 条，只存本机）。
  final List<String> recentSearches;

  /// 每日请求总量限制（默认开启 120 次）。关闭后仍保留频率保护与真实计数。
  final bool dailyBudgetEnabled;

  /// 普通网页的打开方式。
  final WebOpenMode webOpenMode;

  /// 用户指定的浏览器包名；null 表示系统默认。
  final String? webBrowserPackage;

  /// 性能模式；默认智能匹配。
  final PerformanceMode performanceMode;

  /// 自定义模式下的逐项动效开关。
  final MotionConfig customMotion;

  /// 实验性横屏：默认关闭，保持竖屏阅读。
  final bool landscapeEnabled;

  /// 上次确认的官方账号公开身份；不包含凭据。
  final OfficialAccountCache? officialAccount;

  /// 用户已同意的隐私说明版本；0 表示尚未同意（ADR 0031）。
  final int analyticsConsentVersion;

  /// 是否参与使用统计；关闭后立即停止上报。
  final bool analyticsEnabled;

  /// 匿名安装标识；只在用户同意后生成，可重置。
  final String? analyticsDeviceId;

  /// 「仅一次」公告已展示过的 id（只保留最近 100 条）。
  final List<int> seenAnnouncementIds;

  /// 「每日一次」公告上次展示的本地日期：`公告 id -> YYYY-MM-DD`。
  final Map<String, String> announcementDailySeen;

  /// 上次检查应用更新的时间（UTC）；用于 24 小时自动检查节流。
  final DateTime? lastUpdateCheckAt;

  /// 用户选择「跳过当前版本」的 versionCode；只影响自动提示。
  final int? skippedUpdateVersionCode;

  bool get hasAnalyticsConsent =>
      analyticsConsentVersion >= AppSettings.privacyVersion;

  bool get analyticsActive => hasAnalyticsConsent && analyticsEnabled;

  AppSettings copyWith({
    ThemePreference? theme,
    ReadingFont? readingFont,
    ReadingScale? readingScale,
    ReadingLineHeight? readingLineHeight,
    int? cacheLimit,
    List<String>? subscribedTags,
    List<String>? recentSearches,
    bool? dailyBudgetEnabled,
    WebOpenMode? webOpenMode,
    String? webBrowserPackage,
    bool clearWebBrowserPackage = false,
    PerformanceMode? performanceMode,
    MotionConfig? customMotion,
    bool? landscapeEnabled,
    OfficialAccountCache? officialAccount,
    bool clearOfficialAccount = false,
    int? analyticsConsentVersion,
    bool? analyticsEnabled,
    String? analyticsDeviceId,
    List<int>? seenAnnouncementIds,
    Map<String, String>? announcementDailySeen,
    DateTime? lastUpdateCheckAt,
    int? skippedUpdateVersionCode,
    bool clearSkippedUpdateVersionCode = false,
  }) {
    return AppSettings(
      theme: theme ?? this.theme,
      readingFont: readingFont ?? this.readingFont,
      readingScale: readingScale ?? this.readingScale,
      readingLineHeight: readingLineHeight ?? this.readingLineHeight,
      cacheLimit: cacheLimit ?? this.cacheLimit,
      subscribedTags: subscribedTags ?? this.subscribedTags,
      recentSearches: recentSearches ?? this.recentSearches,
      dailyBudgetEnabled: dailyBudgetEnabled ?? this.dailyBudgetEnabled,
      webOpenMode: webOpenMode ?? this.webOpenMode,
      webBrowserPackage: clearWebBrowserPackage
          ? null
          : (webBrowserPackage ?? this.webBrowserPackage),
      performanceMode: performanceMode ?? this.performanceMode,
      customMotion: customMotion ?? this.customMotion,
      landscapeEnabled: landscapeEnabled ?? this.landscapeEnabled,
      officialAccount: clearOfficialAccount
          ? null
          : (officialAccount ?? this.officialAccount),
      analyticsConsentVersion:
          analyticsConsentVersion ?? this.analyticsConsentVersion,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      analyticsDeviceId: analyticsDeviceId ?? this.analyticsDeviceId,
      seenAnnouncementIds: seenAnnouncementIds ?? this.seenAnnouncementIds,
      announcementDailySeen:
          announcementDailySeen ?? this.announcementDailySeen,
      lastUpdateCheckAt: lastUpdateCheckAt ?? this.lastUpdateCheckAt,
      skippedUpdateVersionCode: clearSkippedUpdateVersionCode
          ? null
          : (skippedUpdateVersionCode ?? this.skippedUpdateVersionCode),
    );
  }

  /// 记录一次搜索词：去重并保留最近 6 条。
  AppSettings withRecentSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return this;
    final next = <String>[
      trimmed,
      ...recentSearches.where((String value) => value != trimmed),
    ].take(6).toList(growable: false);
    return copyWith(recentSearches: next);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'theme': theme.wire,
    'readingFont': readingFont.wire,
    'readingScale': readingScale.wire,
    'readingLineHeight': readingLineHeight.wire,
    'cacheLimit': cacheLimit,
    'subscribedTags': subscribedTags,
    'recentSearches': recentSearches,
    'dailyBudgetEnabled': dailyBudgetEnabled,
    'webOpenMode': webOpenMode.wire,
    'webBrowserPackage': webBrowserPackage,
    'performanceMode': performanceMode.wire,
    'customMotion': customMotion.toJson(),
    'landscapeEnabled': landscapeEnabled,
    'officialAccount': officialAccount?.toJson(),
    'analyticsConsentVersion': analyticsConsentVersion,
    'analyticsEnabled': analyticsEnabled,
    'analyticsDeviceId': analyticsDeviceId,
    'seenAnnouncementIds': seenAnnouncementIds,
    'announcementDailySeen': announcementDailySeen,
    'lastUpdateCheckAt': lastUpdateCheckAt?.toUtc().toIso8601String(),
    'skippedUpdateVersionCode': skippedUpdateVersionCode,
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
    final rawSearches = json['recentSearches'];
    final searches = rawSearches is List
        ? rawSearches
              .whereType<String>()
              .map((String value) => value.trim())
              .where((String value) => value.isNotEmpty)
              .take(6)
              .toList(growable: false)
        : const <String>[];
    final rawPackage = json['webBrowserPackage'];
    final browserPackage =
        rawPackage is String &&
            RegExp(r'^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$').hasMatch(rawPackage)
        ? rawPackage
        : null;
    final rawConsent = json['analyticsConsentVersion'];
    final consent = rawConsent is int && rawConsent >= 0 && rawConsent <= 100
        ? rawConsent
        : defaults.analyticsConsentVersion;
    final rawDeviceId = json['analyticsDeviceId'];
    final deviceId =
        rawDeviceId is String &&
            RegExp(r'^[0-9a-f]{32}$').hasMatch(rawDeviceId)
        ? rawDeviceId
        : null;
    final rawSeen = json['seenAnnouncementIds'];
    final seenIds = rawSeen is List
        ? rawSeen
              .whereType<int>()
              .where((int id) => id > 0)
              .toSet()
              .take(100)
              .toList(growable: false)
        : const <int>[];
    final rawDaily = json['announcementDailySeen'];
    final daily = <String, String>{};
    if (rawDaily is Map) {
      for (final entry in rawDaily.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String &&
            RegExp(r'^\d{1,12}$').hasMatch(key) &&
            value is String &&
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
          daily[key] = value;
          if (daily.length >= 100) break;
        }
      }
    }
    final rawLastCheck = json['lastUpdateCheckAt'];
    final lastCheck = rawLastCheck is String
        ? DateTime.tryParse(rawLastCheck)?.toUtc()
        : null;
    final rawSkipped = json['skippedUpdateVersionCode'];
    final skipped = rawSkipped is int && rawSkipped > 0 ? rawSkipped : null;
    return AppSettings(
      theme: ThemePreference.fromWire(json['theme'] as String?),
      readingFont: ReadingFont.fromWire(json['readingFont'] as String?),
      readingScale: ReadingScale.fromWire(json['readingScale'] as String?),
      readingLineHeight: ReadingLineHeight.fromWire(
        json['readingLineHeight'] as String?,
      ),
      cacheLimit: limit,
      subscribedTags: tags,
      recentSearches: searches,
      dailyBudgetEnabled: json['dailyBudgetEnabled'] is bool
          ? json['dailyBudgetEnabled']! as bool
          : defaults.dailyBudgetEnabled,
      webOpenMode: WebOpenMode.fromWire(json['webOpenMode'] as String?),
      webBrowserPackage: browserPackage,
      performanceMode: PerformanceMode.fromWire(
        json['performanceMode'] as String?,
      ),
      customMotion: MotionConfig.fromJson(json['customMotion']),
      landscapeEnabled: json['landscapeEnabled'] is bool
          ? json['landscapeEnabled']! as bool
          : defaults.landscapeEnabled,
      officialAccount: OfficialAccountCache.fromJson(json['officialAccount']),
      analyticsConsentVersion: consent,
      analyticsEnabled: json['analyticsEnabled'] is bool
          ? json['analyticsEnabled']! as bool
          : defaults.analyticsEnabled,
      analyticsDeviceId: deviceId,
      seenAnnouncementIds: seenIds,
      announcementDailySeen: Map<String, String>.unmodifiable(daily),
      lastUpdateCheckAt: lastCheck,
      skippedUpdateVersionCode: skipped,
    );
  }
}
