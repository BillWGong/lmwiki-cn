"""02 代表性词条事实采集。

对固定样本集做匿名抓取，记录：
- 页面级元信息（标题、标签、版本号、创建/编辑者与时间）；
- `.page-tags` 与列表页/状态条 `style="/* tags */"` 注释的一致性；
- 页面体积（原始、gzip、正文 HTML、正文纯文本）；
- 内容块类型普查与被注入的站点工具体积；
- 安全面：script / iframe / 表单 / 内联事件数量。

样本选择覆盖不同媒体类型、不同长度与不同结构（见 docs/RESEARCH.md）。
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

SAMPLES = [
    {"slug": "/kang-xu-ni-ji", "why": "应用/发现/长文，含代码块、表格、画廊、寻回履历"},
    {"slug": "/duo-wei-ai-yan-ti-cao", "why": "音频/来源不明/大量段落与脚注"},
    {"slug": "/thecreepyeye-gif", "why": "图像/来源不明，含 tabview、多图、内联 script"},
    {"slug": "/jiangguozhang911", "why": "视频/丢失/血腥内容，含引用框与图片画廊"},
    {"slug": "/sushesannanjingyatupian", "why": "图像/来源确定，含 B 站 iframe 与样式块"},
    {"slug": "/phigros", "why": "游戏/起草中，列表页状态标记"},
    {"slug": "/metro4", "why": "游戏/部分发现，短篇对照"},
    {"slug": "/samcookeachangeisgonnacome", "why": "视频/起草中，音视频组件"},
    {"slug": "/fengdanzhiyin", "why": "成人内容警告样本（仅统计结构，不保存正文快照）"},
]

CHROME_TEXT_LEN_KEYS = ("pagestyle-container", "tags-tool", "copy-box", "comments-box")

INLINE_HANDLER = re.compile(r"\son[a-z]+\s*=", re.I)


def census(root) -> dict:
    from collections import Counter

    classes = Counter()
    for el in root.find_all(True):
        for cl in el.get("class", []):
            classes[cl] += 1
    top = [el for el in root.find_all(recursive=False)]
    top_kinds = Counter()
    for el in top:
        cls = " ".join(el.get("class", []))
        top_kinds[f"{el.name}.{cls}" if cls else el.name] += 1

    return {
        "top_level": dict(top_kinds.most_common()),
        "key_classes": {
            k: classes[k]
            for k in (
                "scp-image-block",
                "scp-image-caption",
                "gallery-item",
                "gallery-grid-box",
                "collapsible-block",
                "yui-navset",
                "wiki-content-table",
                "footnoteref",
                "footnotes-footer",
                "forum-group",
                "code",
                "方框块",
                "样式块",
                "歌词",
                "lightblock",
                "iframe-container",
                "image",
            )
            if classes[k]
        },
        "scripts": len(root.find_all("script")),
        "iframes": len(root.find_all("iframe")),
        "forms": len(root.find_all("form")),
        "inline_handlers": len(INLINE_HANDLER.findall(str(root))),
        "bilibili_embeds": len(root.select("iframe[src*='player.bilibili.com']")),
        "chrome_text_len": {
            sel: len((root.select_one(f".{sel}").get_text(strip=True) if root.select_one(f".{sel}") else ""))
            for sel in CHROME_TEXT_LEN_KEYS
        },
    }


def collect(f: C.Fetcher, slug: str) -> dict:
    res = f.get(slug)
    soup = C.page_soup(res.text)
    meta = C.get_page_meta(soup)
    root = C.content_root(soup)

    for node in C.inject_chrome(root):
        node.decompose()

    body_html = "".join(str(c) for c in root.find_all(recursive=False))
    body_text = root.get_text("\n", strip=True)

    # 状态条里的标签注释（站点自定义样式，用于快速索引）
    style_tags = []
    for span in root.select(".media-state, .media-type"):
        m = re.match(r"/\*\s*(.*?)\s*\*/", span.get("style", "") or "")
        if m and m.group(1):
            style_tags = m.group(1).split()
            break

    return {
        "slug": slug,
        "url": res.url,
        "http_status": res.status,
        "from_cache": res.from_cache,
        "fetched_at": res.fetched_at,
        "sha256": res.sha256,
        "title": meta["title"],
        "tags": meta["tags"],
        "style_comment_tags": style_tags,
        "tags_match": sorted(meta["tags"]) == sorted(style_tags),
        "revision": meta["revision"],
        "created_at": meta["created_at"],
        "creator": meta["creator"],
        "last_edited": meta["last_edited"],
        "last_editor": meta["last_editor"],
        "rewritten": meta["rewritten"],
        "bytes_raw": res.bytes_raw,
        "bytes_gzip": C.gzip_len(res.text),
        "body_html_bytes": len(body_html.encode("utf-8")),
        "body_html_gzip_bytes": C.gzip_len(body_html),
        "body_text_chars": len(body_text),
        "census": census(root),
    }


def main() -> None:
    f = C.Fetcher(cache_subdir="articles", budget=20)
    rows = []
    for s in SAMPLES:
        row = collect(f, s["slug"])
        row["selection_reason"] = s["why"]
        rows.append(row)
        print(
            f"{row['slug']:32s} tags={len(row['tags']):2d} rev={row['revision']!s:4s} "
            f"raw={row['bytes_raw']/1024:7.1f}KB gz={row['bytes_gzip']/1024:6.1f}KB "
            f"body={row['body_html_bytes']/1024:6.1f}KB text={row['body_text_chars']:6d} "
            f"iframes={row['census']['iframes']:2d} scripts={row['census']['scripts']:2d} "
            f"tags_match={row['tags_match']}"
        )

    C.write_report("02_articles.json", rows)

    total_body = sum(r["body_html_bytes"] for r in rows)
    total_gz = sum(r["body_html_gzip_bytes"] for r in rows)
    n = len(rows)
    print("\n平均正文字节：", round(total_body / n / 1024, 1), "KB；平均 gzip：", round(total_gz / n / 1024, 1), "KB")
    print("标签一致样本：", sum(1 for r in rows if r["tags_match"]), "/", n)
    print("[fetch]", f.stats)
    print("[ok] research/reports/02_articles.json")


if __name__ == "__main__":
    C.main_guard(main)
