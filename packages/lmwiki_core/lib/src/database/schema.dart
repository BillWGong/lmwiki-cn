/// SQLite schema 与迁移。
///
/// 表结构以 `docs/DATA_MODEL.md` 为准；FTS5 的建表 SQL 由本文件显式维护（ADR 0008）。
library;

import 'package:sqlite3/sqlite3.dart';

/// 当前 schema 版本。
///
/// v2：搜索内容表改名，避开 FTS5 影子表命名（`*_content`），
/// 否则在系统 SQLite 上写入会被拒绝。
/// v3：正文缓存增加「需要重新验证」标记，用于首页最近编辑等已知变更提醒。
/// v4：搜索分词改为完整 Unicode 字母（修复越南语等带变音符标题被拆碎），
/// 无表结构变更；升级后重建派生搜索索引，不影响收藏、历史与正文缓存。
const int schemaVersion = 4;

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
  plain_text TEXT,
  needs_revalidate INTEGER NOT NULL DEFAULT 0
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
  createSearchTables(db);
}

/// 建立搜索索引表。
///
/// 内容表名**不得**使用 `<fts>_content`：SQLite 会把该名字识别为 FTS5
/// 影子表并拒绝写入（实测 3.54 报 `table ... may not be modified`）。
void createSearchTables(Database db) {
  db.execute('''
CREATE TABLE IF NOT EXISTS search_title_source (
  id INTEGER PRIMARY KEY,
  title TEXT NOT NULL,
  tags TEXT NOT NULL,
  aliases TEXT NOT NULL
)
''');
  // `remove_diacritics 2` 折叠越南语等二次变音符（如 `chuyện` → `chuyen`），
  // 带/不带变音符的查询可以互相命中（SEARCH-01）。
  db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS search_title USING fts5(
  title, tags, aliases,
  content='search_title_source', content_rowid='id',
  tokenize='unicode61 remove_diacritics 2'
)
''');
  db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS search_title_trigram USING fts5(
  title,
  content='search_title_source', content_rowid='id', tokenize='trigram'
)
''');
  db.execute('''
CREATE TABLE IF NOT EXISTS search_body_source (
  id INTEGER PRIMARY KEY,
  body TEXT NOT NULL
)
''');
  db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS search_body USING fts5(
  body,
  content='search_body_source', content_rowid='id',
  tokenize='unicode61 remove_diacritics 2'
)
''');
}

/// 删除并重建搜索索引表（用于迁移后重建，索引是可再生的派生数据）。
void recreateSearchTables(Database db) {
  for (final name in <String>[
    'search_title',
    'search_title_trigram',
    'search_body',
    'search_title_source',
    'search_body_source',
    // v1 使用的旧内容表名，可能以影子表形式残留。
    'search_title_content',
    'search_body_content',
  ]) {
    db.execute('DROP TABLE IF EXISTS $name');
  }
  createSearchTables(db);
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
  if (current == 1) {
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('BEGIN IMMEDIATE');
    try {
      recreateSearchTables(db);
      _addDocumentRevalidateColumn(db);
      db.userVersion = schemaVersion;
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return;
  }
  if (current == 2) {
    db.execute('BEGIN IMMEDIATE');
    try {
      _addDocumentRevalidateColumn(db);
      db.userVersion = schemaVersion;
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return;
  }
  if (current == 3) {
    // v4 无表结构变更；分词变化后的搜索索引重建由 open() 统一执行。
    db.execute('BEGIN IMMEDIATE');
    try {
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

/// v3：旧库补列。默认 0，不强制所有缓存立刻重新验证。
void _addDocumentRevalidateColumn(Database db) {
  final columns = db
      .select('PRAGMA table_info(article_document)')
      .map((Row row) => row['name'] as String)
      .toSet();
  if (columns.contains('needs_revalidate')) return;
  db.execute(
      'ALTER TABLE article_document ADD COLUMN needs_revalidate INTEGER NOT NULL DEFAULT 0');
}

/// 该版本升级后需要重建搜索索引（调用方负责随后执行重建）。
///
/// v4 修改了 `segmentForFts` 的 Unicode 分词规则，旧 FTS 内容表与新查询
/// 不再一致，因此所有 v1–v3 旧库升级后都必须从原表重建派生索引。
bool needsSearchRebuild(int fromVersion) => fromVersion < 4;
