"""APK 元数据读取：不执行 APK 内代码，只解析 ZIP 与二进制 AndroidManifest。

只提取发布版本管理需要的字段：包名、versionCode、versionName、minSdk 与 ABI，
并计算文件大小与 SHA-256。不依赖 Android SDK，便于在服务器上本地完成。
"""

from __future__ import annotations

import hashlib
import io
import struct
import zipfile
from typing import Dict, List, Optional


class ApkInspectionError(ValueError):
    """上传文件不是可解析的 APK，或缺少必要元数据。"""


_RES_STRING_POOL = 0x0001
_RES_XML = 0x0003
_RES_XML_START_ELEMENT = 0x0102
_RES_XML_RESOURCE_MAP = 0x0180

_TYPE_STRING = 0x03
_TYPE_INT_DEC = 0x10
_TYPE_INT_HEX = 0x11
_TYPE_FIRST_INT = 0x10
_TYPE_LAST_INT = 0x1F

_ATTR_VERSION_CODE = 0x0101021B
_ATTR_VERSION_NAME = 0x0101021C
_ATTR_MIN_SDK_VERSION = 0x0101020C

_MAX_MANIFEST_BYTES = 2 * 1024 * 1024
_MAX_ENTRIES = 20000


def sha256_hex(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _decode_utf8_pool(data: bytes, start: int) -> str:
    """解码字符串池中的 UTF-8 项（长度前缀可能是 1 或 2 字节）。"""
    pos = start
    first = data[pos]
    if first & 0x80:
        char_len = ((first & 0x7F) << 8) | data[pos + 1]
        pos += 2
    else:
        char_len = first
        pos += 1
    byte0 = data[pos]
    if byte0 & 0x80:
        byte_len = ((byte0 & 0x7F) << 8) | data[pos + 1]
        pos += 2
    else:
        byte_len = byte0
        pos += 1
    raw = data[pos : pos + byte_len]
    if len(raw) < byte_len:
        raise ApkInspectionError("manifest string pool is truncated")
    return raw.decode("utf-8", errors="replace")[:char_len]


def _decode_utf16_pool(data: bytes, start: int) -> str:
    pos = start
    length = struct.unpack_from("<H", data, pos)[0]
    pos += 2
    if length & 0x8000:
        low = struct.unpack_from("<H", data, pos)[0]
        pos += 2
        length = ((length & 0x7FFF) << 16) | low
    byte_len = length * 2
    if pos + byte_len > len(data):
        raise ApkInspectionError("manifest string pool is truncated")
    return data[pos : pos + byte_len].decode("utf-16-le", errors="replace")


def _parse_string_pool(data: bytes, offset: int, header_size: int, size: int):
    if size < 28:
        raise ApkInspectionError("manifest string pool is too small")
    count, _style_count, flags, strings_start, _styles_start = struct.unpack_from(
        "<IIIII", data, offset + 8
    )
    if count > 200000:
        raise ApkInspectionError("manifest string pool is too large")
    utf8 = bool(flags & (1 << 8))
    offsets_at = offset + header_size
    strings_at = offset + strings_start
    result: List[str] = []
    for index in range(count):
        item_offset = struct.unpack_from("<I", data, offsets_at + index * 4)[0]
        start = strings_at + item_offset
        if start >= len(data):
            raise ApkInspectionError("manifest string index out of range")
        result.append(
            _decode_utf8_pool(data, start)
            if utf8
            else _decode_utf16_pool(data, start)
        )
    return result


def _typed_value(
    value_type: int, value_data: int, raw_value: int, strings: List[str]
) -> Optional[object]:
    if value_type == _TYPE_STRING and value_data < len(strings):
        return strings[value_data]
    if raw_value != 0xFFFFFFFF and raw_value < len(strings):
        return strings[raw_value]
    if _TYPE_FIRST_INT <= value_type <= _TYPE_LAST_INT:
        signed = struct.unpack("<i", struct.pack("<I", value_data))[0]
        return signed
    return value_data


def parse_binary_manifest(data: bytes) -> Dict[str, object]:
    """解析 Android 二进制 XML，返回 manifest 关键字段。"""
    if len(data) < 8:
        raise ApkInspectionError("manifest is empty")
    chunk_type, header_size, total_size = struct.unpack_from("<HHI", data, 0)
    if chunk_type != _RES_XML or total_size > len(data):
        raise ApkInspectionError("manifest is not a binary XML document")

    strings: List[str] = []
    resource_ids: List[int] = []
    package_name: Optional[str] = None
    version_code: Optional[int] = None
    version_name: Optional[str] = None
    min_sdk: Optional[int] = None

    offset = header_size
    while offset + 8 <= len(data):
        ctype, cheader, csize = struct.unpack_from("<HHI", data, offset)
        if csize < 8 or offset + csize > len(data):
            break
        if ctype == _RES_STRING_POOL:
            strings = _parse_string_pool(data, offset, cheader, csize)
        elif ctype == _RES_XML_RESOURCE_MAP:
            body = data[offset + cheader : offset + csize]
            usable = len(body) - (len(body) % 4)
            resource_ids = list(
                struct.unpack_from(f"<{usable // 4}I", body, 0)
            )
        elif ctype == _RES_XML_START_ELEMENT:
            if csize < 36:
                offset += csize
                continue
            name_idx = struct.unpack_from("<I", data, offset + 20)[0]
            tag = strings[name_idx] if name_idx < len(strings) else ""
            attr_start, attr_size, attr_count = struct.unpack_from(
                "<HHH", data, offset + 24
            )
            if attr_size < 20:
                raise ApkInspectionError("manifest attribute size is invalid")
            attrs_at = offset + 16 + attr_start
            values: Dict[str, object] = {}
            resource_values: Dict[int, object] = {}
            for index in range(attr_count):
                item = attrs_at + index * attr_size
                if item + 20 > offset + csize:
                    raise ApkInspectionError("manifest attribute is truncated")
                raw_item = struct.unpack_from("<I", data, item + 8)[0]
                value_type = data[item + 15]
                value_data = struct.unpack_from("<I", data, item + 16)[0]
                attr_name_idx = struct.unpack_from("<I", data, item + 4)[0]
                attr_name = (
                    strings[attr_name_idx]
                    if attr_name_idx < len(strings)
                    else ""
                )
                value = _typed_value(value_type, value_data, raw_item, strings)
                if attr_name:
                    values[attr_name] = value
                if attr_name_idx < len(resource_ids):
                    resource_values[resource_ids[attr_name_idx]] = value
            if tag == "manifest":
                if isinstance(values.get("package"), str):
                    package_name = values["package"]  # type: ignore[assignment]
                code = resource_values.get(_ATTR_VERSION_CODE)
                if isinstance(code, int):
                    version_code = code
                elif isinstance(values.get("versionCode"), int):
                    version_code = values["versionCode"]  # type: ignore[assignment]
                name = resource_values.get(_ATTR_VERSION_NAME)
                if isinstance(name, str):
                    version_name = name
                elif values.get("versionName") is not None:
                    version_name = str(values["versionName"])
            elif tag == "uses-sdk":
                sdk = resource_values.get(_ATTR_MIN_SDK_VERSION)
                if isinstance(sdk, int):
                    min_sdk = sdk
                elif isinstance(values.get("minSdkVersion"), int):
                    min_sdk = values["minSdkVersion"]  # type: ignore[assignment]
        offset += csize

    result: Dict[str, object] = {
        "package_name": package_name,
        "version_code": version_code,
        "version_name": version_name,
        "min_sdk": min_sdk,
    }
    return result


def inspect_apk_bytes(data: bytes) -> Dict[str, object]:
    """读取 APK 字节，返回元数据、大小、SHA-256 与 ABI 列表。"""
    if not data:
        raise ApkInspectionError("empty file")
    if len(data) > 250 * 1024 * 1024:
        raise ApkInspectionError("apk is too large")
    try:
        archive = zipfile.ZipFile(io.BytesIO(data))
    except zipfile.BadZipFile as error:
        raise ApkInspectionError("not a valid apk archive") from error
    with archive:
        infos = archive.infolist()
        if len(infos) > _MAX_ENTRIES:
            raise ApkInspectionError("apk has too many entries")
        names = {info.filename for info in infos}
        if "AndroidManifest.xml" not in names:
            raise ApkInspectionError("apk has no AndroidManifest.xml")
        info = archive.getinfo("AndroidManifest.xml")
        if info.file_size > _MAX_MANIFEST_BYTES:
            raise ApkInspectionError("manifest is too large")
        try:
            manifest = archive.read("AndroidManifest.xml")
        except (zipfile.BadZipFile, RuntimeError) as error:
            raise ApkInspectionError("cannot read manifest from apk") from error
        abis = sorted(
            {
                name.split("/")[1]
                for name in names
                if name.startswith("lib/")
                and len(name.split("/")) >= 3
                and name.endswith(".so")
                and name.split("/")[1]
            }
        )
    parsed = parse_binary_manifest(manifest)
    if not parsed["package_name"]:
        raise ApkInspectionError("manifest has no package name")
    if not isinstance(parsed["version_code"], int) or parsed["version_code"] <= 0:
        raise ApkInspectionError("manifest has no valid versionCode")
    if not parsed["version_name"]:
        raise ApkInspectionError("manifest has no versionName")
    primary_abi: Optional[str] = None
    if "arm64-v8a" in abis:
        primary_abi = "arm64-v8a"
    elif len(abis) == 1:
        primary_abi = abis[0]
    elif abis:
        primary_abi = abis[0]
    return {
        "package_name": parsed["package_name"],
        "version_code": parsed["version_code"],
        "version_name": parsed["version_name"],
        "min_sdk": parsed["min_sdk"],
        "abis": abis,
        "abi": primary_abi,
        "apk_size": len(data),
        "sha256": sha256_hex(data),
    }
