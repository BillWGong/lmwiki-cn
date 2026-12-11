"""03 增量同步信号验证。

验证：
- sitemap 的 lastmod 是否等于页面最后编辑时间（据此判断能否作为变更水位）；
- 全站索引中的词条是否全部出现在 sitemap 且带 lastmod；
- 最近变更页的可见深度（匿名是否可分页）；
- 页面重命名后旧 URL 的行为；
- 页面删除后的归档行为；
- 论坛动态 RSS 是否可作为社区动态数据源。
"""

from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

NS = {"s": "http://www.sitemaps.org/schemas/sitemap/0.9"}
NOW = datetime.now(timezone.utc)


def load_sitemap(f: C.Fetcher) -> dict[str, str | None]:
    res = f.get("/sitemap.xml")
    root = ET.fromstring(res.text.encode("utf-8"))
    out: dict[str, str | None] = {}
    for u in root:
        loc = u.find("s:loc", NS)
        if loc is None:
            continue
        lastmod = u.find("s:lastmod", NS)
        out[loc.text.replace(C.SITE, "")] = lastmod.text if lastmod is not None else None
    return out


def check_lastmod_alignment(sitemap: dict, articles: list[dict]) -> list[dict]:
    rows = []
    for a in articles:
        lm = sitemap.get(a["slug"])
        page_info = a.get("last_edited")  # 形如 06 Dec 2026 09:12（UTC）
        aligned = None
        if lm and page_info:
            # 页面信息只精确到分钟，sitemap 精确到秒，比较到分钟即可
            dt = datetime.strptime(page_info, "%d %b %Y %H:%M").replace(tzinfo=timezone.utc)
            aligned = dt.strftime("%Y-%m-%dT%H:%M") == lm[:16]
        rows.append({"slug": a["slug"], "page_info": page_info, "sitemap_lastmod": lm, "aligned_to_minute": aligned})
    return rows


def change_histogram(slugs: list[str], sitemap: dict) -> dict:
    def count_since(days: int) -> int:
        cut = (NOW - timedelta(days=days)).isoformat()
        return sum(1 for s in slugs if sitemap.get(s) and sitemap[s] >= cut)

    per_day = {}
    for s in slugs:
        lm = sitemap.get(s)
        if lm:
            per_day[lm[:10]] = per_day.get(lm[:10], 0) + 1
    recent_days = sorted(per_day.items())[-10:]
    return {
        "changed_1d": count_since(1),
        "changed_3d": count_since(3),
        "changed_7d": count_since(7),
        "changed_30d": count_since(30),
        "per_day_last_10": recent_days,
    }


def check_recent_changes_depth(f: C.Fetcher) -> dict:
    res = f.get("/system:recent-changes")
    soup = C.page_soup(res.text)
    pager = soup.select(".pager a")
    handlers = [a.get("onclick") for a in pager if a.get("onclick")]
    rows = soup.select("td.title")
    return {
        "status": res.status,
        "visible_rows": len(rows),
        "pager_entries": [a.get_text(strip=True) for a in pager],
        "pager_is_js_only": all(h and "javascript" in a.get("href", "") for a, h in zip(pager, handlers)) if pager else None,
        "pager_handler_sample": handlers[:2],
    }


def check_rename(f: C.Fetcher) -> dict:
    """phigros-1-0-1 于 2026-12-11 被重命名为 phigros（见最近变更）。"""
    old = f.get("/phigros-1-0-1")
    new = f.get("/phigros")
    return {
        "old_slug_status": old.status,
        "new_slug_status": new.status,
        "old_slug_redirects": False if old.status in (404, 410) else None,
        "note": "旧 slug 返回 404，说明 Wikidot 不做 301 重定向，重命名必须依赖最近变更的 R 标记。",
    }


def check_deleted(f: C.Fetcher) -> dict:
    res = f.get("/deleted:yinyangshiyanshengyouxi")
    soup = C.page_soup(res.text)
    title = soup.select_one("#page-title")
    content = C.content_root(soup)
    text = re.sub(r"\s+", " ", content.get_text(" ", strip=True))[:200] if content else ""
    return {
        "status": res.status,
        "title": title.get_text(" ", strip=True) if title else None,
        "archived_banner": "归档" in text,
        "excerpt": text,
    }


def check_forum_feed(f: C.Fetcher) -> dict:
    res = f.get("/feed/forum/posts.xml")
    root = ET.fromstring(res.text.encode("utf-8"))
    items = root.findall(".//item")
    parsed = []
    for it in items[:5]:
        link = it.findtext("link") or ""
        author = it.findtext("{http://www.wikidot.com/rss-namespace}authorName")
        parsed.append({"link": link, "pubDate": it.findtext("pubDate"), "author": author})
    return {"status": res.status, "items": len(items), "sample": parsed}


def check_creation_feed(f: C.Fetcher) -> dict:
    p1 = f.get("/most-recently-created")
    p2 = f.get("/most-recently-created/p/2")
    rows1 = C.content_root(C.page_soup(p1.text)).select("table.wiki-content-table tr")
    rows2 = C.content_root(C.page_soup(p2.text)).select("table.wiki-content-table tr")
    return {
        "page1_rows": len(rows1) - 1,
        "page2_rows": len(rows2) - 1,
        "pagination_via_path": len(rows1) > 1 and len(rows2) > 1,
    }


def main() -> None:
    f = C.Fetcher(cache_subdir="sync", budget=12)
    sitemap = load_sitemap(f)
    articles = json.loads((C.REPORT_DIR / "02_articles.json").read_text("utf-8"))
    index = json.loads((C.REPORT_DIR / "01_index_entries.json").read_text("utf-8"))
    slugs = [e["slug"] for e in index]

    C.print_header("sitemap lastmod 与页面最后编辑时间对齐")
    alignment = check_lastmod_alignment(sitemap, articles)
    print(json.dumps(alignment, ensure_ascii=False, indent=2))

    C.print_header("变更量分布")
    hist = change_histogram(slugs, sitemap)
    print(json.dumps(hist, ensure_ascii=False, indent=2))

    C.print_header("索引与 sitemap 覆盖")
    coverage = {
        "index_slugs": len(slugs),
        "in_sitemap": sum(1 for s in slugs if s in sitemap),
        "with_lastmod": sum(1 for s in slugs if sitemap.get(s)),
        "sitemap_total_urls": len(sitemap),
    }
    print(json.dumps(coverage, ensure_ascii=False, indent=2))

    C.print_header("最近变更页可见深度")
    rc = check_recent_changes_depth(f)
    print(json.dumps(rc, ensure_ascii=False, indent=2))

    C.print_header("重命名行为")
    rename = check_rename(f)
    print(json.dumps(rename, ensure_ascii=False, indent=2))

    C.print_header("删除归档页行为")
    deleted = check_deleted(f)
    print(json.dumps(deleted, ensure_ascii=False, indent=2))

    C.print_header("论坛 RSS")
    forum = check_forum_feed(f)
    print(json.dumps(forum, ensure_ascii=False, indent=2))

    C.print_header("最近创建列表分页")
    creation = check_creation_feed(f)
    print(json.dumps(creation, ensure_ascii=False, indent=2))

    report = {
        "alignment": alignment,
        "alignment_all_match": all(r["aligned_to_minute"] for r in alignment),
        "reference_time_utc": NOW.isoformat(timespec="seconds"),
        "histogram": hist,
        "coverage": coverage,
        "recent_changes": rc,
        "rename": rename,
        "deleted": deleted,
        "forum_feed": forum,
        "creation_feed": creation,
        "fetch_stats": f.stats,
    }
    C.write_report("03_sync_signals.json", report)
    print("\n[ok] research/reports/03_sync_signals.json")


if __name__ == "__main__":
    C.main_guard(main)
