"""LMWiki CN Admin API。

公共接口只提供 Banner、公告与远程配置；统计接口需要管理员令牌。
所有时间使用 UTC ISO 8601；不记录 Cookie、正文或凭据。
登录事件可带 Wikidot 公开用户名，使用范围见 ADR 0031 与 docs/PRIVACY.md。
"""

from __future__ import annotations

import hmac
import os
import re
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field, ValidationError, field_validator, model_validator

from .apk_inspect import ApkInspectionError, inspect_apk_bytes
from .db import connect, init_db, prune_events, releases_dir
from .releases import (
    InvalidSigningKey,
    SigningNotConfigured,
    public_key_info,
    sign_manifest,
)

app = FastAPI(title="LMWiki CN Admin API", version="0.1.0")

_origins = [
    item.strip()
    for item in os.environ.get(
        "LMWIKI_ADMIN_ORIGINS", "http://localhost:5173"
    ).split(",")
    if item.strip()
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_origins,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)


def _now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def _today() -> str:
    return datetime.now(timezone.utc).date().isoformat()


def require_admin(authorization: Optional[str] = Header(default=None)) -> None:
    token = os.environ.get("LMWIKI_ADMIN_TOKEN", "")
    if not token:
        raise HTTPException(status_code=503, detail="admin token is not configured")
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="missing admin token")
    supplied = authorization[len("Bearer ") :]
    if not hmac.compare_digest(supplied, token):
        raise HTTPException(status_code=403, detail="invalid admin token")


@app.on_event("startup")
def _startup() -> None:
    init_db()
    with connect() as connection:
        prune_events(connection)


@app.middleware("http")
async def _count_requests(request: Request, call_next):
    response = await call_next(request)
    if request.url.path.startswith("/api/"):
        with connect() as connection:
            connection.execute(
                """
                INSERT INTO request_stats(day, requests) VALUES(?, 1)
                ON CONFLICT(day) DO UPDATE SET requests = requests + 1
                """,
                (_today(),),
            )
    return response


def _normalize_time(value: Optional[str]) -> Optional[str]:
    """把 ISO 8601 时间统一为 UTC（无时区按 UTC 处理）；空值视为未设置。"""
    if value is None:
        return None
    text = value.strip()
    if not text:
        return None
    try:
        parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError as error:
        raise ValueError("invalid timestamp, use ISO 8601") from error
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc).replace(microsecond=0).isoformat()


def _is_https_url(value: str) -> bool:
    from urllib.parse import urlparse

    try:
        parsed = urlparse(value)
    except ValueError:
        return False
    return parsed.scheme == "https" and bool(parsed.netloc) and "@" not in parsed.netloc


class BannerBody(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    image_url: str = Field(min_length=1, max_length=500, pattern=r"^https://\S+$")
    target_type: str = Field(pattern="^(article|forum|notice|external)$")
    target: Optional[str] = Field(default=None, max_length=500)
    sort: int = 0
    enabled: bool = True
    starts_at: Optional[str] = None
    ends_at: Optional[str] = None

    @field_validator("starts_at", "ends_at")
    @classmethod
    def _check_time(cls, value: Optional[str]) -> Optional[str]:
        return _normalize_time(value)

    @model_validator(mode="after")
    def _normalize(self) -> "BannerBody":
        if not _is_https_url(self.image_url):
            raise ValueError("image_url must be an https url")
        if self.target is not None:
            self.target = self.target.strip() or None
        if self.target_type == "external":
            if not self.target or not _is_https_url(self.target):
                raise ValueError("external banner requires an https target")
        elif self.target_type == "article" and self.target:
            self.target = self.target.lstrip("/")
        return self


class AnnouncementBody(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    body: str = Field(default="", max_length=4000)
    kind: str = Field(default="notice", pattern="^(notice|maintenance|urgent|update)$")
    enabled: bool = True
    starts_at: Optional[str] = None
    ends_at: Optional[str] = None
    frequency: str = Field(default="once", pattern="^(once|daily|launch|always)$")
    min_version: Optional[str] = Field(default=None, max_length=40)
    max_version: Optional[str] = Field(default=None, max_length=40)

    @field_validator("starts_at", "ends_at")
    @classmethod
    def _check_time(cls, value: Optional[str]) -> Optional[str]:
        return _normalize_time(value)

    @model_validator(mode="after")
    def _normalize(self) -> "AnnouncementBody":
        if self.min_version is not None:
            self.min_version = self.min_version.strip() or None
        if self.max_version is not None:
            self.max_version = self.max_version.strip() or None
        return self


class EventBody(BaseModel):
    """客户端事件。

    `username` 只随登录事件上报；`slug` 只随词条打开事件上报。
    正文、搜索词、IP、Cookie 一律不接收（ADR 0031）。
    """

    installation_id: str = Field(
        min_length=8, max_length=64, pattern=r"^[A-Za-z0-9_-]+$"
    )
    name: str = Field(
        pattern="^(app_open|app_foreground|article_open|session_signed_in)$"
    )
    app_version: Optional[str] = Field(default=None, max_length=40)
    platform: Optional[str] = Field(default=None, max_length=20)
    username: Optional[str] = Field(default=None, max_length=100)
    slug: Optional[str] = Field(
        default=None, max_length=200, pattern=r"^/?[A-Za-z0-9._~%/-]+$"
    )

    @model_validator(mode="after")
    def _normalize(self) -> "EventBody":
        if self.username is not None:
            self.username = self.username.strip()
            if not self.username or any(
                character in self.username for character in "<>\r\n\t"
            ):
                raise ValueError("invalid username")
        if self.slug is not None:
            self.slug = self.slug.lstrip("/")
            if not self.slug:
                raise ValueError("invalid slug")
        if self.name == "session_signed_in" and not self.username:
            raise ValueError("session_signed_in requires username")
        if self.name == "article_open" and not self.slug:
            raise ValueError("article_open requires slug")
        return self


class EventBatchBody(BaseModel):
    events: List[EventBody] = Field(min_length=1, max_length=20)


class ConfigBody(BaseModel):
    values: Dict[str, Any] = Field(default_factory=dict)


def _parse_time(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def _active(start: Optional[str], end: Optional[str]) -> bool:
    now = datetime.now(timezone.utc)
    start_at = _parse_time(start)
    end_at = _parse_time(end)
    if start_at is not None and start_at > now:
        return False
    if end_at is not None and end_at < now:
        return False
    return True


def _banner(row) -> Dict[str, Any]:
    return {
        "id": row["id"],
        "title": row["title"],
        "image_url": row["image_url"],
        "target_type": row["target_type"],
        "target": row["target"],
        "sort": row["sort"],
        "enabled": bool(row["enabled"]),
        "starts_at": row["starts_at"],
        "ends_at": row["ends_at"],
    }


def _announcement(row) -> Dict[str, Any]:
    return {
        "id": row["id"],
        "title": row["title"],
        "body": row["body"],
        "kind": row["kind"],
        "enabled": bool(row["enabled"]),
        "starts_at": row["starts_at"],
        "ends_at": row["ends_at"],
        "frequency": row["frequency"],
        "min_version": row["min_version"],
        "max_version": row["max_version"],
    }


@app.get("/api/v1/health")
def health() -> Dict[str, str]:
    return {"status": "ok", "time": _now()}


@app.get("/api/v1/config")
def public_config() -> Dict[str, Any]:
    with connect() as connection:
        banners = [
            _banner(row)
            for row in connection.execute(
                "SELECT * FROM banners WHERE enabled = 1 ORDER BY sort ASC, id DESC"
            )
            if _active(row["starts_at"], row["ends_at"])
        ]
        announcements = [
            _announcement(row)
            for row in connection.execute(
                "SELECT * FROM announcements WHERE enabled = 1 ORDER BY id DESC"
            )
            if _active(row["starts_at"], row["ends_at"])
        ]
        config_rows = connection.execute("SELECT key, value FROM config").fetchall()
    values: Dict[str, Any] = {}
    import json

    for row in config_rows:
        try:
            values[row["key"]] = json.loads(row["value"])
        except ValueError:
            values[row["key"]] = row["value"]
    return {"banners": banners, "announcements": announcements, "config": values}


_MAX_EVENTS_PER_DEVICE_DAY = 500


def _record_events(bodies: List[EventBody]) -> int:
    """写入事件并返回实际入库条数；重复的每日事件被唯一索引忽略。"""
    now = _now()
    day = _today()
    accepted = 0
    with connect() as connection:
        for body in bodies:
            used = connection.execute(
                "SELECT COUNT(*) AS total FROM events "
                "WHERE installation_id = ? AND day = ?",
                (body.installation_id, day),
            ).fetchone()["total"]
            if used >= _MAX_EVENTS_PER_DEVICE_DAY:
                raise HTTPException(status_code=429, detail="event limit exceeded")
            connection.execute(
                """
                INSERT INTO installations(id, first_seen, last_seen, app_version, platform)
                VALUES(?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    last_seen = excluded.last_seen,
                    app_version = excluded.app_version,
                    platform = excluded.platform
                """,
                (body.installation_id, now, now, body.app_version, body.platform),
            )
            cursor = connection.execute(
                """
                INSERT OR IGNORE INTO events(
                    installation_id, name, app_version, platform,
                    username, slug, day, created_at
                ) VALUES(?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    body.installation_id,
                    body.name,
                    body.app_version,
                    body.platform,
                    body.username,
                    body.slug,
                    day,
                    now,
                ),
            )
            if cursor.rowcount > 0:
                accepted += 1
        prune_events(connection)
    return accepted


@app.post("/api/v1/events")
def record_event(body: EventBody) -> Dict[str, Any]:
    accepted = _record_events([body])
    return {"status": "recorded", "accepted": accepted}


@app.post("/api/v1/events/batch")
def record_events(body: EventBatchBody) -> Dict[str, Any]:
    accepted = _record_events(body.events)
    return {"status": "recorded", "accepted": accepted}


@app.get("/api/v1/admin/banners", dependencies=[Depends(require_admin)])
def list_banners() -> List[Dict[str, Any]]:
    with connect() as connection:
        return [
            _banner(row)
            for row in connection.execute("SELECT * FROM banners ORDER BY sort, id")
        ]


@app.post("/api/v1/admin/banners", dependencies=[Depends(require_admin)])
def create_banner(body: BannerBody) -> Dict[str, Any]:
    now = _now()
    with connect() as connection:
        cursor = connection.execute(
            """
            INSERT INTO banners(title, image_url, target_type, target, sort, enabled,
                                starts_at, ends_at, created_at, updated_at)
            VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                body.title,
                body.image_url,
                body.target_type,
                body.target,
                body.sort,
                1 if body.enabled else 0,
                body.starts_at,
                body.ends_at,
                now,
                now,
            ),
        )
        row = connection.execute(
            "SELECT * FROM banners WHERE id = ?", (cursor.lastrowid,)
        ).fetchone()
    return _banner(row)


@app.patch(
    "/api/v1/admin/banners/{banner_id}", dependencies=[Depends(require_admin)]
)
def update_banner(banner_id: int, body: BannerBody) -> Dict[str, Any]:
    with connect() as connection:
        connection.execute(
            """
            UPDATE banners SET title = ?, image_url = ?, target_type = ?, target = ?,
                sort = ?, enabled = ?, starts_at = ?, ends_at = ?, updated_at = ?
            WHERE id = ?
            """,
            (
                body.title,
                body.image_url,
                body.target_type,
                body.target,
                body.sort,
                1 if body.enabled else 0,
                body.starts_at,
                body.ends_at,
                _now(),
                banner_id,
            ),
        )
        row = connection.execute(
            "SELECT * FROM banners WHERE id = ?", (banner_id,)
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="banner not found")
    return _banner(row)


@app.delete(
    "/api/v1/admin/banners/{banner_id}", dependencies=[Depends(require_admin)]
)
def delete_banner(banner_id: int) -> Dict[str, str]:
    with connect() as connection:
        connection.execute("DELETE FROM banners WHERE id = ?", (banner_id,))
    return {"status": "deleted"}


@app.get("/api/v1/admin/announcements", dependencies=[Depends(require_admin)])
def list_announcements() -> List[Dict[str, Any]]:
    with connect() as connection:
        return [
            _announcement(row)
            for row in connection.execute(
                "SELECT * FROM announcements ORDER BY id DESC"
            )
        ]


@app.post("/api/v1/admin/announcements", dependencies=[Depends(require_admin)])
def create_announcement(body: AnnouncementBody) -> Dict[str, Any]:
    now = _now()
    with connect() as connection:
        cursor = connection.execute(
            """
            INSERT INTO announcements(title, body, kind, enabled, starts_at, ends_at,
                                      frequency, min_version, max_version,
                                      created_at, updated_at)
            VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                body.title,
                body.body,
                body.kind,
                1 if body.enabled else 0,
                body.starts_at,
                body.ends_at,
                body.frequency,
                body.min_version,
                body.max_version,
                now,
                now,
            ),
        )
        row = connection.execute(
            "SELECT * FROM announcements WHERE id = ?", (cursor.lastrowid,)
        ).fetchone()
    return _announcement(row)


@app.patch(
    "/api/v1/admin/announcements/{announcement_id}",
    dependencies=[Depends(require_admin)],
)
def update_announcement(
    announcement_id: int, body: AnnouncementBody
) -> Dict[str, Any]:
    with connect() as connection:
        connection.execute(
            """
            UPDATE announcements SET title = ?, body = ?, kind = ?, enabled = ?,
                starts_at = ?, ends_at = ?, frequency = ?, min_version = ?,
                max_version = ?, updated_at = ?
            WHERE id = ?
            """,
            (
                body.title,
                body.body,
                body.kind,
                1 if body.enabled else 0,
                body.starts_at,
                body.ends_at,
                body.frequency,
                body.min_version,
                body.max_version,
                _now(),
                announcement_id,
            ),
        )
        row = connection.execute(
            "SELECT * FROM announcements WHERE id = ?", (announcement_id,)
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="announcement not found")
    return _announcement(row)


@app.delete(
    "/api/v1/admin/announcements/{announcement_id}",
    dependencies=[Depends(require_admin)],
)
def delete_announcement(announcement_id: int) -> Dict[str, str]:
    with connect() as connection:
        connection.execute(
            "DELETE FROM announcements WHERE id = ?", (announcement_id,)
        )
    return {"status": "deleted"}


@app.get("/api/v1/admin/config", dependencies=[Depends(require_admin)])
def get_config() -> Dict[str, Any]:
    with connect() as connection:
        rows = connection.execute("SELECT key, value FROM config").fetchall()
    import json

    result: Dict[str, Any] = {}
    for row in rows:
        try:
            result[row["key"]] = json.loads(row["value"])
        except ValueError:
            result[row["key"]] = row["value"]
    return result


@app.put("/api/v1/admin/config", dependencies=[Depends(require_admin)])
def put_config(body: ConfigBody) -> Dict[str, Any]:
    import json

    now = _now()
    with connect() as connection:
        for key, value in body.values.items():
            connection.execute(
                """
                INSERT INTO config(key, value, updated_at) VALUES(?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value,
                    updated_at = excluded.updated_at
                """,
                (key, json.dumps(value, ensure_ascii=False), now),
            )
    return get_config()


@app.get("/api/v1/admin/stats", dependencies=[Depends(require_admin)])
def stats(days: int = 30) -> Dict[str, Any]:
    days = max(1, min(days, 90))
    today = datetime.now(timezone.utc).date()
    since = (today - timedelta(days=days - 1)).isoformat()
    with connect() as connection:
        total_installations = connection.execute(
            "SELECT COUNT(*) AS total FROM installations"
        ).fetchone()["total"]
        dau = connection.execute(
            "SELECT COUNT(*) AS total FROM installations WHERE substr(last_seen, 1, 10) = ?",
            (today.isoformat(),),
        ).fetchone()["total"]
        wau = connection.execute(
            "SELECT COUNT(*) AS total FROM installations WHERE substr(last_seen, 1, 10) >= ?",
            ((today - timedelta(days=6)).isoformat(),),
        ).fetchone()["total"]
        mau = connection.execute(
            "SELECT COUNT(*) AS total FROM installations WHERE substr(last_seen, 1, 10) >= ?",
            ((today - timedelta(days=29)).isoformat(),),
        ).fetchone()["total"]
        versions = connection.execute(
            """
            SELECT COALESCE(app_version, 'unknown') AS version, COUNT(*) AS total
            FROM installations GROUP BY version ORDER BY total DESC
            """
        ).fetchall()
        requests = connection.execute(
            "SELECT day, requests FROM request_stats WHERE day >= ? ORDER BY day",
            (since,),
        ).fetchall()
        new_installs = connection.execute(
            "SELECT COUNT(*) AS total FROM installations WHERE substr(first_seen, 1, 10) >= ?",
            (since,),
        ).fetchone()["total"]
        daily = connection.execute(
            """
            SELECT day,
                   COUNT(DISTINCT installation_id) AS devices,
                   SUM(CASE WHEN name = 'article_open' THEN 1 ELSE 0 END) AS opens,
                   SUM(CASE WHEN name = 'session_signed_in' THEN 1 ELSE 0 END) AS logins
            FROM events WHERE day >= ?
            GROUP BY day ORDER BY day
            """,
            (since,),
        ).fetchall()
        logins = connection.execute(
            """
            SELECT username,
                   COUNT(*) AS events,
                   COUNT(DISTINCT day) AS days,
                   MIN(created_at) AS first_seen,
                   MAX(created_at) AS last_seen
            FROM events
            WHERE name = 'session_signed_in' AND username IS NOT NULL
            GROUP BY username
            ORDER BY last_seen DESC
            LIMIT 200
            """
        ).fetchall()
        articles = connection.execute(
            """
            SELECT slug,
                   COUNT(*) AS opens,
                   COUNT(DISTINCT installation_id) AS devices,
                   MAX(created_at) AS last_open
            FROM events
            WHERE name = 'article_open' AND slug IS NOT NULL AND day >= ?
            GROUP BY slug
            ORDER BY opens DESC, last_open DESC
            LIMIT 50
            """,
            (since,),
        ).fetchall()
        totals = connection.execute(
            """
            SELECT COUNT(DISTINCT installation_id) AS devices,
                   SUM(CASE WHEN name = 'article_open' THEN 1 ELSE 0 END) AS opens,
                   SUM(CASE WHEN name = 'session_signed_in' THEN 1 ELSE 0 END) AS logins
            FROM events WHERE day >= ?
            """,
            (since,),
        ).fetchone()
    return {
        "dau": dau,
        "wau": wau,
        "mau": mau,
        "total_installations": total_installations,
        "new_installs": new_installs,
        "versions": [
            {"version": row["version"], "count": row["total"]} for row in versions
        ],
        "requests": [
            {"day": row["day"], "count": row["requests"]} for row in requests
        ],
        "daily": [
            {
                "day": row["day"],
                "devices": row["devices"],
                "opens": row["opens"] or 0,
                "logins": row["logins"] or 0,
            }
            for row in daily
        ],
        "logins": [
            {
                "username": row["username"],
                "events": row["events"],
                "days": row["days"],
                "first_seen": row["first_seen"],
                "last_seen": row["last_seen"],
            }
            for row in logins
        ],
        "articles": [
            {
                "slug": row["slug"],
                "opens": row["opens"],
                "devices": row["devices"],
                "last_open": row["last_open"],
            }
            for row in articles
        ],
        "totals": {
            "devices": totals["devices"] or 0,
            "opens": totals["opens"] or 0,
            "logins": totals["logins"] or 0,
        },
    }


# ---------------------------------------------------------------------------
# 应用内更新：版本发布管理（ADR 0033）
# ---------------------------------------------------------------------------

_VERSION_NAME_PATTERN = r"^[0-9A-Za-z][0-9A-Za-z._+-]{0,39}$"
_ABI_PATTERN = r"^[a-z0-9][a-z0-9_-]{1,31}$"
_SHA256_PATTERN = r"^[0-9a-f]{64}$"
_STORAGE_PATTERN = r"^[0-9a-f]{64}\.apk$"
_CHANNEL_PATTERN = r"^(stable|beta)$"
_MAX_APK_BYTES = 250 * 1024 * 1024


def _public_base_url() -> str:
    configured = os.environ.get("LMWIKI_PUBLIC_BASE_URL", "").strip()
    if configured:
        return configured.rstrip("/")
    return "https://lmwikiapp.lz-s.cn"


class ReleaseBody(BaseModel):
    version_name: str = Field(pattern=_VERSION_NAME_PATTERN)
    version_code: int = Field(gt=0, le=2_100_000_000)
    channel: str = Field(default="stable", pattern=_CHANNEL_PATTERN)
    changelog: str = Field(default="", max_length=8000)
    apk_url: Optional[str] = Field(default=None, max_length=500)
    apk_size: Optional[int] = Field(default=None, gt=0, le=_MAX_APK_BYTES)
    sha256: Optional[str] = Field(default=None, pattern=_SHA256_PATTERN)
    abi: str = Field(pattern=_ABI_PATTERN)
    min_version_code: int = Field(default=0, ge=0, le=2_100_000_000)
    package_name: Optional[str] = Field(
        default=None,
        max_length=200,
        pattern=r"^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$",
    )
    min_sdk: Optional[int] = Field(default=None, ge=1, le=100)
    storage_name: Optional[str] = Field(default=None, pattern=_STORAGE_PATTERN)

    @model_validator(mode="after")
    def _check_url_or_storage(self) -> "ReleaseBody":
        if self.storage_name:
            # 上传文件的 apk_url 一律由服务端派生，忽略客户端传入值。
            return self
        if not self.apk_url:
            raise ValueError("apk_url is required")
        if not _is_https_url(self.apk_url):
            raise ValueError("apk_url must be an https url")
        if self.apk_size is None or not self.sha256:
            raise ValueError("apk_size and sha256 are required")
        return self


class ReleasePatchBody(BaseModel):
    version_name: Optional[str] = Field(default=None, pattern=_VERSION_NAME_PATTERN)
    version_code: Optional[int] = Field(default=None, gt=0, le=2_100_000_000)
    channel: Optional[str] = Field(default=None, pattern=_CHANNEL_PATTERN)
    changelog: Optional[str] = Field(default=None, max_length=8000)
    apk_url: Optional[str] = Field(default=None, max_length=500)
    apk_size: Optional[int] = Field(default=None, gt=0, le=_MAX_APK_BYTES)
    sha256: Optional[str] = Field(default=None, pattern=_SHA256_PATTERN)
    abi: Optional[str] = Field(default=None, pattern=_ABI_PATTERN)
    min_version_code: Optional[int] = Field(default=None, ge=0, le=2_100_000_000)
    package_name: Optional[str] = Field(
        default=None,
        max_length=200,
        pattern=r"^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$",
    )
    min_sdk: Optional[int] = Field(default=None, ge=1, le=100)
    storage_name: Optional[str] = Field(default=None, pattern=_STORAGE_PATTERN)


class ReleaseUploadForm(BaseModel):
    channel: str = Field(default="stable", pattern=_CHANNEL_PATTERN)
    changelog: str = Field(default="", max_length=8000)
    min_version_code: int = Field(default=0, ge=0, le=2_100_000_000)


def _resolve_release_fields(body: ReleaseBody) -> Dict[str, Any]:
    """校验 APK 来源；上传文件以服务端解析结果为准，禁止手填不一致。"""
    fields: Dict[str, Any] = body.model_dump()
    storage_name = fields.get("storage_name")
    if storage_name:
        path = os.path.join(releases_dir(), storage_name)
        if not os.path.isfile(path):
            raise HTTPException(status_code=422, detail="uploaded apk not found")
        try:
            with open(path, "rb") as handle:
                metadata = inspect_apk_bytes(handle.read())
        except ApkInspectionError as error:
            raise HTTPException(status_code=422, detail=str(error)) from error
        expected = {
            "version_name": metadata["version_name"],
            "version_code": metadata["version_code"],
            "abi": metadata["abi"],
            "apk_size": metadata["apk_size"],
            "sha256": metadata["sha256"],
            "package_name": metadata["package_name"],
            "min_sdk": metadata["min_sdk"],
        }
        for key, value in expected.items():
            supplied = fields.get(key)
            if key == "package_name" and supplied is None:
                continue
            if key == "min_sdk" and supplied is None:
                continue
            if supplied != value:
                raise HTTPException(
                    status_code=422,
                    detail=f"{key} does not match uploaded apk",
                )
        fields["apk_url"] = (
            f"{_public_base_url()}/api/v1/releases/files/{storage_name}"
        )
        fields["package_name"] = metadata["package_name"]
        fields["min_sdk"] = metadata["min_sdk"]
    else:
        if not fields.get("apk_url") or not _is_https_url(fields["apk_url"]):
            raise HTTPException(
                status_code=422, detail="apk_url must be an https url"
            )
    return fields


def _release_row(row) -> Dict[str, Any]:
    return {
        "id": row["id"],
        "version_name": row["version_name"],
        "version_code": row["version_code"],
        "channel": row["channel"],
        "status": row["status"],
        "changelog": row["changelog"],
        "apk_url": row["apk_url"],
        "apk_size": row["apk_size"],
        "sha256": row["sha256"],
        "abi": row["abi"],
        "min_version_code": row["min_version_code"],
        "package_name": row["package_name"],
        "min_sdk": row["min_sdk"],
        "storage_name": row["storage_name"],
        "signature": row["manifest_signature"],
        "signature_algorithm": "ed25519",
        "signing_key_id": row["signing_key_id"],
        "published_at": row["published_at"],
        "created_at": row["created_at"],
        "updated_at": row["updated_at"],
    }


def _public_release(row) -> Dict[str, Any]:
    data = _release_row(row)
    data.pop("storage_name", None)
    data.pop("id", None)
    data.pop("created_at", None)
    data.pop("updated_at", None)
    return data


def _insert_release(fields: Dict[str, Any]) -> Dict[str, Any]:
    now = _now()
    with connect() as connection:
        cursor = connection.execute(
            """
            INSERT INTO releases(
                version_name, version_code, channel, status, changelog,
                apk_url, apk_size, sha256, abi, min_version_code,
                package_name, min_sdk, storage_name, created_at, updated_at
            ) VALUES(?, ?, ?, 'draft', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                fields["version_name"],
                fields["version_code"],
                fields["channel"],
                fields["changelog"],
                fields["apk_url"],
                fields["apk_size"],
                fields["sha256"],
                fields["abi"],
                fields["min_version_code"],
                fields.get("package_name"),
                fields.get("min_sdk"),
                fields.get("storage_name"),
                now,
                now,
            ),
        )
        row = connection.execute(
            "SELECT * FROM releases WHERE id = ?", (cursor.lastrowid,)
        ).fetchone()
    return _release_row(row)


@app.get("/api/v1/releases/public-key")
def release_public_key() -> Dict[str, str]:
    info = public_key_info()
    if info is None:
        raise HTTPException(
            status_code=503, detail="release signing key is not configured"
        )
    return info


@app.get("/api/v1/releases/latest")
def latest_release(
    channel: str = "stable",
    abi: str = "arm64-v8a",
    version_code: Optional[int] = None,
) -> Dict[str, Any]:
    """公开版本检查：无需登录、不接收安装标识或任何用户数据。"""
    if not re.fullmatch(_CHANNEL_PATTERN, channel):
        raise HTTPException(status_code=422, detail="invalid channel")
    if not re.fullmatch(_ABI_PATTERN, abi):
        raise HTTPException(status_code=422, detail="invalid abi")
    if version_code is not None and (version_code < 0 or version_code > 2_100_000_000):
        raise HTTPException(status_code=422, detail="invalid version_code")
    with connect() as connection:
        row = connection.execute(
            """
            SELECT * FROM releases
            WHERE status = 'published' AND channel = ? AND abi = ?
            ORDER BY version_code DESC, id DESC
            LIMIT 1
            """,
            (channel, abi),
        ).fetchone()
    if row is None:
        return {"release": None, "update_available": False, "reason": "no_release"}
    release = _public_release(row)
    if version_code is not None and release["version_code"] <= version_code:
        return {
            "release": release,
            "update_available": False,
            "reason": "up_to_date",
        }
    return {"release": release, "update_available": True, "reason": "update"}


@app.get("/api/v1/releases/files/{storage_name}")
def download_release_file(storage_name: str) -> FileResponse:
    if not re.fullmatch(_STORAGE_PATTERN, storage_name):
        raise HTTPException(status_code=404, detail="release file not found")
    path = os.path.join(releases_dir(), storage_name)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="release file not found")
    return FileResponse(
        path,
        media_type="application/vnd.android.package-archive",
        filename=storage_name,
        headers={"Cache-Control": "public, max-age=86400"},
    )


@app.get("/api/v1/admin/releases", dependencies=[Depends(require_admin)])
def list_releases() -> List[Dict[str, Any]]:
    with connect() as connection:
        rows = connection.execute(
            "SELECT * FROM releases ORDER BY version_code DESC, id DESC"
        ).fetchall()
    return [_release_row(row) for row in rows]


@app.post("/api/v1/admin/releases", dependencies=[Depends(require_admin)])
def create_release(body: ReleaseBody) -> Dict[str, Any]:
    fields = _resolve_release_fields(body)
    return _insert_release(fields)


@app.post("/api/v1/admin/releases/upload", dependencies=[Depends(require_admin)])
async def upload_release(
    file: UploadFile = File(...),
    channel: str = Form(default="stable"),
    changelog: str = Form(default=""),
    min_version_code: int = Form(default=0),
) -> Dict[str, Any]:
    try:
        form = ReleaseUploadForm(
            channel=channel,
            changelog=changelog,
            min_version_code=min_version_code,
        )
    except ValidationError as error:
        raise HTTPException(status_code=422, detail=error.errors()) from error
    chunks: List[bytes] = []
    total = 0
    while True:
        chunk = await file.read(1024 * 1024)
        if not chunk:
            break
        total += len(chunk)
        if total > _MAX_APK_BYTES:
            raise HTTPException(status_code=413, detail="apk is too large")
        chunks.append(chunk)
    data = b"".join(chunks)
    try:
        metadata = inspect_apk_bytes(data)
    except ApkInspectionError as error:
        raise HTTPException(status_code=422, detail=str(error)) from error
    if not metadata.get("abi"):
        raise HTTPException(status_code=422, detail="apk has no native library abi")
    directory = releases_dir()
    os.makedirs(directory, exist_ok=True)
    storage_name = f"{metadata['sha256']}.apk"
    target = os.path.join(directory, storage_name)
    if not os.path.isfile(target):
        temporary = f"{target}.tmp"
        with open(temporary, "wb") as handle:
            handle.write(data)
        os.replace(temporary, target)
    fields = {
        "version_name": metadata["version_name"],
        "version_code": metadata["version_code"],
        "channel": form.channel,
        "changelog": form.changelog,
        "apk_url": f"{_public_base_url()}/api/v1/releases/files/{storage_name}",
        "apk_size": metadata["apk_size"],
        "sha256": metadata["sha256"],
        "abi": metadata["abi"],
        "min_version_code": form.min_version_code,
        "package_name": metadata["package_name"],
        "min_sdk": metadata["min_sdk"],
        "storage_name": storage_name,
    }
    return _insert_release(fields)


@app.patch(
    "/api/v1/admin/releases/{release_id}",
    dependencies=[Depends(require_admin)],
)
def update_release(release_id: int, body: ReleasePatchBody) -> Dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="release not found")
    if row["status"] != "draft":
        raise HTTPException(
            status_code=409, detail="only draft releases can be edited"
        )
    merged = _release_row(row)
    updates = body.model_dump(exclude_unset=True)
    merged.update(updates)
    try:
        validated = ReleaseBody(**merged)
    except ValidationError as error:
        raise HTTPException(status_code=422, detail=error.errors()) from error
    fields = _resolve_release_fields(validated)
    with connect() as connection:
        connection.execute(
            """
            UPDATE releases SET version_name = ?, version_code = ?, channel = ?,
                changelog = ?, apk_url = ?, apk_size = ?, sha256 = ?, abi = ?,
                min_version_code = ?, package_name = ?, min_sdk = ?,
                storage_name = ?, updated_at = ?
            WHERE id = ? AND status = 'draft'
            """,
            (
                fields["version_name"],
                fields["version_code"],
                fields["channel"],
                fields["changelog"],
                fields["apk_url"],
                fields["apk_size"],
                fields["sha256"],
                fields["abi"],
                fields["min_version_code"],
                fields.get("package_name"),
                fields.get("min_sdk"),
                fields.get("storage_name"),
                _now(),
                release_id,
            ),
        )
        row = connection.execute(
            "SELECT * FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
    return _release_row(row)


@app.delete(
    "/api/v1/admin/releases/{release_id}",
    dependencies=[Depends(require_admin)],
)
def delete_release(release_id: int) -> Dict[str, str]:
    with connect() as connection:
        row = connection.execute(
            "SELECT status FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="release not found")
        if row["status"] != "draft":
            raise HTTPException(
                status_code=409, detail="only draft releases can be deleted"
            )
        connection.execute("DELETE FROM releases WHERE id = ?", (release_id,))
    return {"status": "deleted"}


@app.post(
    "/api/v1/admin/releases/{release_id}/publish",
    dependencies=[Depends(require_admin)],
)
def publish_release(release_id: int) -> Dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="release not found")
    if row["status"] == "published":
        raise HTTPException(status_code=409, detail="release is already published")
    if row["status"] == "withdrawn":
        raise HTTPException(
            status_code=409, detail="withdrawn release cannot be republished"
        )
    if row["storage_name"]:
        path = os.path.join(releases_dir(), row["storage_name"])
        if not os.path.isfile(path):
            raise HTTPException(status_code=422, detail="uploaded apk not found")
    if not _is_https_url(row["apk_url"]):
        raise HTTPException(status_code=422, detail="apk_url must be an https url")
    with connect() as connection:
        newer = connection.execute(
            """
            SELECT version_code FROM releases
            WHERE status = 'published' AND channel = ? AND abi = ? AND id != ?
            ORDER BY version_code DESC LIMIT 1
            """,
            (row["channel"], row["abi"], release_id),
        ).fetchone()
    if newer is not None and newer["version_code"] >= row["version_code"]:
        raise HTTPException(
            status_code=409,
            detail="a release with the same or newer version_code is already published",
        )
    now = _now()
    signed_fields = dict(row)
    signed_fields["published_at"] = now
    try:
        signature, key_id = sign_manifest(signed_fields)
    except SigningNotConfigured as error:
        raise HTTPException(
            status_code=503, detail="release signing key is not configured"
        ) from error
    except InvalidSigningKey as error:
        raise HTTPException(status_code=503, detail=str(error)) from error
    with connect() as connection:
        connection.execute(
            """
            UPDATE releases SET status = 'published', published_at = ?,
                manifest_signature = ?, signing_key_id = ?, updated_at = ?
            WHERE id = ? AND status = 'draft'
            """,
            (now, signature, key_id, now, release_id),
        )
        row = connection.execute(
            "SELECT * FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
    return _release_row(row)


@app.post(
    "/api/v1/admin/releases/{release_id}/withdraw",
    dependencies=[Depends(require_admin)],
)
def withdraw_release(release_id: int) -> Dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT status FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="release not found")
        connection.execute(
            "UPDATE releases SET status = 'withdrawn', updated_at = ? WHERE id = ?",
            (_now(), release_id),
        )
        row = connection.execute(
            "SELECT * FROM releases WHERE id = ?", (release_id,)
        ).fetchone()
    return _release_row(row)
