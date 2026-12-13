# Phase 5.2 截图目录

> 所有截图均由 Flutter 测试渲染器生成（360×800 逻辑像素，1080×2400 输出），
> **不是 Android 真机截图**。真机字体回退、物理尺寸与 TalkBack 仍需负责人验收。

| 目录 | 内容 | 用途 |
| --- | --- | --- |
| `before/` | `9893daa` 基线的 22 张截图 | 新旧对照的历史参照，不再更新 |
| `current/` | Phase 5.2 当前实现的 20+ 张截图 | 当前评审对象；由 `test/screenshots/ux_screenshots_test.dart` 生成 |
| `compare/` | 4 组同尺寸左右并排图 | 首页明暗、词条、社区的新旧差异 |

历史目录：

- `docs/screenshots/ux/`：Phase 4–5.1 的旧截图，保留用于追溯，**不是当前版本**。
- `docs/screenshots/phase5_1_ui/`：Phase 5.1 C+ 正式迁移截图。
- `docs/screenshots/phase5_1/`：三套原型对比图。

## 夹具声明

截图中的词条（如「失传的动画短片」）、用户（如 `BillWGong`）、统计数字与示例图片
均来自测试夹具或本地生成位图，**只用于内部视觉审查**：

- 不写入生产数据库；
- 不作为对外宣传截图；
- 不代表真实用户、真实媒体或真实站点统计。

## 重新生成

```bash
cd apps/lmwiki_app
UX_SCREENSHOTS=1 flutter test test/screenshots/ux_screenshots_test.dart --update-goldens
```

生成后可用 `docs/screenshots/phase5_2/compare/` 的脚本方式（Pillow）重新合成对照图；
对照图只改变排版，不修改截图内容。
