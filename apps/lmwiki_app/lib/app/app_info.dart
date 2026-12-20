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

  /// 正式发行版本号，与 pubspec 的 `version` 保持一致（不含内部 Phase 编号）。
  static const String version = '0.2.1';

  /// 与 Android 安装包 versionCode 保持一致（ARM64 分包在 pubspec 构建号上加 2000）。
  /// 运行时优先从系统读取；此常量用于非 Android 调试与测试兜底。
  static const int versionCode = 2006;

  /// 构建标识（用户可见，不使用内部阶段编号）。
  static const String buildLabel = '正式版';

  /// 更新清单验签公钥（Ed25519 raw 公钥 base64，ADR 0033）。
  /// 私钥只保存在服务器受保护路径，不进入 Git。
  static const String releasePublicKey =
      'gVrpBerxmTuKD9nW9dy15Pdq5N0fQrmagb83mlpfyqU=';

  /// 与服务器发布签名公钥对应的短标识。
  static const String releaseKeyId = '09857836c76bb7d9';

  /// 开发者署名（永久产品原则 15）。
  static const String developer = 'BillWGong';

  /// 非官方声明（关于页与首次运行展示）。
  static const String unofficialNotice =
      '本应用是社区志愿者开发的第三方客户端，与失传媒体中文维基的站点运营方没有隶属关系，'
      '也不代表站点立场。内容与数据均来自公开站点。';

  /// 内容来源。
  static const String sourceName = '失传媒体中文维基';
  static const String sourceUrl = 'https://lostmedia.wikidot.com/';
  static const String sourceHost = 'lostmedia.wikidot.com';

  /// 原创程序代码授权（分范围授权，见根目录 `LICENSING.md`）。
  ///
  /// BPL 属于源码可用许可，不是 OSI 认可的开源许可证。
  static const String applicationLicenseName = 'BillW Public License 1.0';
  static const String applicationLicenseShort = 'BPL-1.0';
  static const String applicationLicenseSpdx = 'LicenseRef-BillW-1.0';
  static const String applicationLicenseUrl =
      'https://github.com/BillWGong/bpl/blob/main/licenses/BPL-1.0.txt';
  static const String applicationLicenseNote =
      '仅适用于项目有权重新授权的原创程序代码；属于源码可用许可，'
      '不是 OSI 认可的开源许可证。v0.1.0–v0.2.0 历史版本仍按 GPL-3.0 提供。';

  /// 项目与反馈入口（均为真实公开地址）。
  static const String projectHomepageUrl = 'https://lmwiki.lz-s.cn/';
  static const String repositoryUrl = 'https://github.com/BillWGong/lmwiki-cn';
  static const String issuesUrl = 'https://github.com/BillWGong/lmwiki-cn/issues';

  /// 正文授权。
  static const String contentLicense = 'CC BY-SA 4.0';
  static const String contentLicenseUrl =
      'https://creativecommons.org/licenses/by-sa/4.0/deed.zh';

  /// 授权例外说明（`docs/CONTENT_POLICY.md`）。
  static const String licenseNote = '图片、音频等媒体可能另有授权，请以原文站点为准。';

  /// 隐私说明：同意后才上报匿名统计，登录时记录公开用户名。
  static const String privacyNote =
      '同意后可上报匿名使用统计；在应用内登录时会记录公开用户名。'
      '不会上传正文、搜索词、Cookie 或凭据，可随时在设置中关闭或重置标识。';

  /// 正式站点域名白名单：站内跳转与深链接只允许这些地址。
  static const Set<String> allowedHosts = <String>{
    'lostmedia.wikidot.com',
    'www.lostmedia.wikidot.com',
    'lostmediawiki.cn',
  };
}
