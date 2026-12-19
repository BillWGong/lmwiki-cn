/// 正式发行版本号一致性：pubspec.yaml、AppInfo 与 Android ARM64 versionCode。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app_info.dart';

void main() {
  test('正式发行版本号统一且使用 vMAJOR.MINOR.PATCH，不含内部 Phase 编号', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec 必须使用 MAJOR.MINOR.PATCH+build');
    expect(match!.group(1), AppInfo.version);
    // Flutter ARM64 分包在 pubspec 构建号上加 2000。
    expect(2000 + int.parse(match.group(2)!), AppInfo.versionCode);
    expect(AppInfo.version, isNot(startsWith('5.')));
    expect(AppInfo.version, isNot(contains('Phase')));
  });

  test('更新清单内置公钥与 key id 长度合法且私钥不在代码中', () {
    expect(AppInfo.releasePublicKey, isNotEmpty);
    expect(AppInfo.releasePublicKey.contains('PRIVATE'), isFalse);
    expect(AppInfo.releaseKeyId, hasLength(16));
  });
}
