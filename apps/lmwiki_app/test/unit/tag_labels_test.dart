/// 动态标签展示：只保留官方定义语义，不猜测地区/IP/Hoax 标签。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/tag_labels.dart';

void main() {
  test('只展示站规定义的状态、类型、警告与页面标记', () {
    expect(
      officialTagLabels(<String>['丢失', '音频', 'de', 'us', 'hoax']),
      <String>['丢失', '音频'],
    );
    expect(
      officialTagLabels(<String>['cn', '部编', '视频', '成人内容', '待改进']),
      <String>['视频', '成人内容', '待改进'],
    );
    expect(officialTagLabels(<String>['de', 'us', 'cn', 'hoax']), isEmpty);
  });

  test('最多展示三个，保持原始顺序', () {
    expect(
      officialTagLabels(<String>['发现', '电影', '来源确定', '血腥内容'], limit: 3),
      <String>['发现', '电影', '来源确定'],
    );
  });
}
