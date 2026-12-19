# 数据模型

> 依据：`docs/RESEARCH.md`、`research/reports/09_quality_metrics.json`、`research/reports/10_page_identity.json`
> 关联：`docs/SYNC_SPEC.md`（写入时机）、`docs/SEARCH_SPEC.md`（索引）、`docs/RENDERER_SPEC.md`（块渲染）

## 1. 设计原则

1. **身份与寻址分离**：`page_id`（Wikidot 数字 ID）是主键，`slug` 只是可变的寻址属性。
   实测 9/9 页面暴露 `pageId`，归档页同样保留（`10_page_identity.json`）。
2. **索引与正文分离**：索引（1315 条，轻量）与正文（按需获取）是两张表、两种生命周期。
3. **不确定就不写**：上游没给的字段一律可空，不用默认值伪造。
4. **一切时间 UTC**：存储 ISO-8601 UTC；展示层按设备时区转换。
5. **来源可追**：每条记录带 `provenance`，标明来自索引、sitemap、页面还是推断。
6. **软删除优先**：收藏、历史、订阅引用 `page_id`，正文可删除，引用不级联删除。

## 2. 枚举

所有枚举都保留 `unknown`，用于吸收上游新增值，**不得**在解析时丢弃或猜测。

### 2.1 MediaStatus（LM 过程）

| 值 | 上游标签 | 含义 |
| --- | --- | --- |
| `lost` | 丢失 | 媒体未找到 |
| `partiallyFound` | 部分发现 | 部分内容已寻回 |
| `found` | 发现 | 已寻回 |
| `existenceUnconfirmed` | 存在性待定 | 无法确认是否存在 |
| `nonexistent` | 不存在 | 确认不存在 |
| `unknown` | — | 无标签或无法判断 |

### 2.2 SourceStatus（LW 过程，仅音频/图像）

| 值 | 上游标签 |
| --- | --- |
| `sourceUnknown` | 来源不明 |
| `sourcePartiallyConfirmed` | 部分确定 |
| `sourceConfirmed` | 来源确定 |
| `unknown` | — |

### 2.3 ExistenceStatus

与 `MediaStatus` 的 `existenceUnconfirmed` / `nonexistent` 同源，但独立建模，
因为「存在性」可以独立于「寻回进度」被查询：

| 值 | 判定 |
| --- | --- |
| `confirmed` | 有 `发现` 或 `部分发现` |
| `unconfirmed` | 有 `存在性待定` |
| `denied` | 有 `不存在` |
| `unknown` | 其余 |

### 2.4 其他

| 枚举 | 值 | 未知处理 |
| --- | --- | --- |
| `MediaType` | `audio` `animation` `movie` `series` `video` `comic` `image` `game` `app` `text` `other` `unknown` | 标签不在表内 → `unknown`，原始标签仍存 `tags` |
| `ContentWarning` | `adult` `gore` | 未知警告标签 → 记入 `unknownTags`，按受限处理 |
| `PageMark` | `drafting` `needsUpdate` `needsImprovement` `missingSource` `pending` `protected` | 其余 → 忽略展示，保留标签 |
| `SyncPhase` | `idle` `bootstrap` `incremental` `onDemand` | — |
| `ContentTier` | `normal` `restricted` `unknown` | `unknown` 按 `restricted` 处理 |

`ContentTier` 的判定规则见 `docs/CONTENT_POLICY.md` 第 3 节。

## 3. 实体

### 3.1 ArticleIndex（词条索引）

来自 `/all:all`，轻量、可全量持有。

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `id` | int | 否 | 本地自增主键；索引阶段可能还没有 `pageId`，不能直接用它做主键 |
| `pageId` | int | 是 | 上游稳定 ID，唯一索引；首次打开详情后回填 |
| `identitySource` | text | 否 | `page` / `slug`（回填失败时的降级标记） |
| `slug` | text | 否 | 当前路径，唯一索引，可变 |
| `lastModifiedHint` | text | 是 | 冗余存储的 sitemap lastmod，供增量 diff 免 join |
| `missCount` | int | 否 | 连续未在 `/all:all` 中出现的次数，用于 stale 判定 |
| `title` | text | 否 | 含状态与年代的完整标题 |
| `titleNorm` | text | 否 | 归一化标题（去空格、全角转半角），用于排序与匹配 |
| `primaryStatus` | MediaStatus | 否 | 由标签推导，无则 `unknown` |
| `sourceStatus` | SourceStatus | 否 | 同上 |
| `existenceStatus` | ExistenceStatus | 否 | 同上 |
| `mediaType` | MediaType | 否 | 同上 |
| `tier` | ContentTier | 否 | 分级结果 |
| `indexedAt` | datetime(UTC) | 否 | 写入时间 |
| `lastSeenInIndex` | datetime(UTC) | 否 | 最近一次在 `/all:all` 中出现 |

`pageId` 在索引阶段可能未知（`/all:all` 不含数字 ID），因此数据库用本地自增 `id` 作主键。
策略：**首次打开详情或增量抓取后回填 `pageId`**；回填时若发现另一行已有同一 `pageId`，
则把收藏、历史、正文引用迁移到保留行并删除重复行（见 5.1 合并规则）。

`pageId` 是“外部稳定身份”，`id` 是“本地物理主键”，二者不可混用。

### 3.2 ArticleDocument（正文文档）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `pageId` | int | 否 | 主键，外键 → ArticleIndex |
| `revision` | int | 是 | `#page-info` 的页面版本；未知时不写 |
| `fetchedAt` | datetime(UTC) | 否 | 抓取时间 |
| `contentHash` | text | 否 | 正文规范化后的 SHA-256，用于判断真实变化 |
| `parserVersion` | text | 否 | 解析器版本，升级后可触发重解析 |
| `blocks` | json | 否 | `ContentBlock[]` |
| `plainText` | text | 是 | 供 FTS 与摘要；受限内容不写 |
| `footnotes` | json | 是 | 脚注定义（冗余，便于跳转） |
| `attachments` | json | 是 | `AttachmentReference[]` |
| `unsupportedCount` | int | 否 | 未支持块数量 |
| `parseWarnings` | json | 是 | 解析告警（结构异常） |

### 3.3 ArticleMetadata（页面元信息）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `pageId` | int | 否 | 主键，外键 |
| `createdAt` | datetime(UTC) | 是 | `.top-info`，精确到分钟 |
| `createdBy` | text | 是 | 创建者用户名 |
| `lastEditedAt` | datetime(UTC) | 是 | `.top-info` / sitemap |
| `lastEditedBy` | text | 是 | 最后编辑者 |
| `rewritten` | bool | 否 | 是否标记「由 X 重写」 |
| `provenance` | json | 否 | 每个字段的来源：`top_info` / `page_info` / `sitemap` / `inferred` |

`top-info` 缺失时字段留空，**禁止**用 `fetchedAt` 冒充编辑时间。

### 3.4 RevisionMetadata（修订信息）

V1.0 只拥有「当前版本」，不具备历史版本能力。

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `pageId` | int | 否 | 外键 |
| `revision` | int | 是 | 当前修订号 |
| `observedAt` | datetime(UTC) | 否 | 首次观测到该修订号的时间 |
| `source` | text | 否 | `page_info` / `recent_changes` / `sitemap` |
| `historyAvailable` | bool | 否 | 固定 `false`（匿名不可得） |

> 明确限制：无法展示历史版本、diff、逐条贡献者。UI 不得暗示具备该能力。
> Phase 4.5 复核后依然成立：官方 API 只有 `revisions` 计数，没有历史列表或旧版源码接口。
> Phase 5 的 `ArticleRevision`（3.17）只是**本地观测**，不是上游历史。

### 3.5 Tag

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `tag` | text | 否 | 主键，上游原始字符串 |
| `kind` | text | 否 | `status` `type` `warning` `region` `ip` `nature` `mark` `unknown` |
| `firstSeenAt` | datetime(UTC) | 否 | — |
| `pageCount` | int | 否 | 最近一次统计值 |

关联表 `ArticleTag(pageId, tag)`，联合主键，`pageId` 外键级联，`tag` 外键级联。

### 3.6 AttachmentReference

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `id` | text | 否 | 主键：`sha1(pageId + url)` |
| `pageId` | int | 否 | 外键 |
| `url` | text | 否 | 绝对 URL（`lostmedia.wdfiles.com`） |
| `kind` | text | 否 | `image` `audio` `video` `file` `unknown` |
| `caption` | text | 是 | 图注纯文本 |
| `license` | text | 是 | 未知时为空，**不得**默认填 CC BY-SA |
| `licenseStatus` | text | 否 | `unknown` `declared` `confirmed` |
| `firstSeenAt` | datetime(UTC) | 否 | — |

`licenseStatus != confirmed` 时，客户端只做外链（见 `docs/CONTENT_POLICY.md`）。

### 3.7 Bookmark

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `pageId` | int | 否 | 主键 |
| `slugAtSave` | text | 否 | 保存时的 slug，用于页面消失后仍可展示 |
| `titleAtSave` | text | 否 | 同上 |
| `note` | text | 是 | 用户备注 |
| `createdAt` | datetime(UTC) | 否 | — |

收藏**不因正文缓存清理、页面归档、页面 404 而删除**。归档时 `Bookmark` 增加 `archivedAt`（可空）标记。

### 3.8 ReadingHistory

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `pageId` | int | 否 | 主键 |
| `lastReadAt` | datetime(UTC) | 否 | — |
| `readCount` | int | 否 | — |
| `scrollProgress` | real | 是 | 0–1，退出阅读时写入 |
| `excluded` | bool | 否 | 受限内容不计入历史 |

### 3.9 Subscription（标签订阅）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `id` | text | 否 | 主键 |
| `kind` | text | 否 | `tag`（V1.0 仅此一种） |
| `value` | text | 否 | 标签名 |
| `createdAt` | datetime(UTC) | 否 | — |

V1.0 的订阅只影响「动态」页的本地筛选，不做推送。

### 3.10 SyncState

| key | 值 | 说明 |
| --- | --- | --- |
| `sitemap_lastmod_cursor` | ISO-8601 | 已处理的最大 lastmod |
| `last_bootstrap_at` | ISO-8601 | 上次索引同步 |
| `last_incremental_at` | ISO-8601 | 上次增量 |
| `last_incremental_result` | json | 变更数/失败数/耗时 |
| `index_etag` | text | `/all:all` 内容哈希（自算，非 HTTP ETag） |
| `db_schema_version` | int | 迁移版本 |
| `parser_version` | text | 当前解析器版本 |

### 3.11 ContentRestriction

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `pageId` | int | 否 | 主键，外键 |
| `tier` | ContentTier | 否 | — |
| `reasons` | json | 否 | `["adult"]` / `["gore"]` / `["unknownTag"]` |
| `decidedAt` | datetime(UTC) | 否 | — |
| `decidedBy` | text | 否 | `tag_rule` / `manual` / `default_unknown` |

分级结果独立成表，便于统计与审计，也便于规则升级后批量重算。

### 3.12 UserReference（Phase 5 只读已实现，不落库）

论坛、词条署名、用户资料共用的轻量身份引用。**不落库**，随展示对象一起序列化。

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `userId` | int | 是 | 头像 URL 的 `userid` 或成员链接取得；**不从用户名推测** |
| `name` | text | 否 | Wikidot 用户名原始大小写（`H_W`） |
| `profileUrl` | text | 是 | 从 DOM `href` 直接取得，**不由客户端拼接** |
| `avatarUrl` | text | 是 | 官方头像地址（`avatar.php?userid=…`），可公开展示 |
| `avatarKind` | text | 是 | `user` / `default` / `unknown` |
| `karmaUrl` | text | 是 | 官方 Karma 图形地址（`userkarma.php?u=…`），仅展示 |
| `source` | text | 否 | `article_top_info` / `article_printuser` / `post_author` / `api_get_me` / `members_module` |

头像 URL 属公开图片地址，但仍按图片策略加载；`v=<hash>` 为版本参数，缓存上限 7 天。

### 3.13 UserProfile（Phase 5 只读已实现，不落库）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `ref` | UserReference | 否 | 身份与头像 |
| `wikidotUserId` | text | 是 | `get_me.id` 或头像 URL 的 `userid` |
| `registeredAt` | datetime(UTC) | 是 | Wikidot 注册时间（用户主页） |
| `joinedSiteAt` | datetime(UTC) | 是 | 加入本站时间（成员列表第一页） |
| `introduction` | text | 是 | 公开介绍文本；**不含**真实姓名、网站、联系方式 |
| `isSiteMember` | bool | 是 | 未知为 `null`，不默认 `false` |
| `siteRoles` | json | 是 | 仅在来源明确标注时填 |
| `recentContributions` | json | 是 | 最多 10 条摘要，口径「创建的词条」 |

只在内存缓存 1 小时；唯一持久化的用户数据是当前账号自己的 `get_me` 结果。
真实姓名、联系方式、地理位置、出生日期**不采集、不存储、不展示**。

### 3.14 AccountSession（Phase 5 规划）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `accountRef` | text | 否 | `sha256(apiKey)[0..8]`，分区标识 |
| `userName` / `displayName` / `userId` | text | 否 | `users.get_me` 结果 |
| `keyScope` | text | 否 | `readOnly` / `readWrite` / `unknown` |
| `state` | text | 否 | 见 `AUTH_SPEC` 第 4 节 |
| `verifiedAt` | datetime(UTC) | 否 | 最近一次校验成功 |
| `lastErrorKind` | text | 是 | `unauthorized` / `noApiAccess` / `network` |

**Key 本身不入库**，只存 Keystore（ADR 0014）。

### 3.15 SiteMembership / UserPermission（Phase 5 规划）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `accountRef` | text | 否 | 关联账号 |
| `isMember` | bool | 是 | 来自成员列表匹配 |
| `roles` | json | 是 | 仅在来源明确时填（`admin` / `moderator`） |
| `observedAt` | datetime(UTC) | 否 | 观测时间 |
| `evidence` | text | 否 | `members_module` / `page_role_label` / `api_result` |

权限不做「权限位表」：没有接口支持，**禁止**用推测值填充。

### 3.16 ArticleSource（Phase 5 规划）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `slug` | text | 否 | 提交目标 |
| `pageId` | int | 是 | 本地索引回填，不参与提交 |
| `title` | text | 是 | 与 slug 分开保存 |
| `source` | text | 否 | wikitext 源码 |
| `sourceHash` | text | 否 | `sha256(normalize(source))` |
| `revisions` | int | 是 | 基线修订号 |
| `updatedAt` / `updatedBy` | — | 是 | 基线元信息 |
| `fetchedAt` | datetime(UTC) | 否 | 抓取时间 |
| `accountRef` | text | 否 | 私有分区 |

### 3.17 ArticleRevision（Phase 5 规划，本地观测）

**不是**上游修订历史（无接口）。只记录本客户端观测到的基线变化：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | int | 自增主键 |
| `slug` | text | 页面 |
| `revisions` | int | 观测到的修订号 |
| `sourceHash` | text | 对应源码哈希（若已取过源码） |
| `observedAt` | datetime(UTC) | 观测时间 |
| `accountRef` | text | 观测账号 |

UI 不得把它描述为「版本历史」或「编辑记录」。

### 3.18 EditDraft（Phase 5 规划）

| 字段 | 类型 | 可空 | 说明 |
| --- | --- | --- | --- |
| `id` | text | 否 | 主键 |
| `accountRef` | text | 否 | 分区 |
| `slug` | text | 否 | 目标页面 |
| `baseHash` / `baseRevisions` | — | 否 | 基线 |
| `content` | text | 否 | 编辑中的源码 |
| `summary` | text | 是 | 编辑摘要 |
| `tagChanges` | json | 是 | 计划中的标签并集/差集 |
| `updatedAt` | datetime(UTC) | 否 | — |

上限 50 份/账号，超出按最旧清理；**端到端加密不做**，依赖应用沙盒与 Keystore 边界。

### 3.19 EditConflict（Phase 5 规划）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | text | 主键 |
| `slug` | text | 页面 |
| `baseHash` / `localHash` / `remoteHash` | text | 三方 |
| `baseRevisions` / `remoteRevisions` | int | 冲突信号 |
| `detectedAt` | datetime(UTC) | — |
| `resolution` | text | `manualMerged` / `draftSaved` / `abandoned` |

### 3.20 TagMutation（Phase 5 规划）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | text | 主键 |
| `slug` | text | 页面 |
| `added` / `removed` | json | 计算出的差集 |
| `baseTags` / `resultTags` | json | 读改写前后 |
| `submittedAt` | datetime(UTC) | — |
| `result` | text | `saved` / `conflict` / `rejected` |

用于审计与冲突排查，不含正文。

### 3.21 ForumCategory / ForumThread / ForumPost（Phase 5 只读已实现，仅内存）

| 实体 | 关键字段 |
| --- | --- |
| `ForumCategory` | `id`（`c-` 数字）、`slug`、`title`、`description`、`threadCount`、`postCount`、`lastPostAt`、`lastPostBy`、`group` |
| `ForumThread` | `id`（`t-` 数字）、`slug`、`categoryId`、`title`、`pinned`、`startedAt`、`startedBy`、`postCount`、`pageIndex` |
| `ForumPost` | `id`（`post-` 数字）、`threadId`、`parentId`、`depth`、`author`（UserReference）、`createdAt`、`title`、`blocks`、`permalink` |

只做内存快照（TTL 10 分钟），不写入 `article_index` / 搜索索引 / 正文缓存。
2026-12-12 实测：主题页无分页，全部帖子在静态 HTML 中；帖子为平铺兄弟节点，
`parentId`/`depth` 仅在上游 DOM 确实嵌套时填充。成员列表只读第一页（108 人）。

### 3.22 PostDraft（Phase 5 规划，默认不启用）

论坛写入未实现（ADR 0015），因此 `post_draft` 仅作为「本地写好的回复草稿」保留，
不提供提交按钮，只提供「复制到网页」；若未来平台提供写入 API 再启用提交。

## 4. ContentBlock 与 InlineContent

结构与 Phase 0 验证结果一致（见 `docs/RENDERER_SPEC.md` 的映射表）：

- 块：`heading` `paragraph` `list` `table` `quote` `code` `image` `gallery`
  `collapsible` `tabview` `embed` `foundRecord` `footnotes` `divider` `unsupported`
- 行内：`text` `link` `image` `user` `footnoteRef`

序列化为 JSON，字段名与 `research/reports/parsed/*.json` 保持兼容（snake_case → camelCase 的映射由 codec 负责）。
`blocks` 的 schema 版本写在文档级 `parserVersion`，不逐块写。

## 5. 数据库

```sql
CREATE TABLE article_index(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  page_id INTEGER UNIQUE,
  identity_source TEXT NOT NULL DEFAULT 'slug',
  slug TEXT NOT NULL UNIQUE,
  last_modified_hint TEXT,
  miss_count INTEGER NOT NULL DEFAULT 0,
  title TEXT NOT NULL,
  title_norm TEXT NOT NULL,
  primary_status TEXT NOT NULL,
  source_status TEXT NOT NULL,
  existence_status TEXT NOT NULL,
  media_type TEXT NOT NULL,
  tier TEXT NOT NULL,
  indexed_at TEXT NOT NULL,
  last_seen_in_index TEXT NOT NULL
);

CREATE TABLE article_document(
  article_id INTEGER PRIMARY KEY REFERENCES article_index(id) ON DELETE CASCADE,
  revision INTEGER,
  fetched_at TEXT NOT NULL,
  content_hash TEXT NOT NULL,
  parser_version TEXT NOT NULL,
  blocks TEXT NOT NULL,
  plain_text TEXT,
  footnotes TEXT,
  attachments TEXT,
  unsupported_count INTEGER NOT NULL DEFAULT 0,
  parse_warnings TEXT
);

CREATE TABLE article_metadata(
  article_id INTEGER PRIMARY KEY REFERENCES article_index(id) ON DELETE CASCADE,
  created_at TEXT, created_by TEXT,
  last_edited_at TEXT, last_edited_by TEXT,
  rewritten INTEGER NOT NULL DEFAULT 0,
  provenance TEXT NOT NULL
);

CREATE TABLE article_tag(
  article_id INTEGER NOT NULL REFERENCES article_index(id) ON DELETE CASCADE,
  tag TEXT NOT NULL,
  PRIMARY KEY(article_id, tag)
);
CREATE INDEX idx_article_tag_tag ON article_tag(tag);

CREATE TABLE content_restriction(
  article_id INTEGER PRIMARY KEY REFERENCES article_index(id) ON DELETE CASCADE,
  tier TEXT NOT NULL,
  reasons TEXT NOT NULL,
  decided_at TEXT NOT NULL,
  decided_by TEXT NOT NULL
);

CREATE TABLE bookmark(
  article_id INTEGER PRIMARY KEY,
  slug_at_save TEXT NOT NULL,
  title_at_save TEXT NOT NULL,
  note TEXT,
  created_at TEXT NOT NULL,
  archived_at TEXT
);

CREATE TABLE reading_history(
  article_id INTEGER PRIMARY KEY,
  last_read_at TEXT NOT NULL,
  read_count INTEGER NOT NULL DEFAULT 1,
  scroll_progress REAL,
  excluded INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE sync_state(key TEXT PRIMARY KEY, value TEXT NOT NULL);

-- 身份合并审计
CREATE TABLE merge_log(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  from_article_id INTEGER NOT NULL,
  into_article_id INTEGER NOT NULL,
  page_id INTEGER,
  reason TEXT NOT NULL,
  merged_at TEXT NOT NULL
);
```

FTS 与 trigram 表定义见 `docs/SEARCH_SPEC.md`。

### 5.1 关系与删除

| 关系 | 行为 |
| --- | --- |
| `article_index` → `article_document` | `ON DELETE CASCADE` |
| `article_index` → `article_tag` | `ON DELETE CASCADE` |
| `article_index` → `content_restriction` | `ON DELETE CASCADE` |
| `bookmark` → `article_index` | **无外键**，仅逻辑引用（`article_id` + slug/title 快照） |
| `reading_history` → `article_index` | **无外键**，保留历史 |

### 5.1 身份合并

`pageId` 回填时若发生冲突（两行指向同一页面，通常是重命名 + 重新建索引导致）：

1. 选择 `pageId` 已存在、`revision` 较新的行为保留行；
2. 迁移 `bookmark` / `reading_history` 的 `article_id`（保留用户备注与阅读进度）；
3. 删除重复行，级联删除其 document / tags；
4. 写入一条 `merge_log`，便于排查。

合并必须在单个事务内完成。

#### 5.1.1 事务级合并规则（Phase 2 增量修订）

**触发条件**：只允许「同一 `pageId`」触发合并。禁止仅凭标题、标题归一化、slug 相似度、
标签集合或其他弱信号自动合并；弱信号只能作为诊断提示，不能写库。

合并算法（单事务，`BEGIN IMMEDIATE`）：

1. 读取目标行与被合并行；若两者 `page_id` 不同或任一为空 → 中止并抛 `IdentityMergeConflict`。
2. 选择保留行：`revision` 大者优先；相同则 `last_seen_in_index` 新者优先；再相同取 `id` 小者。
3. 迁移 `bookmark`：若目标行已有收藏，保留较早的 `created_at`、较新的非空 `note`，
   冲突时以用户最后写入为准（`created_at` 较大者）；否则改 `article_id`。
4. 迁移 `reading_history`：`read_count` 相加（上限 `2^31-1`），`last_read_at` 取较新，
   `scroll_progress` 取较新记录的对应值，`excluded` 取逻辑或。
5. 正文：保留行已有 `article_document` 时按 `content_hash` 比较，保留较新 `fetched_at`；
   另一行的 document 删除；若保留行没有文档而另一行有，改 `article_id` 迁移。
6. 标签、分级：并集；若任一行 `restricted` 则结果 `restricted`（取更保守值）。
7. 搜索索引：删除两行的 `search_title`/`search_title_trigram`/`search_body` 行，
   按保留行的最终数据重建；正文只重建保留行实际存在的那份。
8. `article_tag`、`article_metadata` 迁移后删除重复行；`article_index` 删除被合并行。
9. 写入 `merge_log(from_article_id, into_article_id, page_id, reason, merged_at)`。
10. 任何一步失败 → 整体回滚，两行保持原状；合并可重复执行（幂等：第二次找不到冲突即无操作）。

**不迁移**：`slug_alias` 历史保留；`sync_state` 不因合并改变；`merge_log` 永久保留。

**禁止**：合并过程中删除 `bookmark`（即使目标行已存在同页收藏），只能按上述规则合并字段。

#### 5.1.2 删除与归档

删除正文（缓存清理）只删 `article_document`，不动索引、收藏、历史。
页面 404 只标记 `missing`，不删除任何用户数据；30 天后移除索引行时，`bookmark`/`reading_history`
仍保留 `article_id` 与快照字段（无外键），列表按快照展示并标注「可能已删除」。

### 5.2 迁移

- 手写 SQL（ADR 0008）；`PRAGMA user_version` 单调递增，每次迁移必须可前向执行且幂等。
- 迁移脚本必须附带测试：用 vN-1 的样例库跑迁移，断言数据完整。
- 破坏性变更（字段删除）走「新增列 → 双写 → 回填 → 删列」多版本流程。
- **v2（2026-12-12）**：搜索内容表改名为 `search_title_source` /
  `search_body_source`，避开 FTS5 影子表命名（`<fts>_content` 在系统 SQLite 上
  禁止写入，见 ADR 0011）。迁移会重建搜索表，并从 `article_index` /
  `article_document` 重建派生索引；收藏、历史、正文缓存不受影响。
- **v3（规划，未实施）**：社区能力表。只新增表，不改既有表结构：

```sql
CREATE TABLE account_meta(
  account_ref TEXT PRIMARY KEY,
  user_name TEXT NOT NULL,
  display_name TEXT NOT NULL,
  user_id TEXT NOT NULL,
  key_scope TEXT NOT NULL,
  state TEXT NOT NULL,
  verified_at TEXT NOT NULL,
  last_error_kind TEXT
);

CREATE TABLE account_membership(
  account_ref TEXT PRIMARY KEY,
  is_member INTEGER,
  roles TEXT,
  observed_at TEXT NOT NULL,
  evidence TEXT NOT NULL
);

CREATE TABLE article_source(
  account_ref TEXT NOT NULL,
  slug TEXT NOT NULL,
  page_id INTEGER,
  title TEXT,
  source TEXT NOT NULL,
  source_hash TEXT NOT NULL,
  revisions INTEGER,
  updated_at TEXT,
  updated_by TEXT,
  fetched_at TEXT NOT NULL,
  PRIMARY KEY(account_ref, slug)
);

CREATE TABLE article_revision_observation(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_ref TEXT NOT NULL,
  slug TEXT NOT NULL,
  revisions INTEGER,
  source_hash TEXT,
  observed_at TEXT NOT NULL
);

CREATE TABLE edit_draft(
  id TEXT PRIMARY KEY,
  account_ref TEXT NOT NULL,
  slug TEXT NOT NULL,
  base_hash TEXT NOT NULL,
  base_revisions INTEGER,
  content TEXT NOT NULL,
  summary TEXT,
  tag_changes TEXT,
  updated_at TEXT NOT NULL
);

CREATE TABLE edit_conflict(
  id TEXT PRIMARY KEY,
  account_ref TEXT NOT NULL,
  slug TEXT NOT NULL,
  base_hash TEXT NOT NULL,
  local_hash TEXT NOT NULL,
  remote_hash TEXT NOT NULL,
  base_revisions INTEGER,
  remote_revisions INTEGER,
  detected_at TEXT NOT NULL,
  resolution TEXT NOT NULL
);

CREATE TABLE tag_mutation(
  id TEXT PRIMARY KEY,
  account_ref TEXT NOT NULL,
  slug TEXT NOT NULL,
  added TEXT NOT NULL,
  removed TEXT NOT NULL,
  base_tags TEXT NOT NULL,
  result_tags TEXT NOT NULL,
  submitted_at TEXT NOT NULL,
  result TEXT NOT NULL
);
```

- v3 不含 `forum_*` 表：论坛只做内存快照（`FORUM_SPEC` 第 5 节），不落库。
- v3 不含任何凭据列：API Key 只在 Keystore（ADR 0014）。
- 迁移测试要求：v2 库升级到 v3 后，匿名数据（索引/正文/搜索/收藏/历史）逐表校验不变；
  删除全部 `account_ref` 行后，匿名功能仍可正常工作。
- **社区表在功能未实现前不得随版本发布**：schema 变更与功能开关必须同一提交，避免空表误导。

### 5.3 序列化

- JSON 使用 `camelCase`，缺字段 = `null`，不写哨兵值。
- 枚举序列化为字符串；反序列化遇到未知值 → 对应 `unknown`，并保留 `rawValue` 字段。
- 时间统一 `yyyy-MM-ddTHH:mm:ssZ`。

### 5.4 生命周期

| 数据 | 写入时机 | 清理策略 |
| --- | --- | --- |
| `article_index` | bootstrap / incremental | `missCount ≥ 3` → 标记 `stale`，保留 30 天 |
| `article_document` | onDemand / incremental | 超出缓存上限按 LRU 清理；收藏词条豁免 |
| `article_metadata` | 与 document 同批 | 跟随 document |
| `bookmark` | 用户操作 | 仅用户删除 |
| `reading_history` | 阅读结束 | 保留最近 500 条 / 180 天 |

## 6. 缓存失效

| 场景 | 判定 | 动作 |
| --- | --- | --- |
| sitemap lastmod > 本地 `lastEditedAt` | 变更候选 | 后台重取 |
| revision 变化 | 明确变更 | 重取并重解析 |
| contentHash 变化但 revision 未变 | 内容被静默修改 | 以 contentHash 为准更新 |
| parserVersion 升级 | 解析规则变化 | 标记需重解析，按访问顺序懒重解析 |
| tier 变为 restricted | 分级规则或标签变化 | 立即删除正文与全文索引，只留墓碑 |
| 页面 404 | 已删除 | 保留索引条目 30 天并标 `missing`，之后移除 |

`contentHash` 只能**在重新获取后**用于比较，不能单独发现远程变更。

## 7. 数据可信度

| 字段 | 可信度 | 说明 |
| --- | --- | --- |
| slug / title / tags | 高 | 来自索引与页面，双源一致 |
| pageId | 高 | 来自页面 HTML |
| revision | 高 | 来自 `#page-info` |
| createdAt / createdBy | 中 | 来自 `.top-info`，可能缺失 |
| lastEditedAt / lastEditedBy | 中高 | 与 sitemap 交叉验证 |
| 历史版本 / 逐条贡献者 | 无 | 匿名不可得，不做 |
| 附件授权 | 低 | 仅站点声明「未必 CC BY-SA」 |
| 标签语义 | 高 | 来自 `/guide:tags` 官方说明 |
| 账号身份（`get_me`） | 高 | 官方 API，需有效 Key |
| 本站成员身份 | 中高 | 成员列表可读；分页与时效未全验证 |
| 用户注册时间 / 简介 | 中 | 用户自填或主页文案，可能过时 |
| 用户贡献 | 低 | 仅「创建的词条」与主页近期列表，不是完整编辑历史 |
| 论坛帖子与作者 | 高 | 公开页面实测 |
| 论坛「已编辑」状态 | 低 | 文案形式，未逐项验证 |
| 上游修订历史 | 无 | 无 API，不得伪造 |
| 权限位（是否可编辑） | 低 | 只能由操作结果反推 |

## 8. Phase 5.3：schema v3

- `article_document` 新增 `needs_revalidate INTEGER NOT NULL DEFAULT 0`。
- v1 → v3：重建搜索表并补列；v2 → v3：只补列。
- 迁移在事务内执行，失败回滚；不清除索引、正文、收藏或历史。
- `saveDocument` 成功写入后把标记清零；`markDocumentNeedsRevalidate(slug)`
  只作用于已有正文。
- 首页最近编辑/发现/创建保存快照时标记对应缓存，下次打开先验证。

## 9. Phase 5.5 / SEARCH-01：schema v4

- `schemaVersion` 3 → 4；**无新增或修改表字段**。
- `search_title` / `search_body` 的 FTS5 tokenizer 改为
  `unicode61 remove_diacritics 2`，`search_title_trigram` 保持 `trigram`。
  背景：v3 默认 `remove_diacritics 1` 无法折叠越南语等二次变音符，且应用层旧分词
  只识别 `[A-Za-z0-9_]`，会把带变音符字母当分隔符（SEARCH-01，ADR 0032）。
- 迁移：
  - v1/v2/v3 旧库打开：`migrate()` 只推进 `user_version`；`LmWikiDatabase.open`
    检测 `previousVersion > 0 && needsSearchRebuild(previousVersion)`（`< 4`）后调用
    `rebuildSearchIndex()`：在事务内 `recreateSearchTables` 清空旧搜索表，再从
    `article_index` / `article_document` 重建 `search_title`、`search_title_trigram`、`search_body`。
  - 收藏、历史、正文缓存、标签、slug 别名、同步状态与请求预算均不删除、不改写。
  - 迁移回归：`packages/lmwiki_core/test/unit/search_migration_test.dart`
    （v1→v4 与模拟旧分词的 v3→v4，逐项断言用户数据保留、越南语与受限正式词条可召回）。
- 搜索层行为变化不属于 schema：受限词条按 `CONTENT_POLICY` 3.2 可返回标题与标签
  （无摘要、无正文命中），正文 FTS 仍强制 `tier='normal'`。
