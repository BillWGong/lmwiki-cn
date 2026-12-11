"""Phase 0 研究脚本共用的抓取与解析工具。

设计约束：
- 默认 1.2s 请求间隔，单次运行有请求预算，避免对上游造成压力；
- 磁盘缓存 + 条件复用，重复运行不重复抓取；
- 明确 UA，标明这是可行性研究；
- 只做匿名公开读取，不处理任何凭据。
"""

from __future__ import annotations

import gzip
import hashlib
import json
import random
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path

from bs4 import BeautifulSoup

PROJECT_ROOT = Path(__file__).resolve().parents[2]
CACHE_DIR = PROJECT_ROOT / "research" / ".cache"
FIXTURE_DIR = PROJECT_ROOT / "research" / "fixtures"
REPORT_DIR = PROJECT_ROOT / "research" / "reports"

SITE = "https://lostmedia.wikidot.com"
UA = (
    "LMWikiCN-Research/0.1 (Phase 0 feasibility study; "
    "low-rate anonymous read; +https://github.com/lmwiki-cn)"
)

DEFAULT_MIN_INTERVAL = 1.2
DEFAULT_TIMEOUT = 90
DEFAULT_RETRIES = 3
DEFAULT_BUDGET = 40


@dataclass
class FetchResult:
    url: str
    status: int
    text: str
    fetched_at: str
    sha256: str
    from_cache: bool
    elapsed_ms: int
    bytes_raw: int = 0
    extra: dict = field(default_factory=dict)


class BudgetExceeded(RuntimeError):
    pass


class Fetcher:
    """带缓存、限速与预算的匿名抓取器。"""

    def __init__(
        self,
        cache_subdir: str = "raw",
        min_interval: float = DEFAULT_MIN_INTERVAL,
        timeout: int = DEFAULT_TIMEOUT,
        retries: int = DEFAULT_RETRIES,
        budget: int = DEFAULT_BUDGET,
    ) -> None:
        self.cache_dir = CACHE_DIR / cache_subdir
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self.min_interval = min_interval
        self.timeout = timeout
        self.retries = retries
        self.budget = budget
        self.used = 0
        self._last_request = 0.0
        self.stats = {"network": 0, "cache": 0, "failed": 0}

    def _cache_paths(self, url: str) -> tuple[Path, Path]:
        key = hashlib.sha1(url.encode("utf-8")).hexdigest()[:16]
        return self.cache_dir / f"{key}.html", self.cache_dir / f"{key}.json"

    def get(self, path_or_url: str, *, force: bool = False) -> FetchResult:
        url = path_or_url if path_or_url.startswith("http") else SITE + path_or_url
        body_path, meta_path = self._cache_paths(url)

        if not force and body_path.exists() and meta_path.exists():
            meta = json.loads(meta_path.read_text("utf-8"))
            text = body_path.read_text("utf-8", errors="replace")
            self.stats["cache"] += 1
            return FetchResult(
                url=url,
                status=int(meta.get("status", 200)),
                text=text,
                fetched_at=meta.get("fetched_at", ""),
                sha256=meta.get("sha256", ""),
                from_cache=True,
                elapsed_ms=0,
                bytes_raw=int(meta.get("bytes_raw", len(text.encode("utf-8")))),
                extra=meta.get("extra", {}),
            )

        if self.used >= self.budget:
            raise BudgetExceeded(f"请求预算已用尽（{self.budget}），停止抓取：{url}")

        delay = self.min_interval - (time.time() - self._last_request)
        if delay > 0:
            time.sleep(delay)

        last_err: Exception | None = None
        for attempt in range(1, self.retries + 1):
            started = time.time()
            try:
                req = urllib.request.Request(
                    url,
                    headers={
                        "User-Agent": UA,
                        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.6",
                        "Accept-Encoding": "gzip",
                    },
                )
                with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                    raw = resp.read()
                    if resp.headers.get("Content-Encoding") == "gzip":
                        raw = gzip.decompress(raw)
                    status = resp.status
                    charset = resp.headers.get_content_charset() or "utf-8"
                text = raw.decode(charset, errors="replace")
                elapsed = int((time.time() - started) * 1000)
                sha = hashlib.sha256(raw).hexdigest()

                meta = {
                    "url": url,
                    "status": status,
                    "fetched_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                    "sha256": sha,
                    "bytes_raw": len(raw),
                    "elapsed_ms": elapsed,
                }
                body_path.write_text(text, "utf-8")
                meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=2), "utf-8")
                self.used += 1
                self.stats["network"] += 1
                self._last_request = time.time()
                return FetchResult(url, status, text, meta["fetched_at"], sha, False, elapsed, len(raw))

            except urllib.error.HTTPError as exc:
                last_err = exc
                if 400 <= exc.code < 500 and exc.code != 429:
                    # 4xx 是有效观测结果（如 404 表示页面不存在），原样返回不缓存
                    body = exc.read().decode("utf-8", "replace")
                    self.stats["failed"] += 1
                    self._last_request = time.time()
                    return FetchResult(
                        url=url,
                        status=exc.code,
                        text=body,
                        fetched_at=datetime.now(timezone.utc).isoformat(timespec="seconds"),
                        sha256=hashlib.sha256(body.encode("utf-8")).hexdigest(),
                        from_cache=False,
                        elapsed_ms=int((time.time() - started) * 1000),
                        bytes_raw=len(body.encode("utf-8")),
                    )
            except Exception as exc:  # 网络超时、DNS、连接重置等
                last_err = exc

            self._last_request = time.time()
            if attempt < self.retries:
                backoff = (2 ** attempt) + random.uniform(0, 0.8)
                time.sleep(backoff)

        self.stats["failed"] += 1
        raise RuntimeError(f"抓取失败（{self.retries} 次）：{url} :: {last_err}")


# ---------------------------------------------------------------- 解析辅助


CHROME_SELECTORS = (
    ".pagestyle-container",  # 主题控件（暗色模式等）
    ".tags-tool",            # 编辑用标签工具
    ".copy-box",             # 快捷语法复制
    ".comments-box",         # 评论模块占位
)


def page_soup(html: str) -> BeautifulSoup:
    return BeautifulSoup(html, "lxml")


def get_page_meta(soup: BeautifulSoup) -> dict:
    """提取 Wikidot 页面级的元信息（标题、标签、版本、顶部信息）。"""
    title_el = soup.select_one("#page-title")
    info_el = soup.select_one("#page-info")
    tags = [a.get_text(strip=True) for a in soup.select(".page-tags a")]

    revision = None
    last_edited = None
    if info_el:
        text = info_el.get_text(" ", strip=True)
        # 形如：页面版本: 29, 最后编辑于: 06 Dec 2026 09:12
        import re

        m = re.search(r"页面版本[:：]\s*(\d+)", text)
        if m:
            revision = int(m.group(1))
        m = re.search(r"最后编辑于[:：]\s*([0-9]{1,2} \w{3} \d{4} \d{2}:\d{2})", text)
        if m:
            last_edited = m.group(1)

    content = soup.select_one("#page-content")
    top_info = None
    created_at = None
    creator = None
    last_editor = None
    rewritten = False
    if content:
        ti = content.select_one(".top-info")
        if ti:
            top_info = ti.get_text(" ", strip=True)
            import re

            m = re.search(r"页面于\s*([0-9]{1,2} \w{3} \d{4} \d{2}:\d{2})\s*由\s*(\S+)\s*创建", top_info)
            if m:
                created_at, creator = m.group(1), m.group(2)
            m = re.search(r"最近于\s*([0-9]{1,2} \w{3} \d{4} \d{2}:\d{2})\s*前?由\s*(\S+)\s*编辑", top_info)
            if m:
                last_editor = m.group(2)
            rewritten = "重写" in top_info

    return {
        "title": title_el.get_text(" ", strip=True) if title_el else None,
        "tags": tags,
        "revision": revision,
        "last_edited": last_edited,
        "created_at": created_at,
        "creator": creator,
        "last_editor": last_editor,
        "rewritten": rewritten,
        "top_info": top_info,
    }


def content_root(soup: BeautifulSoup):
    root = soup.select_one("#page-content")
    if root is None:
        return None
    return root


def inject_chrome(root) -> list:
    """返回 #page-content 中被注入的站点/编辑工具节点。"""
    nodes = []
    for sel in CHROME_SELECTORS:
        nodes.extend(root.select(sel))
    return nodes


def gzip_len(text: str) -> int:
    return len(gzip.compress(text.encode("utf-8"), 9))


def write_report(name: str, payload) -> Path:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    path = REPORT_DIR / name
    if isinstance(payload, (dict, list)):
        path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), "utf-8")
    else:
        path.write_text(str(payload), "utf-8")
    return path


def print_header(text: str) -> None:
    print()
    print("=" * 72)
    print(text)
    print("=" * 72)


def main_guard(fn):
    """统一处理预算用尽，保证脚本可重复运行且不会失控。"""
    try:
        return fn()
    except BudgetExceeded as exc:
        print(f"[budget] {exc}", file=sys.stderr)
        return None


__all__ = [
    "CACHE_DIR",
    "FIXTURE_DIR",
    "REPORT_DIR",
    "SITE",
    "BudgetExceeded",
    "Fetcher",
    "content_root",
    "get_page_meta",
    "gzip_len",
    "inject_chrome",
    "main_guard",
    "page_soup",
    "print_header",
    "write_report",

]
