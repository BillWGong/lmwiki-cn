/// 数据模型往返序列化测试：覆盖全部 ContentBlock / InlineContent 与未知值降级。
library;

import 'package:lmwiki_core/lmwiki_core.dart';
import 'package:test/test.dart';

ArticleDocument _document(List<ContentBlock> blocks) => ArticleDocument(
      pageId: 42,
      slug: '/model-roundtrip',
      url: 'https://lostmedia.wikidot.com/model-roundtrip',
      title: '模型往返（发现的测试样本）',
      tags: const <String>['发现', '游戏'],
      revision: 12,
      blocks: blocks,
      metadata: ArticleMetadata(
        createdAt: DateTime.utc(2020, 1, 2, 3, 4),
        createdBy: 'someone',
        lastEditedAt: DateTime.utc(2026, 12, 1, 5, 6),
        lastEditedBy: 'editor',
        rewritten: true,
        provenance: const <String, String>{'createdAt': 'top_info'},
      ),
      fetchedAt: DateTime.utc(2026, 12, 11, 8),
      contentHash: 'deadbeef',
      plainText: '正文纯文本',
      diagnostics: ParseDiagnostics(
        unknownValues: const <String, String>{'悬疑': 'contentWarning'},
        warnings: const <String>['footnote_ref_without_definition:3'],
        blockCounts: const <String, int>{'paragraph': 2, 'unsupported': 1},
      ),
      source: const ArticleSource(fetchedFrom: 'https://lostmedia.wikidot.com'),
    );

List<ContentBlock> _allBlocks() => <ContentBlock>[
      HeadingBlock(level: 2, inlines: const <InlineContent>[
        TextInline(text: '标题', marks: <String>['bold']),
      ]),
      ParagraphBlock(inlines: const <InlineContent>[
        TextInline(text: '普通文本'),
        LinkInline(href: '/another-page', text: '站内链接', internal: true),
        LinkInline(href: 'https://example.com', text: '站外链接', internal: false),
        ImageInline(src: 'https://lostmedia.wdfiles.com/a.png', alt: '图'),
        UserInline(name: 'someone'),
        FootnoteRefInline(index: 1),
      ]),
      ListBlock(ordered: true, items: <ListItem>[
        ListItem(
          inlines: const <InlineContent>[TextInline(text: '第一项')],
          children: <ContentBlock>[
            ParagraphBlock(
                inlines: const <InlineContent>[TextInline(text: '嵌套段')]),
          ],
        ),
      ]),
      TableBlock(rows: <List<List<InlineContent>>>[
        <List<InlineContent>>[
          <InlineContent>[const TextInline(text: '表头 A')],
          <InlineContent>[const TextInline(text: '表头 B')],
        ],
        <List<InlineContent>>[
          <InlineContent>[const TextInline(text: 'a')],
          <InlineContent>[const TextInline(text: 'b')],
        ],
      ], headerRows: 1),
      QuoteBlock(variant: 'note', blocks: <ContentBlock>[
        ParagraphBlock(inlines: const <InlineContent>[TextInline(text: '引用')]),
      ]),
      const CodeBlock(text: 'print(1);', language: 'dart'),
      ImageBlock(
        src: 'https://lostmedia.wdfiles.com/b.png',
        fullSrc: 'https://lostmedia.wdfiles.com/b-full.png',
        alt: '受限图',
        caption: const <InlineContent>[TextInline(text: '图注')],
        float: 'right',
        gate: const ImageGate(
          kind: 'adult',
          title: '内容提示',
          message: '需要确认后查看',
          revealLabel: '显示图片',
        ),
      ),
      GalleryBlock(
        images: const <GalleryImage>[
          GalleryImage(
              src: 'https://lostmedia.wdfiles.com/c.png',
              fullSrc: 'https://lostmedia.wdfiles.com/c-full.png',
              alt: '画廊图'),
        ],
        collapseLabel: '展开画廊',
      ),
      CollapsibleBlock(label: '折叠内容', blocks: <ContentBlock>[
        ParagraphBlock(
            inlines: const <InlineContent>[TextInline(text: '折叠正文')]),
      ]),
      TabViewBlock(tabs: <TabItem>[
        TabItem(label: '标签一', blocks: <ContentBlock>[
          ParagraphBlock(
              inlines: const <InlineContent>[TextInline(text: '页一')]),
        ]),
        TabItem(label: '标签二', blocks: <ContentBlock>[
          ParagraphBlock(
              inlines: const <InlineContent>[TextInline(text: '页二')]),
        ]),
      ]),
      const EmbedBlock(
        provider: 'bilibili',
        src: 'https://player.bilibili.com/player.html?bvid=BV1xx411c7mD',
        title: '相关视频',
        bvid: 'BV1xx411c7mD',
        page: '1',
        start: 12,
        url: 'https://www.bilibili.com/video/BV1xx411c7mD',
      ),
      FoundRecordBlock(
        headers: const <String>['时间', '内容'],
        rows: const <Map<String, String>>[
          <String, String>{'时间': '2020', '内容': '被发现'},
        ],
      ),
      FootnotesBlock(title: '脚注', items: <FootnoteItem>[
        FootnoteItem(index: 1, inlines: const <InlineContent>[
          TextInline(text: '脚注正文'),
        ]),
      ]),
      const DividerBlock(),
      UnsupportedBlock(
        element: 'div',
        classes: const <String>['unknown-widget'],
        text: '未知组件文本',
        htmlExcerpt: '<div class="unknown-widget">未知组件文本</div>',
      ),
    ];

void main() {
  test('全部块类型往返序列化保持一致', () {
    final document = _document(_allBlocks());
    final once = document.toJson();
    final restored = ArticleDocument.fromJson(once);
    final twice = restored.toJson();

    expect(twice, once);
    expect(restored.blocks.length, _allBlocks().length);
    expect(restored.blocks.map((ContentBlock block) => block.type).toList(),
        _allBlocks().map((ContentBlock block) => block.type).toList());
    expect(restored.blocks.whereType<TableBlock>().single.rows.first.length, 2);
    expect(restored.blocks.whereType<UnsupportedBlock>().single.element, 'div');
    expect(restored.diagnostics.unknownValues['悬疑'], 'contentWarning');
    expect(restored.unsupportedCount, 1);
  });

  test('未知块类型降级为 UnsupportedBlock 而不是丢弃', () {
    final block = ContentBlock.fromJson(<String, Object?>{
      'type': 'future-widget',
      'payload': <String, Object?>{'x': 1},
    });
    expect(block, isA<UnsupportedBlock>());
    expect(block.type, 'unsupported');
  });

  test('未知枚举值归入 unknown，原始标签仍保留在实体上', () {
    expect(
      decodeEnumOrDefault('未来状态', ContentTier.byWire, ContentTier.unknown),
      ContentTier.unknown,
    );
    expect(
      decodeEnumOrDefault('新类型', MediaType.byWire, MediaType.unknown),
      MediaType.unknown,
    );
    expect(ContentTier.unknown.isBlocked, isTrue,
        reason: '未知分级按受限处理（DATA_MODEL 2.4）');

    final entry = ArticleIndexEntry.fromJson(<String, Object?>{
      'slug': '/x',
      'title': 'X',
      'tags': <Object?>['发现', '未知新标签'],
      'tier': '未来分级',
      'state': 'active',
    });
    expect(entry.tier, ContentTier.unknown);
    expect(entry.tags, contains('未知新标签'));
  });

  test('高版本 schema 被拒绝', () {
    final json = _document(const <ContentBlock>[]).toJson();
    json['schemaVersion'] = 99;
    expect(() => ArticleDocument.fromJson(json),
        throwsA(isA<JsonFormatException>()));
  });

  test('未知字段被忽略（向前兼容）', () {
    final json = _document(const <ContentBlock>[]).toJson();
    json['futureField'] = <String, Object?>{'a': 1};
    json['blocks'] = <Object?>[
      ...(json['blocks']! as List<Object?>),
      <String, Object?>{
        'type': 'paragraph',
        'inlines': <Object?>[
          <String, Object?>{'type': 'text', 'text': 'x', 'futureMark': true},
        ],
        'unknownBlockField': 3,
      },
    ];
    final restored = ArticleDocument.fromJson(json);
    expect(restored.blocks.single, isA<ParagraphBlock>());
  });

  test('所有时间写为 UTC', () {
    final document = ArticleDocument(
      slug: '/utc',
      url: 'https://lostmedia.wikidot.com/utc',
      blocks: const <ContentBlock>[],
      metadata: ArticleMetadata(
        createdAt: DateTime(2026, 12, 11, 8),
        lastEditedAt: DateTime(2026, 12, 11, 9),
      ),
      fetchedAt: DateTime(2026, 12, 11, 10),
      contentHash: 'h',
    );
    final json = document.toJson();
    expect(json['fetchedAt'], endsWith('Z'));
    final metadata = json['metadata']! as Map<String, Object?>;
    expect(metadata['createdAt'], endsWith('Z'));
    expect(metadata['lastEditedAt'], endsWith('Z'));
    expect(document.fetchedAt.isUtc, isTrue);
  });

  test('实体 JSON 往返', () {
    final entry = ArticleIndexEntry(
      id: 7,
      pageId: 1470260573,
      slug: '/phigros',
      title: 'Phigros（部分发现的音乐游戏）',
      tags: const <String>['游戏', '部分发现'],
      primaryStatus: MediaStatus.partiallyFound,
      mediaType: MediaType.game,
      tier: ContentTier.normal,
      lastModifiedHint: DateTime.utc(2026, 12, 10),
      indexedAt: DateTime.utc(2026, 12, 11),
      lastSeenInIndex: DateTime.utc(2026, 12, 11),
    );
    final restored = ArticleIndexEntry.fromJson(entry.toJson());
    expect(restored.toJson(), entry.toJson());
    expect(restored.primaryStatus, MediaStatus.partiallyFound);
    expect(restored.mediaType, MediaType.game);
  });

  test('脚注展示去掉站点自带的重复编号', () {
    final item = FootnoteItem(
      index: 2,
      inlines: <InlineContent>[
        const TextInline(text: '2. '),
        const TextInline(text: '参考资料'),
      ],
    );
    expect(item.displayInlines, hasLength(1));
    expect((item.displayInlines.single as TextInline).text, '参考资料');
    // 原始数据保持不变，JSON 往返不受影响。
    expect(item.toJson()['inlines'], hasLength(2));

    final noNumber = FootnoteItem(
      index: 3,
      inlines: <InlineContent>[const TextInline(text: '没有编号')],
    );
    expect(noNumber.displayInlines.single, isA<TextInline>());
    expect((noNumber.displayInlines.single as TextInline).text, '没有编号');
  });
}
