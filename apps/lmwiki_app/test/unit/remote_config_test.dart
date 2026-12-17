/// 远程公告 / Banner 解析、版本比较与配置拉取。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/core/remote_config.dart';

void main() {
  test('解析后台配置并过滤非法 Banner 与公告', () {
    final snapshot = RemoteConfigSnapshot.fromJson(<String, Object?>{
      'banners': <Object?>[
        <String, Object?>{
          'id': 2,
          'title': '正式版发布',
          'image_url': 'https://lmwiki.lz-s.cn/og.png',
          'target_type': 'external',
          'target': 'https://lmwiki.lz-s.cn/',
        },
        <String, Object?>{
          'id': 3,
          'title': '不安全的图片',
          'image_url': 'http://example.com/a.png',
          'target_type': 'external',
          'target': 'https://example.com/',
        },
        <String, Object?>{
          'id': 4,
          'title': '非 https 跳转',
          'image_url': 'https://example.com/a.png',
          'target_type': 'external',
          'target': 'javascript:alert(1)',
        },
        <String, Object?>{
          'id': 5,
          'title': '词条横幅',
          'image_url': 'https://example.com/a.png',
          'target_type': 'article',
          'target': '/phigros',
        },
      ],
      'announcements': <Object?>[
        <String, Object?>{
          'id': 7,
          'title': '欢迎',
          'body': '第一行\n第二行',
          'kind': 'update',
          'frequency': 'once',
          'min_version': '0.1.0',
          'max_version': '0.2.0',
        },
        <String, Object?>{
          'id': 8,
          'title': '未知类型回退',
          'kind': 'unknown',
          'frequency': 'weird',
        },
        <String, Object?>{'id': 9, 'title': '   '},
      ],
      'config': <String, Object?>{'home_banner_enabled': true},
    });

    expect(snapshot, isNotNull);
    final result = snapshot!;
    expect(result.banners.map((RemoteBanner b) => b.id), <int>[2, 5]);
    expect(result.banners.first.target, 'https://lmwiki.lz-s.cn/');
    expect(result.announcements.map((RemoteAnnouncement a) => a.id), <int>[7, 8]);
    expect(result.announcements.first.body, '第一行\n第二行');
    expect(result.announcements.last.kind, 'notice');
    expect(result.announcements.last.frequency, 'once');
    expect(result.config['home_banner_enabled'], isTrue);
  });

  test('语义版本比较与公告版本范围', () {
    expect(compareVersions('0.1.0', '0.1.0'), 0);
    expect(compareVersions('0.1.0', '0.10.0'), lessThan(0));
    expect(compareVersions('1.0', '1.0.0'), 0);
    expect(compareVersions('0.1.0+2', '0.1.0'), 0);

    const announcement = RemoteAnnouncement(
      id: 1,
      title: '公告',
      body: '',
      kind: 'notice',
      frequency: 'once',
      minVersion: '0.1.0',
      maxVersion: '0.2.0',
    );
    expect(matchesAppVersion(announcement, version: '0.1.0'), isTrue);
    expect(matchesAppVersion(announcement, version: '0.0.9'), isFalse);
    expect(matchesAppVersion(announcement, version: '0.3.0'), isFalse);
    expect(
      matchesAppVersion(
        const RemoteAnnouncement(
          id: 2,
          title: '公告',
          body: '',
          kind: 'notice',
          frequency: 'always',
        ),
        version: '9.9.9',
      ),
      isTrue,
    );
  });

  test('本地日期键格式', () {
    expect(localDayKey(DateTime(2026, 1, 9, 23, 59)), '2026-01-09');
  });

  test('从本地 HTTP 服务拉取配置，失败时返回 null', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var fail = false;
    server.listen((HttpRequest request) async {
      if (request.uri.path != '/api/v1/config' || fail) {
        request.response.statusCode = 500;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode(<String, Object?>{
          'banners': <Object?>[],
          'announcements': <Object?>[
            <String, Object?>{
              'id': 1,
              'title': '来自后台',
              'body': '正文',
              'kind': 'notice',
              'frequency': 'always',
            },
          ],
          'config': <String, Object?>{},
        }),
      );
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final endpoint = Uri.parse('http://127.0.0.1:${server.port}/');
    final snapshot = await fetchRemoteConfig(endpoint);
    expect(snapshot, isNotNull);
    expect(snapshot!.announcements.single.title, '来自后台');

    fail = true;
    expect(await fetchRemoteConfig(endpoint), isNull);
  });
}
