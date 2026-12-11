"""08 讨论串与附件直链验证。

- 讨论串：嵌套层级、作者、时间、正文 HTML 是否可结构化；
- 词条关联讨论入口：文章页「讨论 (N)」链接；
- 附件：wdfiles 直链是否可匿名访问、返回什么类型。

不下载附件内容，只做 HEAD。
"""

from __future__ import annotations

import json
import re
import sys
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

THREAD = "/forum/t-18542417/kang-xu-ni-ji"
ARTICLE = "/kang-xu-ni-ji"
ASSET = "https://lostmedia.wdfiles.com/local--files/kang-xu-ni-ji/kang-icon.png"


def parse_posts(root) -> list[dict]:
    """讨论串是 post-container 的嵌套树，回复直接嵌在父帖内部。"""
    posts = []
    for post in root.select(".post-container"):
        head = post.select_one(":scope > .post .head") or post.select_one(":scope > .post")
        body = post.select_one(":scope > .post .content")
        author = None
        unix = None
        if head is not None:
            # 第一个 <a> 只包头像，取有文字的那个
            author = None
            for a in head.select(".printuser a"):
                if a.get_text(strip=True):
                    author = a.get_text(strip=True)
                    break
            odate = head.select_one(".odate")
            m = re.search(r"time_(\d+)", " ".join(odate.get("class", []))) if odate else None
            unix = int(m.group(1)) if m else None
        posts.append(
            {
                "depth": len(post.find_parents(class_="post-container")),
                "author": author,
                "unix": unix,
                "text": re.sub(r"\s+", " ", body.get_text(" ", strip=True))[:400] if body else "",
            }
        )
    return posts


def head(url: str) -> dict:
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": C.UA})
    try:
        with urllib.request.urlopen(req, timeout=45) as resp:
            return {
                "status": resp.status,
                "content_type": resp.headers.get_content_type(),
                "bytes": resp.headers.get("content-length"),
                "cache_control": resp.headers.get("cache-control"),
            }
    except Exception as exc:
        return {"error": str(exc)}


def main() -> None:
    f = C.Fetcher(cache_subdir="forum", budget=5)

    res = f.get(THREAD)
    soup = C.page_soup(res.text)
    root = C.content_root(soup)
    posts = parse_posts(root)
    thread_title = soup.select_one("#page-title")

    art = f.get(ARTICLE)
    asoup = C.page_soup(art.text)
    discuss = None
    link = asoup.select_one("#page-options-container a[href^='/forum/t-']")
    if link is not None:
        discuss = {"href": link.get("href"), "label": link.get_text(" ", strip=True)[:40]}

    asset = head(ASSET)

    report = {
        "thread": {
            "url": THREAD,
            "status": res.status,
            "title": thread_title.get_text(" ", strip=True) if thread_title else None,
            "posts": len(posts),
            "max_depth": max((p["depth"] for p in posts), default=0),
            "sample": posts[:4],
        },
        "article_discussion_link": discuss,
        "asset_head": {"url": ASSET, **asset},
        "note": "附件直链可匿名访问，但授权不统一：客户端只做外链，不转存。",
        "fetch_stats": f.stats,
    }
    C.write_report("08_forum_assets.json", report)

    C.print_header("讨论串")
    print(json.dumps({k: v for k, v in report["thread"].items() if k != "sample"}, ensure_ascii=False, indent=2))
    for p in posts[:4]:
        print(f"  depth={p['depth']} {p['author']} {p['text'][:60]}")
    C.print_header("文章页讨论入口")
    print(discuss)
    C.print_header("附件 HEAD")
    print(asset)


if __name__ == "__main__":
    C.main_guard(main)
