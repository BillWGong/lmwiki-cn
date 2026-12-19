/// 搜索索引维护。
///
/// 三套索引（`docs/SEARCH_SPEC.md`）：
/// - `search_title`：unicode61 + 应用层单字切分，覆盖标题 / 标签 / 已确认别名；
/// - `search_title_trigram`：标题 trigram，补英文中缀；
/// - `search_body`：只覆盖允许持久化的本地正文缓存。
///
/// FTS5 使用 external content：内容表存放切分后的文本，原文本另存于 `article_index` /
/// `article_document`，查询结果一律从原表读取，避免把切分文本展示给用户。
library;

import 'package:sqlite3/sqlite3.dart';

/// 是否为 CJK 字符。
bool isCjk(int rune) =>
    (rune >= 0x4E00 && rune <= 0x9FFF) ||
    (rune >= 0x3400 && rune <= 0x4DBF) ||
    (rune >= 0xF900 && rune <= 0xFAFF) ||
    (rune >= 0x3040 && rune <= 0x30FF);

/// 单字切分：CJK 每个字之间插入空格，其余 Unicode 字母/数字保持整词。
///
/// `虚拟机的故事` → `虚 拟 机 的 故 事`；`CreepyEye GIF` → `creepyeye gif`；
/// `Bẽ bàng` → `bẽ bàng`（越南语等带变音符字母不得被当作分隔符）。
String segmentForFts(String text) {
  final buffer = StringBuffer();
  final token = StringBuffer();

  void flushToken() {
    if (token.isEmpty) return;
    buffer.write(token.toString().toLowerCase());
    buffer.write(' ');
    token.clear();
  }

  for (final rune in text.runes) {
    if (isCjk(rune)) {
      flushToken();
      buffer.write(String.fromCharCode(rune));
      buffer.write(' ');
    } else if (_isWordRune(rune)) {
      token.writeCharCode(rune);
    } else {
      flushToken();
    }
  }
  flushToken();
  return buffer.toString().trim();
}

/// Unicode 字母、组合变音符号、数字与下划线。
///
/// 旧实现只识别 `[A-Za-z0-9_]`，会把越南语 `bẽ bàng` 拆成 `b b ng`，
/// 导致带/不带变音符的查询无法互相命中（SEARCH-01）。
final RegExp _wordRunePattern = RegExp(r'[\p{L}\p{N}\p{M}_]', unicode: true);

bool _isWordRune(int rune) =>
    rune >= 0x80
        ? _wordRunePattern.hasMatch(String.fromCharCode(rune))
        : (rune >= 0x30 && rune <= 0x39) ||
            (rune >= 0x41 && rune <= 0x5A) ||
            (rune >= 0x61 && rune <= 0x7A) ||
            rune == 0x5F;

/// 把用户输入转为安全的 FTS5 短语查询。
///
/// 单字切分后整体加双引号，内部双引号加倍；不使用 NEAR/OR 等语法，
/// 避免把用户输入当查询语法执行。
String buildFtsPhrase(String text) {
  final segmented = segmentForFts(text);
  if (segmented.isEmpty) return '""';
  return '"${segmented.replaceAll('"', '""')}"';
}

/// 搜索索引写入器。
class SearchIndex {
  SearchIndex(this._db);

  final Database _db;

  void upsertTitle({
    required int id,
    required String title,
    required List<String> tags,
    List<String> aliases = const <String>[],
  }) {
    deleteTitle(id);
    final segmentedTitle = segmentForFts(title);
    final segmentedTags = tags.map(segmentForFts).join(' ');
    final segmentedAliases = aliases.map(segmentForFts).join(' ');
    _db.execute(
      'INSERT INTO search_title_source(id, title, tags, aliases) VALUES (?, ?, ?, ?)',
      <Object?>[id, segmentedTitle, segmentedTags, segmentedAliases],
    );
    _db.execute(
      'INSERT INTO search_title(rowid, title, tags, aliases) VALUES (?, ?, ?, ?)',
      <Object?>[id, segmentedTitle, segmentedTags, segmentedAliases],
    );
    _db.execute(
      'INSERT INTO search_title_trigram(rowid, title) VALUES (?, ?)',
      <Object?>[id, segmentedTitle],
    );
  }

  void deleteTitle(int id) {
    final rows = _db.select(
      'SELECT title, tags, aliases FROM search_title_source WHERE id = ?',
      <Object?>[id],
    );
    if (rows.isEmpty) return;
    final row = rows.first;
    _db.execute(
      "INSERT INTO search_title(search_title, rowid, title, tags, aliases) VALUES ('delete', ?, ?, ?, ?)",
      <Object?>[id, row['title'], row['tags'], row['aliases']],
    );
    _db.execute(
      "INSERT INTO search_title_trigram(search_title_trigram, rowid, title) VALUES ('delete', ?, ?)",
      <Object?>[id, row['title']],
    );
    _db.execute('DELETE FROM search_title_source WHERE id = ?', <Object?>[id]);
  }

  void upsertBody(int id, String body) {
    deleteBody(id);
    final segmented = segmentForFts(body);
    _db.execute(
      'INSERT INTO search_body_source(id, body) VALUES (?, ?)',
      <Object?>[id, segmented],
    );
    _db.execute(
      'INSERT INTO search_body(rowid, body) VALUES (?, ?)',
      <Object?>[id, segmented],
    );
  }

  void deleteBody(int id) {
    final rows = _db.select(
        'SELECT body FROM search_body_source WHERE id = ?', <Object?>[id]);
    if (rows.isEmpty) return;
    _db.execute(
      "INSERT INTO search_body(search_body, rowid, body) VALUES ('delete', ?, ?)",
      <Object?>[id, rows.first['body']],
    );
    _db.execute('DELETE FROM search_body_source WHERE id = ?', <Object?>[id]);
  }
}
