"""04 词条解析 PoC。

把渲染后的 Wikidot 页面转成结构化 `ArticleDocument`，并与原始页面逐项对照：
- 文本覆盖率（解析结果 vs 去除站点工具后的正文）；
- 语义元素计数一致性（图片、画廊、表格、折叠块、Tab、脚注、视频）；
- 未支持元素的显式记录（不静默丢弃）。

同时导出 fixtures（裁剪后的正文 HTML + 来源清单），供回归测试使用。
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import parse_qs, quote, urlparse

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

# 站点注入的、不属于词条正文的节点
CHROME = (
    ".pagestyle-container",
    ".tags-tool",
    ".copy-box",
    ".comments-box",
    ".anchor",       # 目录
    ".top-info",     # 创建/编辑信息
    ".radius-div",   # 状态/类型条
)

BOX_CLASSES = {
    "方框块": "box",
    "lightblock": "box",
    "darkblock": "box-dark",
    "样式块": "quote",
    "styled-quote": "quote",
    "dark-styled-quote": "quote-dark",
    "歌词": "lyrics",
    "wiki-note": "note",
    "error-inline": "error",
}

BLOCK_TAGS = {"p", "ul", "ol", "table", "blockquote", "h1", "h2", "h3", "h4", "h5", "h6", "hr", "div", "iframe", "pre"}

# 直接挂在正文下的行内元素，需要聚合成段落
INLINE_TAGS = {"a", "img", "br", "span", "strong", "b", "em", "i", "code", "tt", "sup", "sub", "big", "small"}

# 对照基准中需要去掉的“重复 UI 文案”（折叠块与画廊的展开/收回按钮各渲染一份）
BASELINE_DROP = (
    ".collapsible-block-folded",
    ".foldable-list-container",
    ".colmod-link-top",
    ".short",
)


# ------------------------------------------------------------------ inline


def parse_inlines(el) -> list[dict]:
    out: list[dict] = []

    def push(node: dict) -> None:
        if node.get("type") == "text" and not node.get("text"):
            return
        out.append(node)

    def walk(node, marks: list[str]) -> None:
        for child in node.children:
            name = getattr(child, "name", None)
            if name is None:
                text = re.sub(r"\s+", " ", str(child))
                if text.strip() or (text and out and out[-1].get("type") == "text"):
                    push({"type": "text", "text": text, "marks": list(marks)})
                continue

            if name in ("script", "style", "noscript"):
                continue
            if name in ("strong", "b"):
                walk(child, marks + ["bold"])
            elif name in ("em", "i"):
                walk(child, marks + ["italic"])
            elif name in ("code", "tt"):
                walk(child, marks + ["code"])
            elif name == "sup":
                # 脚注引用：<sup class="footnoteref"><a ...>1</a></sup>
                ref = child.select_one("a[id^='footnoteref-']")
                if ref is not None:
                    m = re.search(r"(\d+)$", ref.get("id", ""))
                    push({"type": "footnote_ref", "index": int(m.group(1)) if m else ref.get_text(strip=True)})
                else:
                    walk(child, marks + ["sup"])
            elif name == "sub":
                walk(child, marks + ["sub"])
            elif name == "br":
                push({"type": "text", "text": "\n", "marks": list(marks)})
            elif name == "a":
                href = child.get("href", "")
                text = child.get_text(" ", strip=True)
                if child.get("class") and "footnoteref" in child.get("class"):
                    m = re.search(r"(\d+)$", child.get("id", ""))
                    push({"type": "footnote_ref", "index": int(m.group(1)) if m else text})
                elif href.startswith("javascript"):
                    walk(child, marks)
                else:
                    push(
                        {
                            "type": "link",
                            "href": href,
                            "text": text,
                            "internal": href.startswith("/") or "lostmedia.wikidot.com" in href,
                            "marks": list(marks),
                        }
                    )
            elif name == "img":
                push({"type": "image", "src": child.get("src", ""), "alt": child.get("alt", "")})
            elif name == "span" and "printuser" in (child.get("class") or []):
                # 头一个 <a> 只包头像，取有文字的那个
                user = None
                for a in child.select("a[href*='/user:info/']"):
                    if a.get_text(strip=True):
                        user = a
                        break
                name_text = user.get_text(strip=True) if user is not None else child.get_text(strip=True)
                if name_text:
                    push({"type": "user", "name": name_text})
                else:
                    walk(child, marks)
            elif name == "span":
                style = child.get("style", "") or ""
                extra = []
                m = re.search(r"color:\s*([^;]+)", style)
                if m:
                    extra.append(f"color:{m.group(1).strip()}")
                m = re.search(r"font-size:\s*([^;]+)", style)
                if m:
                    extra.append(f"size:{m.group(1).strip()}")
                walk(child, marks + extra)
            elif name == "div":
                # 正文里的 div 容器（如 .样式块 内嵌）：保留结构，递归取 inline
                walk(child, marks)
            elif name == "table":
                # 单元格内的表格：降级为文本
                push({"type": "text", "text": child.get_text(" ", strip=True), "marks": list(marks)})
            else:
                walk(child, marks)

    walk(el, [])
    # 合并相邻同类文本节点
    merged: list[dict] = []
    for node in out:
        if (
            node["type"] == "text"
            and merged
            and merged[-1]["type"] == "text"
            and merged[-1].get("marks") == node.get("marks")
        ):
            merged[-1]["text"] += node["text"]
        else:
            merged.append(node)
    return [n for n in merged if not (n["type"] == "text" and not n["text"].strip())]


def inline_text(nodes: list[dict]) -> str:
    parts = []
    for n in nodes:
        if n["type"] == "text":
            parts.append(n["text"])
        elif n["type"] == "link":
            parts.append(n["text"])
        elif n["type"] == "user":
            parts.append(n["name"])
        elif n["type"] == "footnote_ref":
            parts.append(f"[{n['index']}]")
        elif n["type"] == "image":
            parts.append(n.get("alt", ""))
    return "".join(parts)


# ------------------------------------------------------------------ blocks


def parse_table(el) -> dict:
    rows = []
    header_rows = 0
    for tr in el.find_all("tr"):
        cells = []
        is_header = True
        for cell in tr.find_all(["th", "td"], recursive=False):
            cells.append(parse_inlines(cell))
            if cell.name != "th":
                is_header = False
        if cells:
            rows.append(cells)
            if is_header:
                header_rows += 1
    return {"type": "table", "rows": rows, "header_rows": header_rows}


def parse_image_block(el) -> dict:
    """图片块，含站点自定义的“限制级图片折叠”与“长图折叠”变体。"""
    classes = el.get("class") or []
    float_side = "right" if "block-right" in classes else ("center" if "block-center" in classes else None)

    inner = el.select_one(".image-block-warn") or el.select_one(".image-block-long") or el
    gate = None
    reveal = None
    if inner is not el:
        text_el = inner.select_one(".image-block-warn-text, .image-block-long-text")
        main_el = inner.select_one(".image-block-warn-text-main, .image-block-long-text-main")
        folded = inner.select_one(".collapsible-block-folded .collapsible-block-link")
        reveal = folded.get_text(strip=True) if folded else None
        head = text_el.get_text(" ", strip=True) if text_el else ""
        body = main_el.get_text(" ", strip=True) if main_el else ""
        if "成人" in head:
            kind = "adult"
        elif "血腥" in head:
            kind = "gore"
        elif "惊吓" in head:
            kind = "scary"
        else:
            kind = "long"
        gate = {"kind": kind, "title": head, "message": body, "reveal_label": reveal}

    img = inner.find("img") or el.find("img")
    full = inner.find("a", href=True) or el.find("a", href=True)
    cap = el.select_one(".scp-image-caption")
    return {
        "type": "image",
        "src": img.get("src", "") if img else "",
        "full_src": full.get("href") if full else None,
        "alt": img.get("alt", "") if img else "",
        "caption": parse_inlines(cap) if cap else [],
        "float": float_side,
        "gate": gate,
    }


def parse_gallery(el) -> dict:
    images = []
    label = None
    link = el.select_one(".foldable-list-container a")
    if link:
        label = link.get_text(strip=True)
    for item in el.select(".gallery-item"):
        a = item.find("a", href=True)
        img = item.find("img")
        images.append(
            {
                "src": img.get("src", "") if img else (a.get("href") if a else ""),
                "full_src": a.get("href") if a else None,
                "alt": img.get("alt", "") if img else "",
            }
        )
    return {"type": "gallery", "images": images, "collapse_label": label}


def parse_collapsible(el) -> dict:
    folded = el.select_one(".collapsible-block-folded .collapsible-block-link")
    label = folded.get_text(strip=True) if folded else ""
    content = el.select_one(".collapsible-block-content")
    blocks = parse_blocks(content) if content is not None else []
    return {"type": "collapsible", "label": label, "blocks": blocks}


def parse_tabview(el) -> dict:
    tabs = []
    nav = el.select(".yui-nav li")
    bodies = el.select(".yui-content > div")
    for i, body in enumerate(bodies):
        label = ""
        if i < len(nav):
            label = nav[i].get_text(" ", strip=True)
        tabs.append({"label": label, "blocks": parse_blocks(body)})
    return {"type": "tabview", "tabs": tabs}


def parse_embed(el) -> dict:
    if el.name == "iframe":
        src = el.get("src", "") or ""
        title = el.get("title", "") or ""
    else:
        iframe = el.find("iframe")
        src = iframe.get("src", "") if iframe else ""
        title_el = el.find(["p", "div"], class_=re.compile("title|caption"))
        title = title_el.get_text(" ", strip=True) if title_el else ""
        if not title:
            siblings = el.find_all_next("p", limit=1)
            title = siblings[0].get_text(" ", strip=True) if siblings else ""

    if "player.bilibili.com" in src:
        qs = parse_qs(urlparse("https:" + src if src.startswith("//") else src).query)
        return {
            "type": "embed",
            "provider": "bilibili",
            "bvid": (qs.get("bvid") or qs.get("aid") or [""])[0],
            "page": (qs.get("p") or ["1"])[0],
            "start": int((qs.get("t") or ["0"])[0] or 0),
            "title": title,
            "src": src,
        }
    if "lostmedia.cn/component/audio" in src:
        qs = parse_qs(urlparse(src).query)
        return {
            "type": "embed",
            "provider": "audio",
            "url": (qs.get("url") or [""])[0],
            "title": title,
            "src": src,
        }
    return {"type": "embed", "provider": "unknown", "src": src, "title": title}


def parse_found_record(el) -> dict:
    table = el.find("table")
    rows = []
    headers = []
    for tr in table.find_all("tr"):
        cells = tr.find_all(["th", "td"])
        values = [c.get_text(" ", strip=True) for c in cells]
        cls = tr.get("class") or []
        if "head" in cls:
            headers = values
        else:
            rows.append(dict(zip(headers or [f"col{i}" for i in range(len(values))], values)))
    return {"type": "found_record", "headers": headers, "rows": rows}


def parse_footnotes(el) -> dict:
    items = []
    title = el.select_one(".title")
    for f in el.select(".footnote-footer"):
        m = re.search(r"footnote-(\d+)$", f.get("id", ""))
        body = f.get_text(" ", strip=True)
        body = re.sub(r"^\d+\.\s*", "", body)
        items.append({"index": int(m.group(1)) if m else len(items) + 1, "inlines": parse_inlines(f)})
    return {"type": "footnotes", "title": title.get_text(strip=True) if title else "脚注", "items": items}


def parse_block(el) -> list[dict]:
    name = el.name
    classes = el.get("class") or []
    cls = set(classes)

    if name in ("script", "style", "noscript"):
        return []
    if name in ("h1", "h2", "h3", "h4", "h5", "h6"):
        return [{"type": "heading", "level": int(name[1]), "inlines": parse_inlines(el)}]
    if name == "p":
        inlines = parse_inlines(el)
        return [{"type": "paragraph", "inlines": inlines}] if inline_text(inlines).strip() else []
    if name in ("ul", "ol"):
        return [parse_list(el)]
    if name == "table":
        return [parse_table(el)]
    if name == "blockquote":
        return [{"type": "quote", "variant": "blockquote", "blocks": parse_blocks(el)}]
    if name == "hr":
        return [{"type": "divider"}]
    if name == "pre":
        return [{"type": "code", "text": el.get_text("\n"), "language": None}]
    if name in ("iframe",) or (name == "div" and "iframe-container" in cls):
        return [parse_embed(el)]

    if name == "div":
        if any(c in cls for c in ("pagestyle-container", "tags-tool", "copy-box", "comments-box", "anchor", "top-info", "radius-div")):
            return []
        if "code" in cls:
            code = el.find("pre") or el
            return [{"type": "code", "text": code.get_text("\n"), "language": None}]
        if "scp-image-block" in cls:
            # 含 scp-image-block-warn / scp-image-block-long / scp-image-block-gallery 变体
            return [parse_image_block(el)]
        if "gallery-grid-box" in cls or "gallery-box" in cls:
            return [parse_gallery(el)]
        if "collapsible-block" in cls:
            return [parse_collapsible(el)]
        if "yui-navset" in cls:
            return [parse_tabview(el)]
        if "forum-group" in cls:
            return [parse_found_record(el)]
        if "footnotes-footer" in cls:
            return [parse_footnotes(el)]
        for klass, variant in BOX_CLASSES.items():
            if klass in cls:
                return [{"type": "quote", "variant": variant, "blocks": parse_blocks(el)}]
        # 普通容器：如果内部有块级元素就递归，否则当段落
        if el.find(BLOCK_TAGS):
            return parse_blocks(el)
        inlines = parse_inlines(el)
        return [{"type": "paragraph", "inlines": inlines}] if inline_text(inlines).strip() else []

    # 未知块级元素：不静默丢弃，记录并保留文本
    text = el.get_text(" ", strip=True)
    html = str(el)
    return [
        {
            "type": "unsupported",
            "element": name,
            "classes": classes,
            "text": text[:2000],
            "html_excerpt": html[:800],
        }
    ]


def parse_list(el) -> dict:
    ordered = el.name == "ol"
    items = []
    for li in el.find_all("li", recursive=False):
        # 分离本层内容与嵌套列表
        sub = li.find(["ul", "ol"], recursive=False)
        nested = []
        if sub is not None:
            nested = [parse_list(sub)]
            sub.extract()
        items.append({"inlines": parse_inlines(li), "children": nested})
    return {"type": "list", "ordered": ordered, "items": items}


def parse_blocks(container) -> list[dict]:
    if container is None:
        return []
    out: list[dict] = []
    buffer: list = []

    def flush() -> None:
        if not buffer:
            return
        wrapper = C.page_soup("<div></div>").select_one("div")
        for node in buffer:
            wrapper.append(node.extract())
        inlines = parse_inlines(wrapper)
        buffer.clear()
        if inline_text(inlines).strip() or any(n["type"] == "image" for n in inlines):
            out.append({"type": "paragraph", "inlines": inlines})

    for child in container.children:
        name = getattr(child, "name", None)
        if name is None:
            text = str(child)
            if text.strip():
                out.append({"type": "paragraph", "inlines": [{"type": "text", "text": text, "marks": []}]})
            continue
        if name in INLINE_TAGS:
            buffer.append(child)
            continue
        flush()
        out.extend(parse_block(child))
    flush()
    return out


# ------------------------------------------------------------------ document


def build_document(html: str, url: str) -> tuple[dict, dict]:
    soup = C.page_soup(html)
    meta = C.get_page_meta(soup)
    root = C.content_root(soup)

    # 对照基准：剥离站点注入节点、重复 UI 文案与脚本样式后的正文
    for node in root.select(",".join(CHROME)):
        node.decompose()
    for node in root.select(",".join(BASELINE_DROP)):
        node.decompose()
    for node in root.find_all(["script", "style", "noscript"]):
        node.decompose()
    baseline_text = re.sub(r"\s+", "", root.get_text("", strip=True))

    counts = Counter()
    for sel, key in (
        (".scp-image-block", "image"),
        (".gallery-item", "gallery_item"),
        (".collapsible-block", "collapsible"),
        (".image-block-warn .collapsible-block, .image-block-long .collapsible-block", "gated_collapsible"),
        (".yui-navset", "tabview"),
        ("table.wiki-content-table", "table"),
        (".footnoteref", "footnote_ref"),
        (".forum-group", "found_record"),
        ("iframe[src*='player.bilibili.com']", "bilibili"),
    ):
        counts[key] = len(root.select(sel))

    blocks = parse_blocks(root)

    doc = {
        "schema": "ArticleDocument/0.1",
        "slug": urlparse(url).path,
        "url": url,
        "title": meta["title"],
        "tags": meta["tags"],
        "revision": meta["revision"],
        "created_at": meta["created_at"],
        "creator": meta["creator"],
        "last_edited": meta["last_edited"],
        "last_editor": meta["last_editor"],
        "rewritten": meta["rewritten"],
        "blocks": blocks,
        "source": {
            "fetched_from": url,
            "license": "CC BY-SA 4.0（正文）；附件授权另计，见 docs/CONTENT_POLICY.md",
        },
    }
    return doc, {"baseline_text": baseline_text, "dom_counts": counts}


def flatten_text(blocks: list[dict]) -> str:
    parts: list[str] = []

    def walk(bs: list[dict]) -> None:
        for b in bs:
            t = b["type"]
            if t in ("paragraph", "heading"):
                parts.append(inline_text(b["inlines"]))
            elif t == "list":
                for item in b["items"]:
                    parts.append(inline_text(item["inlines"]))
                    walk(item["children"])
            elif t == "table":
                for row in b["rows"]:
                    for cell in row:
                        parts.append(inline_text(cell))
            elif t == "quote":
                walk(b["blocks"])
            elif t == "collapsible":
                parts.append(b["label"])
                walk(b["blocks"])
            elif t == "tabview":
                for tab in b["tabs"]:
                    parts.append(tab["label"])
                    walk(tab["blocks"])
            elif t == "image":
                if b.get("gate"):
                    parts.append(b["gate"]["title"])
                    parts.append(b["gate"]["message"])
                    parts.append(b["gate"].get("reveal_label") or "")
                parts.append(inline_text(b["caption"]))
            elif t == "gallery":
                for img in b["images"]:
                    parts.append(img.get("alt", ""))
            elif t == "found_record":
                for row in b["rows"]:
                    parts.extend(row.values())
            elif t == "footnotes":
                parts.append(b.get("title", ""))
                for item in b["items"]:
                    parts.append(inline_text(item["inlines"]))
            elif t == "code":
                parts.append(b["text"])
            elif t == "embed":
                parts.append(b.get("title", ""))
            elif t == "unsupported":
                parts.append(b["text"])

    walk(blocks)
    return re.sub(r"\s+", "", "".join(parts))


def count_blocks(blocks: list[dict]) -> Counter:
    c = Counter()

    def walk(bs: list[dict]) -> None:
        for b in bs:
            c[b["type"]] += 1
            if b["type"] == "quote":
                walk(b["blocks"])
            elif b["type"] == "collapsible":
                walk(b["blocks"])
            elif b["type"] == "tabview":
                for tab in b["tabs"]:
                    walk(tab["blocks"])
            elif b["type"] == "list":
                for item in b["items"]:
                    walk(item["children"])

    walk(blocks)
    return c


def iter_blocks(blocks: list[dict]):
    """深度遍历所有块（含折叠块、Tab、列表子块）。"""
    for b in blocks:
        yield b
        if b["type"] == "quote":
            yield from iter_blocks(b["blocks"])
        elif b["type"] == "collapsible":
            yield from iter_blocks(b["blocks"])
        elif b["type"] == "tabview":
            for tab in b["tabs"]:
                yield from iter_blocks(tab["blocks"])
        elif b["type"] == "list":
            for item in b["items"]:
                yield from iter_blocks(item["children"])


def to_markdown(doc: dict, depth: int = 0) -> str:
    lines: list[str] = []
    pad = "  " * depth

    def render(bs: list[dict], level: int) -> None:
        for b in bs:
            t = b["type"]
            if t == "heading":
                lines.append(f"{'#' * min(b['level'] + 1, 6)} {inline_text(b['inlines'])}")
            elif t == "paragraph":
                lines.append(inline_text(b["inlines"]))
            elif t == "list":
                for i, item in enumerate(b["items"]):
                    bullet = f"{i + 1}." if b["ordered"] else "-"
                    lines.append(f"{bullet} {inline_text(item['inlines'])}")
                    render(item["children"], level + 1)
            elif t == "table":
                lines.append("| " + " | ".join(" | ".join(inline_text(c) for c in row) for row in b["rows"][:1]) + " |")
                lines.append("|" + "---|" * len(b["rows"][0]) if b["rows"] else "|")
                for row in b["rows"][b.get("header_rows", 1) or 1 :]:
                    lines.append("| " + " | ".join(inline_text(c) for c in row) + " |")
            elif t == "quote":
                inner = "\n".join(l for l in to_markdown({"blocks": b["blocks"]}, level + 1).splitlines())
                lines.extend(f"> {l}" for l in inner.splitlines())
            elif t == "code":
                lines.append("```")
                lines.append(b["text"].strip())
                lines.append("```")
            elif t == "image":
                gate = b.get("gate")
                label = inline_text(b["caption"])[:60]
                if gate:
                    lines.append(f"[受限图片/{gate['kind']}] {gate['title']} — {gate['message']}")
                lines.append(f"![{label}]({b['src']})")
            elif t == "gallery":
                lines.append(f"[画廊 {len(b['images'])} 张]")
            elif t == "collapsible":
                lines.append(f"<details><summary>{b['label']}</summary>")
                render(b["blocks"], level + 1)
                lines.append("</details>")
            elif t == "tabview":
                for tab in b["tabs"]:
                    lines.append(f"**〔{tab['label']}〕**")
                    render(tab["blocks"], level + 1)
            elif t == "embed":
                lines.append(f"[嵌入 {b['provider']}: {b.get('bvid') or b.get('url') or b['src'][:60]}] {b.get('title', '')}")
            elif t == "found_record":
                lines.append("| " + " | ".join(b["headers"]) + " |")
                for row in b["rows"]:
                    lines.append("| " + " | ".join(row.values()) + " |")
            elif t == "footnotes":
                for item in b["items"]:
                    lines.append(f"{item['index']}. {inline_text(item['inlines'])}")
            elif t == "divider":
                lines.append("---")
            elif t == "unsupported":
                lines.append(f"[未支持元素 <{b['element']}>] {b['text'][:200]}")

    render(doc["blocks"], depth)
    return "\n".join(lines)


def cache_body_path(url: str) -> Path | None:
    key = hashlib.sha1(url.encode("utf-8")).hexdigest()[:16]
    p = C.CACHE_DIR / "articles" / f"{key}.html"
    return p if p.exists() else None


def main() -> None:
    rows = json.loads((C.REPORT_DIR / "02_articles.json").read_text("utf-8"))
    parsed_dir = C.REPORT_DIR / "parsed"
    md_dir = C.REPORT_DIR / "parsed_md"
    fixture_dir = C.FIXTURE_DIR / "articles"
    for d in (parsed_dir, md_dir, fixture_dir):
        d.mkdir(parents=True, exist_ok=True)

    manifest = []
    summary = []
    for row in rows:
        url = row["url"]
        path = cache_body_path(url)
        if path is None:
            print(f"[skip] 无缓存：{url}")
            continue
        html = path.read_text("utf-8", errors="replace")
        doc, ctx = build_document(html, url)

        parsed_text = flatten_text(doc["blocks"])
        baseline = ctx["baseline_text"]
        missing = Counter(baseline) - Counter(parsed_text)
        coverage = len(parsed_text) / len(baseline) if baseline else 1.0
        missing_charset = sorted(set(baseline) - set(parsed_text))
        charset_recall = 1 - len(missing_charset) / len(set(baseline)) if baseline else 1.0

        counts = count_blocks(doc["blocks"])
        unsupported = [b for b in iter_blocks(doc["blocks"]) if b["type"] == "unsupported"]
        doc_counts = ctx["dom_counts"]
        checks = {
            "bilibili": doc_counts["bilibili"] == counts["embed"],
            "table": doc_counts["table"] == counts["table"],
            # 受限/长图图片的折叠被建模为 image.gate，不计入 collapsible
            "collapsible": doc_counts["collapsible"] - doc_counts["gated_collapsible"] == counts["collapsible"],
            "tabview": doc_counts["tabview"] == counts["tabview"],
            "found_record": doc_counts["found_record"] == counts["found_record"],
            "images": doc_counts["image"] + doc_counts["gallery_item"] >= counts["image"] + sum(
                len(b["images"]) for b in doc["blocks"] if b["type"] == "gallery"
            ),
        }

        slug = row["slug"].strip("/").replace("/", "_")
        restricted = bool({"成人内容", "血腥内容"} & set(doc["tags"]))
        if not restricted:
            (parsed_dir / f"{slug}.json").write_text(json.dumps(doc, ensure_ascii=False, indent=2), "utf-8")
            (md_dir / f"{slug}.md").write_text(
                f"# {doc['title']}\n\n> 来源：{url}\n> 版本：{doc['revision']}；最后编辑：{doc['last_edited']}\n> 标签：{'、'.join(doc['tags'])}\n\n"
                + to_markdown(doc),
                "utf-8",
            )

            # fixture：只保留正文区，去掉站点外壳
            soup = C.page_soup(html)
            root = C.content_root(soup)
            for node in root.select(",".join(CHROME)):
                node.decompose()
            (fixture_dir / f"{slug}.content.html").write_text(str(root), "utf-8")

        manifest.append(
            {
                "slug": row["slug"],
                "url": url,
                "title": doc["title"],
                "revision": doc["revision"],
                "fetched_at": row["fetched_at"],
                "sha256_full_page": row["sha256"],
                "tags": doc["tags"],
                "license": "CC BY-SA 4.0",
                "restricted": restricted,
                "fixture": None if restricted else f"research/fixtures/articles/{slug}.content.html",
                "note": "含内容警告，不落盘正文快照，仅保留结构性统计。" if restricted else "",
            }
        )

        summary.append(
            {
                "slug": row["slug"],
                "coverage_multiset": round(coverage, 4),
                "charset_recall": round(charset_recall, 4),
                "baseline_chars": len(baseline),
                "parsed_chars": len(parsed_text),
                "missing_chars": sum(missing.values()),
                "missing_charset_sample": "".join(missing_charset[:12]),
                "block_counts": dict(counts),
                "dom_counts": doc_counts,
                "checks": checks,
                "unsupported": unsupported,
            }
        )
        print(
            f"{row['slug']:32s} coverage={coverage:6.2%} charset_recall={charset_recall:6.2%} "
            f"blocks={dict(counts)} unsupported={len(unsupported)} checks={checks}"
        )

    (C.FIXTURE_DIR / "manifest.json").write_text(
        json.dumps(
            {
                "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                "source_site": C.SITE,
                "note": "仅保留词条正文区（已剥离站点注入的编辑工具与主题控件），用于离线回归测试。"
                "原始 <script>/<iframe> 被刻意保留，用于验证解析器会丢弃脚本；这些文件不得被直接渲染。",
                "articles": manifest,
            },
            ensure_ascii=False,
            indent=2,
        ),
        "utf-8",
    )
    C.write_report("04_parse_poc.json", summary)

    print("\n平均覆盖率：", round(sum(s["coverage_multiset"] for s in summary) / len(summary), 4) if summary else "n/a")
    print("[ok] research/reports/04_parse_poc.json")
    print("[ok] research/reports/parsed/  research/reports/parsed_md/  research/fixtures/articles/")


if __name__ == "__main__":
    C.main_guard(main)
