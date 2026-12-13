/// 探索页的本地浏览：媒体类型、发现状态、年代标签与最近搜索。
///
/// 只读 SQLite 索引与设置文件，不发起任何上游请求。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lmwiki_core/lmwiki_core.dart';

import '../../bootstrap/app_providers.dart';

/// 一次本地浏览筛选；record 具备结构相等，可直接作为 family 参数。
typedef BrowseRequest = ({
  MediaType? mediaType,
  MediaStatus? status,
  String? tag,
});

final class BrowseFacets {
  const BrowseFacets({
    required this.mediaTypeCounts,
    required this.statusCounts,
    required this.decadeTags,
  });

  final Map<MediaType, int> mediaTypeCounts;
  final Map<MediaStatus, int> statusCounts;
  final Map<String, int> decadeTags;

  bool get isEmpty =>
      mediaTypeCounts.isEmpty && statusCounts.isEmpty && decadeTags.isEmpty;
}

final browseFacetsProvider = FutureProvider<BrowseFacets>((Ref ref) async {
  final repository = await ref.watch(repositoryProvider.future);
  final media = <MediaType, int>{};
  for (final entry in repository.mediaTypeCounts().entries) {
    final type = MediaType.byWire[entry.key] ?? MediaType.unknown;
    if (type == MediaType.unknown) continue;
    media[type] = entry.value;
  }
  final status = <MediaStatus, int>{};
  for (final entry in repository.statusCounts().entries) {
    final value = MediaStatus.byWire[entry.key] ?? MediaStatus.unknown;
    if (value == MediaStatus.unknown) continue;
    status[value] = entry.value;
  }
  final decadePattern = RegExp(r'^\d{4}年代$');
  final decades = <String, int>{
    for (final entry in repository.tagCounts(limit: 200).entries)
      if (decadePattern.hasMatch(entry.key)) entry.key: entry.value,
  };
  return BrowseFacets(
    mediaTypeCounts: media,
    statusCounts: status,
    decadeTags: decades,
  );
});

final browseResultsProvider =
    FutureProvider.family<List<ArticleIndexEntry>, BrowseRequest>((
      Ref ref,
      BrowseRequest request,
    ) async {
      final repository = await ref.watch(repositoryProvider.future);
      return repository.browseArticles(
        mediaType: request.mediaType,
        status: request.status,
        tag: request.tag,
        limit: 30,
      );
    });
