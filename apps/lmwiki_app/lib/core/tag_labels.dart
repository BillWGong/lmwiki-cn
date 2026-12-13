/// 动态列表中的标签展示。
///
/// 只展示站规明确定义的状态、类型、警告与页面标记；
/// 地区代码、IP、Hoax 等未知语义标签不堆叠在动态元信息里，
/// 也不擅自翻译或猜测（标签指导页：`/guide:tags`）。
library;

const Set<String> _officialStatusTags = <String>{
  '丢失',
  '部分发现',
  '发现',
  '存在性待定',
  '不存在',
  '来源不明',
  '部分确定',
  '来源确定',
};

const Set<String> _officialTypeTags = <String>{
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

const Set<String> _officialWarningTags = <String>{'成人内容', '血腥内容', '政治性错误'};

const Set<String> _officialPageMarks = <String>{
  '起草中',
  '需更新',
  '待改进',
  '来源缺失',
  '待处理',
  '编辑保护',
};

/// 动态行可展示的官方语义标签（保持原始顺序，最多 [limit] 个）。
List<String> officialTagLabels(Iterable<String> tags, {int limit = 3}) {
  final result = <String>[];
  for (final tag in tags) {
    if (_officialStatusTags.contains(tag) ||
        _officialTypeTags.contains(tag) ||
        _officialWarningTags.contains(tag) ||
        _officialPageMarks.contains(tag)) {
      result.add(tag);
      if (result.length >= limit) break;
    }
  }
  return result;
}
