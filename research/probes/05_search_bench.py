"""05 中文搜索方案实验。

语料：/all:all 的 1315 条标题 + 已解析的 7 篇正文（真实内容，非模拟）。
对同一批查询比较 5 种 SQLite 方案：

  V0  LIKE 基线（ground truth，用于判定召回）
  V1  FTS5 unicode61（默认分词）
  V2  FTS5 trigram（3 字符子串）
  V3  FTS5 unicode61 + 单字切分（按短语查询）
  V4  FTS5 unicode61 + 双字切分（bigram token）
  V5  jieba 分词后写入 unicode61（查询同样分词）

指标：召回是否等于 ground truth、Top3 是否命中标题、查询延迟、索引体积。
"""

from __future__ import annotations

import json
import re
import sqlite3
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

CJK = r"[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]"
CJK_RUN = re.compile(f"{CJK}+")

QUERIES = [
    ("中文连续串", "多维爱眼体操"),
    ("中文连续串", "虚拟机"),
    ("中文短词(2字)", "爱眼"),
    ("中文短词(2字)", "配乐"),
    ("中文短词(2字)", "音游"),
    ("中文字(1字)", "眼"),
    ("中文字(1字)", "游"),
    ("英文", "KANG"),
    ("英文小写", "phigros"),
    ("英文缩写", "GIF"),
    ("英文驼峰", "CreepyEye"),
    ("中英混合", "KANG虚拟机"),
    ("中英混合", "Phigros音游"),
    ("含符号", "9·11"),
    ("标签词", "部分发现"),
]


def uni_split(text: str) -> str:
    """把每个汉字拆成单独 token，非汉字保持原样。"""
    out = []
    for part in re.split(f"({CJK_RUN.pattern})", text):
        if CJK_RUN.fullmatch(part or ""):
            out.append(" ".join(part))
        else:
            out.append(part)
    return " ".join(out)


def bi_split(text: str) -> str:
    """把连续汉字切成重叠双字 token。"""
    out = []
    for part in re.split(f"({CJK_RUN.pattern})", text):
        if CJK_RUN.fullmatch(part or ""):
            if len(part) == 1:
                out.append(part)
            else:
                out.extend(part[i : i + 2] for i in range(len(part) - 1))
        else:
            out.append(part)
    return " ".join(out)


def uni_query(q: str) -> str:
    parts = []
    for part in re.split(f"({CJK_RUN.pattern})", q):
        if CJK_RUN.fullmatch(part or ""):
            parts.append('"' + " ".join(part) + '"')
        elif part.strip():
            parts.append(part)
    return " AND ".join(parts) if parts else q


def bi_query(q: str) -> str:
    parts = []
    for part in re.split(f"({CJK_RUN.pattern})", q):
        if CJK_RUN.fullmatch(part or ""):
            if len(part) == 1:
                parts.append(part)
            else:
                grams = [part[i : i + 2] for i in range(len(part) - 1)]
                parts.append("(" + " AND ".join(f'"{g}"' for g in grams) + ")")
        elif part.strip():
            parts.append(f'"{part.strip()}"')
    return " AND ".join(parts) if parts else q


class Corpus:
    def __init__(self) -> None:
        index = json.loads((C.REPORT_DIR / "01_index_entries.json").read_text("utf-8"))
        parsed_dir = C.REPORT_DIR / "parsed"
        bodies: dict[str, str] = {}
        for f in parsed_dir.glob("*.json"):
            doc = json.loads(f.read_text("utf-8"))
            texts = []

            def walk(bs):
                for b in bs:
                    t = b["type"]
                    if t in ("paragraph", "heading"):
                        texts.append("".join(n.get("text", "") or n.get("name", "") for n in b["inlines"]))
                    elif t == "list":
                        for it in b["items"]:
                            texts.append("".join(n.get("text", "") for n in it["inlines"]))
                            walk(it["children"])
                    elif t in ("quote", "collapsible"):
                        walk(b["blocks"])
                    elif t == "tabview":
                        for tab in b["tabs"]:
                            walk(tab["blocks"])
                    elif t == "table":
                        for row in b["rows"]:
                            for cell in row:
                                texts.append("".join(n.get("text", "") for n in cell))

            walk(doc["blocks"])
            bodies[doc["slug"]] = "\n".join(texts)

        self.rows = []
        for e in index:
            self.rows.append(
                {
                    "slug": e["slug"],
                    "title": e["title"],
                    "tags": " ".join(e["tags_in_style"]),
                    "body": bodies.get(e["slug"], ""),
                }
            )


def build(db_path: Path, mode: str) -> sqlite3.Connection:
    if db_path.exists():
        db_path.unlink()
    conn = sqlite3.connect(db_path)
    conn.execute("CREATE TABLE articles(id INTEGER PRIMARY KEY, slug TEXT, title TEXT, tags TEXT, body TEXT)")
    conn.execute(
        f"CREATE VIRTUAL TABLE fts USING fts5(title, tags, body, tokenize='{mode}')"
    )
    return conn


def index(conn: sqlite3.Connection, corpus: Corpus, transform) -> None:
    for i, r in enumerate(corpus.rows, 1):
        conn.execute(
            "INSERT INTO articles(id, slug, title, tags, body) VALUES (?,?,?,?,?)",
            (i, r["slug"], r["title"], r["tags"], r["body"]),
        )
        conn.execute(
            "INSERT INTO fts(rowid, title, tags, body) VALUES (?,?,?,?)",
            (i, transform(r["title"]), transform(r["tags"]), transform(r["body"])),
        )
    conn.commit()


def truth(conn: sqlite3.Connection, q: str) -> set[str]:
    rows = conn.execute(
        "SELECT slug FROM articles WHERE title LIKE ? OR body LIKE ? OR tags LIKE ?",
        (f"%{q}%", f"%{q}%", f"%{q}%"),
    ).fetchall()
    return {r[0] for r in rows}


def fts_hits(conn: sqlite3.Connection, expr: str, limit: int = 1000) -> tuple[set[str], list[str]]:
    rows = conn.execute(
        "SELECT a.slug, a.title FROM fts JOIN articles a ON a.id = fts.rowid WHERE fts MATCH ? "
        f"ORDER BY bm25(fts) LIMIT {limit}",
        (expr,),
    ).fetchall()
    return {r[0] for r in rows}, [r[1] for r in rows]


def timed(fn, repeat: int = 5) -> float:
    samples = []
    for _ in range(repeat):
        t0 = time.perf_counter()
        fn()
        samples.append((time.perf_counter() - t0) * 1000)
    samples.sort()
    return round(samples[len(samples) // 2], 2)


def main() -> None:
    corpus = Corpus()
    total_chars = sum(len(r["title"]) + len(r["body"]) + len(r["tags"]) for r in corpus.rows)
    with_body = sum(1 for r in corpus.rows if r["body"])
    print(f"语料：{len(corpus.rows)} 条标题，其中 {with_body} 条带正文，共 {total_chars} 字符")

    tmp = C.CACHE_DIR / "tmp"
    tmp.mkdir(parents=True, exist_ok=True)

    variants = {
        "V1_unicode61": ("unicode61", lambda s: s, lambda q: q, "unicode61"),
        "V2_trigram": ("trigram", lambda s: s, lambda q: q, "trigram"),
        "V3_unigram": ("unicode61", uni_split, uni_query, "unicode61(单字切分)"),
        "V4_bigram": ("unicode61", bi_split, bi_query, "unicode61(双字切分)"),
    }

    results: dict[str, dict] = {}
    for name, (mode, idx_fn, q_fn, label) in variants.items():
        db = tmp / f"{name}.db"
        conn = build(db, mode)
        index(conn, corpus, idx_fn)
        conn.execute("INSERT INTO fts(fts) VALUES('optimize')")
        conn.commit()
        size = db.stat().st_size
        per_query = []
        recall_ok = 0
        top3_ok = 0
        for kind, q in QUERIES:
            gt = truth(conn, q)
            expr = q_fn(q)
            try:
                hits, titles = fts_hits(conn, expr)
                err = None
            except Exception as exc:
                hits, titles, err = set(), [], str(exc)
            ok = hits == gt
            recall_ok += int(ok)
            top3 = any(q.lower() in (t or "").lower() for t in titles[:3])
            top3_ok += int(top3)
            latency = timed(lambda: fts_hits(conn, expr))
            per_query.append(
                {
                    "kind": kind,
                    "query": q,
                    "expr": expr,
                    "ground_truth": len(gt),
                    "hits": len(hits),
                    "exact_recall": ok,
                    "top3_title_match": top3,
                    "latency_ms": latency,
                    "error": err,
                }
            )
        results[name] = {
            "label": label,
            "index_bytes": size,
            "bytes_per_article": round(size / len(corpus.rows), 1),
            "exact_recall_queries": f"{recall_ok}/{len(QUERIES)}",
            "top3_queries": f"{top3_ok}/{len(QUERIES)}",
            "queries": per_query,
        }
        conn.close()

    # LIKE 基线延迟
    db = tmp / "V1_unicode61.db"
    conn = sqlite3.connect(db)
    like_latency = timed(lambda: [truth(conn, q) for _, q in QUERIES], repeat=3)
    like_counts = {q: len(truth(conn, q)) for _, q in QUERIES}
    conn.close()

    # jieba 分词方案（可选依赖）
    jieba_result = None
    try:
        import jieba  # type: ignore

        jieba.setLogLevel(60)
        db = tmp / "V5_jieba.db"
        conn = build(db, "unicode61")

        def cut(s: str) -> str:
            return " ".join(jieba.cut(s))

        index(conn, corpus, cut)
        per_query = []
        recall_ok = 0
        for kind, q in QUERIES:
            gt = truth(conn, q)
            expr = " AND ".join(f'"{t}"' for t in jieba.cut(q) if t.strip())
            hits, titles = fts_hits(conn, expr)
            ok = hits == gt
            recall_ok += int(ok)
            per_query.append(
                {
                    "kind": kind,
                    "query": q,
                    "expr": expr,
                    "ground_truth": len(gt),
                    "hits": len(hits),
                    "exact_recall": ok,
                    "top3_title_match": any(q.lower() in (t or "").lower() for t in titles[:3]),
                    "latency_ms": timed(lambda: fts_hits(conn, expr)),
                }
            )
        jieba_result = {
            "label": "unicode61(jieba 分词)",
            "index_bytes": db.stat().st_size,
            "exact_recall_queries": f"{recall_ok}/{len(QUERIES)}",
            "queries": per_query,
        }
        conn.close()
    except Exception as exc:
        jieba_result = {"error": str(exc)}

    report = {
        "corpus": {
            "articles": len(corpus.rows),
            "with_body": with_body,
            "chars": total_chars,
        },
        "like_baseline": {"latency_ms_all_queries": like_latency, "counts": like_counts},
        "variants": results,
        "jieba": jieba_result,
    }
    C.write_report("05_search_bench.json", report)

    C.print_header("方案对比")
    header = f"{'方案':28s} {'索引KB':>8s} {'精确召回':>10s} {'Top3':>6s}"
    print(header)
    for name, r in results.items():
        print(
            f"{r['label']:28s} {r['index_bytes']/1024:8.1f} {r['exact_recall_queries']:>10s} {r['top3_queries']:>6s}"
        )
    if jieba_result and "exact_recall_queries" in jieba_result:
        print(f"{jieba_result['label']:28s} {jieba_result['index_bytes']/1024:8.1f} {jieba_result['exact_recall_queries']:>10s}")
    print(f"\nLIKE 基线（全部查询）延迟中位数：{like_latency} ms")

    C.print_header("逐查询明细（V2 trigram）")
    for q in results["V2_trigram"]["queries"]:
        print(f"{q['query']:14s} gt={q['ground_truth']:3d} hits={q['hits']:3d} ok={q['exact_recall']} {q['latency_ms']:6.2f}ms")


if __name__ == "__main__":
    C.main_guard(main)
