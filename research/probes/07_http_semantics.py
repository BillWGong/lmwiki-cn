"""07 HTTP 语义与缓存行为。

目的：确认客户端能否依赖 HTTP 缓存做增量同步。
结论写入 docs/RESEARCH.md 第 4 节。
"""

from __future__ import annotations

import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

TARGETS = ["/phigros", "/kang-xu-ni-ji", "/metro4", "/thecreepyeye-gif", "/system:cc"]


def request(url: str, extra_headers: dict | None = None, method: str = "GET") -> dict:
    headers = {"User-Agent": C.UA, "Accept-Encoding": "gzip"}
    if extra_headers:
        headers.update(extra_headers)
    req = urllib.request.Request(url, headers=headers, method=method)
    started = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            body = resp.read()
            elapsed = int((time.perf_counter() - started) * 1000)
            return {
                "status": resp.status,
                "elapsed_ms": elapsed,
                "bytes": len(body),
                "headers": {
                    k.lower(): v
                    for k, v in resp.headers.items()
                    if k.lower()
                    in ("cache-control", "pragma", "expires", "etag", "last-modified", "content-encoding", "content-type", "set-cookie", "x-wikidot-static-cache")
                },
            }
    except urllib.error.HTTPError as exc:
        return {"status": exc.code, "elapsed_ms": int((time.perf_counter() - started) * 1000), "bytes": 0, "headers": {}}


def main() -> None:
    base = C.SITE
    out = {"targets": {}, "conditional_get": {}, "not_found": None, "latency": []}

    for path in TARGETS:
        r = request(base + path)
        out["targets"][path] = r
        out["latency"].append({"path": path, "ms": r["elapsed_ms"], "bytes": r["bytes"]})
        time.sleep(1.2)

    # 条件请求：用同一资源上一次响应里的 ETag / Last-Modified
    first = request(base + "/phigros")
    etag = first["headers"].get("etag")
    last_modified = first["headers"].get("last-modified")

    # 连续请求两次，观察 ETag 是否稳定
    immediate = request(base + "/phigros", {"If-None-Match": etag}) if etag else None
    time.sleep(1.2)
    after_gap = request(base + "/phigros", {"If-None-Match": etag}) if etag else None

    out["conditional_get"] = {
        "etag_present": etag,
        "last_modified_present": last_modified,
        "if_none_match_immediate": immediate,
        "if_none_match_after_one_request": after_gap,
        "if_modified_since": request(base + "/phigros", {"If-Modified-Since": last_modified}) if last_modified else None,
        "conclusion": "ETag 每次响应都变，只有紧接着的那一次条件请求可能返回 304，不能作为同步依据。",
    }
    time.sleep(1.2)

    out["not_found"] = request(base + "/definitely-not-a-page-20261211")
    time.sleep(1.2)

    # ETag 稳定性：连续 3 次 GET 同一页面
    etags = []
    for _ in range(3):
        r = request(base + "/metro4")
        etags.append(r["headers"].get("etag"))
        time.sleep(1.2)
    out["etag_stability"] = {"samples": etags, "stable": len(set(etags)) == 1}

    # HEAD 与 GET 的 ETag 是否一致
    head = request(base + "/phigros", method="HEAD")
    out["head_vs_get"] = {"head_etag": head["headers"].get("etag"), "get_etag": first["headers"].get("etag")}

    C.write_report("07_http_semantics.json", out)

    C.print_header("响应头")
    for path, r in out["targets"].items():
        print(f"{path:22s} {r['status']} {r['elapsed_ms']:5d}ms {r['bytes']/1024:7.1f}KB cache={r['headers'].get('cache-control')} etag={'Y' if r['headers'].get('etag') else 'N'}")
    C.print_header("条件请求")
    cg = out["conditional_get"]
    print("ETag:", cg["etag_present"])
    print("If-None-Match（紧接着）->", cg["if_none_match_immediate"]["status"] if cg["if_none_match_immediate"] else None)
    print("If-None-Match（隔一次请求）->", cg["if_none_match_after_one_request"]["status"] if cg["if_none_match_after_one_request"] else None)
    print("Last-Modified:", cg["last_modified_present"])
    print("If-Modified-Since ->", cg["if_modified_since"]["status"] if cg["if_modified_since"] else None)
    print("ETag 稳定:", out["etag_stability"]["stable"], out["etag_stability"]["samples"])
    print("HEAD vs GET ETag:", out["head_vs_get"])
    print("404 page ->", out["not_found"]["status"])


if __name__ == "__main__":
    C.main_guard(main)
