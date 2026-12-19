"""版本发布管理与公开版本检查 API 回归（ADR 0033）。"""

from __future__ import annotations

import base64
import io
import struct
import zipfile

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from fastapi.testclient import TestClient

from app.apk_inspect import inspect_apk_bytes
from app.db import connect, init_db
from app.main import app
from app.releases import canonical_manifest_payload

ATTR_VERSION_CODE = 0x0101021B
ATTR_VERSION_NAME = 0x0101021C
ATTR_MIN_SDK_VERSION = 0x0101020C


def _make_string_pool(strings: list[str]) -> bytes:
    offsets: list[int] = []
    body = bytearray()
    for text in strings:
        offsets.append(len(body))
        encoded = text.encode("utf-16-le")
        body += struct.pack("<H", len(text))
        body += encoded
        body += b"\x00\x00"
    header_size = 28
    strings_start = header_size + len(strings) * 4
    size = strings_start + len(body)
    out = bytearray()
    out += struct.pack("<HHI", 0x0001, header_size, size)
    out += struct.pack(
        "<IIIII", len(strings), 0, 0, strings_start, 0
    )
    for offset in offsets:
        out += struct.pack("<I", offset)
    out += body
    return bytes(out)


def _make_resource_map(ids: list[int]) -> bytes:
    body = b"".join(struct.pack("<I", value) for value in ids)
    return struct.pack("<HHI", 0x0180, 8, 8 + len(body)) + body


def _start_element(
    name_idx: int, attrs: list[tuple[int, int, int, int, int]]
) -> bytes:
    # attrs: (ns_idx, name_idx, raw_value, data_type, data)
    attr_blob = bytearray()
    for ns_idx, attr_name_idx, raw_value, data_type, data in attrs:
        attr_blob += struct.pack("<III", ns_idx, attr_name_idx, raw_value)
        attr_blob += struct.pack("<HBBI", 8, 0, data_type, data)
    size = 16 + 20 + len(attr_blob)
    out = bytearray()
    out += struct.pack("<HHI", 0x0102, 16, size)
    out += struct.pack("<II", 1, 0xFFFFFFFF)
    out += struct.pack("<II", 0xFFFFFFFF, name_idx)
    out += struct.pack(
        "<HHHHHH", 20, 20, len(attrs), 0, 0, 0
    )
    out += attr_blob
    return bytes(out)


def _end_element(name_idx: int, ns_idx: int = 0xFFFFFFFF) -> bytes:
    out = bytearray()
    out += struct.pack("<HHI", 0x0103, 16, 24)
    out += struct.pack("<II", 1, 0xFFFFFFFF)
    out += struct.pack("<II", ns_idx, name_idx)
    return bytes(out)


def make_manifest_xml(
    package: str = "community.lmwiki.lmwiki_app",
    version_code: int = 2003,
    version_name: str = "0.1.0",
    min_sdk: int = 24,
) -> bytes:
    strings = [
        "versionCode",
        "versionName",
        "minSdkVersion",
        "manifest",
        "package",
        "uses-sdk",
        "android",
        "http://schemas.android.com/apk/res/android",
        package,
        version_name,
    ]
    ns = 7
    pool = _make_string_pool(strings)
    res_map = _make_resource_map(
        [ATTR_VERSION_CODE, ATTR_VERSION_NAME, ATTR_MIN_SDK_VERSION]
    )
    manifest_attrs = [
        (0xFFFFFFFF, 4, 8, 0x03, 8),  # package="..."
        (ns, 0, 0xFFFFFFFF, 0x10, version_code),  # versionCode
        (ns, 1, 0xFFFFFFFF, 0x03, 9),  # versionName
    ]
    sdk_attrs = [
        (ns, 2, 0xFFFFFFFF, 0x10, min_sdk),
    ]
    chunks = [
        _start_element(3, manifest_attrs),
        _start_element(5, sdk_attrs),
        _end_element(5),
        _end_element(3),
    ]
    body = pool + res_map + b"".join(chunks)
    header = struct.pack("<HHI", 0x0003, 8, 8 + len(body))
    return header + body


def make_apk(
    package: str = "community.lmwiki.lmwiki_app",
    version_code: int = 2003,
    version_name: str = "0.1.0",
    min_sdk: int = 24,
    abis: tuple[str, ...] = ("arm64-v8a",),
) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(
            "AndroidManifest.xml",
            make_manifest_xml(package, version_code, version_name, min_sdk),
        )
        for abi in abis:
            archive.writestr(f"lib/{abi}/libflutter.so", b"fake-native-lib")
    return buffer.getvalue()


@pytest.fixture()
def signing_key(monkeypatch):
    private = Ed25519PrivateKey.generate()
    seed = private.private_bytes(
        serialization.Encoding.Raw,
        serialization.PrivateFormat.Raw,
        serialization.NoEncryption(),
    )
    monkeypatch.setenv(
        "LMWIKI_RELEASE_SIGNING_KEY", base64.b64encode(seed).decode()
    )
    public = private.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )
    return base64.b64encode(public).decode(), private


@pytest.fixture()
def client(tmp_path, monkeypatch, signing_key):
    monkeypatch.setenv("LMWIKI_DB_PATH", str(tmp_path / "admin.db"))
    monkeypatch.setenv("LMWIKI_ADMIN_TOKEN", "test-token")
    monkeypatch.setenv("LMWIKI_PUBLIC_BASE_URL", "https://updates.example")
    init_db()
    with TestClient(app) as test_client:
        yield test_client


def _auth() -> dict:
    return {"Authorization": "Bearer test-token"}


def _url_body(version_code: int = 2003, **overrides):
    body = {
        "version_name": "0.1.0",
        "version_code": version_code,
        "channel": "stable",
        "changelog": "### 更新内容\n- 修复搜索",
        "apk_url": "https://updates.example/lmwiki.apk",
        "apk_size": 23293524,
        "sha256": "a" * 64,
        "abi": "arm64-v8a",
        "min_version_code": 2000,
        "package_name": "community.lmwiki.lmwiki_app",
    }
    body.update(overrides)
    return body


def test_inspect_real_manifest_shape():
    data = make_apk()
    metadata = inspect_apk_bytes(data)
    assert metadata["package_name"] == "community.lmwiki.lmwiki_app"
    assert metadata["version_code"] == 2003
    assert metadata["version_name"] == "0.1.0"
    assert metadata["min_sdk"] == 24
    assert metadata["abi"] == "arm64-v8a"
    assert metadata["abis"] == ["arm64-v8a"]


def test_admin_release_endpoints_require_token(client):
    assert client.get("/api/v1/admin/releases").status_code == 401
    assert (
        client.post("/api/v1/admin/releases", json=_url_body()).status_code
        == 401
    )
    assert client.post("/api/v1/admin/releases/upload").status_code == 401
    assert client.post("/api/v1/admin/releases/1/publish").status_code == 401
    assert client.post("/api/v1/admin/releases/1/withdraw").status_code == 401


def test_public_key_endpoint(client, signing_key):
    public_b64, _private = signing_key
    payload = client.get("/api/v1/releases/public-key").json()
    assert payload["algorithm"] == "ed25519"
    assert payload["public_key"] == public_b64
    assert len(payload["key_id"]) == 16


def test_public_key_endpoint_unavailable_without_key(tmp_path, monkeypatch):
    monkeypatch.setenv("LMWIKI_DB_PATH", str(tmp_path / "admin.db"))
    monkeypatch.delenv("LMWIKI_RELEASE_SIGNING_KEY", raising=False)
    monkeypatch.delenv("LMWIKI_RELEASE_SIGNING_KEY_FILE", raising=False)
    init_db()
    with TestClient(app) as test_client:
        assert test_client.get("/api/v1/releases/public-key").status_code == 503
        assert test_client.get("/api/v1/releases/latest").json() == {
            "release": None,
            "update_available": False,
            "reason": "no_release",
        }


def test_url_release_create_publish_verify_and_no_downgrade(
    client, signing_key
):
    public_b64, private = signing_key
    assert client.post("/api/v1/admin/releases", json=_url_body()).status_code == 401
    created = client.post(
        "/api/v1/admin/releases", headers=_auth(), json=_url_body()
    )
    assert created.status_code == 200
    release = created.json()
    assert release["status"] == "draft"
    assert release["signature"] is None

    # 草稿不会被公开接口返回。
    assert client.get("/api/v1/releases/latest").json()["release"] is None

    published = client.post(
        f"/api/v1/admin/releases/{release['id']}/publish", headers=_auth()
    )
    assert published.status_code == 200
    body = published.json()
    assert body["status"] == "published"
    assert body["signature_algorithm"] == "ed25519"
    assert body["signing_key_id"] == client.get(
        "/api/v1/releases/public-key"
    ).json()["key_id"]

    # 公开接口：无需登录，校验更新可用与更低版本判断。
    public = client.get(
        "/api/v1/releases/latest?channel=stable&abi=arm64-v8a&version_code=2002"
    ).json()
    assert public["update_available"] is True
    manifest = public["release"]
    assert manifest["version_code"] == 2003
    assert "storage_name" not in manifest
    assert "id" not in manifest

    # 独立数字签名验证：客户端用内置公钥验签。
    signature = base64.b64decode(manifest["signature"])
    from cryptography.hazmat.primitives.asymmetric.ed25519 import (
        Ed25519PublicKey,
    )

    public_key = Ed25519PublicKey.from_public_bytes(
        base64.b64decode(public_b64)
    )
    public_key.verify(
        signature, canonical_manifest_payload(manifest)
    )

    # 篡改任一字段都验签失败。
    tampered = dict(manifest)
    tampered["version_code"] = 2004
    with pytest.raises(Exception):
        public_key.verify(
            signature, canonical_manifest_payload(tampered)
        )

    # 已是相同或更高版本：不提供降级更新。
    assert (
        client.get(
            "/api/v1/releases/latest?version_code=2003"
        ).json()["update_available"]
        is False
    )
    assert (
        client.get(
            "/api/v1/releases/latest?version_code=2004"
        ).json()["update_available"]
        is False
    )

    # 撤回后不再返回。
    withdrawn = client.post(
        f"/api/v1/admin/releases/{release['id']}/withdraw", headers=_auth()
    )
    assert withdrawn.status_code == 200
    assert withdrawn.json()["status"] == "withdrawn"
    assert client.get("/api/v1/releases/latest").json()["release"] is None
    # 撤回或已发布版本不可再编辑/删除。
    assert (
        client.patch(
            f"/api/v1/admin/releases/{release['id']}",
            headers=_auth(),
            json={"changelog": "新日志"},
        ).status_code
        == 409
    )
    assert (
        client.delete(
            f"/api/v1/admin/releases/{release['id']}", headers=_auth()
        ).status_code
        == 409
    )


def test_upload_apk_derives_metadata_and_signature(client, signing_key, tmp_path):
    public_b64, private = signing_key
    apk = make_apk()
    uploaded = client.post(
        "/api/v1/admin/releases/upload",
        headers=_auth(),
        data={
            "channel": "stable",
            "changelog": "## 0.1.0\n- 测试上传",
            "min_version_code": "2000",
        },
        files={"file": ("lmwiki.apk", apk, "application/vnd.android.package-archive")},
    )
    assert uploaded.status_code == 200, uploaded.text
    draft = uploaded.json()
    assert draft["status"] == "draft"
    assert draft["version_code"] == 2003
    assert draft["version_name"] == "0.1.0"
    assert draft["abi"] == "arm64-v8a"
    assert draft["apk_size"] == len(apk)
    assert draft["package_name"] == "community.lmwiki.lmwiki_app"
    assert draft["min_sdk"] == 24
    assert draft["apk_url"].startswith("https://updates.example/api/v1/releases/files/")
    assert draft["storage_name"].endswith(".apk")

    # 上传的 APK 可通过公开地址下载，且内容一致。
    path = draft["apk_url"].replace("https://updates.example", "")
    downloaded = client.get(path)
    assert downloaded.status_code == 200
    assert downloaded.content == apk
    assert (
        downloaded.headers["content-type"]
        == "application/vnd.android.package-archive"
    )

    # 管理员修改草稿日志，然后发布。
    patched = client.patch(
        f"/api/v1/admin/releases/{draft['id']}",
        headers=_auth(),
        json={"changelog": "## 0.1.0\n- 修改后的日志"},
    )
    assert patched.status_code == 200, patched.text
    assert patched.json()["changelog"].endswith("修改后的日志")
    published = client.post(
        f"/api/v1/admin/releases/{draft['id']}/publish", headers=_auth()
    )
    assert published.status_code == 200, published.text
    manifest = client.get(
        "/api/v1/releases/latest?version_code=2002"
    ).json()["release"]
    assert manifest["apk_url"] == draft["apk_url"]
    from cryptography.hazmat.primitives.asymmetric.ed25519 import (
        Ed25519PublicKey,
    )

    Ed25519PublicKey.from_public_bytes(
        base64.b64decode(public_b64)
    ).verify(
        base64.b64decode(manifest["signature"]),
        canonical_manifest_payload(manifest),
    )


def test_upload_rejects_invalid_apk(client):
    response = client.post(
        "/api/v1/admin/releases/upload",
        headers=_auth(),
        data={"channel": "stable"},
        files={"file": ("fake.apk", b"not a zip", "application/octet-stream")},
    )
    assert response.status_code == 422


def test_url_config_rejects_insecure_or_incomplete(client):
    assert (
        client.post(
            "/api/v1/admin/releases",
            headers=_auth(),
            json=_url_body(apk_url="http://updates.example/app.apk"),
        ).status_code
        == 422
    )
    body = _url_body()
    body.pop("sha256")
    assert (
        client.post("/api/v1/admin/releases", headers=_auth(), json=body).status_code
        == 422
    )


def test_release_channels_and_publish_order(client):
    beta = client.post(
        "/api/v1/admin/releases",
        headers=_auth(),
        json=_url_body(version_code=2005),
    ).json()
    # 改成 beta 渠道需要先创建为 draft；这里直接创建 beta。
    beta = client.post(
        "/api/v1/admin/releases",
        headers=_auth(),
        json=_url_body(version_code=2005, channel="beta"),
    ).json()
    assert (
        client.post(
            f"/api/v1/admin/releases/{beta['id']}/publish", headers=_auth()
        ).status_code
        == 200
    )
    assert client.get("/api/v1/releases/latest?channel=stable").json()["release"] is None
    assert (
        client.get("/api/v1/releases/latest?channel=beta").json()["release"][
            "version_code"
        ]
        == 2005
    )

    stable = client.post(
        "/api/v1/admin/releases",
        headers=_auth(),
        json=_url_body(version_code=2003),
    ).json()
    assert (
        client.post(
            f"/api/v1/admin/releases/{stable['id']}/publish", headers=_auth()
        ).status_code
        == 200
    )
    # 已发布更高版本时，不允许再发布更低版本（避免默认降级）。
    lower = client.post(
        "/api/v1/admin/releases",
        headers=_auth(),
        json=_url_body(version_code=2002),
    ).json()
    assert (
        client.post(
            f"/api/v1/admin/releases/{lower['id']}/publish", headers=_auth()
        ).status_code
        == 409
    )
    # 相同 version_code 重复发布被拒绝。
    duplicate = client.post(
        "/api/v1/admin/releases",
        headers=_auth(),
        json=_url_body(version_code=2003),
    ).json()
    assert (
        client.post(
            f"/api/v1/admin/releases/{duplicate['id']}/publish", headers=_auth()
        ).status_code
        == 409
    )
    # 草稿可以删除。
    assert (
        client.delete(
            f"/api/v1/admin/releases/{lower['id']}", headers=_auth()
        ).status_code
        == 200
    )


def test_public_api_does_not_collect_installation_or_require_analytics(client):
    created = client.post(
        "/api/v1/admin/releases", headers=_auth(), json=_url_body()
    ).json()
    client.post(f"/api/v1/admin/releases/{created['id']}/publish", headers=_auth())
    client.get("/api/v1/releases/latest?version_code=2002")
    with connect() as connection:
        assert (
            connection.execute("SELECT COUNT(*) AS c FROM installations").fetchone()["c"]
            == 0
        )
        assert (
            connection.execute("SELECT COUNT(*) AS c FROM events").fetchone()["c"]
            == 0
        )


def test_publish_without_signing_key_fails(tmp_path, monkeypatch):
    monkeypatch.setenv("LMWIKI_DB_PATH", str(tmp_path / "admin.db"))
    monkeypatch.setenv("LMWIKI_ADMIN_TOKEN", "test-token")
    monkeypatch.delenv("LMWIKI_RELEASE_SIGNING_KEY", raising=False)
    monkeypatch.delenv("LMWIKI_RELEASE_SIGNING_KEY_FILE", raising=False)
    init_db()
    with TestClient(app) as test_client:
        draft = test_client.post(
            "/api/v1/admin/releases",
            headers=_auth(),
            json=_url_body(),
        ).json()
        response = test_client.post(
            f"/api/v1/admin/releases/{draft['id']}/publish", headers=_auth()
        )
        assert response.status_code == 503
