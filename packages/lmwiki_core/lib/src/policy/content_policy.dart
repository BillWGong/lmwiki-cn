/// 官方标签映射与分级规则（`docs/CONTENT_POLICY.md` 第 3 节）。
///
/// 规则随包发布，不做远程配置；未知标签保留原始字符串，不猜测含义。
library;

import '../models/enums.dart';

/// 标签分类结果。
final class TagMapping {
  TagMapping({
    required this.primaryStatus,
    required this.sourceStatus,
    required this.existenceStatus,
    required this.mediaType,
    required this.warnings,
    required this.marks,
    required this.unknownTags,
  });

  final MediaStatus primaryStatus;
  final SourceStatus sourceStatus;
  final ExistenceStatus existenceStatus;
  final MediaType mediaType;
  final List<ContentWarning> warnings;
  final List<PageMark> marks;
  final List<String> unknownTags;
}

/// 标签 → 领域枚举。
class TagMapper {
  const TagMapper();

  static const Set<String> knownTags = <String>{
    // LM 过程
    '丢失', '部分发现', '发现', '存在性待定', '不存在',
    // LW 过程
    '来源不明', '部分确定', '来源确定',
    // 媒体类型
    '音频', '动画', '电影', '剧集', '视频', '漫画', '图像', '游戏', '应用', '文本', '其他',
    // 警告
    '成人内容', '血腥内容',
    // 维护标记
    '起草中', '需更新', '需改进', '缺少来源', '待处理', '受保护',
  };

  /// 警告类关键词：命中即受限。宁可误判，不可放过。
  static const List<String> warningKeywords = <String>[
    '成人',
    '血腥',
    '猎奇',
    '惊吓',
    'R18',
    'NSFW'
  ];

  /// 获取状态维度（`docs/SEARCH_SPEC.md` 第 7 节）。
  static const Set<String> statusTags = <String>{
    '丢失',
    '部分发现',
    '发现',
    '存在性待定',
    '不存在',
  };

  /// 来源状态维度。
  static const Set<String> sourceTags = <String>{'来源不明', '部分确定', '来源确定'};

  /// 媒体类型维度。
  static const Set<String> mediaTags = <String>{
    '音频',
    '动画',
    '电影',
    '剧集',
    '视频',
    '漫画',
    '图像',
    '游戏',
    '应用',
    '文本',
    '其他',
  };

  /// 页面标记维度。
  static const Set<String> markTags = <String>{
    '起草中',
    '需更新',
    '需改进',
    '缺少来源',
    '待处理',
    '受保护',
  };

  static final RegExp _regionTag = RegExp(r'^(cn|jp|us|uk|kr|tw|hk|de|fr|ru)$');

  /// 筛选维度：同一维度内多选为 OR，不同维度之间为 AND（`SEARCH_SPEC` 第 7 节）。
  ///
  /// 未知标签统一归入「特性」维度，仍按同维度 OR 处理。
  static String dimensionOf(String tag) {
    if (mediaTags.contains(tag)) return 'media';
    if (statusTags.contains(tag)) return 'status';
    if (sourceTags.contains(tag)) return 'source';
    if (markTags.contains(tag)) return 'mark';
    if (_regionTag.hasMatch(tag)) return 'region';
    return 'feature';
  }

  TagMapping map(List<String> tags) {
    final warnings = <ContentWarning>[];
    final marks = <PageMark>[];
    final unknown = <String>[];

    for (final tag in tags) {
      if (tag == ContentWarning.adult.tag) {
        warnings.add(ContentWarning.adult);
      } else if (tag == ContentWarning.gore.tag) {
        warnings.add(ContentWarning.gore);
      } else {
        final mark = _markFor(tag);
        if (mark != null) {
          marks.add(mark);
        } else if (!knownTags.contains(tag)) {
          unknown.add(tag);
        }
      }
    }

    return TagMapping(
      primaryStatus: _primaryStatus(tags),
      sourceStatus: _sourceStatus(tags),
      existenceStatus: _existenceStatus(tags),
      mediaType: _mediaType(tags),
      warnings: warnings,
      marks: marks,
      unknownTags: unknown,
    );
  }

  MediaStatus _primaryStatus(List<String> tags) {
    if (tags.contains('发现')) return MediaStatus.found;
    if (tags.contains('部分发现')) return MediaStatus.partiallyFound;
    if (tags.contains('丢失')) return MediaStatus.lost;
    if (tags.contains('存在性待定')) return MediaStatus.existenceUnconfirmed;
    if (tags.contains('不存在')) return MediaStatus.nonexistent;
    return MediaStatus.unknown;
  }

  SourceStatus _sourceStatus(List<String> tags) {
    if (tags.contains('来源确定')) return SourceStatus.sourceConfirmed;
    if (tags.contains('部分确定')) return SourceStatus.sourcePartiallyConfirmed;
    if (tags.contains('来源不明')) return SourceStatus.sourceUnknown;
    return SourceStatus.unknown;
  }

  ExistenceStatus _existenceStatus(List<String> tags) {
    if (tags.contains('发现') || tags.contains('部分发现')) {
      return ExistenceStatus.confirmed;
    }
    if (tags.contains('存在性待定')) return ExistenceStatus.unconfirmed;
    if (tags.contains('不存在')) return ExistenceStatus.denied;
    return ExistenceStatus.unknown;
  }

  MediaType _mediaType(List<String> tags) {
    const map = <String, MediaType>{
      '音频': MediaType.audio,
      '动画': MediaType.animation,
      '电影': MediaType.movie,
      '剧集': MediaType.series,
      '视频': MediaType.video,
      '漫画': MediaType.comic,
      '图像': MediaType.image,
      '游戏': MediaType.game,
      '应用': MediaType.app,
      '文本': MediaType.text,
      '其他': MediaType.other,
    };
    for (final tag in tags) {
      final type = map[tag];
      if (type != null) return type;
    }
    return MediaType.unknown;
  }

  PageMark? _markFor(String tag) {
    switch (tag) {
      case '起草中':
        return PageMark.drafting;
      case '需更新':
        return PageMark.needsUpdate;
      case '需改进':
        return PageMark.needsImprovement;
      case '缺少来源':
        return PageMark.missingSource;
      case '待处理':
        return PageMark.pending;
      case '受保护':
        return PageMark.protected;
    }
    return null;
  }

  /// 是否为警告类标签（含未知警告词）。
  bool isWarningLike(String tag) {
    if (tag == ContentWarning.adult.tag || tag == ContentWarning.gore.tag) {
      return true;
    }
    final lower = tag.toLowerCase();
    return warningKeywords
        .any((String keyword) => lower.contains(keyword.toLowerCase()));
  }
}

/// 分级判定结果。
final class TierDecision {
  const TierDecision({required this.tier, required this.reasons});

  final ContentTier tier;
  final List<String> reasons;

  bool get restricted => tier != ContentTier.normal;
}

/// 内容分级策略。
class ContentPolicy {
  const ContentPolicy({TagMapper mapper = const TagMapper()})
      : _mapper = mapper;

  final TagMapper _mapper;

  /// 判定规则（不可远程改写）：
  /// - 含 `成人内容` / `血腥内容` → restricted；
  /// - 标签为空 → restricted（缺失即异常）；
  /// - 含警告类关键词 → restricted；
  /// - 其余 → normal。
  TierDecision evaluate(List<String> tags) {
    if (tags.isEmpty) {
      return const TierDecision(
          tier: ContentTier.restricted, reasons: <String>['missing_tags']);
    }
    final reasons = <String>[];
    for (final tag in tags) {
      if (tag == ContentWarning.adult.tag) {
        reasons.add('adult');
      } else if (tag == ContentWarning.gore.tag) {
        reasons.add('gore');
      } else if (_mapper.isWarningLike(tag) &&
          !TagMapper.knownTags.contains(tag)) {
        reasons.add('unknownWarning:$tag');
      }
    }
    if (reasons.isNotEmpty) {
      return TierDecision(tier: ContentTier.restricted, reasons: reasons);
    }
    return const TierDecision(tier: ContentTier.normal, reasons: <String>[]);
  }
}
