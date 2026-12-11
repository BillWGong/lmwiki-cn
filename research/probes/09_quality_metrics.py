"""09 解析质量指标。

Phase 0 用“字符多重集覆盖率”衡量解析完整度，100.38% 无法说明内容是否正确。
本脚本改用可独立验收的指标，输入全部来自本地夹具与已有解析结果，不发网络请求：

- 正文召回率：基准 3-gram 中被解析结果覆盖的比例
- 正文精确率：解析结果 3-gram 中能在基准里找到的比例（惩罚臆造与重复）
- 重复内容率：解析结果内部 3-gram 的重复比例
- 结构保真度：各类语义元素的数量匹配率
- 脚注对应正确性：引用与定义的双向匹配
- 链接完整性：链接数量与站内链接可解析率
- 未支持组件：数量与类型
"""

from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

# 夹具中不属于“正文文本”的节点
BASELINE_DROP = (
    "script",
    "style",
    "noscript",
    ".collapsible-block-folded",
    ".foldable-list-container",
    ".colmod-link-top",
    ".short",
)


def norm(text: str) -> str:
    return re.sub(r"\s+", "", text)


def ngrams(text: str, n: int = 3) -> Counter:
    return Counter(text[i : i + n] for i in range(max(0, len(text) - n + 1)))


def flatten(blocks: list[dict]) -> tuple[str, list[dict]]:
    """返回 (纯文本, 统计) 同时收集脚注与链接。"""
    parts: list[str] = []
    stats = {"footnote_refs": [], "links": [], "footnote_items": [], "unsupported": []}

    def inlines(nodes: list[dict]) -> None:
        for n in nodes:
            t = n["type"]
            if t == "text":
                parts.append(n.get("text", ""))
            elif t == "link":
                parts.append(n.get("text", ""))
                stats["links"].append(n)
            elif t == "user":
                parts.append(n.get("name", ""))
            elif t == "footnote_ref":
                parts.append(f"[{n['index']}]")
                stats["footnote_refs"].append(n["index"])
            elif t == "image":
                parts.append(n.get("alt", ""))

    def walk(bs: list[dict]) -> None:
        for b in bs:
            t = b["type"]
            if t in ("paragraph", "heading"):
                inlines(b["inlines"])
            elif t == "list":
                for item in b["items"]:
                    inlines(item["inlines"])
                    walk(item["children"])
            elif t == "table":
                for row in b["rows"]:
                    for cell in row:
                        inlines(cell)
            elif t == "quote":
                walk(b["blocks"])
            elif t == "collapsible":
                parts.append(b.get("label", ""))
                walk(b["blocks"])
            elif t == "tabview":
                for tab in b["tabs"]:
                    parts.append(tab.get("label", ""))
                    walk(tab["blocks"])
            elif t == "image":
                gate = b.get("gate") or {}
                parts.append(gate.get("title", ""))
                parts.append(gate.get("message", ""))
                parts.append(gate.get("reveal_label", ""))
                inlines(b.get("caption", []))
            elif t == "gallery":
                for img in b["images"]:
                    parts.append(img.get("alt", ""))
            elif t == "found_record":
                parts.extend(b.get("headers", []))
                for row in b["rows"]:
                    parts.extend(row.values())
            elif t == "footnotes":
                parts.append(b.get("title", ""))
                for item in b["items"]:
                    stats["footnote_items"].append(item["index"])
                    inlines(item["inlines"])
            elif t == "code":
                parts.append(b.get("text", ""))
            elif t == "embed":
                parts.append(b.get("title", ""))
            elif t == "unsupported":
                parts.append(b.get("text", ""))
                stats["unsupported"].append({"element": b.get("element"), "classes": b.get("classes")})

    walk(blocks)
    return norm("".join(p for p in parts if p)), stats


def baseline_text(fixture: Path) -> str:
    from bs4 import BeautifulSoup

    soup = BeautifulSoup(fixture.read_text("utf-8", errors="replace"), "lxml")
    for sel in BASELINE_DROP:
        for node in soup.select(sel):
            node.decompose()
    return norm(soup.get_text("", strip=True))


def main() -> None:
    manifest = json.loads((C.FIXTURE_DIR / "manifest.json").read_text("utf-8"))
    index = json.loads((C.REPORT_DIR / "01_index_entries.json").read_text("utf-8"))
    known_slugs = {e["slug"] for e in index}

    # 站内链接是否“存在”要看 sitemap 的全部页面，而不是只看向词条索引：
    # /linkrot、/about 这类页面不在索引里，但真实存在。
    sitemap_slugs: set[str] = set()
    for meta_path in (C.CACHE_DIR / "raw").glob("*.json"):
        meta = json.loads(meta_path.read_text("utf-8"))
        if meta["url"].endswith("/sitemap.xml"):
            import xml.etree.ElementTree as ET

            root = ET.fromstring(meta_path.with_suffix(".html").read_text("utf-8").encode("utf-8"))
            ns = {"s": "http://www.sitemaps.org/schemas/sitemap/0.9"}
            sitemap_slugs = {u.find("s:loc", ns).text.replace(C.SITE, "") for u in root if u.find("s:loc", ns) is not None}
            break
    known_pages = sitemap_slugs or known_slugs

    rows = []
    for entry in manifest["articles"]:
        if entry["restricted"] or not entry["fixture"]:
            continue
        slug_file = entry["slug"].strip("/")
        parsed_path = C.REPORT_DIR / "parsed" / f"{slug_file}.json"
        if not parsed_path.exists():
            continue
        doc = json.loads(parsed_path.read_text("utf-8"))
        base = baseline_text(C.PROJECT_ROOT / entry["fixture"])
        parsed, stats = flatten(doc["blocks"])

        bg, pg = ngrams(base), ngrams(parsed)
        overlap = sum((bg & pg).values())
        recall = overlap / sum(bg.values()) if bg else 1.0
        precision = overlap / sum(pg.values()) if pg else 1.0
        # 重复率用 8-gram：自然语言里 3-gram 本就会重复，8-gram 重复才说明内容被复制
        b8, p8 = ngrams(base, 8), ngrams(parsed, 8)
        dup = 1 - len(p8) / sum(p8.values()) if p8 else 0.0

        # 结构：目标数量来自夹具 DOM
        from bs4 import BeautifulSoup

        soup = BeautifulSoup((C.PROJECT_ROOT / entry["fixture"]).read_text("utf-8", errors="replace"), "lxml")
        # 画廊容器会嵌套（grid 包 box），只计最外层
        galleries = [
            g
            for g in soup.select(".gallery-grid-box, .gallery-box")
            if not g.find_parent(class_=("gallery-box", "gallery-grid-box"))
        ]
        expected = {
            "table": len(soup.select("table.wiki-content-table")),
            "image": len(soup.select(".scp-image-block")),
            "gallery": len(galleries),
            "collapsible": len(soup.select(".collapsible-block"))
            - len(soup.select(".image-block-warn .collapsible-block, .image-block-long .collapsible-block")),
            "tabview": len(soup.select(".yui-navset")),
            "embed": len(soup.select("iframe[src*='player.bilibili.com'], iframe[src*='component/audio']")),
            "found_record": len(soup.select(".forum-group")),
        }
        got_counter = Counter()

        def count(bs: list[dict]) -> None:
            for b in bs:
                got_counter[b["type"]] += 1
                if b["type"] == "quote":
                    count(b["blocks"])
                elif b["type"] == "collapsible":
                    count(b["blocks"])
                elif b["type"] == "tabview":
                    for tab in b["tabs"]:
                        count(tab["blocks"])
                elif b["type"] == "list":
                    for item in b["items"]:
                        count(item["children"])

        count(doc["blocks"])
        structure = {}
        for key, exp in expected.items():
            if key == "gallery":
                got = got_counter.get("gallery", 0)
            elif key == "embed":
                got = got_counter.get("embed", 0)
            else:
                got = got_counter.get(key, 0)
            structure[key] = {"expected": exp, "parsed": got, "ok": exp == got}
        fidelity = sum(1 for v in structure.values() if v["ok"]) / len(structure) if structure else 1.0

        # 脚注：引用与定义双向匹配
        refs = set(stats["footnote_refs"])
        items = set(stats["footnote_items"])
        footnote_ok = refs == items and not (refs - items) and not (items - refs)

        # 链接：站内链接是否指向索引中的词条
        internal = [l for l in stats["links"] if l.get("internal")]
        resolvable = []
        for l in internal:
            href = l.get("href", "")
            path = "/" + href.split("lostmedia.wikidot.com/")[-1].lstrip("/") if "lostmedia.wikidot.com" in href else href
            path = path.split("#")[0].split("?")[0]
            if not path.startswith("/"):
                path = "/" + path
            resolvable.append(
                path in known_pages
                or path.startswith(("/system:", "/guide:", "/forum/", "/nav:", "/component:", "/search:", "/tag/"))
            )

        rows.append(
            {
                "slug": entry["slug"],
                "title": entry["title"],
                "baseline_chars": len(base),
                "parsed_chars": len(parsed),
                "recall_3gram": round(recall, 4),
                "precision_3gram": round(precision, 4),
                "duplication_3gram": round(dup, 4),
                "structure": structure,
                "structure_fidelity": round(fidelity, 4),
                "footnote_refs": len(refs),
                "footnote_items": len(items),
                "footnote_ok": footnote_ok,
                "links_total": len(stats["links"]),
                "links_internal": len(internal),
                "links_resolvable": sum(resolvable),
                "unsupported": len(stats["unsupported"]),
                "unsupported_types": stats["unsupported"],
            }
        )

    summary = {
        "articles": len(rows),
        "recall_3gram_min": min((r["recall_3gram"] for r in rows), default=None),
        "recall_3gram_avg": round(sum(r["recall_3gram"] for r in rows) / len(rows), 4) if rows else None,
        "precision_3gram_min": min((r["precision_3gram"] for r in rows), default=None),
        "duplication_8gram_max": max((r["duplication_3gram"] for r in rows), default=None),
        "structure_fidelity_min": min((r["structure_fidelity"] for r in rows), default=None),
        "footnote_all_ok": all(r["footnote_ok"] for r in rows),
        "unsupported_total": sum(r["unsupported"] for r in rows),
        "link_resolution_basis": "sitemap" if sitemap_slugs else "article_index",
        "links_resolvable_ratio": round(
            sum(r["links_resolvable"] for r in rows) / max(1, sum(r["links_internal"] for r in rows)), 4
        ),
    }
    C.write_report("09_quality_metrics.json", {"summary": summary, "rows": rows})

    C.print_header("解析质量指标")
    for r in rows:
        print(
            f"{r['slug']:34s} recall={r['recall_3gram']:.4f} precision={r['precision_3gram']:.4f} "
            f"dup={r['duplication_3gram']:.4f} struct={r['structure_fidelity']:.2f} "
            f"fn={'ok' if r['footnote_ok'] else 'FAIL'} unsupported={r['unsupported']}"
        )
    print()
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    print("[ok] research/reports/09_quality_metrics.json")


if __name__ == "__main__":
    C.main_guard(main)
