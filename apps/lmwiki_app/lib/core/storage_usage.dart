/// 应用内可测量的存储占用（Phase 5.4.3）。
///
/// 只统计应用私有目录与缓存目录；不扫描外部存储，不读取文件内容。
/// 无法精确归属的空间计入「其他」，不伪造分类数字。
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final class StorageUsage {
  const StorageUsage({
    this.databaseBytes = 0,
    this.articleCacheBytes = 0,
    this.draftBytes = 0,
    this.settingsBytes = 0,
    this.webViewBytes = 0,
    this.temporaryBytes = 0,
    this.otherBytes = 0,
    this.totalBytes = 0,
  });

  static const StorageUsage empty = StorageUsage();

  /// SQLite 主库与 WAL/SHM。
  final int databaseBytes;

  /// 正文缓存（数据库内正文体积，来自仓库统计）。
  final int articleCacheBytes;

  /// 本地编辑草稿。
  final int draftBytes;

  /// 设置与性能采样。
  final int settingsBytes;

  /// Android WebView 站点数据（`app_webview`），只测量、不擅自清除。
  final int webViewBytes;

  /// 应用缓存目录（临时文件、引擎缓存）。
  final int temporaryBytes;

  /// 应用数据目录中未能归类的文件。
  final int otherBytes;

  final int totalBytes;
}

/// 读取真实目录占用；任何一项失败都按 0 处理，不影响页面。
Future<StorageUsage> readStorageUsage({
  required Directory dataDirectory,
  required String databasePath,
  required int articleCacheBytes,
}) async {
  final databaseFile = File(databasePath);
  final database =
      _fileSize(databaseFile) +
      _fileSize(File('$databasePath-wal')) +
      _fileSize(File('$databasePath-shm'));
  final drafts = _fileSize(
    File(p.join(dataDirectory.path, 'edit_drafts.json')),
  );
  final settings =
      _fileSize(File(p.join(dataDirectory.path, 'settings.json'))) +
      _fileSize(File(p.join(dataDirectory.path, 'perf.json')));
  final dataTotal = await _directorySize(dataDirectory);
  final other = (dataTotal - database - drafts - settings).clamp(0, dataTotal);

  Directory? cacheDirectory;
  try {
    cacheDirectory = await getTemporaryDirectory();
  } catch (_) {
    cacheDirectory = null;
  }
  final temporary = cacheDirectory == null
      ? 0
      : await _directorySize(cacheDirectory);

  // Android 将 WebView 数据放在 app_webview，与 files/cache 同级。
  final webView = await _directorySize(
    Directory(
      p.join(
        cacheDirectory?.parent.path ?? dataDirectory.parent.path,
        'app_webview',
      ),
    ),
  );

  return StorageUsage(
    databaseBytes: database,
    articleCacheBytes: articleCacheBytes,
    draftBytes: drafts,
    settingsBytes: settings,
    webViewBytes: webView,
    temporaryBytes: temporary,
    otherBytes: other,
    totalBytes: dataTotal + temporary + webView,
  );
}

/// 清理一天前的临时文件；返回释放的字节数。
///
/// 不删除应用数据目录、数据库、草稿、设置或 WebView 站点数据。
Future<int> clearTemporaryFiles({
  Duration olderThan = const Duration(days: 1),
}) async {
  Directory? cacheDirectory;
  try {
    cacheDirectory = await getTemporaryDirectory();
  } catch (_) {
    return 0;
  }
  if (!cacheDirectory.existsSync()) return 0;
  final cutoff = DateTime.now().subtract(olderThan);
  var freed = 0;
  try {
    await for (final entity in cacheDirectory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      try {
        final stat = entity.statSync();
        if (stat.modified.isAfter(cutoff)) continue;
        final size = stat.size;
        entity.deleteSync();
        freed += size;
      } catch (_) {
        // 正在使用的文件跳过。
      }
    }
  } catch (_) {
    // 目录不可读时保持已统计结果。
  }
  return freed;
}

int _fileSize(File file) {
  try {
    return file.existsSync() ? file.lengthSync() : 0;
  } catch (_) {
    return 0;
  }
}

Future<int> _directorySize(Directory directory) async {
  if (!directory.existsSync()) return 0;
  var total = 0;
  try {
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      try {
        total += entity.lengthSync();
      } catch (_) {
        // 单个文件不可读时跳过。
      }
    }
  } catch (_) {
    // 目录不可读时返回已统计部分。
  }
  return total;
}
