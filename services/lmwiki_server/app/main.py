"""LMWiki CN Admin API。

公共接口只提供 Banner、公告与远程配置；统计接口需要管理员令牌。
所有时间使用 UTC ISO 8601；不记录 Cookie、正文或凭据。
登录事件可带 Wikidot 公开用户名，使用范围见 ADR 0031 与 docs/PRIVACY.md。
"""

from __future__ import annotations

import hmac
import os
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field, field_validator, model_validator

from .db import connect, init_db, prune_events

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
