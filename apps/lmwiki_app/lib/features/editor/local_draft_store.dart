/// 本地编辑草稿（Phase 5.1）。
///
/// 只保存在应用私有目录的 JSON 文件中：不上传、不进入 SQLite、
/// 不参与同步，也不包含任何凭据。正式发布仍由官方网页完成。
library;

import 'dart:convert';
import 'dart:io';

/// 一份本地草稿。
final class LocalDraft {
  const LocalDraft({
    required this.slug,
    required this.title,
    required this.source,
    required this.savedAt,
  });

  final String slug;
  final String title;
  final String source;
  final DateTime savedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'slug': slug,
    'title': title,
    'source': source,
    'savedAt': savedAt.toUtc().toIso8601String(),
  };

  static LocalDraft? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final slug = raw['slug'];
    final source = raw['source'];
    if (slug is! String || source is! String) return null;
    return LocalDraft(
      slug: slug,
      title: raw['title'] is String ? raw['title']! as String : '',
      source: source,
      savedAt:
          DateTime.tryParse('${raw['savedAt']}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

class LocalDraftStore {
  LocalDraftStore(this.file);

  final File file;

  Map<String, LocalDraft> _readAll() {
    if (!file.existsSync()) return <String, LocalDraft>{};
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return <String, LocalDraft>{};
      final result = <String, LocalDraft>{};
      for (final entry in decoded.entries) {
        final draft = LocalDraft.fromJson(entry.value);
        if (draft != null) result['${entry.key}'] = draft;
      }
      return result;
    } catch (_) {
      return <String, LocalDraft>{};
    }
  }

  LocalDraft? load(String slug) => _readAll()[_key(slug)];

  void save(LocalDraft draft) {
    final all = _readAll();
    all[_key(draft.slug)] = draft;
    _write(all);
  }

  void delete(String slug) {
    final all = _readAll();
    all.remove(_key(slug));
    _write(all);
  }

  void _write(Map<String, LocalDraft> all) {
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(
      jsonEncode(<String, Object?>{
        for (final entry in all.entries) entry.key: entry.value.toJson(),
      }),
      flush: true,
    );
    temp.renameSync(file.path);
  }

  static String _key(String slug) {
    final trimmed = slug.trim();
    return trimmed.isEmpty ? 'draft' : trimmed;
  }
}
