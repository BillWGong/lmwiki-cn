/// 领域枚举。
///
/// 所有枚举都保留 `unknown`，用于吸收上游新增值（`docs/DATA_MODEL.md` 第 2 节）。
/// 原始字符串不会被丢弃：标签存在实体的 `tags`，分级原因存在 `ContentRestriction.reasons`，
/// 解析器无法识别的值记录在 `ParseDiagnostics.unknownValues`。
library;

/// LM 过程（寻回状态）。
enum MediaStatus {
  lost('lost'),
  partiallyFound('partiallyFound'),
  found('found'),
  existenceUnconfirmed('existenceUnconfirmed'),
  nonexistent('nonexistent'),
  unknown('unknown');

  const MediaStatus(this.wire);
  final String wire;

  static const Map<String, MediaStatus> byWire = <String, MediaStatus>{
    'lost': lost,
    'partiallyFound': partiallyFound,
    'found': found,
    'existenceUnconfirmed': existenceUnconfirmed,
    'nonexistent': nonexistent,
    'unknown': unknown,
  };
}

/// LW 过程（来源状态）。
enum SourceStatus {
  sourceUnknown('sourceUnknown'),
  sourcePartiallyConfirmed('sourcePartiallyConfirmed'),
  sourceConfirmed('sourceConfirmed'),
  unknown('unknown');

  const SourceStatus(this.wire);
  final String wire;

  static const Map<String, SourceStatus> byWire = <String, SourceStatus>{
    'sourceUnknown': sourceUnknown,
    'sourcePartiallyConfirmed': sourcePartiallyConfirmed,
    'sourceConfirmed': sourceConfirmed,
    'unknown': unknown,
  };
}

/// 存在性。
enum ExistenceStatus {
  confirmed('confirmed'),
  unconfirmed('unconfirmed'),
  denied('denied'),
  unknown('unknown');

  const ExistenceStatus(this.wire);
  final String wire;

  static const Map<String, ExistenceStatus> byWire = <String, ExistenceStatus>{
    'confirmed': confirmed,
    'unconfirmed': unconfirmed,
    'denied': denied,
    'unknown': unknown,
  };
}

/// 媒体类型。
enum MediaType {
  audio('audio', '音频'),
  animation('animation', '动画'),
  movie('movie', '电影'),
  series('series', '剧集'),
  video('video', '视频'),
  comic('comic', '漫画'),
  image('image', '图像'),
  game('game', '游戏'),
  app('app', '应用'),
  text('text', '文本'),
  other('other', '其他'),
  unknown('unknown', '未知');

  const MediaType(this.wire, this.label);
  final String wire;
  final String label;

  static const Map<String, MediaType> byWire = <String, MediaType>{
    'audio': audio,
    'animation': animation,
    'movie': movie,
    'series': series,
    'video': video,
    'comic': comic,
    'image': image,
    'game': game,
    'app': app,
    'text': text,
    'other': other,
    'unknown': unknown,
  };
}

/// 内容警告。
enum ContentWarning {
  adult('adult', '成人内容'),
  gore('gore', '血腥内容');

  const ContentWarning(this.wire, this.tag);
  final String wire;
  final String tag;

  static const Map<String, ContentWarning> byWire = <String, ContentWarning>{
    'adult': adult,
    'gore': gore,
  };
}

/// 页面维护标记。
enum PageMark {
  drafting('drafting', '起草中'),
  needsUpdate('needsUpdate', '需更新'),
  needsImprovement('needsImprovement', '需改进'),
  missingSource('missingSource', '缺少来源'),
  pending('pending', '待处理'),
  protected('protected', '受保护'),
  unknown('unknown', '—');

  const PageMark(this.wire, this.label);
  final String wire;
  final String label;

  static const Map<String, PageMark> byWire = <String, PageMark>{
    'drafting': drafting,
    'needsUpdate': needsUpdate,
    'needsImprovement': needsImprovement,
    'missingSource': missingSource,
    'pending': pending,
    'protected': protected,
    'unknown': unknown,
  };
}

/// 内容分级。`unknown` 按 `restricted` 处理。
enum ContentTier {
  normal('normal'),
  restricted('restricted'),
  unknown('unknown');

  const ContentTier(this.wire);
  final String wire;

  static const Map<String, ContentTier> byWire = <String, ContentTier>{
    'normal': normal,
    'restricted': restricted,
    'unknown': unknown,
  };

  /// 数据层统一的保守判定入口。
  bool get isBlocked => this != ContentTier.normal;
}

/// 标签类别。
enum TagKind {
  status('status'),
  type('type'),
  warning('warning'),
  region('region'),
  ip('ip'),
  nature('nature'),
  mark('mark'),
  unknown('unknown');

  const TagKind(this.wire);
  final String wire;

  static const Map<String, TagKind> byWire = <String, TagKind>{
    'status': status,
    'type': type,
    'warning': warning,
    'region': region,
    'ip': ip,
    'nature': nature,
    'mark': mark,
    'unknown': unknown,
  };
}

/// 同步阶段。
enum SyncPhase {
  idle('idle'),
  bootstrap('bootstrap'),
  incremental('incremental'),
  onDemand('onDemand');

  const SyncPhase(this.wire);
  final String wire;

  static const Map<String, SyncPhase> byWire = <String, SyncPhase>{
    'idle': idle,
    'bootstrap': bootstrap,
    'incremental': incremental,
    'onDemand': onDemand,
  };
}

/// 索引条目的生命周期状态。
enum ArticleState {
  active('active'),
  stale('stale'),
  missing('missing'),
  archived('archived'),
  unlisted('unlisted');

  const ArticleState(this.wire);
  final String wire;

  static const Map<String, ArticleState> byWire = <String, ArticleState>{
    'active': active,
    'stale': stale,
    'missing': missing,
    'archived': archived,
    'unlisted': unlisted,
  };
}

/// 身份来源。
enum IdentitySource {
  page('page'),
  slug('slug');

  const IdentitySource(this.wire);
  final String wire;

  static const Map<String, IdentitySource> byWire = <String, IdentitySource>{
    'page': page,
    'slug': slug,
  };
}

/// 附件类型。
enum AttachmentKind {
  image('image'),
  audio('audio'),
  video('video'),
  file('file'),
  unknown('unknown');

  const AttachmentKind(this.wire);
  final String wire;

  static const Map<String, AttachmentKind> byWire = <String, AttachmentKind>{
    'image': image,
    'audio': audio,
    'video': video,
    'file': file,
    'unknown': unknown,
  };
}

/// 附件授权状态。`unknown` 时只允许外链。
enum LicenseStatus {
  unknown('unknown'),
  declared('declared'),
  confirmed('confirmed');

  const LicenseStatus(this.wire);
  final String wire;

  static const Map<String, LicenseStatus> byWire = <String, LicenseStatus>{
    'unknown': unknown,
    'declared': declared,
    'confirmed': confirmed,
  };
}

/// 请求优先级。
enum RequestPriority {
  userInteractive(0),
  syncBackground(1),
  maintenance(2);

  const RequestPriority(this.rank);
  final int rank;
}

/// 预算耗尽等场景下的降级原因。
enum DegradationReason {
  none('none'),
  budgetExhausted('budgetExhausted'),
  networkUnavailable('networkUnavailable'),
  serverError('serverError'),
  parseFailure('parseFailure'),
  restricted('restricted');

  const DegradationReason(this.wire);
  final String wire;
}
