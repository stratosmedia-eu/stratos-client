import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import '../mappers/stratos_item_mapper.dart';
import 'stratos_misc_apis.dart';
import 'stratos_user_views_api.dart';

/// Stratos's catalog behind Moonfin's [ItemsApi]: `/api/v1/items`,
/// `/items/latest`, `/search` and the home rows of `/accounts/me`.
///
/// Answers are mapped into Jellyfin's `BaseItemDto` and `{Items,
/// TotalRecordCount}` shapes. What Stratos doesn't have yet (genres,
/// studios, people pages, playlists, similar items, extras, segments)
/// answers empty, the way Silo's client does for what Silo lacks, so screens
/// show nothing instead of failing. Changes to the catalog (collections,
/// playlists, deleting) throw [UnsupportedError] (see [noSuchMethod]).
class StratosItemsApi implements ItemsApi {
  StratosItemsApi(this._dio, this._artwork, this._views);

  final Dio _dio;
  final StratosArtwork _artwork;
  final StratosUserViewsApi Function() _views;

  /// Stratos's largest page.
  static const maxPageSize = 100;

  static Map<String, dynamic> _result(
    List<Map<String, dynamic>> items, {
    int? total,
    int startIndex = 0,
  }) => {
    'Items': items,
    'TotalRecordCount': total ?? items.length,
    'StartIndex': startIndex,
  };

  static Map<String, dynamic> get _empty => _result(const []);

  List<Map<String, dynamic>> _map(Object? items) =>
      stratosItemsToBaseItems(items, artwork: _artwork);

  /// One window of a paged Stratos list ([startIndex], [limit]) out of its
  /// fixed-size pages: the page holding [startIndex], and the next one when
  /// the window crosses into it.
  Future<Map<String, dynamic>> _paged(
    String path,
    Map<String, dynamic> query, {
    int? startIndex,
    int? limit,
  }) async {
    final start = startIndex ?? 0;
    final size = (limit ?? 50).clamp(1, maxPageSize);
    final firstPage = start ~/ size + 1;
    final offset = start % size;
    Future<Map<String, dynamic>?> page(int number) async {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: {...query, 'page': number, 'pageSize': size},
      );
      return asJsonMap(response.data);
    }

    final first = await page(firstPage);
    final items = [...?(first?['items'] as List?)];
    final total = (first?['totalItems'] as num?)?.toInt() ?? items.length;
    if (offset > 0 && firstPage * size < total) {
      final next = await page(firstPage + 1);
      items.addAll([...?(next?['items'] as List?)]);
    }
    final window = items.skip(offset).take(size).toList();
    return _result(_map(window), total: total, startIndex: start);
  }

  static String? _sort(String? sortBy) {
    final first = sortBy?.split(',').first.trim().toLowerCase();
    return switch (first) {
      null || '' => null,
      'sortname' || 'name' => 'title',
      'datecreated' => 'dateAdded',
      'productionyear' || 'premieredate' => 'year',
      'indexnumber' || 'parentindexnumber' => 'indexNumber',
      'dateplayed' => 'lastPlayed',
      'random' => 'random',
      // Not an order the server has (CAPI-19): its own default, not a title
      // order passed off as the one asked for.
      _ => null,
    };
  }

  static String? _order(String? sortOrder) {
    final first = sortOrder?.split(',').first.trim().toLowerCase();
    return switch (first) {
      'descending' => 'desc',
      'ascending' => 'asc',
      _ => null,
    };
  }

  @override
  Future<Map<String, dynamic>> getItems({
    bool? serverWide,
    String? parentId,
    List<String>? ids,
    List<String>? includeItemTypes,
    List<String>? excludeItemTypes,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? searchTerm,
    String? fields,
    List<String>? personIds,
    List<String>? artistIds,
    List<String>? filters,
    List<String>? seriesStatus,
    String? nameStartsWith,
    String? nameLessThan,
    List<String>? genreIds,
    List<String>? genres,
    bool? isFavorite,
    bool? collapseBoxSetItems,
    bool? enableTotalRecordCount,
    String? enableImageTypes,
    int? imageTypeLimit,
    List<String>? tags,
    List<String>? studios,
    DateTime? minPremiereDate,
    String? maxOfficialRating,
    bool? hasParentalRating,
    String? anyProviderIdEquals,
    List<String>? officialRatings,
    List<int>? years,
    List<String>? videoTypes,
    List<String>? audioLanguages,
    List<String>? subtitleLanguages,
    bool? hasSubtitles,
    bool? hasTrailer,
    bool? hasSpecialFeature,
    bool? hasThemeSong,
    bool? hasThemeVideo,
    bool? isHd,
    bool? is4K,
    bool? is3D,
    bool? enableUserData,
  }) async {
    if (ids != null && ids.isNotEmpty) {
      final found = <Map<String, dynamic>>[];
      for (final id in ids.take(maxPageSize)) {
        try {
          found.add(await getItem(id));
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow;
        }
      }
      return _result(found);
    }
    // Filters Stratos can't apply would answer the unfiltered list, which
    // is wrong rather than empty.
    final unsupportedFilter =
        (personIds?.isNotEmpty ?? false) ||
        (artistIds?.isNotEmpty ?? false) ||
        (genreIds?.isNotEmpty ?? false) ||
        (genres?.isNotEmpty ?? false) ||
        (studios?.isNotEmpty ?? false) ||
        (years?.isNotEmpty ?? false) ||
        (officialRatings?.isNotEmpty ?? false) ||
        isFavorite == true ||
        nameStartsWith != null ||
        nameLessThan != null ||
        anyProviderIdEquals != null;
    if (unsupportedFilter) return _empty;

    final term = searchTerm?.trim();
    if (term != null && term.isNotEmpty) {
      return _paged(
        '/api/v1/search',
        {'q': term},
        startIndex: startIndex,
        limit: limit,
      );
    }
    final kinds = stratosKindFilter(includeItemTypes);
    if (includeItemTypes != null &&
        includeItemTypes.isNotEmpty &&
        kinds == null) {
      // Only kinds Stratos has no filter for (music, books, ...).
      return _empty;
    }
    final played = filters?.map((f) => f.toLowerCase()).toSet() ?? const {};
    final page = await _paged(
      '/api/v1/items',
      {
        'parentId': ?parentId,
        if (recursive == true) 'recursive': true,
        'type': ?kinds,
        'sort': ?_sort(sortBy),
        'order': ?_order(sortOrder),
      },
      startIndex: startIndex,
      limit: limit,
    );
    if (played.contains('isplayed') || played.contains('isunplayed')) {
      // Applied to the page only (no server filter yet): good enough for
      // the "hide watched" switch of a row, not for exact counts.
      final want = played.contains('isplayed');
      final items = (page['Items'] as List)
          .cast<Map<String, dynamic>>()
          .where((i) => (i['UserData']?['Played'] == true) == want)
          .toList();
      return _result(items, startIndex: startIndex ?? 0);
    }
    return page;
  }

  @override
  Future<QueryFilterValues> getQueryFilters({
    String? parentId,
    List<String>? includeItemTypes,
  }) async => const QueryFilterValues();

  @override
  Future<Map<String, dynamic>> getPersons({
    required String searchTerm,
    int? limit,
    String? fields,
    String? enableImageTypes,
  }) async => _empty;

  /// `GET /api/v1/items/{id}`. A library id answers its user view.
  @override
  Future<Map<String, dynamic>> getItem(
    String itemId, {
    String? mediaSourceId,
    String? fields,
  }) async {
    if (_views().viewById(itemId) case final view?) return view;
    final response = await _dio.get<dynamic>(
      '/api/v1/items/${Uri.encodeComponent(itemId)}',
    );
    final item = asJsonMap(response.data);
    final mapped = item == null
        ? null
        : stratosItemToBaseItemDto(item, artwork: _artwork);
    if (mapped == null) throw StateError('Stratos sent no item for $itemId');
    return mapped;
  }

  /// The parent chain is not in Stratos's answers yet: an episode's season
  /// and series, from its own fields.
  @override
  Future<List<Map<String, dynamic>>> getAncestors(String itemId) async {
    final item = await getItem(itemId);
    return [
      if (item['SeasonId'] case final String season)
        {'Id': season, 'Type': 'Season'},
      if (item['SeriesId'] case final String series)
        {'Id': series, 'Type': 'Series', 'Name': ?item['SeriesName']},
    ];
  }

  @override
  Future<Map<String, dynamic>> getSimilarItems(
    String itemId, {
    int? limit,
    String? bypass,
  }) async => _empty;

  /// `GET /accounts/me/next-up`. For one series, the server answers the
  /// episode to play next (`?seriesId=`): a list with that one episode, or
  /// an empty list when all is played. A 404 (a series the profile may not
  /// see, or an id that is not a series) is "no next episode", not an error.
  @override
  Future<Map<String, dynamic>> getNextUp({
    String? seriesId,
    String? parentId,
    int? startIndex,
    int? limit,
    String? fields,
    bool? enableResumable,
    DateTime? nextUpDateCutoff,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async {
    if (seriesId != null) {
      try {
        final response = await _dio.get<dynamic>(
          '/api/v1/accounts/me/next-up',
          queryParameters: {'seriesId': seriesId},
        );
        return _result(_map(response.data));
      } on DioException catch (e) {
        if (e.response?.statusCode != 404) rethrow;
        return _result(const []);
      }
    }
    final response = await _dio.get<dynamic>(
      '/api/v1/accounts/me/next-up',
      queryParameters: {'limit': (limit ?? 20).clamp(1, 100)},
    );
    var items = _map(response.data);
    if (parentId != null) {
      items = items
          .where((i) => i[stratosOriginalKey]?['libraryId'] == parentId)
          .toList();
    }
    return _result(items.skip(startIndex ?? 0).take(limit ?? 20).toList());
  }

  /// `GET /accounts/me/continue` (Continue watching).
  @override
  Future<Map<String, dynamic>> getResumeItems({
    String? parentId,
    List<String>? includeItemTypes,
    String? mediaTypes,
    int? startIndex,
    int? limit,
    String? fields,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async {
    final response = await _dio.get<dynamic>(
      '/api/v1/accounts/me/continue',
      queryParameters: {'limit': (limit ?? 20).clamp(1, 100)},
    );
    var items = _map(response.data);
    if (parentId != null) {
      items = items
          .where((i) => i[stratosOriginalKey]?['libraryId'] == parentId)
          .toList();
    }
    final kinds = stratosKindFilter(includeItemTypes);
    if (kinds != null) {
      final wanted = kinds.split(',').toSet();
      items = items
          .where((i) => wanted.contains(i[stratosOriginalKey]?['kind']))
          .toList();
    }
    return _result(items.skip(startIndex ?? 0).toList());
  }

  /// `GET /items/latest?libraryId=` (Recently added per library).
  @override
  Future<Map<String, dynamic>> getLatestItems({
    String? parentId,
    List<String>? includeItemTypes,
    int? limit,
    String? fields,
    String? enableImageTypes,
    int? imageTypeLimit,
  }) async {
    final response = await _dio.get<dynamic>(
      '/api/v1/items/latest',
      queryParameters: {
        'libraryId': ?parentId,
        'limit': (limit ?? 20).clamp(1, 100),
      },
    );
    return _result(_map(response.data));
  }

  @override
  Future<Map<String, dynamic>> getRecentlyReleasedItems({
    String? parentId,
    List<String>? includeItemTypes,
    int? limit,
    String? fields,
    String? enableImageTypes,
    int? imageTypeLimit,
    bool recursive = false,
    bool? hideWatched,
  }) async => _empty;

  Future<List<Map<String, dynamic>>> _allChildren(
    String parentId, {
    bool recursive = false,
    String? type,
  }) async {
    final all = <Map<String, dynamic>>[];
    for (var page = 1; page <= 20; page++) {
      final response = await _dio.get<dynamic>(
        '/api/v1/items',
        queryParameters: {
          'parentId': parentId,
          if (recursive) 'recursive': true,
          'type': ?type,
          'sort': 'indexNumber',
          'order': 'asc',
          'page': page,
          'pageSize': maxPageSize,
        },
      );
      final json = asJsonMap(response.data);
      final items = json?['items'];
      if (items is! List || items.isEmpty) break;
      all.addAll(_map(items));
      final totalPages = (json?['totalPages'] as num?)?.toInt() ?? 1;
      if (page >= totalPages) break;
    }
    return all;
  }

  @override
  Future<Map<String, dynamic>> getSeasons(
    String seriesId, {
    String? fields,
  }) async {
    final children = await _allChildren(seriesId);
    return _result(children.where((i) => i['Type'] == 'Season').toList());
  }

  @override
  Future<Map<String, dynamic>> getEpisodes(
    String seriesId, {
    String? seasonId,
    String? fields,
  }) async {
    final episodes = seasonId != null
        ? await _allChildren(seasonId)
        : await _allChildren(seriesId, recursive: true, type: 'episode');
    return _result(episodes.where((i) => i['Type'] == 'Episode').toList());
  }

  @override
  Future<Map<String, dynamic>> getThemeMedia(
    String itemId, {
    bool inheritFromParent = true,
  }) async => {
    'ThemeVideosResult': _empty,
    'ThemeSongsResult': _empty,
    'SoundtrackSongsResult': _empty,
  };

  @override
  Future<Map<String, dynamic>> getPlaylists() async => _empty;

  @override
  Future<Map<String, dynamic>> getArtists({
    String? parentId,
    String? userId,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? fields,
    String? nameStartsWith,
    String? nameLessThan,
    bool? isFavorite,
  }) async => _empty;

  @override
  Future<Map<String, dynamic>> getAlbumArtists({
    String? parentId,
    String? userId,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? fields,
    String? nameStartsWith,
    String? nameLessThan,
    bool? isFavorite,
  }) async => _empty;

  @override
  Future<Map<String, dynamic>> getPlaylistItems(
    String playlistId, {
    int? startIndex,
    int? limit,
    String? fields,
  }) async => _empty;

  @override
  Future<Map<String, dynamic>> getGenres({
    String? parentId,
    String? userId,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? fields,
    List<String>? includeItemTypes,
  }) async => _empty;

  @override
  Future<Map<String, dynamic>> getStudios({
    String? parentId,
    String? userId,
    String? sortBy,
    String? sortOrder,
    int? startIndex,
    int? limit,
    bool? recursive,
    String? fields,
    List<String>? includeItemTypes,
  }) async => _empty;

  @override
  Future<List<Map<String, dynamic>>> getLocalTrailers(String itemId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getIntros(String itemId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getSpecialFeatures(String itemId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getAdditionalParts(String itemId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> getMediaSegments(String itemId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> searchRemoteSubtitles(
    String itemId, {
    required String language,
    bool? isPerfectMatch,
  }) async => const [];

  /// Playlists, collections, deleting media and lyrics are not on Stratos
  /// yet.
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      stratosUnsupported('ItemsApi', invocation);
}
