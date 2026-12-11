"""05b 搜索方案的规模化测量。

05 的语料只有 7 篇正文，索引体积与延迟不足以支撑架构决策。本脚本用真实正文
循环拼接成 1315 篇、约 500 万字的语料，测量：
- 各分词方案的实际索引体积（FTS5 external content，正文只存一份）；
- 查询延迟（含 1~2 字中文、英文子串、标签过滤）；
- LIKE 基线的延迟。

注意：语料规模是合成的（真实文本重复拼接），仅用于容量与延迟评估，
不代表真实词条的语义分布；语义召回结论以 05 的真实语料为准。
"""

from __future__ import annotations

import importlib.util
import json
import sqlite3
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

# 复用 05 的分词与查询构造
spec = importlib.util.spec_from_file_location("bench05", Path(__file__).with_name("05_search_bench.py"))
bench05 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bench05)


def load_corpus() -> tuple[list[dict], str]:
    index = json.loads((C.REPORT_DIR / "01_index_entries.json").read_text("utf-8"))
    bodies = []
    for f in (C.REPORT_DIR / "parsed").glob("*.json"):
        doc = json.loads(f.read_text("utf-8"))
        texts = []

        def walk(bs):
            for b in bs:
                if b["type"] in ("paragraph", "heading"):
                    texts.append("".join(n.get("text", "") for n in b["inlines"]))
                elif b["type"] == "list":
                    for it in b["items"]:
                        texts.append("".join(n.get("text", "") for n in it["inlines"]))
                        walk(it["children"])
                elif b["type"] in ("quote", "collapsible"):
                    walk(b["blocks"])
                elif b["type"] == "tabview":
                    for tab in b["tabs"]:
                        walk(tab["blocks"])
                elif b["type"] == "table":
                    for row in b["rows"]:
                        for cell in row:
                            texts.append("".join(n.get("text", "") for n in cell))

        walk(doc["blocks"])
        bodies.append("".join(texts))
    pool = "\n".join(bodies)

    rows = []
    for i, e in enumerate(index):
        # 用固定窗口从真实文本池中截取 ~3800 字，保证每篇内容不同
        start = (i * 977) % max(1, len(pool) - 4000)
        body = pool[start : start + 3800]
        rows.append({"slug": e["slug"], "title": e["title"], "tags": " ".join(e["tags_in_style"]), "body": body})
    return rows, pool


def build(path: Path, mode: str) -> sqlite3.Connection:
    if path.exists():
        path.unlink()
    conn = sqlite3.connect(path)
    conn.execute("CREATE TABLE articles(id INTEGER PRIMARY KEY, slug TEXT, title TEXT, tags TEXT, body TEXT)")
    conn.execute(
        f"CREATE VIRTUAL TABLE fts USING fts5(title, tags, body, content='articles', content_rowid='id', tokenize='{mode}')"
    )
    return conn


def rebuild(conn: sqlite3.Connection) -> None:
    conn.execute("INSERT INTO fts(fts) VALUES('rebuild')")
    conn.execute("INSERT INTO fts(fts) VALUES('optimize')")
    conn.commit()


def timed(fn, repeat: int = 5) -> float:
    s = []
    for _ in range(repeat):
        t0 = time.perf_counter()
        fn()
        s.append((time.perf_counter() - t0) * 1000)
    s.sort()
    return round(s[len(s) // 2], 2)


def main() -> None:
    rows, pool = load_corpus()
    total_chars = sum(len(r["body"]) + len(r["title"]) for r in rows)
    print(f"规模：{len(rows)} 篇，{total_chars/1e6:.2f} 百万字符；文本池 {len(pool)} 字符")

    tmp = C.CACHE_DIR / "tmp"
    tmp.mkdir(parents=True, exist_ok=True)

    variants = {
        "trigram": ("trigram", lambda s: s, lambda q: q),
        "unigram": ("unicode61", bench05.uni_split, bench05.uni_query),
        "bigram": ("unicode61", bench05.bi_split, bench05.bi_query),
    }
    queries = ["多维爱眼体操", "虚拟机", "爱眼", "配乐", "眼", "KANG", "CreepyEye", "9·11", "部分发现"]

    report = {"corpus": {"articles": len(rows), "chars": total_chars}, "variants": {}}
    for name, (mode, idx_fn, q_fn) in variants.items():
        db = tmp / f"scale_{name}.db"
        conn = build(db, mode)
        t0 = time.perf_counter()
        for i, r in enumerate(rows, 1):
            conn.execute(
                "INSERT INTO articles(id, slug, title, tags, body) VALUES (?,?,?,?,?)",
                (i, r["slug"], idx_fn(r["title"]), idx_fn(r["tags"]), idx_fn(r["body"])),
            )
        conn.commit()
        rebuild(conn)
        build_ms = int((time.perf_counter() - t0) * 1000)
        size = db.stat().st_size
        per_query = []
        for q in queries:
            expr = q_fn(q)
            try:
                hits = conn.execute(
                    "SELECT count(*) FROM fts WHERE fts MATCH ?", (expr,)
                ).fetchone()[0]
                lat = timed(lambda: conn.execute("SELECT count(*) FROM fts WHERE fts MATCH ?", (expr,)).fetchone())
                err = None
            except Exception as exc:
                hits, lat, err = None, None, str(exc)
            like_lat = timed(
                lambda: conn.execute(
                    "SELECT count(*) FROM articles WHERE body LIKE ? OR title LIKE ?", (f"%{q}%", f"%{q}%")
                ).fetchone(),
                repeat=3,
            )
            per_query.append(
                {"query": q, "hits": hits, "fts_latency_ms": lat, "like_latency_ms": like_lat, "error": err}
            )
        report["variants"][name] = {
            "index_bytes": size,
            "bytes_per_char": round(size / total_chars, 3),
            "build_ms": build_ms,
            "projected_mb_at_5m_chars": round(size / total_chars * 5_000_000 / 1024 / 1024, 1),
            "queries": per_query,
        }
        print(f"{name:10s} size={size/1024/1024:6.1f}MB  {size/total_chars:5.2f}B/char  build={build_ms}ms")
        for q in per_query:
            print(f"   {q['query']:10s} hits={q['hits']} fts={q['fts_latency_ms']}ms like={q['like_latency_ms']}ms")
        conn.close()

    C.write_report("05b_search_scale.json", report)
    print("\n[ok] research/reports/05b_search_scale.json")


if __name__ == "__main__":
    C.main_guard(main)
