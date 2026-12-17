/// 自有后台下发的公告、首页 Banner 与远程配置（`GET /api/v1/config`）。
///
/// 只读取配置数据，不上传任何设备标识或个人信息；请求失败时静默降级，
/// 不影响本地阅读。字段做严格白名单校验，非法条目直接丢弃。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

final class RemoteBanner {
  const RemoteBanner({
    required this.id,
    required this.title,
    required this.imageUrl,
    required this.targetType,
    this.target,
  });

  final int id;
  final String title;
  final String imageUrl;

  /// `article` / `forum` / `notice` / `external`
  final String targetType;
  final String? target;
}

final class RemoteAnnouncement {
  const RemoteAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.frequency,
    this.minVersion,
    this.maxVersion,
  });

  final int id;
  final String title;
  final String body;

  /// `notice` / `maintenance` / `urgent` / `update`
  final String kind;

  /// `once` / `daily` / `launch` / `always`
  final String frequency;
  final String? minVersion;
  final String? maxVersion;
}

final class RemoteConfigSnapshot {
  const RemoteConfigSnapshot({
    required this.banners,
    required this.announcements,
    required this.config,
    required this.fetchedAt,
  });

  final List<RemoteBanner> banners;
  final List<RemoteAnnouncement> announcements;
  final Map<String, Object?> config;
  final DateTime fetchedAt;

  static RemoteConfigSnapshot? fromJson(Object? raw, {DateTime? fetchedAt}) {
    if (raw is! Map) return null;
    final banners = <RemoteBanner>[];
    final rawBanners = raw['banners'];
    if (rawBanners is List) {
      for (final item in rawBanners) {
        if (banners.length >= 10) break;
        final banner = _parseBanner(item);
        if (banner != null) banners.add(banner);
      }
    }
    final announcements = <RemoteAnnouncement>[];
    final rawAnnouncements = raw['announcements'];
    if (rawAnnouncements is List) {
      for (final item in rawAnnouncements) {
        if (announcements.length >= 30) break;
        final announcement = _parseAnnouncement(item);
        if (announcement != null) announcements.add(announcement);
      }
    }
    final config = <String, Object?>{};
    final rawConfig = raw['config'];
    if (rawConfig is Map) {
      for (final entry in rawConfig.entries) {
        if (entry.key is String) config[entry.key as String] = entry.value;
      }
    }
    return RemoteConfigSnapshot(
      banners: List<RemoteBanner>.unmodifiable(banners),
      announcements: List<RemoteAnnouncement>.unmodifiable(announcements),
      config: Map<String, Object?>.unmodifiable(config),
      fetchedAt: fetchedAt ?? DateTime.now().toUtc(),
    );
  }
}

RemoteBanner? _parseBanner(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final title = raw['title'];
  final imageUrl = raw['image_url'];
  final targetType = raw['target_type'];
  if (id is! int || id <= 0) return null;
  if (title is! String || title.trim().isEmpty) return null;
  if (imageUrl is! String || !_isHttpsUrl(imageUrl)) return null;
  if (targetType is! String ||
      !const <String>{'article', 'forum', 'notice', 'external'}
          .contains(targetType)) {
    return null;
  }
  final rawTarget = raw['target'];
  final target = rawTarget is String && rawTarget.trim().isNotEmpty
      ? rawTarget.trim()
      : null;
  if (targetType == 'external' &&
      (target == null || !_isHttpsUrl(target))) {
    return null;
  }
  return RemoteBanner(
    id: id,
    title: title.trim(),
    imageUrl: imageUrl,
    targetType: targetType,
    target: target,
  );
}

RemoteAnnouncement? _parseAnnouncement(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final title = raw['title'];
  if (id is! int || id <= 0) return null;
  if (title is! String || title.trim().isEmpty) return null;
  final body = raw['body'] is String ? raw['body'] as String : '';
  final rawKind = raw['kind'];
  final kind = rawKind is String &&
          const <String>{'notice', 'maintenance', 'urgent', 'update'}
              .contains(rawKind)
      ? rawKind
      : 'notice';
  final rawFrequency = raw['frequency'];
  final frequency = rawFrequency is String &&
          const <String>{'once', 'daily', 'launch', 'always'}
              .contains(rawFrequency)
      ? rawFrequency
      : 'once';
  String? version(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  return RemoteAnnouncement(
    id: id,
    title: title.trim(),
    body: body.length > 4000 ? body.substring(0, 4000) : body,
    kind: kind,
    frequency: frequency,
    minVersion: version(raw['min_version']),
    maxVersion: version(raw['max_version']),
  );
}

bool _isHttpsUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

/// 请求 `/api/v1/config`；失败、超时或响应非法时返回 null，不抛出。
Future<RemoteConfigSnapshot?> fetchRemoteConfig(
  Uri backendUrl, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final base = backendUrl.path.isEmpty || backendUrl.path.endsWith('/')
        ? backendUrl.path
        : '${backendUrl.path}/';
    final uri = backendUrl.replace(path: '${base}api/v1/config', query: null);
    final request = await client.getUrl(uri).timeout(timeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.drain<void>();
      return null;
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(timeout)) {
      bytes.addAll(chunk);
      if (bytes.length > 512 * 1024) return null;
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    return RemoteConfigSnapshot.fromJson(decoded);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// 比较语义化版本（忽略预发布与构建后缀，缺失段按 0 处理）。
int compareVersions(String a, String b) {
  List<int> parts(String value) {
    final core = value.trim().split('+').first.split('-').first;
    return core.split('.').map((String part) {
      final match = RegExp(r'^\d+').firstMatch(part.trim());
      return match == null ? 0 : int.parse(match.group(0)!);
    }).toList(growable: false);
  }

  final left = parts(a);
  final right = parts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var index = 0; index < length; index++) {
    final x = index < left.length ? left[index] : 0;
    final y = index < right.length ? right[index] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// 公告的版本范围是否包含当前版本；空范围表示所有版本。
bool matchesAppVersion(
  RemoteAnnouncement announcement, {
  required String version,
}) {
  final min = announcement.minVersion;
  if (min != null && compareVersions(version, min) < 0) return false;
  final max = announcement.maxVersion;
  if (max != null && compareVersions(version, max) > 0) return false;
  return true;
}

/// 本地日历日键，用于「每日一次」公告的去重。
String localDayKey(DateTime now) {
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}
