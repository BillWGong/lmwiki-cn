/// 入口：确定应用私有目录后立刻渲染界面，初始化在后台进行。
///
/// 首帧不等待数据库与网络（Phase 3 第 6 节：Bootstrap 不阻塞基本界面交互）。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'bootstrap/app_environment.dart';
import 'bootstrap/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final launchWatch = Stopwatch()..start();
  final supportDirectory = await getApplicationSupportDirectory();
  const configuredAdminUrl = String.fromEnvironment('LMWIKI_ADMIN_URL');
  final environment = AppEnvironment(
    dataDirectory: Directory(p.join(supportDirectory.path, 'lmwiki')),
    backendUrl: _backendUrl(configuredAdminUrl),
  );
  // 根容器与进程同寿命：不随界面销毁重建，保证仓库/数据库单实例。
  final container = ProviderContainer(
    overrides: <Override>[
      appEnvironmentProvider.overrideWithValue(environment),
    ],
  );
  runApp(
    UncontrolledProviderScope(container: container, child: const LmWikiApp()),
  );
  // 首帧耗时写入本地 perf.json（`docs/ARCHITECTURE.md` 第 10 节）。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final trace = container.read(perfTraceProvider);
    trace.record('first_frame', launchWatch.elapsed);
    trace.flush();
  });
}

/// 自有后台地址：默认 `https://lmwikiapp.lz-s.cn/`；构建参数非法时关闭远程配置与统计。
Uri? _backendUrl(String configured) {
  final raw = configured.trim();
  if (raw.isEmpty) return AppEnvironment.defaultBackendUrl;
  final uri = Uri.tryParse(raw);
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
      ? uri
      : null;
}
