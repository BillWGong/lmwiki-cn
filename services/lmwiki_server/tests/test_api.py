"""Admin API 基础回归：鉴权、Banner/公告、事件统计与远程配置。"""

from __future__ import annotations

import os

import pytest
from fastapi.testclient import TestClient

from app.db import init_db
from app.main import app


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("LMWIKI_DB_PATH", str(tmp_path / "admin.db"))
    monkeypatch.setenv("LMWIKI_ADMIN_TOKEN", "test-token")
    init_db()
    with TestClient(app) as test_client:
        yield test_client


def _auth() -> dict:
    return {"Authorization": "Bearer test-token"}


def test_health_and_empty_config(client):
    assert client.get("/api/v1/health").json()["status"] == "ok"
    payload = client.get("/api/v1/config").json()
    assert payload["banners"] == []
    assert payload["announcements"] == []


def test_admin_requires_token(client):
    assert client.get("/api/v1/admin/banners").status_code == 401
    assert (
        client.get(
            "/api/v1/admin/banners", headers={"Authorization": "Bearer wrong"}
        ).status_code
        == 403
    )


def test_banner_crud_and_public_config(client):
    created = client.post(
        "/api/v1/admin/banners",
        headers=_auth(),
        json={
            "title": "测试横幅",
            "image_url": "https://example.com/banner.png",
            "target_type": "article",
            "target": "/kang",
            "sort": 1,
            "enabled": True,
        },
    )
    assert created.status_code == 200
    banner_id = created.json()["id"]
    public = client.get("/api/v1/config").json()
    assert public["banners"][0]["title"] == "测试横幅"

    updated = client.patch(
        f"/api/v1/admin/banners/{banner_id}",
        headers=_auth(),
        json={
            "title": "停用横幅",
            "image_url": "https://example.com/banner.png",
            "target_type": "article",
            "target": "/kang",
            "sort": 1,
            "enabled": False,
        },
    )
    assert updated.status_code == 200
    assert client.get("/api/v1/config").json()["banners"] == []

    assert (
        client.delete(
            f"/api/v1/admin/banners/{banner_id}", headers=_auth()
        ).status_code
        == 200
    )


def test_announcement_and_event_stats(client):
    announcement = client.post(
        "/api/v1/admin/announcements",
        headers=_auth(),
        json={
            "title": "维护通知",
            "body": "今晚维护",
            "kind": "maintenance",
            "frequency": "once",
        },
    )
    assert announcement.status_code == 200
    assert client.get("/api/v1/config").json()["announcements"][0]["title"] == "维护通知"

    event = client.post(
        "/api/v1/events",
        json={
            "installation_id": "install-12345678",
            "name": "app_open",
            "app_version": "0.1.0",
            "platform": "android",
        },
    )
    assert event.status_code == 200
    stats = client.get("/api/v1/admin/stats?days=7", headers=_auth()).json()
    assert stats["dau"] == 1
    assert stats["total_installations"] == 1
    assert stats["versions"][0]["version"] == "0.1.0"
    assert stats["requests"]


def test_event_batch_login_and_article_stats(client):
    batch = client.post(
        "/api/v1/events/batch",
        json={
            "events": [
                {
                    "installation_id": "install-abcdef12",
                    "name": "app_open",
                    "app_version": "0.1.0",
                    "platform": "android",
                },
                {
                    "installation_id": "install-abcdef12",
                    "name": "article_open",
                    "slug": "/kang",
                    "app_version": "0.1.0",
                    "platform": "android",
                },
                {
                    "installation_id": "install-abcdef12",
                    "name": "article_open",
                    "slug": "/kang",
                    "app_version": "0.1.0",
                    "platform": "android",
                },
                {
                    "installation_id": "install-abcdef12",
                    "name": "session_signed_in",
                    "username": "ExampleUser",
                    "app_version": "0.1.0",
                    "platform": "android",
                },
            ]
        },
    )
    assert batch.status_code == 200
    assert batch.json()["accepted"] == 4

    # 同一天重复上报 app_open 与登录被去重，词条打开保留逐次计数。
    duplicate = client.post(
        "/api/v1/events",
        json={
            "installation_id": "install-abcdef12",
            "name": "app_open",
            "platform": "android",
        },
    )
    assert duplicate.json()["accepted"] == 0
    client.post(
        "/api/v1/events",
        json={
            "installation_id": "install-abcdef12",
            "name": "session_signed_in",
            "username": "ExampleUser",
        },
    )

    stats = client.get("/api/v1/admin/stats?days=7", headers=_auth()).json()
    assert stats["totals"]["opens"] == 2
    assert stats["totals"]["logins"] == 1
    assert stats["articles"][0]["slug"] == "kang"
    assert stats["articles"][0]["opens"] == 2
    assert stats["logins"][0]["username"] == "ExampleUser"
    assert stats["logins"][0]["events"] == 1
    assert stats["daily"][0]["devices"] == 1
    assert stats["daily"][0]["opens"] == 2


def test_event_validation(client):
    missing_slug = client.post(
        "/api/v1/events",
        json={"installation_id": "install-abcdef12", "name": "article_open"},
    )
    assert missing_slug.status_code == 422
    missing_user = client.post(
        "/api/v1/events",
        json={"installation_id": "install-abcdef12", "name": "session_signed_in"},
    )
    assert missing_user.status_code == 422
    unknown = client.post(
        "/api/v1/events",
        json={"installation_id": "install-abcdef12", "name": "search"},
    )
    assert unknown.status_code == 422


def test_remote_config_roundtrip(client):
    response = client.put(
        "/api/v1/admin/config",
        headers=_auth(),
        json={"values": {"home_banner_enabled": True, "min_supported": "0.1.0"}},
    )
    assert response.status_code == 200
    public = client.get("/api/v1/config").json()["config"]
    assert public["home_banner_enabled"] is True
    assert public["min_supported"] == "0.1.0"


def test_banner_validation_and_active_window(client):
    invalid_image = client.post(
        "/api/v1/admin/banners",
        headers=_auth(),
        json={
            "title": "非 https 图片",
            "image_url": "http://example.com/a.png",
            "target_type": "article",
            "target": "phigros",
        },
    )
    assert invalid_image.status_code == 422

    invalid_external = client.post(
        "/api/v1/admin/banners",
        headers=_auth(),
        json={
            "title": "非 https 跳转",
            "image_url": "https://example.com/a.png",
            "target_type": "external",
            "target": "javascript:alert(1)",
        },
    )
    assert invalid_external.status_code == 422

    active = client.post(
        "/api/v1/admin/banners",
        headers=_auth(),
        json={
            "title": "生效中",
            "image_url": "https://example.com/a.png",
            "target_type": "article",
            "target": "/phigros",
            "starts_at": "2026-01-01T00:00:00",
            "ends_at": "2099-01-01T00:00:00",
        },
    )
    assert active.status_code == 200
    payload = active.json()
    assert payload["target"] == "phigros"
    assert payload["starts_at"] == "2026-01-01T00:00:00+00:00"

    future = client.post(
        "/api/v1/admin/banners",
        headers=_auth(),
        json={
            "title": "尚未生效",
            "image_url": "https://example.com/b.png",
            "target_type": "external",
            "target": "https://example.com/",
            "starts_at": "2099-01-01T00:00:00Z",
        },
    )
    assert future.status_code == 200
    public = client.get("/api/v1/config").json()
    assert [item["title"] for item in public["banners"]] == ["生效中"]

    expired = client.post(
        "/api/v1/admin/announcements",
        headers=_auth(),
        json={
            "title": "已结束公告",
            "body": "",
            "kind": "notice",
            "frequency": "always",
            "ends_at": "2020-01-01T00:00:00+00:00",
        },
    )
    assert expired.status_code == 200
    assert client.get("/api/v1/config").json()["announcements"] == []


def test_legacy_v010_announcement_contract(client):
    """v0.1.0 客户端公告解析契约：字段、类型与取值必须保持兼容。

    v0.1.0 的 `_parseAnnouncement` 只读取下列字段，并用
    `min_version`/`max_version` 与 `compareVersions` 做本地版本过滤：
    - kind 支持 notice/maintenance/urgent/update；
    - frequency 支持 once/daily/launch/always；
    - min_version / max_version 为字符串或 null。
    服务端不得按版本自行过滤（旧客户端不发送版本），也不得改名或改变类型。
    """
    created = client.post(
        "/api/v1/admin/announcements",
        headers=_auth(),
        json={
            "title": "LMWiki CN v0.2.0 已发布，请手动升级",
            "body": "请前往官网下载 v0.2.0 正式版 APK 覆盖安装：\nhttps://lmwiki.lz-s.cn",
            "kind": "update",
            "frequency": "launch",
            "enabled": True,
            "min_version": None,
            "max_version": "0.1.99",
        },
    )
    assert created.status_code == 200
    public = client.get("/api/v1/config")
    assert public.status_code == 200
    announcements = public.json()["announcements"]
    assert len(announcements) == 1
    item = announcements[0]
    assert set(item) >= {
        "id",
        "title",
        "body",
        "kind",
        "enabled",
        "starts_at",
        "ends_at",
        "frequency",
        "min_version",
        "max_version",
    }
    assert isinstance(item["id"], int) and item["id"] > 0
    assert isinstance(item["title"], str) and item["title"].strip()
    assert isinstance(item["body"], str)
    assert item["kind"] == "update"
    assert item["frequency"] == "launch"
    assert item["min_version"] is None
    assert item["max_version"] == "0.1.99"
    assert item["enabled"] is True
    # 旧版升级公告的版本上限：0.1.0/0.1.1 命中，0.2.0 排除。
    assert item["max_version"] == "0.1.99"


def test_missing_admin_token_disables_admin(monkeypatch, tmp_path):
    monkeypatch.setenv("LMWIKI_DB_PATH", str(tmp_path / "admin.db"))
    monkeypatch.delenv("LMWIKI_ADMIN_TOKEN", raising=False)
    init_db()
    with TestClient(app) as test_client:
        assert test_client.get("/api/v1/admin/banners").status_code == 503
