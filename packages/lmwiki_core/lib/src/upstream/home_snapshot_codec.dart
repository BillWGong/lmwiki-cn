/// 首页快照的本地持久化编码。
///
/// 只保存公开首页模块，用于请求预算耗尽或离线时继续展示上次成功内容；
/// 受限词条在写入前已由 Repository 过滤（CONTENT_POLICY）。
library;

import 'dart:convert';

import 'home_adapter.dart';

String encodeHomeSnapshot(HomeSnapshot snapshot) {
  return jsonEncode(<String, Object?>{
    'version': 1,
    'stats': <String, Object?>{
      'totalArticles': snapshot.stats.totalArticles,
      'weeklyCreated': snapshot.stats.weeklyCreated,
      'workingArticles': snapshot.stats.workingArticles,
    },
    'found': <Object?>[
      for (final HomeFoundEntry entry in snapshot.found)
        <String, Object?>{
          'slug': entry.slug,
          'title': entry.title,
          'url': entry.url,
          'monthLabel': entry.monthLabel,
          'dateLabel': entry.dateLabel,
          'actors': entry.actors,
          'phrase': entry.phrase,
        },
    ],
    'notices': <Object?>[
      for (final HomeNotice notice in snapshot.notices)
        <String, Object?>{
          'title': notice.title,
          'slug': notice.slug,
          'url': notice.url,
          'publishedAt': notice.publishedAt?.toUtc().toIso8601String(),
          'author': notice.author,
          'summary': notice.summary,
        },
    ],
    'recentCreated': <Object?>[
      for (final HomeRecentCreated entry in snapshot.recentCreated)
        <String, Object?>{
          'slug': entry.slug,
          'title': entry.title,
          'url': entry.url,
          'tags': entry.tags,
        },
    ],
    'recentEdits': <Object?>[
      for (final HomeRecentEdit entry in snapshot.recentEdits)
        <String, Object?>{
          'slug': entry.slug,
          'title': entry.title,
          'url': entry.url,
          'editor': <String, Object?>{
            'name': entry.editor.name,
            'userId': entry.editor.userId,
            'profileUrl': entry.editor.profileUrl,
            'avatarUrl': entry.editor.avatarUrl,
            'karmaUrl': entry.editor.karmaUrl,
          },
          'editedAt': entry.editedAt?.toUtc().toIso8601String(),
        },
    ],
    'fetchedAt': snapshot.fetchedAt.toUtc().toIso8601String(),
    'sourceUrl': snapshot.sourceUrl,
    'missingModules': snapshot.missingModules,
  });
}

HomeSnapshot? decodeHomeSnapshot(String source) {
  final Object? raw;
  try {
    raw = jsonDecode(source);
  } on FormatException {
    return null;
  }
  final map = _map(raw);
  if (map == null || map['version'] != 1) return null;

  final stats = _map(map['stats']);
  final fetchedAt = _date(map['fetchedAt']);
  final sourceUrl = _string(map['sourceUrl']);
  if (stats == null || fetchedAt == null || sourceUrl == null) return null;

  return HomeSnapshot(
    stats: HomeStats(
      totalArticles: _int(stats['totalArticles']),
      weeklyCreated: _int(stats['weeklyCreated']),
      workingArticles: _int(stats['workingArticles']),
    ),
    found: _found(map['found']),
    notices: _notices(map['notices']),
    recentCreated: _recentCreated(map['recentCreated']),
    recentEdits: _recentEdits(map['recentEdits']),
    fetchedAt: fetchedAt,
    sourceUrl: sourceUrl,
    missingModules: _strings(map['missingModules']),
  );
}

List<HomeFoundEntry> _found(Object? raw) {
  final items = <HomeFoundEntry>[];
  for (final Object? item in _list(raw)) {
    final map = _map(item);
    if (map == null) continue;
    final slug = _string(map['slug']);
    final title = _string(map['title']);
    if (slug == null || title == null) continue;
    items.add(
      HomeFoundEntry(
        slug: slug,
        title: title,
        url: _string(map['url']) ?? '',
        monthLabel: _string(map['monthLabel']),
        dateLabel: _string(map['dateLabel']),
        actors: _strings(map['actors']),
        phrase: _string(map['phrase']) ?? '',
      ),
    );
  }
  return items;
}

List<HomeNotice> _notices(Object? raw) {
  final items = <HomeNotice>[];
  for (final Object? item in _list(raw)) {
    final map = _map(item);
    if (map == null) continue;
    final title = _string(map['title']);
    if (title == null) continue;
    items.add(
      HomeNotice(
        title: title,
        slug: _string(map['slug']) ?? '',
        url: _string(map['url']) ?? '',
        publishedAt: _date(map['publishedAt']),
        author: _string(map['author']),
        summary: _string(map['summary']) ?? '',
      ),
    );
  }
  return items;
}

List<HomeRecentCreated> _recentCreated(Object? raw) {
  final items = <HomeRecentCreated>[];
  for (final Object? item in _list(raw)) {
    final map = _map(item);
    if (map == null) continue;
    final slug = _string(map['slug']);
    final title = _string(map['title']);
    if (slug == null || title == null) continue;
    items.add(
      HomeRecentCreated(
        slug: slug,
        title: title,
        url: _string(map['url']) ?? '',
        tags: _strings(map['tags']),
      ),
    );
  }
  return items;
}

List<HomeRecentEdit> _recentEdits(Object? raw) {
  final items = <HomeRecentEdit>[];
  for (final Object? item in _list(raw)) {
    final map = _map(item);
    if (map == null) continue;
    final slug = _string(map['slug']);
    final title = _string(map['title']);
    if (slug == null || title == null) continue;
    items.add(
      HomeRecentEdit(
        slug: slug,
        title: title,
        url: _string(map['url']) ?? '',
        editor: _editor(map['editor']),
        editedAt: _date(map['editedAt']),
      ),
    );
  }
  return items;
}

HomeUser _editor(Object? raw) {
  final map = _map(raw);
  if (map == null) return const HomeUser(name: '');
  return HomeUser(
    name: _string(map['name']) ?? '',
    userId: _int(map['userId']),
    profileUrl: _string(map['profileUrl']),
    avatarUrl: _string(map['avatarUrl']),
    karmaUrl: _string(map['karmaUrl']),
  );
}

Map<String, Object?>? _map(Object? raw) {
  if (raw is Map<String, Object?>) return raw;
  if (raw is Map) {
    return <String, Object?>{
      for (final MapEntry<Object?, Object?> entry in raw.entries)
        if (entry.key is String) entry.key! as String: entry.value,
    };
  }
  return null;
}

List<Object?> _list(Object? raw) => raw is List ? raw : const <Object?>[];

List<String> _strings(Object? raw) {
  final items = <String>[];
  for (final Object? item in _list(raw)) {
    if (item is String && item.isNotEmpty) items.add(item);
  }
  return items;
}

String? _string(Object? raw) => raw is String && raw.isNotEmpty ? raw : null;

int? _int(Object? raw) => raw is int ? raw : (raw is num ? raw.toInt() : null);

DateTime? _date(Object? raw) {
  if (raw is! String) return null;
  return DateTime.tryParse(raw)?.toUtc();
}
