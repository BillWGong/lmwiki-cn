"""版本清单签名与规范化（ADR 0033）。

签名独立于 TLS：使用 Ed25519 私钥对规范化清单签名，私钥只放服务器环境
或受保护的本地文件，不提交 Git；客户端内置对应公钥验证。签名覆盖
versionCode / versionName / APK 地址 / 大小 / SHA-256 / ABI / 最低兼容版本 /
发布时间与更新日志摘要，任何一个字段被改动都会导致验证失败。
"""

from __future__ import annotations

import base64
import hashlib
import os
from datetime import datetime, timezone
from typing import Dict, Optional, Tuple

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
)

MANIFEST_VERSION = "v1"


class SigningNotConfigured(RuntimeError):
    """服务器未配置发布签名私钥。"""


class InvalidSigningKey(RuntimeError):
    """发布签名私钥格式无效。"""


def changelog_sha256(changelog: str) -> str:
    return hashlib.sha256((changelog or "").encode("utf-8")).hexdigest()


def canonical_time(value: object) -> str:
    """统一为 `YYYY-MM-DDTHH:MM:SSZ`，避免 +00:00 与 .000Z 表示差异。"""
    text = str(value or "").strip()
    if not text:
        return ""
    parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def canonical_manifest_payload(release: Dict[str, object]) -> bytes:
    """与客户端 `ReleaseManifest.canonicalPayloadBytes` 保持逐字节一致。"""
    lines = [
        MANIFEST_VERSION,
        f"version_name={release.get('version_name') or ''}",
        f"version_code={int(release.get('version_code') or 0)}",
        f"channel={release.get('channel') or ''}",
        f"abi={release.get('abi') or ''}",
        f"apk_url={release.get('apk_url') or ''}",
        f"apk_size={int(release.get('apk_size') or 0)}",
        f"sha256={release.get('sha256') or ''}",
        f"min_version_code={int(release.get('min_version_code') or 0)}",
        f"package_name={release.get('package_name') or ''}",
        f"published_at={canonical_time(release.get('published_at'))}",
        f"changelog_sha256={changelog_sha256(str(release.get('changelog') or ''))}",
    ]
    return "\n".join(lines).encode("utf-8")


def public_key_id(public_key: bytes) -> str:
    return hashlib.sha256(public_key).hexdigest()[:16]


def _parse_private_bytes(raw: bytes) -> bytes:
    """支持 PEM PKCS#8 或 base64 原始 32 字节种子。"""
    stripped = raw.strip()
    if stripped.startswith(b"-----BEGIN"):
        try:
            key = serialization.load_pem_private_key(stripped, password=None)
        except Exception as error:  # noqa: BLE001 - 统一转为配置错误
            raise InvalidSigningKey("invalid PEM signing key") from error
        if not isinstance(key, Ed25519PrivateKey):
            raise InvalidSigningKey("signing key must be Ed25519")
        return key.private_bytes(
            encoding=serialization.Encoding.Raw,
            format=serialization.PrivateFormat.Raw,
            encryption_algorithm=serialization.NoEncryption(),
        )
    try:
        decoded = base64.b64decode(stripped, validate=True)
    except Exception as error:  # noqa: BLE001
        raise InvalidSigningKey("signing key must be base64 or PEM") from error
    if len(decoded) != 32:
        raise InvalidSigningKey("Ed25519 seed must be 32 bytes")
    return decoded


def load_signing_key() -> Tuple[Ed25519PrivateKey, str, str]:
    """返回（私钥对象、公钥 base64、key id）；未配置时抛出异常。"""
    encoded = os.environ.get("LMWIKI_RELEASE_SIGNING_KEY", "").strip()
    key_file = os.environ.get("LMWIKI_RELEASE_SIGNING_KEY_FILE", "").strip()
    raw: bytes
    if encoded:
        raw = encoded.encode("utf-8")
    elif key_file:
        try:
            with open(key_file, "rb") as handle:
                raw = handle.read()
        except OSError as error:
            raise SigningNotConfigured("signing key file is not readable") from error
    else:
        raise SigningNotConfigured("release signing key is not configured")
    seed = _parse_private_bytes(raw)
    private_key = Ed25519PrivateKey.from_private_bytes(seed)
    public_bytes = private_key.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    return (
        private_key,
        base64.b64encode(public_bytes).decode("ascii"),
        public_key_id(public_bytes),
    )


def public_key_info() -> Optional[Dict[str, str]]:
    """返回公钥信息；未配置或无效时返回 None（公开接口仍可用，只是无新发布）。"""
    try:
        _key, public_b64, key_id = load_signing_key()
    except (SigningNotConfigured, InvalidSigningKey):
        return None
    return {
        "algorithm": "ed25519",
        "public_key": public_b64,
        "key_id": key_id,
    }


def sign_manifest(release: Dict[str, object]) -> Tuple[str, str]:
    """对清单签名，返回（base64 签名、key id）。"""
    private_key, _public_b64, key_id = load_signing_key()
    signature = private_key.sign(canonical_manifest_payload(release))
    return base64.b64encode(signature).decode("ascii"), key_id
