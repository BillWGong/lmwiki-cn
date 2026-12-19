"""SQLite 存储：单文件、可备份、无需额外服务。"""

from __future__ import annotations

import os
import sqlite3
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from typing import Iterator

TABLES = """
CREATE TABLE IF NOT EXISTS banners (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    image_url TEXT NOT NULL,
    target_type TEXT NOT NULL,
    target TEXT,
    sort INTEGER NOT NULL DEFAULT 0,
    enabled INTEGER NOT NULL DEFAULT 1,
    starts_at TEXT,
    ends_at TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS announcements (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    body TEXT NOT NULL DEFAULT '',
    kind TEXT NOT NULL DEFAULT 'notice',
    enabled INTEGER NOT NULL DEFAULT 1,
    starts_at TEXT,
    ends_at TEXT,
    frequency TEXT NOT NULL DEFAULT 'once',
    min_version TEXT,
    max_version TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS installations (
    id TEXT PRIMARY KEY,
    first_seen TEXT NOT NULL,
    last_seen TEXT NOT NULL,
    app_version TEXT,
    platform TEXT
);

CREATE TABLE IF NOT EXISTS events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    installation_id TEXT NOT NULL,
    name TEXT NOT NULL,
    app_version TEXT,
    platform TEXT,
    username TEXT,
    slug TEXT,
    day TEXT NOT NULL,
    created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS request_stats (
    day TEXT PRIMARY KEY,
    requests INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS config (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS releases (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    version_name TEXT NOT NULL,
    version_code INTEGER NOT NULL,
    channel TEXT NOT NULL DEFAULT 'stable',
    status TEXT NOT NULL DEFAULT 'draft',
    changelog TEXT NOT NULL DEFAULT '',
    apk_url TEXT NOT NULL,
    apk_size INTEGER NOT NULL,
    sha256 TEXT NOT NULL,
    abi TEXT NOT NULL,
    min_version_code INTEGER NOT NULL DEFAULT 0,
    package_name TEXT,
    min_sdk INTEGER,
    storage_name TEXT,
    manifest_signature TEXT,
    signing_key_id TEXT,
    published_at TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
"""

# 唯一索引承担去重：启动/前台每天每安装一次，登录每天每用户一次。
# 同一天内重复打开词条仍逐次计数，用于观察词条热度变化。
INDEXES = """
CREATE INDEX IF NOT EXISTS idx_events_day ON events(day);
CREATE INDEX IF NOT EXISTS idx_events_install ON events(installation_id);
CREATE INDEX IF NOT EXISTS idx_events_name_day ON events(name, day);
CREATE INDEX IF NOT EXISTS idx_events_slug_day ON events(slug, day);
CREATE INDEX IF NOT EXISTS idx_events_username ON events(username);

CREATE UNIQUE INDEX IF NOT EXISTS ux_events_app_open_day
    ON events(installation_id, day) WHERE name = 'app_open';
CREATE UNIQUE INDEX IF NOT EXISTS ux_events_foreground_day
    ON events(installation_id, day) WHERE name = 'app_foreground';
CREATE UNIQUE INDEX IF NOT EXISTS ux_events_login_day
    ON events(username, day) WHERE name = 'session_signed_in';
"""

_DEDUPE = """
DELETE FROM events WHERE name = 'app_open' AND id NOT IN (
    SELECT MIN(id) FROM events WHERE name = 'app_open'
    GROUP BY installation_id, day
);
DELETE FROM events WHERE name = 'app_foreground' AND id NOT IN (
    SELECT MIN(id) FROM events WHERE name = 'app_foreground'
    GROUP BY installation_id, day
);
DELETE FROM events WHERE name = 'session_signed_in' AND username IS NOT NULL
    AND id NOT IN (
        SELECT MIN(id) FROM events
        WHERE name = 'session_signed_in' AND username IS NOT NULL
        GROUP BY username, day
    );
"""


def database_path() -> str:
    return os.environ.get("LMWIKI_DB_PATH", "lmwiki_admin.db")


def retention_days() -> int:
    """原始事件保留天数（ADR 0031）；聚合统计不随原始事件删除。"""
    raw = os.environ.get("LMWIKI_EVENT_RETENTION_DAYS", "90")
    try:
        value = int(raw)
    except ValueError:
        value = 90
    return max(7, min(value, 3650))


@contextmanager
def connect() -> Iterator[sqlite3.Connection]:
    connection = sqlite3.connect(database_path())
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA journal_mode=WAL")
    try:
        yield connection
        connection.commit()
    finally:
        connection.close()


def _migrate(connection: sqlite3.Connection) -> None:
    columns = {
        row["name"] for row in connection.execute("PRAGMA table_info(events)")
    }
    if "username" not in columns:
        connection.execute("ALTER TABLE events ADD COLUMN username TEXT")
    if "slug" not in columns:
        connection.execute("ALTER TABLE events ADD COLUMN slug TEXT")
    # 旧库可能已有重复事件；先合并再去重，避免唯一索引创建失败。
    connection.executescript(_DEDUPE)
    connection.executescript(INDEXES)


RELEASE_INDEXES = """
CREATE INDEX IF NOT EXISTS idx_releases_lookup
    ON releases(status, channel, abi, version_code);
CREATE INDEX IF NOT EXISTS idx_releases_version
    ON releases(version_code);
"""


def init_db() -> None:
    with connect() as connection:
        connection.executescript(TABLES)
        connection.executescript(RELEASE_INDEXES)
        _migrate(connection)


def data_dir() -> str:
    path = os.environ.get("LMWIKI_DB_PATH", "lmwiki_admin.db")
    return os.path.dirname(os.path.abspath(path))


def releases_dir() -> str:
    configured = os.environ.get("LMWIKI_RELEASE_DIR", "").strip()
    return configured or os.path.join(data_dir(), "releases")


def prune_events(connection: sqlite3.Connection) -> int:
    cutoff = (
        datetime.now(timezone.utc).date() - timedelta(days=retention_days())
    ).isoformat()
    cursor = connection.execute("DELETE FROM events WHERE day < ?", (cutoff,))
    return cursor.rowcount if cursor.rowcount > 0 else 0
