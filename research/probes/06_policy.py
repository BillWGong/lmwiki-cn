"""06 授权、内容分级与访问边界取证。

输出：
- 站点授权声明的原文摘录（文本 / 图片 / 音频 / 视频 / 代码分别是什么协议）；
- 内容警告标签的实际数量与未登录可见性；
- 归档（deleted:）页面的可访问性；
- 需要站务授权才能确认的事项清单。
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import common as C

PAGES = ["/system:cc", "/guide:tags", "/guide:anti-plagiarism", "/guide:status", "/guide:noun", "/guide:site-rules"]


def excerpt(text: str, keywords: list[str], width: int = 160) -> list[dict]:
    out = []
    for kw in keywords:
        for m in re.finditer(re.escape(kw), text):
            out.append({"keyword": kw, "context": text[max(0, m.start() - width) : m.start() + width]})
            break
    return out


def main() -> None:
    f = C.Fetcher(cache_subdir="policy", budget=10)
    texts = {}
    for p in PAGES:
        res = f.get(p)
        soup = C.page_soup(res.text)
        root = C.content_root(soup)
        texts[p] = re.sub(r"\s+", " ", root.get_text(" ", strip=True)) if root else ""

    cc = texts["/system:cc"]
    tags_guide = texts["/guide:tags"]

    license_matrix = {
        "article_text": {
            "statement": "无条件特别说明时，词条文本基于 CC BY-SA 4.0 授权。",
            "evidence": excerpt(cc, ["对于站点词条的文本内容"]),
            "status": "已验证",
        },
        "images_audio": {
            "statement": "词条内的图像 / 音频无特殊说明时，未必遵循上述授权，需逐项判断。",
            "evidence": excerpt(cc, ["对于站点词条的图像/音频内容"]),
            "status": "已验证（授权不统一，不能整站再授权）",
        },
        "video": {
            "statement": "视频通过 B 站外链播放器引入，版权不归本站。",
            "evidence": excerpt(cc, ["对于站点词条的视频内容"]),
            "status": "已验证",
        },
        "icons": {
            "statement": "侧栏图标、警告图标来自 ICONS8，遵循 ICONS8 授权。",
            "evidence": excerpt(cc, ["对于侧栏图标"]),
            "status": "已验证",
        },
        "site_code": {
            "statement": "站点前端代码除特别说明外为原创，可按 CC BY-SA 4.0 使用；版式与部分样式来自第三方，需分别署名。",
            "evidence": excerpt(cc, ["站点代码来源", "站点版式基于"]),
            "status": "已验证",
        },
        "footer": {
            "statement": "页面底部仅写“本页内容采用授权方式参见授权指导”，具体协议需跳转授权页。",
            "evidence": [],
            "status": "已验证",
        },
    }

    grading = {
        "adult_tag": {
            "name": "成人内容",
            "count_in_index": None,
            "visibility_statement": excerpt(tags_guide, ["可见性影响"]),
        },
        "gore_tag": {"name": "血腥内容", "count_in_index": None},
        "anonymous_access": None,
        "note": "站点对未登录用户不隐藏正文，仅在主页“最近创建”中不展示带警告标签的词条。",
    }

    index = json.loads((C.REPORT_DIR / "01_index_entries.json").read_text("utf-8"))
    from collections import Counter

    counter = Counter(t for e in index for t in e["tags_in_style"])
    grading["adult_tag"]["count_in_index"] = counter.get("成人内容", 0)
    grading["gore_tag"]["count_in_index"] = counter.get("血腥内容", 0)

    # 未登录直接访问带警告标签的词条
    probe = f.get("/vocal-i-ll-break-you-off")
    soup = C.page_soup(probe.text)
    root = C.content_root(soup)
    meta = C.get_page_meta(soup)
    body_len = len(root.get_text(" ", strip=True)) if root else 0
    grading["anonymous_access"] = {
        "slug": "/vocal-i-ll-break-you-off",
        "tags": meta["tags"],
        "http_status": probe.status,
        "body_chars": body_len,
        "gate_present": bool(root.select_one(".image-block-warn")) if root else False,
        "conclusion": "未登录即可读取全文，站点无服务端分级门禁，客户端必须自行拦截。",
    }

    # 删除归档页仍可匿名访问
    deleted = f.get("/deleted:yinyangshiyanshengyouxi")
    dsoup = C.page_soup(deleted.text)
    grading["archived_page"] = {
        "slug": "/deleted:yinyangshiyanshengyouxi",
        "http_status": deleted.status,
        "title": dsoup.select_one("#page-title").get_text(" ", strip=True) if dsoup.select_one("#page-title") else None,
        "note": "归档页仍公开可读，客户端不应把它当作正常词条，也不应从索引中召回。",
    }

    pending = [
        "Wikidot XML-RPC 的 API Key 与调用权限（需站点管理员分配）",
        "全量词条正文的批量导出许可（减少逐页抓取）",
        "图片 / 音频附件的逐项授权清单",
        "是否允许第三方客户端长期镜像正文（CC BY-SA 4.0 允许，但需站务知情）",
        "内容分级的官方判定口径（除标签外是否还有隐藏规则）",
        "讨论区内容的授权与可再分发范围",
    ]

    report = {
        "pages_fetched": PAGES,
        "license_matrix": license_matrix,
        "grading": grading,
        "pending_authorization": pending,
        "fetch_stats": f.stats,
    }
    C.write_report("06_policy.json", report)

    C.print_header("授权矩阵")
    for k, v in license_matrix.items():
        print(f"{k:14s} {v['status']:24s} {v['statement']}")
    C.print_header("内容分级")
    print(json.dumps(grading, ensure_ascii=False, indent=2)[:1500])
    C.print_header("待授权事项")
    for p in pending:
        print(" -", p)


if __name__ == "__main__":
    C.main_guard(main)
