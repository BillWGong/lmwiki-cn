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


def test_missing_admin_token_disables_admin(monkeypatch, tmp_path):
    monkeypatch.setenv("LMWIKI_DB_PATH", str(tmp_path / "admin.db"))
    monkeypatch.delenv("LMWIKI_ADMIN_TOKEN", raising=False)
    init_db()
    with TestClient(app) as test_client:
        assert test_client.get("/api/v1/admin/banners").status_code == 503
