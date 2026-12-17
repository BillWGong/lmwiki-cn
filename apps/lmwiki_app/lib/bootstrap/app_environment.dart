/// 应用运行环境：数据目录、上游地址与预算参数。
///
/// 所有可变参数集中在这里，测试通过构造不同的 [AppEnvironment] 注入。
library;

import 'dart:io';

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:path/path.dart' as p;

final class AppEnvironment {
  const AppEnvironment({
    required this.dataDirectory,
    this.baseUrl,
    this.backendUrl,
    this.dailyBudget = 120,
    this.transportFactory,
    this.enableHomeModules = true,
  });

  /// 默认上游站点根地址（Wikidot 主站）。
  static final Uri defaultBaseUrl = Uri.parse('https://lostmedia.wikidot.com');

  /// 默认自有后台地址：公告/Banner/远程配置与使用统计；不代理正文。
  static final Uri defaultBackendUrl = Uri.parse(
    'https://lmwikiapp.lz-s.cn/',
  );

  /// 应用私有目录（iOS/macOS 沙盒内，Android 为应用 files 目录）。
  final Directory dataDirectory;

  /// 上游站点根地址；为空时使用 [defaultBaseUrl]。
  final Uri? baseUrl;

  /// 自有后台地址；为空表示不读取远程配置且不上报统计（测试与离线构建）。
  final Uri? backendUrl;

  /// 每日请求上限（`docs/SYNC_SPEC.md` 5.1）。
  final int dailyBudget;

  /// 测试注入的传输层；为空时使用真实网络。
  final HttpTransport Function()? transportFactory;

  /// 启动后是否自动加载首页模块（统计 / 最新发现 / 通告 / 最近创建）。
  ///
  /// Widget 测试默认关闭：一次真实请求会在伪异步环境里留下未完成的调度定时器。
  final bool enableHomeModules;

  Uri get effectiveBaseUrl => baseUrl ?? defaultBaseUrl;

  String get databasePath => p.join(dataDirectory.path, 'lmwiki.db');

  String get settingsPath => p.join(dataDirectory.path, 'settings.json');

  /// 同步创建目录：Widget 测试运行在伪异步环境里，真实文件 I/O 会挂起。
  Future<void> ensureDirectories() async {
    if (!dataDirectory.existsSync()) {
      dataDirectory.createSync(recursive: true);
    }
  }

  HttpTransport createTransport() =>
      transportFactory?.call() ?? IoHttpTransport();
}
