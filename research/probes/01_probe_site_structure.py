"""01 站点结构与平台能力探测。

验证内容：
- robots.txt 与 sitemap 是否可用；
- 全站页面索引（/all:all）是否完整、含标签；
- 最近创建 / 最近变更 / 标签云 / 统计页 / 授权页是否可匿名读取；
- Wikidot XML-RPC 是否可匿名调用。
"""

from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

NS = {"s": "http://www.sitemaps.org/schemas/sitemap/0.9"}


def probe_robots(f: C.Fetcher) -> dict:
    res = f.get("/robots.txt")
    groups: dict[str, list[str]] = {}
    current = None
    for raw in res.text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        key, _, value = line.partition(":")
        key, value = key.strip().lower(), value.strip()
        if key == "user-agent":
            current = value
            groups.setdefault(current, [])
        elif key == "disallow" and current is not None:
            groups[current].append(value)
    sitemaps = [ln.split(":", 1)[1].strip() for ln in res.text.splitlines() if ln.lower().startswith("sitemap:")]
    wildcard = groups.get("*", [])
    return {
        "status": res.status,
        "groups": groups,
        "wildcard_disallow": wildcard,
        "wildcard_blocks_all": "/" in wildcard,
        "sitemap": sitemaps,
        "from_cache": res.from_cache,
    }


def probe_sitemap(f: C.Fetcher) -> dict:
    res = f.get("/sitemap.xml")
    root = ET.fromstring(res.text.encode("utf-8"))
    urls = []
    for u in root:
        loc = u.find("s:loc", NS)
        lastmod = u.find("s:lastmod", NS)
        if loc is not None:
            urls.append((loc.text, lastmod.text if lastmod is not None else None))
    cats = Counter()
    for loc, _ in urls:
        path = loc.replace(C.SITE + "/", "")
        head = path.split("/")[0]
        cats[head.split(":")[0] + ":" if ":" in head else "_default"] += 1
    return {
        "status": res.status,
        "count": len(urls),
        "with_lastmod": sum(1 for _, m in urls if m),
        "latest_lastmod": sorted([m for _, m in urls if m])[-1] if urls else None,
        "categories": dict(cats.most_common()),
        "sample": urls[:5],
        "bytes_raw": res.bytes_raw,
        "elapsed_ms": res.elapsed_ms,
    }


def probe_index(f: C.Fetcher) -> dict:
    res = f.get("/all:all")
    soup = C.page_soup(res.text)
    root = C.content_root(soup)
    rows = [tr for t in root.select("table.wiki-content-table") for tr in t.find_all("tr")]
    entries = []
    for tr in rows:
        a = tr.find("a", href=True)
        if not a:
            continue
        span = tr.select_one(".article-link")
        m = re.match(r"/\*\s*(.*?)\s*\*/", span.get("style", "")) if span else None
        entries.append(
            {
                "slug": a["href"],
                "title": a.get_text(strip=True),
                "tags_in_style": m.group(1).split() if m and m.group(1) else [],
            }
        )
    total_expected = None
    home = C.content_root(C.page_soup(f.get("/").text))
    if home:
        m = re.search(r"站点词条总数\s*(\d+)", home.get_text(" ", strip=True))
        if m:
            total_expected = int(m.group(1))
    return {
        "status": res.status,
        "entries": len(entries),
        "total_expected": total_expected,
        "entries_missing_tags": sum(1 for e in entries if not e["tags_in_style"]),
        "bytes_raw": res.bytes_raw,
        "elapsed_ms": res.elapsed_ms,
        "sample": entries[:3],
        "_entries": entries,
    }


def probe_recent_changes(f: C.Fetcher) -> dict:
    res = f.get("/system:recent-changes")
    soup = C.page_soup(res.text)
    root = C.content_root(soup)
    cats = [o.get_text(strip=True) for o in soup.select("#rev-category option")]
    rows = []
    for td in root.select("td.title"):
        tr = td.find_parent("tr")
        a = td.find("a", href=True)
        flag = tr.select_one("td.flags span.spantip")
        odate = tr.select_one(".odate")
        m = re.search(r"time_(\d+)", odate.get("class", []) and " ".join(odate.get("class", [])) or "")
        by = tr.select_one("td.mod-by")
        rev = tr.select_one("td.revision-no")
        rows.append(
            {
                "slug": a["href"] if a else None,
                "title": a.get_text(strip=True) if a else None,
                "flag": flag.get_text(strip=True) if flag else None,
                "flag_title": flag.get("title") if flag else None,
                "unix": int(m.group(1)) if m else None,
                "user": by.get_text(strip=True) if by else None,
                "revision": rev.get_text(strip=True) if rev else None,
            }
        )
    return {
        "status": res.status,
        "categories": cats,
        "rows": len(rows),
        "sample": rows[:5],
        "_rows": rows,
    }


def probe_tag_cloud(f: C.Fetcher) -> dict:
    res = f.get("/system:page-tags")
    soup = C.page_soup(res.text)
    root = C.content_root(soup)
    cloud = root.select_one(".TagCloud-non-admin") or root
    tags = []
    for a in cloud.select("a[href*='/system:page-tags/tag/']"):
        tags.append({"tag": a.get_text(strip=True), "href": a.get("href")})
    return {"status": res.status, "count": len(tags), "tags": tags}


def probe_tag_filter(f: C.Fetcher, tag: str) -> dict:
    from urllib.parse import quote

    res = f.get(f"/system:page-tags/tag/{quote(tag)}")
    soup = C.page_soup(res.text)
    root = C.content_root(soup)
    plist = root.select_one(".pages-list")
    links = [a["href"] for a in plist.select("a[href^='/']")] if plist else []
    heading = plist.find_previous(["h2", "h3"])
    return {
        "tag": tag,
        "status": res.status,
        "heading": heading.get_text(" ", strip=True) if heading else None,
        "pages": len(links),
        "pager": [p.get_text(" ", strip=True) for p in root.select(".pager")],
        "sample": links[:5],
    }


def probe_statistics(f: C.Fetcher) -> dict:
    res = f.get("/statistics:all")
    soup = C.page_soup(res.text)
    text = soup.get_text(" ", strip=True)
    m = re.search(r"站点词条总数[:：]\s*(\d+)", text)
    years = re.findall(r"(20\d{2})\s*\((\d+)\)", text)
    return {"status": res.status, "total_articles": int(m.group(1)) if m else None, "years": years[:8]}


def probe_license(f: C.Fetcher) -> dict:
    res = f.get("/system:cc")
    soup = C.page_soup(res.text)
    root = C.content_root(soup)
    text = re.sub(r"\s+", " ", root.get_text(" ", strip=True))
    return {
        "status": res.status,
        "mentions_cc_by_sa_4": "CC BY-SA 4.0" in text,
        "text_excerpt": text[:600],
    }


def probe_xmlrpc(f: C.Fetcher) -> dict:
    """XML-RPC 需要 HTTP Basic 认证（用户名=程序名，密码=API Key）。"""
    import urllib.request

    body = (
        '<?xml version="1.0"?><methodCall><methodName>system.listMethods</methodName>'
        "<params></params></methodCall>"
    ).encode("utf-8")
    req = urllib.request.Request(
        "https://www.wikidot.com/xml-rpc-api.php",
        data=body,
        headers={"Content-Type": "text/xml", "User-Agent": C.UA},
    )
    try:
        with urllib.request.urlopen(req, timeout=45) as resp:
            text = resp.read().decode("utf-8", "replace")
            return {"anonymous": True, "status": resp.status, "body_head": text[:200]}
    except urllib.error.HTTPError as exc:
        return {"anonymous": False, "status": exc.code, "body_head": exc.read().decode("utf-8", "replace")[:300]}
    except Exception as exc:
        return {"anonymous": None, "status": None, "error": str(exc)}


def main() -> None:
    f = C.Fetcher(cache_subdir="raw", budget=30)

    C.print_header("robots.txt")
    robots = probe_robots(f)
    print(json.dumps(robots, ensure_ascii=False, indent=2))

    C.print_header("sitemap.xml")
    sitemap = probe_sitemap(f)
    print(json.dumps({k: v for k, v in sitemap.items() if k != "sample"}, ensure_ascii=False, indent=2))
    print("sample:", sitemap["sample"][:3])

    C.print_header("全站索引 /all:all")
    idx = probe_index(f)
    print(
        json.dumps(
            {k: v for k, v in idx.items() if k != "_entries"},
            ensure_ascii=False,
            indent=2,
        )
    )

    C.print_header("最近变更 /system:recent-changes")
    rc = probe_recent_changes(f)
    print(json.dumps({k: v for k, v in rc.items() if k != "_rows"}, ensure_ascii=False, indent=2))
    for row in rc["_rows"][:5]:
        print(" ", row)

    C.print_header("标签云 /system:page-tags")
    cloud = probe_tag_cloud(f)
    print("标签数:", cloud["count"])
    print("前 20:", [t["tag"] for t in cloud["tags"]][:20])

    C.print_header("标签筛选 /system:page-tags/tag/丢失")
    tf = probe_tag_filter(f, "丢失")
    print(json.dumps(tf, ensure_ascii=False, indent=2))

    C.print_header("统计 /statistics:all")
    stats = probe_statistics(f)
    print(json.dumps(stats, ensure_ascii=False, indent=2))

    C.print_header("授权 /system:cc")
    lic = probe_license(f)
    print(json.dumps({k: v for k, v in lic.items() if k != "text_excerpt"}, ensure_ascii=False, indent=2))

    C.print_header("XML-RPC 匿名探测")
    rpc = probe_xmlrpc(f)
    print(json.dumps(rpc, ensure_ascii=False, indent=2))

    report = {
        "robots": robots,
        "sitemap": sitemap,
        "index": {k: v for k, v in idx.items() if k != "_entries"},
        "recent_changes": {k: v for k, v in rc.items() if k != "_rows"},
        "tag_cloud_count": cloud["count"],
        "tag_cloud": [t["tag"] for t in cloud["tags"]],
        "tag_filter": tf,
        "statistics": stats,
        "license": lic,
        "xmlrpc_anonymous": rpc,
        "fetch_stats": f.stats,
    }
    C.write_report("01_site_structure.json", report)
    # 索引明细单独落盘，供后续同步与搜索实验复用
    C.write_report("01_index_entries.json", idx["_entries"])
    C.write_report("01_recent_changes.json", rc["_rows"])
    print("\n[ok] 报告写入 research/reports/01_site_structure.json")
    print("[fetch]", f.stats)


if __name__ == "__main__":
    C.main_guard(main)
