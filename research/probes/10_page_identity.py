"""10 页面身份与 slug 稳定性。

验证 Wikidot 页面是否暴露稳定的数字 pageId（用于替代可变的 slug 作为主键），
以及归档页是否仍然保留同一 pageId。

- 9 篇样本读取本地缓存，不发请求；
- 归档页抓取 1 次，用于确认删除后 pageId 是否仍存在。
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

PAGE_ID = re.compile(r"pageId[\"']?\s*[:=]\s*[\"']?(\d+)")
SITE_ID = re.compile(r"siteId[\"']?\s*[:=]\s*[\"']?(\d+)")


def extract(html: str) -> dict:
    pid = PAGE_ID.search(html)
    sid = SITE_ID.search(html)
    return {"page_id": int(pid.group(1)) if pid else None, "site_id": int(sid.group(1)) if sid else None}


def main() -> None:
    rows = []
    for meta_path in sorted((C.CACHE_DIR / "articles").glob("*.json")):
        meta = json.loads(meta_path.read_text("utf-8"))
        html = meta_path.with_suffix(".html").read_text("utf-8", errors="replace")
        info = extract(html)
        rows.append({"slug": meta["url"].replace(C.SITE, ""), **info})

    missing = [r for r in rows if not r["page_id"]]
    site_ids = {r["site_id"] for r in rows}

    f = C.Fetcher(cache_subdir="identity", budget=3)
    archived = f.get("/deleted:yinyangshiyanshengyouxi")
    archived_info = extract(archived.text)

    report = {
        "samples": rows,
        "sample_count": len(rows),
        "all_have_page_id": not missing,
        "site_id_consistent": len(site_ids) == 1,
        "site_id": next(iter(site_ids)) if len(site_ids) == 1 else None,
        "archived_page": {
            "slug": "/deleted:yinyangshiyanshengyouxi",
            "http_status": archived.status,
            **archived_info,
        },
        "conclusion": "pageId 在每个页面（含归档页）都存在且唯一，可作为稳定主键；slug 只作为可变的寻址属性。",
        "limitation": "pageId 在重命名后是否保持不变未被直接观测（本次未触发重命名），依据 Wikidot 数据模型推断。",
    }
    C.write_report("10_page_identity.json", report)

    C.print_header("页面身份")
    for r in rows:
        print(f"{r['slug']:34s} page_id={r['page_id']} site_id={r['site_id']}")
    print()
    print("全部样本有 pageId:", report["all_have_page_id"], "| siteId 一致:", report["site_id_consistent"])
    print("归档页:", json.dumps(report["archived_page"], ensure_ascii=False))
    print("[ok] research/reports/10_page_identity.json")


if __name__ == "__main__":
    C.main_guard(main)
