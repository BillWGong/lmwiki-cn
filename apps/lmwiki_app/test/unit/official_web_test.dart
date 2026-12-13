/// 官方协作容器的地址边界（Phase 5.1）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:lmwiki_app/features/community/official_web_entry.dart';
import 'package:lmwiki_app/navigation/routes.dart';

void main() {
  test('只接受官方 HTTPS 页面', () {
    expect(
      isOfficialWebUri(Uri.parse('https://www.wikidot.com/account/settings')),
      isTrue,
    );
    expect(
      isOfficialWebUri(Uri.parse('https://lostmedia.wikidot.com/phigros')),
      isTrue,
    );
    expect(
      isOfficialWebUri(Uri.parse('http://www.wikidot.com/account/settings')),
      isFalse,
    );
    expect(
      isOfficialWebUri(Uri.parse('https://evil.example/account/settings')),
      isFalse,
    );
    expect(isOfficialWebUri(Uri.parse('javascript:alert(1)')), isFalse);
    expect(
      isOfficialWebUri(Uri.parse('https://user:pass@www.wikidot.com/x')),
      isFalse,
    );
  });

  test('登录入口是 Wikidot 官方登录表单，而不是账号设置页', () {
    final login = CommunityLinks.wikidotLogin();
    expect(login.host, 'www.wikidot.com');
    expect(login.path, '/default--flow/login__LoginPopupScreen');
    expect(login.queryParameters['originSiteId'], '4979479');
    expect(isOfficialWebUri(login), isTrue);

    final create = CommunityLinks.wikidotCreateAccount();
    expect(create.path, '/default--flow/login__CreateAccountScreen');
    expect(create.queryParameters['originSiteId'], '4979479');

    // 账号设置仍保留，但不再作为「登录」入口。
    expect(CommunityLinks.wikidotAccount().path, '/account/settings');
  });

  test('官方页面路由携带完整 URL 与标题', () {
    final location = AppRoutes.officialPage(
      url: 'https://lostmedia.wikidot.com/phigros/edit/true',
      title: '编辑词条',
    );
    final uri = Uri.parse(location);
    expect(uri.path, AppRoutes.official);
    expect(
      uri.queryParameters['url'],
      'https://lostmedia.wikidot.com/phigros/edit/true',
    );
    expect(uri.queryParameters['title'], '编辑词条');
  });
}
