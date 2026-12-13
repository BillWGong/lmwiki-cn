/// 官方网页会话状态（Phase 5.3）。
///
/// 只根据官方页面自身可见的登录状态判断，不读取、不导出 Cookie，
/// 不接触密码/验证码，也不把网页会话当成原生 API 认证。
///
/// 证据来源（缺一不可）：
/// - 站点页 `#login-status` / 账号页 `.loginStatus` 出现登录表单 → 未登录；
/// - 同一区域出现用户主页链接或退出入口 → 已登录；
/// - 账号页出现「需要有效账号」说明 → 未登录；
/// - 页面加载失败、脚本执行失败或没有任何标记 → 暂时无法确认。
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 会话状态。`unverified` 只表示本进程尚未检查，不代表未登录。
enum OfficialSessionStatus {
  unverified('未验证'),
  signedOut('未登录'),
  signedIn('已登录'),
  expired('会话已结束'),
  unavailable('暂时无法确认');

  const OfficialSessionStatus(this.label);

  final String label;
}

/// 从官方页面可靠取得的当前账号身份；字段缺失时为 null，不猜测。
final class OfficialIdentity {
  const OfficialIdentity({required this.name, this.profileUrl, this.avatarUrl});

  final String name;
  final String? profileUrl;
  final String? avatarUrl;

  bool get isUsable => name.trim().isNotEmpty;

  OfficialIdentity merge(OfficialIdentity? next) {
    if (next == null || !next.isUsable) return this;
    return OfficialIdentity(
      name: next.name,
      profileUrl: next.profileUrl ?? profileUrl,
      avatarUrl: next.avatarUrl ?? avatarUrl,
    );
  }
}

/// 一次页面检查的结果。
final class SessionProbeResult {
  const SessionProbeResult({
    required this.status,
    this.identity,
    this.evidence = 'unknown',
    this.message,
  });

  final OfficialSessionStatus status;
  final OfficialIdentity? identity;

  /// 证据类型，仅用于诊断与测试，不显示原始 DOM。
  final String evidence;
  final String? message;

  static const SessionProbeResult unavailable = SessionProbeResult(
    status: OfficialSessionStatus.unavailable,
    evidence: 'unavailable',
    message: '无法确认官方会话',
  );

  /// 解析 WebView 返回的 JSON。
  ///
  /// 非 JSON、未知状态或缺少证据时一律降级为「暂时无法确认」，
  /// 绝不因为解析失败就断言未登录。
  static SessionProbeResult fromRaw(Object? raw) {
    Object? value = raw;
    // 不同平台可能返回 JSON 字符串，或被再次编码的 JSON 字符串。
    for (var depth = 0; depth < 2 && value is String; depth++) {
      final text = value.trim();
      if (text.isEmpty) return unavailable;
      try {
        value = jsonDecode(text);
      } on FormatException {
        return unavailable;
      }
    }
    if (value is! Map) return unavailable;
    final map = value.cast<Object?, Object?>();
    final state = '${map['state'] ?? ''}';
    final evidence = '${map['evidence'] ?? 'unknown'}';
    final name = '${map['name'] ?? ''}'.trim();
    final profileUrl = _httpsOrNull(map['profileUrl']);
    final avatarUrl = _httpsOrNull(map['avatarUrl']);
    switch (state) {
      case 'signed_in':
        return SessionProbeResult(
          status: OfficialSessionStatus.signedIn,
          identity: name.isEmpty
              ? null
              : OfficialIdentity(
                  name: name,
                  profileUrl: profileUrl,
                  avatarUrl: avatarUrl,
                ),
          evidence: evidence,
        );
      case 'signed_out':
        return SessionProbeResult(
          status: OfficialSessionStatus.signedOut,
          evidence: evidence,
        );
      default:
        return SessionProbeResult(
          status: OfficialSessionStatus.unavailable,
          evidence: evidence,
          message: '官方页面没有给出可确认的登录状态',
        );
    }
  }

  static String? _httpsOrNull(Object? raw) {
    final value = raw is String ? raw.trim() : '';
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https') return null;
    if (uri.userInfo.isNotEmpty) return null;
    return uri.toString();
  }
}

/// 应用级会话状态。
final class OfficialSessionState {
  const OfficialSessionState({
    required this.status,
    this.identity,
    this.checkedAt,
    this.evidence = '',
    this.message,
    this.identityCached = false,
  });

  static const OfficialSessionState initial = OfficialSessionState(
    status: OfficialSessionStatus.unverified,
  );

  final OfficialSessionStatus status;
  final OfficialIdentity? identity;
  final DateTime? checkedAt;
  final String evidence;
  final String? message;

  /// 身份是否来自本地缓存（冷启动恢复），而非本次页面验证。
  final bool identityCached;

  bool get isSignedIn => status == OfficialSessionStatus.signedIn;

  bool get hasCachedIdentity => identityCached && identity?.isUsable == true;

  OfficialSessionState copyWith({
    OfficialSessionStatus? status,
    OfficialIdentity? identity,
    DateTime? checkedAt,
    String? evidence,
    String? message,
    bool? identityCached,
    bool clearIdentity = false,
  }) => OfficialSessionState(
    status: status ?? this.status,
    identity: clearIdentity ? null : (identity ?? this.identity),
    checkedAt: checkedAt ?? this.checkedAt,
    evidence: evidence ?? this.evidence,
    message: message,
    identityCached: identityCached ?? this.identityCached,
  );
}

final officialSessionProvider =
    NotifierProvider<OfficialSessionController, OfficialSessionState>(
      OfficialSessionController.new,
      name: 'officialSession',
    );

class OfficialSessionController extends Notifier<OfficialSessionState> {
  @override
  OfficialSessionState build() => OfficialSessionState.initial;

  /// 冷启动恢复上次确认的公开身份；状态仍为未验证，随后静默复验。
  void restore({
    required OfficialIdentity identity,
    required DateTime verifiedAt,
  }) {
    if (!identity.isUsable) return;
    state = OfficialSessionState(
      status: OfficialSessionStatus.unverified,
      identity: identity,
      checkedAt: verifiedAt,
      evidence: 'cached',
      identityCached: true,
    );
  }

  /// 合并一次页面检查结果。
  ///
  /// 已登录后再次看到未登录，视为会话结束（过期 / 退出），
  /// 但仍保留「官方页面明确显示」这一证据，不把网络故障当未登录。
  void report(SessionProbeResult result) {
    final previous = state;
    final now = DateTime.now();
    switch (result.status) {
      case OfficialSessionStatus.signedIn:
        state = OfficialSessionState(
          status: OfficialSessionStatus.signedIn,
          identity:
              previous.identity?.merge(result.identity) ?? result.identity,
          checkedAt: now,
          evidence: result.evidence,
        );
      case OfficialSessionStatus.signedOut:
        final hadIdentity =
            previous.identity?.isUsable == true || previous.identityCached;
        state = OfficialSessionState(
          status: hadIdentity
              ? OfficialSessionStatus.expired
              : OfficialSessionStatus.signedOut,
          identity: hadIdentity ? previous.identity : null,
          identityCached: hadIdentity,
          checkedAt: now,
          evidence: result.evidence,
        );
      case OfficialSessionStatus.unavailable:
      case OfficialSessionStatus.unverified:
      case OfficialSessionStatus.expired:
        // 无法确认时保留上次已确认的身份，界面同时标注「暂时无法确认」。
        state = state.copyWith(
          status: OfficialSessionStatus.unavailable,
          checkedAt: now,
          evidence: result.evidence,
          message: result.message ?? '暂时无法确认官方会话',
          identityCached:
              previous.identity?.isUsable == true || previous.identityCached,
        );
    }
  }

  /// 页面或脚本失败：保留身份但标记无法确认，不当作未登录。
  void markUnavailable([String? reason]) {
    state = state.copyWith(
      status: OfficialSessionStatus.unavailable,
      checkedAt: DateTime.now(),
      message: reason ?? '暂时无法确认官方会话',
      identityCached: state.identity?.isUsable == true || state.identityCached,
    );
  }

  /// 用户在「我的」主动重新验证，或从外部浏览器模式切回内置浏览器。
  ///
  /// 保留上次确认的身份，避免验证期间界面闪回空白或要求重新登录。
  void requestVerification() {
    state = state.copyWith(
      status: OfficialSessionStatus.unverified,
      evidence: 'manual',
      message: null,
      identityCached: state.identity?.isUsable == true || state.identityCached,
    );
  }

  /// 用户明确退出（官方页面确认后）。
  void clear() {
    state = const OfficialSessionState(status: OfficialSessionStatus.signedOut);
  }
}

/// 手动验证请求计数：根级探测组件据此重新启动隐藏 WebView。
final sessionProbeRequestProvider =
    NotifierProvider<SessionProbeRequestController, int>(
      SessionProbeRequestController.new,
      name: 'sessionProbeRequest',
    );

class SessionProbeRequestController extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state += 1;
}

/// 在 WebView 中执行的最小检查脚本。
///
/// 只读取登录状态区域的可见文本、链接与头像地址；
/// 不读取表单值、Cookie、LocalStorage 或其他账号资料。
const String sessionProbeScript = r'''
(function () {
  function text(el) {
    return el ? (el.innerText || el.textContent || '').trim() : '';
  }
  function abs(url) {
    if (!url) return '';
    try { return new URL(url, location.href).href; } catch (e) { return ''; }
  }
  function nameOf(link) {
    if (!link) return '';
    var candidates = [
      text(link),
      link.getAttribute('title') || '',
      link.getAttribute('data-name') || ''
    ];
    var img = link.querySelector('img[alt]');
    if (img) candidates.push(img.getAttribute('alt') || '');
    for (var i = 0; i < candidates.length; i++) {
      var value = (candidates[i] || '').trim();
      if (value) return value;
    }
    return '';
  }
  function userLink() {
    var selectors = [
      '#account-topbutton a[href*="user:info"]',
      '#account-options a[href*="user:info"]',
      '#login-status a[href*="user:info"]',
      '.loginStatus a[href*="user:info"]',
      'a.login-status-username',
      'a[href*="user:info"][class*="username"]'
    ];
    for (var i = 0; i < selectors.length; i++) {
      var found = document.querySelector(selectors[i]);
      if (found) return found;
    }
    return null;
  }
  function avatarOf(link) {
    var scopes = ['#account-topbutton', '#account-options', '#login-status', '.loginStatus'];
    if (link) {
      var inside = link.querySelector('img[src*="avatar.php"]');
      if (inside) return inside;
    }
    for (var i = 0; i < scopes.length; i++) {
      var scope = document.querySelector(scopes[i]);
      if (!scope) continue;
      var img = scope.querySelector('img[src*="avatar.php"]');
      if (img) return img;
    }
    return null;
  }

  var login = document.querySelector('#login-status') ||
              document.querySelector('.loginStatus');
  var body = document.body ? (document.body.innerText || '') : '';
  var accountPage = location.hostname === 'www.wikidot.com' &&
                    /^\/account(\/|$)/.test(location.pathname);
  var signedOut = !!(login && login.querySelector('.login-status-create-account'));
  if (!signedOut && accountPage &&
      body.indexOf('To access account preferences') >= 0) {
    signedOut = true;
  }

  var link = userLink();
  var avatar = avatarOf(link);
  if (link) {
    return JSON.stringify({
      state: 'signed_in',
      name: nameOf(link),
      profileUrl: abs(link.getAttribute('href')),
      avatarUrl: avatar ? abs(avatar.getAttribute('src')) : '',
      evidence: 'user-link'
    });
  }
  var accountButton = document.querySelector('#account-topbutton') ||
                      document.querySelector('#account-options');
  var logout = false;
  if (login) {
    logout = !!login.querySelector('.login-status-sign-out') ||
             !!login.querySelector('a[href*="Logout"]') ||
             !!login.querySelector('a[href*="logout"]');
  }
  if (accountButton || logout) {
    return JSON.stringify({
      state: 'signed_in', name: '', profileUrl: '',
      avatarUrl: avatar ? abs(avatar.getAttribute('src')) : '',
      evidence: accountButton ? 'account-menu' : 'logout-link'
    });
  }
  if (signedOut) {
    return JSON.stringify({state: 'signed_out', evidence: 'login-form'});
  }
  return JSON.stringify({state: 'unknown', evidence: 'no-marker'});
})()
''';
