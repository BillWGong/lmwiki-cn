/// 测试用内存设置存储，避免在伪异步环境里做真实文件 I/O。
library;

import 'dart:io';

import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/settings_store.dart';

class MemorySettingsStore extends SettingsStore {
  MemorySettingsStore([this._settings = AppSettings.defaults])
    : super(File('/dev/null'));

  AppSettings _settings;

  @override
  Future<AppSettings> load() async => _settings;

  @override
  Future<void> save(AppSettings settings) async {
    _settings = settings;
  }
}
