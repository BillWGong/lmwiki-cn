/// 应用身份、来源与授权信息。
///
/// 本项目是**独立社区项目**，未获得官方身份或品牌授权：
/// 界面、商店描述与关于页都不得暗示官方（`AGENTS.md` 第 1 节）。
library;

abstract final class AppInfo {
  /// 应用名称：不使用站点 Logo，也不自称官方。
  static const String name = 'LMWiki CN';

  /// 副标题：说明它是什么。
  static const String tagline = '失传媒体中文维基的非官方客户端';

  /// 与 pubspec 的 `version` 保持一致。
  static const String version = '0.1.0';

  /// 构建标识（Phase 3 预览）。
  static const String buildLabel = 'Phase 3 预览';

  /// 非官方声明（关于页与首次运行展示）。
  static const String unofficialNotice =
      '本应用是社区志愿者开发的第三方客户端，与失传媒体中文维基的站点运营方没有隶属关系，'
      '也不代表站点立场。内容与数据均来自公开站点。';

  /// 源码主页（社区仓库，不暗示官方）。
  static const String projectUrl = 'https://lostmedia.wikidot.com/';

  /// 内容来源。
  static const String sourceName = '失传媒体中文维基';
  static const String sourceUrl = 'https://lostmedia.wikidot.com/';
  static const String sourceHost = 'lostmedia.wikidot.com';

  /// 正文授权。
  static const String contentLicense = 'CC BY-SA 4.0';
  static const String contentLicenseUrl =
      'https://creativecommons.org/licenses/by-sa/4.0/deed.zh';

  /// 授权例外说明（`docs/CONTENT_POLICY.md`）。
  static const String licenseNote =
      '词条正文以 CC BY-SA 4.0 授权；图片、音频等第三方媒体可能另有授权，'
      '本应用只提供原文外链，不转存。';

  /// 隐私说明：无账号、无遥测。
  static const String privacyNote = '本应用不需要账号，不收集使用数据，也不含第三方统计工具。';

  /// 正式站点域名白名单：站内跳转与深链接只允许这些地址。
  static const Set<String> allowedHosts = <String>{
    'lostmedia.wikidot.com',
    'www.lostmedia.wikidot.com',
    'lostmediawiki.cn',
  };
}
