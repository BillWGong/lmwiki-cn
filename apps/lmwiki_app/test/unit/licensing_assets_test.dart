/// 分范围授权：仓库法律文件、应用内资源副本与 AppInfo 声明保持一致。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/app/app_info.dart';

void main() {
  test('根许可证为 BPL-1.0 且历史 GPL 文本与应用资源一致', () {
    final rootLicense = File('../../LICENSE').readAsStringSync();
    final bplAsset = File('assets/legal/BPL-1.0.txt').readAsStringSync();
    expect(rootLicense, bplAsset);
    expect(rootLicense, contains('BillW Public License 1.0'));

    final gpl = File('../../LICENSES/GPL-3.0.txt').readAsStringSync();
    final gplAsset = File('assets/legal/GPL-3.0.txt').readAsStringSync();
    expect(gpl, gplAsset);
    expect(gpl, contains('GNU GENERAL PUBLIC LICENSE'));
    expect(gpl, contains('Version 3, 29 June 2007'));
  });

  test('LICENSING、第三方声明与隐私政策与仓库文档同步', () {
    final pairs = <List<String>>[
      <String>['../../LICENSING.md', 'assets/legal/LICENSING.md'],
      <String>[
        '../../THIRD_PARTY_NOTICES.md',
        'assets/legal/THIRD_PARTY_NOTICES.md',
      ],
      <String>['../../docs/PRIVACY_POLICY.md', 'assets/legal/PRIVACY_POLICY.md'],
    ];
    for (final pair in pairs) {
      final repo = File(pair[0]).readAsStringSync();
      final asset = File(pair[1]).readAsStringSync();
      expect(asset, repo, reason: '${pair[1]} 与 ${pair[0]} 不一致');
    }
    final licensing = File('../../LICENSING.md').readAsStringSync();
    expect(licensing, contains('LicenseRef-BillW-1.0'));
    expect(licensing, contains('CC BY-SA 4.0'));
    expect(licensing, contains('SIL OFL 1.1'));
    expect(licensing, contains('不是 OSI'));
    expect(licensing, contains('GPL-3.0'));
    final notices = File('../../THIRD_PARTY_NOTICES.md').readAsStringSync();
    expect(notices, contains('SIL Open Font License 1.1'));
    expect(notices, contains('AndroidX Core'));
    expect(notices, contains('certifi'));
  });

  test('应用声明的许可证状态为 BPL-1.0 且不称为 OSI 开源', () {
    expect(AppInfo.applicationLicenseName, 'BillW Public License 1.0');
    expect(AppInfo.applicationLicenseShort, 'BPL-1.0');
    expect(AppInfo.applicationLicenseSpdx, 'LicenseRef-BillW-1.0');
    expect(AppInfo.applicationLicenseNote, contains('不是 OSI'));
    expect(AppInfo.applicationLicenseNote, contains('GPL-3.0'));
    expect(AppInfo.contentLicense, 'CC BY-SA 4.0');
  });
}
