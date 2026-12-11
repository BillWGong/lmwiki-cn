/// SQLite schema 与迁移。
///
/// 表结构以 `docs/DATA_MODEL.md` 为准；FTS5 的建表 SQL 由本文件显式维护（ADR 0008）。
library;

import 'package:sqlite3/sqlite3.dart';

/// 当前 schema 版本。
const int schemaVersion = 1;

/// 建立全部表与索引。
void createSchema(Database db) {
  db.execute('PRAGMA foreign_keys = ON');
  db.execute('''
CREATE TABLE IF NOT EXISTS article_index (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  page_id INTEGER UNIQUE,
  identity_source TEXT NOT NULL DEFAULT 'slug',
  slug TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  title_norm TEXT NOT NULL,
  primary_status TEXT NOT NULL DEFAULT 'unknown',
  source_status TEXT NOT NULL DEFAULT 'unknown',
  existence_status TEXT NOT NULL DEFAULT 'unknown',
  media_type TEXT NOT NULL DEFAULT 'unknown',
  tier TEXT NOT NULL DEFAULT 'unknown',
  state TEXT NOT NULL DEFAULT 'active',
  last_modified_hint TEXT,
  miss_count INTEGER NOT NULL DEFAULT 0,
  indexed_at TEXT NOT NULL,
  last_seen_in_index TEXT NOT NULL
)
''');
  db.execute(
      'CREATE INDEX IF NOT EXISTS idx_article_title_norm ON article_index(title_norm)');
  db.execute(
      'CREATE INDEX IF NOT EXISTS idx_article_state ON article_index(state)');
  db.execute(
      'CREATE INDEX IF NOT EXISTS idx_article_tier ON article_index(tier)');

  db.execute('''
CREATE TABLE IF NOT EXISTS article_document (
  article_id INTEGER PRIMARY KEY REFERENCES article_index(id) ON DELETE CASCADE,
  page_id INTEGER,
  slug TEXT NOT NULL,
  url TEXT NOT NULL,
  title TEXT,
  tags_json TEXT NOT NULL,
  revision INTEGER,
  schema_version INTEGER NOT NULL,
  parser_version TEXT NOT NULL,
  content_hash TEXT NOT NULL,
  fetched_at TEXT NOT NULL,
  metadata_json TEXT NOT NULL,
  blocks_json TEXT NOT NULL,
  attachments_json TEXT NOT NULL,
  diagnostics_json TEXT NOT NULL,
  source_json TEXT,
  plain_text TEXT
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS article_metadata (
  article_id INTEGER PRIMARY KEY REFERENCES article_index(id) ON DELETE CASCADE,
  created_at TEXT,
  created_by TEXT,
  last_edited_at TEXT,
  last_edited_by TEXT,
  rewritten INTEGER NOT NULL DEFAULT 0,
  provenance_json TEXT NOT NULL DEFAULT '{}'
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS article_tag (
  article_id INTEGER NOT NULL REFERENCES article_index(id) ON DELETE CASCADE,
  tag TEXT NOT NULL,
  kind TEXT NOT NULL DEFAULT 'unknown',
  PRIMARY KEY (article_id, tag)
)
''');
  db.execute(
      'CREATE INDEX IF NOT EXISTS idx_article_tag_tag ON article_tag(tag)');

  db.execute('''
CREATE TABLE IF NOT EXISTS tag_dictionary (
  tag TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  first_seen_at TEXT NOT NULL,
  page_count INTEGER NOT NULL DEFAULT 0
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS content_restriction (
  article_id INTEGER PRIMARY KEY REFERENCES article_index(id) ON DELETE CASCADE,
  tier TEXT NOT NULL,
  reasons_json TEXT NOT NULL,
  decided_at TEXT NOT NULL,
  decided_by TEXT NOT NULL
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS bookmark (
  article_id INTEGER PRIMARY KEY,
  slug_at_save TEXT NOT NULL,
  title_at_save TEXT NOT NULL,
  note TEXT,
  created_at TEXT NOT NULL,
  archived_at TEXT
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS reading_history (
  article_id INTEGER PRIMARY KEY,
  last_read_at TEXT NOT NULL,
  read_count INTEGER NOT NULL DEFAULT 1,
  scroll_progress REAL,
  excluded INTEGER NOT NULL DEFAULT 0
)
''');
  db.execute(
      'CREATE INDEX IF NOT EXISTS idx_history_time ON reading_history(last_read_at DESC)');

  db.execute('''
CREATE TABLE IF NOT EXISTS slug_alias (
  old_slug TEXT PRIMARY KEY,
  new_slug TEXT NOT NULL,
  observed_at TEXT NOT NULL,
  expires_at TEXT
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS sync_state (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS sync_run (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  started_at TEXT NOT NULL,
  finished_at TEXT,
  phase TEXT NOT NULL,
  candidates INTEGER NOT NULL DEFAULT 0,
  succeeded INTEGER NOT NULL DEFAULT 0,
  failed INTEGER NOT NULL DEFAULT 0,
  aborted_reason TEXT
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS request_budget (
  day TEXT PRIMARY KEY,
  used INTEGER NOT NULL
)
''');

  db.execute('''
CREATE TABLE IF NOT EXISTS merge_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  from_article_id INTEGER NOT NULL,
  into_article_id INTEGER NOT NULL,
  page_id INTEGER,
  reason TEXT NOT NULL,
  merged_at TEXT NOT NULL
)
''');

  // ---- 搜索：内容表 + FTS5 external content（单字切分后写入） ----
  db.execute('''
CREATE TABLE IF NOT EXISTS search_title_content (
  id INTEGER PRIMARY KEY,
  title TEXT NOT NULL,
  tags TEXT NOT NULL,
  aliases TEXT NOT NULL
)
''');
  db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS search_title USING fts5(
  title, tags, aliases,
  content='search_title_content', content_rowid='id', tokenize='unicode61'
)
''');
  db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS search_title_trigram USING fts5(
  title,
  content='search_title_content', content_rowid='id', tokenize='trigram'
)
''');
  db.execute('''
CREATE TABLE IF NOT EXISTS search_body_content (
  id INTEGER PRIMARY KEY,
  body TEXT NOT NULL
)
''');
  db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS search_body USING fts5(
  body,
  content='search_body_content', content_rowid='id', tokenize='unicode61'
)
''');
}

/// 迁移入口：`user_version` 单调递增。
void migrate(Database db) {
  final current = db.userVersion;
  if (current > schemaVersion) {
    throw StateError('数据库版本 $current 高于当前支持的 $schemaVersion');
  }
  if (current == 0) {
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('BEGIN IMMEDIATE');
    try {
      createSchema(db);
      db.userVersion = schemaVersion;
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return;
  }
  // 未来版本在此按 current 逐级迁移。
}
