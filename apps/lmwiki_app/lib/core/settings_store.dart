/// 设置持久化：应用私有目录下的 JSON 文件。
///
/// 写入采用「临时文件 + 重命名」，避免进程被杀时留下半个文件。
library;

import 'dart:convert';
import 'dart:io';

import 'app_settings.dart';

class SettingsStore {
  SettingsStore(this.file);

  final File file;

  /// 读取设置；文件不存在或损坏时返回默认值。
  Future<AppSettings> load() async {
    try {
      if (!await file.exists()) return AppSettings.defaults;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return AppSettings.defaults;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return AppSettings.defaults;
      return AppSettings.fromJson(decoded);
    } on FormatException {
      return AppSettings.defaults;
    } on FileSystemException {
      return AppSettings.defaults;
    }
  }

  Future<void> save(AppSettings settings) async {
    final directory = file.parent;
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(settings.toJson()),
      flush: true,
    );
    await temporary.rename(file.path);
  }
}
