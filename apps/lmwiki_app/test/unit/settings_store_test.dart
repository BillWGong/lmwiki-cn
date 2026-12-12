/// 设置读写：持久化、容错与默认值。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/app_settings.dart';
import 'package:lmwiki_app/core/settings_store.dart';

void main() {
  late Directory directory;
  late SettingsStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('lmwiki_settings');
    store = SettingsStore(File('${directory.path}/settings.json'));
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('文件不存在时返回默认值', () async {
    final settings = await store.load();
    expect(settings.theme, ThemePreference.system);
    expect(settings.readingFont, ReadingFont.serif);
    expect(settings.readingScale, ReadingScale.standard);
    expect(settings.cacheLimit, 200);
  });

  test('写入后可完整读回', () async {
    const settings = AppSettings(
      theme: ThemePreference.dark,
      readingFont: ReadingFont.sans,
      readingScale: ReadingScale.larger,
      cacheLimit: 500,
    );
    await store.save(settings);
    final loaded = await store.load();
    expect(loaded.theme, ThemePreference.dark);
    expect(loaded.readingFont, ReadingFont.sans);
    expect(loaded.readingScale, ReadingScale.larger);
    expect(loaded.cacheLimit, 500);
  });

  test('写入使用临时文件，不残留半成品', () async {
    await store.save(const AppSettings(theme: ThemePreference.light));
    final files = directory
        .listSync()
        .map((FileSystemEntity e) => e.path)
        .toList();
    expect(files.any((String path) => path.endsWith('.tmp')), isFalse);
    expect(files.any((String path) => path.endsWith('settings.json')), isTrue);
  });

  test('损坏的 JSON 回退默认值，不抛异常', () async {
    await File('${directory.path}/settings.json').writeAsString('{not json');
    final settings = await store.load();
    expect(settings.theme, ThemePreference.system);
  });

  test('未知枚举值与越界上限回退默认值', () async {
    await File('${directory.path}/settings.json').writeAsString(
      '{"theme":"neon","readingFont":"mono","readingScale":"huge","cacheLimit":99999}',
    );
    final settings = await store.load();
    expect(settings.theme, ThemePreference.system);
    expect(settings.readingFont, ReadingFont.serif);
    expect(settings.readingScale, ReadingScale.standard);
    expect(settings.cacheLimit, 200);
  });

  test('部分字段缺失时保留其它字段', () async {
    await File('${directory.path}/settings.json')
        .writeAsString('{"theme":"dark"}');
    final settings = await store.load();
    expect(settings.theme, ThemePreference.dark);
    expect(settings.readingFont, ReadingFont.serif);
  });
}
