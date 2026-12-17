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
    expect(settings.readingFont, ReadingFont.sans);
    expect(settings.readingScale, ReadingScale.standard);
    expect(settings.cacheLimit, 200);
    expect(settings.recentSearches, isEmpty);
    expect(settings.dailyBudgetEnabled, isTrue);
    expect(settings.webOpenMode, WebOpenMode.inApp);
    expect(settings.webBrowserPackage, isNull);
  });

  test('每日预算开关与浏览器选择可持久化', () async {
    const settings = AppSettings(
      dailyBudgetEnabled: false,
      webOpenMode: WebOpenMode.customTabs,
      webBrowserPackage: 'com.android.chrome',
    );
    await store.save(settings);
    final loaded = await store.load();
    expect(loaded.dailyBudgetEnabled, isFalse);
    expect(loaded.webOpenMode, WebOpenMode.customTabs);
    expect(loaded.webBrowserPackage, 'com.android.chrome');
  });

  test('非法浏览器包名被拒绝，回退系统默认', () async {
    await File('${directory.path}/settings.json').writeAsString(
      '{"webOpenMode":"external","webBrowserPackage":"javascript:alert(1)"}',
    );
    final settings = await store.load();
    expect(settings.webOpenMode, WebOpenMode.external);
    expect(settings.webBrowserPackage, isNull);
  });

  test('最近搜索去重、保留 6 条并可持久化', () async {
    var settings = const AppSettings();
    for (final query in <String>['一', '二', '三', '四', '五', '六', '七']) {
      settings = settings.withRecentSearch(query);
    }
    expect(settings.recentSearches, <String>['七', '六', '五', '四', '三', '二']);
    settings = settings.withRecentSearch('五');
    expect(settings.recentSearches, <String>['五', '七', '六', '四', '三', '二']);

    await store.save(settings);
    final loaded = await store.load();
    expect(loaded.recentSearches, settings.recentSearches);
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
    expect(settings.readingFont, ReadingFont.sans);
    expect(settings.readingScale, ReadingScale.standard);
    expect(settings.cacheLimit, 200);
  });

  test('部分字段缺失时保留其它字段', () async {
    await File('${directory.path}/settings.json')
        .writeAsString('{"theme":"dark"}');
    final settings = await store.load();
    expect(settings.theme, ThemePreference.dark);
    expect(settings.readingFont, ReadingFont.sans);
  });

  test('默认未同意统计，同意前不上报', () async {
    final settings = await store.load();
    expect(settings.analyticsEnabled, isTrue);
    expect(settings.hasAnalyticsConsent, isFalse);
    expect(settings.analyticsActive, isFalse);
    expect(settings.analyticsDeviceId, isNull);
  });

  test('隐私同意、开关与匿名标识可持久化', () async {
    const settings = AppSettings(
      analyticsConsentVersion: AppSettings.privacyVersion,
      analyticsEnabled: false,
      analyticsDeviceId: '0123456789abcdef0123456789abcdef',
    );
    await store.save(settings);
    final loaded = await store.load();
    expect(loaded.hasAnalyticsConsent, isTrue);
    expect(loaded.analyticsEnabled, isFalse);
    expect(loaded.analyticsActive, isFalse);
    expect(loaded.analyticsDeviceId, '0123456789abcdef0123456789abcdef');
  });

  test('非法统计标识被拒绝', () async {
    await File('${directory.path}/settings.json').writeAsString(
      '{"analyticsDeviceId":"not-a-valid-id","analyticsConsentVersion":1}',
    );
    final settings = await store.load();
    expect(settings.analyticsDeviceId, isNull);
    expect(settings.hasAnalyticsConsent, isTrue);
  });

  test('公告已读记录可持久化并容错解析', () async {
    const settings = AppSettings(
      seenAnnouncementIds: <int>[42, 7],
      announcementDailySeen: <String, String>{'9': '2026-12-17'},
    );
    await store.save(settings);
    final loaded = await store.load();
    expect(loaded.seenAnnouncementIds, <int>[42, 7]);
    expect(loaded.announcementDailySeen['9'], '2026-12-17');

    await File('${directory.path}/settings.json').writeAsString(
      '{"seenAnnouncementIds":[-1,"x",3],"announcementDailySeen":{"a":"bad","2":"2026-12-17"}}',
    );
    final tolerant = await store.load();
    expect(tolerant.seenAnnouncementIds, <int>[3]);
    expect(tolerant.announcementDailySeen, <String, String>{'2': '2026-12-17'});
  });
}
