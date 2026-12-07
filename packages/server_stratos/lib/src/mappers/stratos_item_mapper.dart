import 'package:server_core/server_core.dart';

/// Key under which the native Stratos JSON stays on a mapped item.
const stratosOriginalKey = '_stratos';

/// Moonfin counts time in Jellyfin ticks (100 ns); Stratos in milliseconds.
const _ticksPerMs = 10000;

/// Artwork Stratos links to that is not at an item's own image route
/// (library covers, profile avatars, cast photos), by the id Moonfin asks
/// [ImageApi] for. Filled while answers are mapped.
class StratosArtwork {
  final Map<String, String> _urls = {};

  /// The server-relative URL registered for [id], if any.
  String? urlFor(String id) => _urls[id];

  void register(String id, String? url) {
    if (url == null || url.isEmpty) return;
    _urls[id] = url;
  }

  void clear() => _urls.clear();
}

/// The Jellyfin `Type`, `MediaType` and folder flag of a Stratos `kind`.
({String type, String? mediaType, bool isFolder}) stratosKindToJellyfin(
  String? kind,
) => switch (kind) {
  'movie' => (type: 'Movie', mediaType: 'Video', isFolder: false),
  'series' => (type: 'Series', mediaType: null, isFolder: true),
  'season' => (type: 'Season', mediaType: null, isFolder: true),
  'episode' => (type: 'Episode', mediaType: 'Video', isFolder: false),
  'collection' => (type: 'BoxSet', mediaType: null, isFolder: true),
  'album' => (type: 'MusicAlbum', mediaType: null, isFolder: true),
  'track' => (type: 'Audio', mediaType: 'Audio', isFolder: false),
  'audiobook' => (type: 'AudioBook', mediaType: 'Audio', isFolder: false),
  'podcast' => (type: 'Folder', mediaType: null, isFolder: true),
  'podcastEpisode' => (type: 'Audio', mediaType: 'Audio', isFolder: false),
  'book' => (type: 'Book', mediaType: 'Book', isFolder: false),
  'comicSeries' => (type: 'Folder', mediaType: null, isFolder: true),
  'comicIssue' => (type: 'Book', mediaType: 'Book', isFolder: false),
  'photo' => (type: 'Photo', mediaType: 'Photo', isFolder: false),
  'photoAlbum' => (type: 'PhotoAlbum', mediaType: null, isFolder: true),
  'homeVideo' => (type: 'Video', mediaType: 'Video', isFolder: false),
  'homeVideoFolder' => (type: 'Folder', mediaType: null, isFolder: true),
  _ => (type: 'Video', mediaType: 'Video', isFolder: false),
};

/// The Stratos `type` filter values for Jellyfin item types (`movie`,
/// `series`, `season`, `episode`); types Stratos has no filter for are
/// dropped. Null when nothing is left, which means no filter.
String? stratosKindFilter(List<String>? includeItemTypes) {
  if (includeItemTypes == null || includeItemTypes.isEmpty) return null;
  final kinds = <String>{
    for (final t in includeItemTypes)
      ?switch (t.toLowerCase()) {
        'movie' => 'movie',
        'series' => 'series',
        'season' => 'season',
        'episode' => 'episode',
        _ => null,
      },
  };
  return kinds.isEmpty ? null : kinds.join(',');
}

/// The `tag` query of an image URL Stratos sent
/// (`/api/v1/items/{id}/images/primary?tag=…`), Moonfin's image tag.
String? stratosImageTag(String? url) {
  if (url == null) return null;
  return Uri.tryParse(url)?.queryParameters['tag'];
}

/// Maps a Stratos `MediaItemSummaryDto` or `MediaItemDetailDto` into the
/// Jellyfin `BaseItemDto` shape the rest of Moonfin reads. Returns null for
/// an answer without an id.
///
/// Cast photos are registered in [artwork] under synthetic person ids
/// (`stratos-person:<item>:<order>`), because Stratos has no person ids yet.
Map<String, dynamic>? stratosItemToBaseItemDto(
  Map<String, dynamic> item, {
  StratosArtwork? artwork,
}) {
  final id = jsonText(item['id']);
  if (id == null) return null;
  final kind = jsonText(item['kind']);
  final mapped = stratosKindToJellyfin(kind);
  final title = jsonText(item['title']) ?? '';
  final durationMs = _int(item['durationMs']);
  final year = _int(item['year']);
  final premiere =
      jsonText(item['releaseDate']) ?? jsonText(item['firstAirDate']);

  final dto = <String, dynamic>{
    'Id': id,
    'Name': title,
    'SortName': title,
    'Type': mapped.type,
    'MediaType': ?mapped.mediaType,
    'IsFolder': mapped.isFolder,
    'LocationType': item['unavailable'] == true ? 'Virtual' : 'FileSystem',
    'OriginalTitle': ?jsonText(item['originalTitle']),
    'Overview': ?jsonText(item['overview']),
    'Taglines': [?jsonText(item['tagline'])],
    'Genres': _strings(item['genres']),
    'GenreItems': [
      for (final g in _strings(item['genres'])) {'Name': g, 'Id': g},
    ],
    'Studios': [
      for (final s in [
        ..._strings(item['studios']),
        ..._strings(item['networks']),
      ])
        {'Name': s, 'Id': s},
    ],
    'Tags': _strings(item['tags']),
    'ProductionYear': ?year ?? DateTime.tryParse(premiere ?? '')?.year,
    'PremiereDate': ?premiere,
    'EndDate': ?jsonText(item['lastAirDate']),
    'Status': ?jsonText(item['seriesStatus']),
    'OfficialRating': ?jsonText(item['certification']),
    if (item['communityRating'] case final num rating)
      'CommunityRating': rating.toDouble(),
    if (durationMs != null && durationMs > 0)
      'RunTimeTicks': durationMs * _ticksPerMs,
    'ChildCount': ?_int(item['childCount']),
    'DateCreated': ?jsonText(item['dateAdded']),
    'ProviderIds': _providerIds(item['externalIds']),
    'ParentId': ?jsonText(item['parentId']),
    ..._imageFields(item['images']),
    ..._seriesFields(item, kind),
    'UserData': _userData(item['userData'], durationMs),
    'People': _people(item['people'], id, artwork),
    stratosOriginalKey: item,
  };

  final streams = item['streams'];
  if (!mapped.isFolder && streams is List) {
    final mediaStreams = [
      for (final s in streams)
        if (asJsonMap(s) case final stream?) _mediaStream(stream),
    ];
    dto['MediaStreams'] = mediaStreams;
    dto['MediaSources'] = [
      {
        'Id': id,
        'Protocol': 'Http',
        'Type': 'Default',
        'Name': title,
        'Container': ?jsonText(item['container']),
        'Size': ?_int(item['sizeBytes']),
        'Bitrate': ?_int(item['bitrate']),
        if (durationMs != null) 'RunTimeTicks': durationMs * _ticksPerMs,
        'SupportsDirectPlay': true,
        'SupportsDirectStream': true,
        'SupportsTranscoding': true,
        'MediaStreams': mediaStreams,
      },
    ];
  }
  return dto;
}

Map<String, dynamic> _imageFields(Object? images) {
  final tags = <String, String>{};
  final backdrops = <({int index, String tag})>[];
  final blurHashes = <String, Map<String, String>>{};
  if (images is List) {
    for (final raw in images) {
      final image = asJsonMap(raw);
      if (image == null) continue;
      final url = jsonText(image['url']);
      final tag = stratosImageTag(url);
      if (tag == null) continue;
      final type = switch (jsonText(image['type'])) {
        'primary' => 'Primary',
        'backdrop' => 'Backdrop',
        'logo' => 'Logo',
        'thumb' => 'Thumb',
        _ => null,
      };
      if (type == null) continue;
      if (jsonText(image['blurHash']) case final hash?) {
        (blurHashes[type] ??= {})[tag] = hash;
      }
      if (type == 'Backdrop') {
        final index =
            int.tryParse(Uri.parse(url!).queryParameters['index'] ?? '') ?? 0;
        backdrops.add((index: index, tag: tag));
      } else {
        tags[type] = tag;
      }
    }
  }
  backdrops.sort((a, b) => a.index.compareTo(b.index));
  return {
    'ImageTags': tags,
    'BackdropImageTags': [for (final b in backdrops) b.tag],
    if (tags.containsKey('Primary'))
      'PrimaryImageAspectRatio': _aspect(images, 'primary') ?? 2 / 3,
    'ImageBlurHashes': blurHashes,
  };
}

double? _aspect(Object? images, String type) {
  if (images is! List) return null;
  for (final raw in images) {
    final image = asJsonMap(raw);
    if (image?['type'] != type) continue;
    final w = image?['width'], h = image?['height'];
    if (w is num && h is num && h > 0) return w / h;
  }
  return null;
}

Map<String, dynamic> _seriesFields(Map<String, dynamic> item, String? kind) {
  final seriesId = jsonText(item['seriesId']);
  final season = _int(item['seasonNumber']);
  final episode = _int(item['episodeNumber']);
  return switch (kind) {
    'episode' => {
      'SeriesId': ?seriesId,
      'SeriesName': ?jsonText(item['seriesTitle']),
      'SeasonId': ?jsonText(item['parentId']),
      'ParentIndexNumber': ?season,
      'IndexNumber': ?episode,
    },
    'season' => {
      'SeriesId': ?seriesId,
      'SeriesName': ?jsonText(item['seriesTitle']),
      // Season summaries carry no number yet (API gap): "Season 3" → 3.
      'IndexNumber': ?season ?? _seasonFromTitle(jsonText(item['title'])),
    },
    _ => const {},
  };
}

int? _seasonFromTitle(String? title) {
  if (title == null) return null;
  final match = RegExp(r'(\d+)\s*$').firstMatch(title);
  if (match != null) return int.tryParse(match.group(1)!);
  return RegExp(r'^specials?$', caseSensitive: false).hasMatch(title)
      ? 0
      : null;
}

Map<String, dynamic> _userData(Object? raw, int? durationMs) {
  final data = asJsonMap(raw);
  final positionMs = _int(data?['positionMs']) ?? 0;
  final played = data?['isPlayed'] == true;
  return {
    'PlaybackPositionTicks': positionMs * _ticksPerMs,
    'Played': played,
    // "My list" is the closest Stratos has to Jellyfin's favourites.
    'IsFavorite': data?['inWatchlist'] == true,
    'PlayCount': played ? 1 : 0,
    if (positionMs > 0 && durationMs != null && durationMs > 0)
      'PlayedPercentage': (positionMs / durationMs * 100).clamp(0, 100),
    'LastPlayedDate': ?jsonText(data?['lastPlayedAt']),
  };
}

Map<String, String> _providerIds(Object? raw) {
  final ids = asJsonMap(raw);
  if (ids == null) return const {};
  return {
    for (final MapEntry(:key, :value) in ids.entries)
      if (value is String && value.isNotEmpty)
        switch (key) {
          'imdb' => 'Imdb',
          'tmdb' => 'Tmdb',
          'tvdb' => 'Tvdb',
          'tmdb_collection' => 'TmdbCollection',
          _ => key,
        }: value,
  };
}

List<Map<String, dynamic>> _people(
  Object? raw,
  String itemId,
  StratosArtwork? artwork,
) {
  if (raw is! List) return const [];
  final people = <Map<String, dynamic>>[];
  for (final entry in raw) {
    final person = asJsonMap(entry);
    final name = jsonText(person?['name']);
    if (person == null || name == null) continue;
    final order = _int(person['order']) ?? people.length;
    final id = 'stratos-person:$itemId:$order';
    final image = jsonText(person['imageUrl']);
    artwork?.register(id, image);
    people.add({
      'Id': id,
      'Name': name,
      'Role': ?jsonText(person['role']) ?? jsonText(person['job']),
      'Type': switch (jsonText(person['kind'])) {
        'actor' => 'Actor',
        'director' => 'Director',
        'writer' => 'Writer',
        'producer' => 'Producer',
        'guestStar' => 'GuestStar',
        'composer' => 'Composer',
        _ => 'Unknown',
      },
      if (image != null) 'PrimaryImageTag': 'p',
    });
  }
  return people;
}

Map<String, dynamic> _mediaStream(Map<String, dynamic> stream) {
  final kind = jsonText(stream['kind']);
  final codec = jsonText(stream['codec']);
  final language = jsonText(stream['language']);
  final title = jsonText(stream['title']);
  final type = switch (kind) {
    'video' => 'Video',
    'audio' => 'Audio',
    'subtitle' => 'Subtitle',
    _ => 'Data',
  };
  final display = [
    ?title ?? language,
    ?codec?.toUpperCase(),
    if (stream['channels'] case final num ch) '${ch.toInt()}ch',
    if (stream['height'] case final num h) '${h.toInt()}p',
  ].join(' ');
  return {
    'Index': _int(stream['index']) ?? 0,
    'Type': type,
    'Codec': ?codec,
    'Profile': ?jsonText(stream['profile']),
    'Language': ?language,
    'Title': ?title,
    'DisplayTitle': display,
    'IsDefault': stream['isDefault'] == true,
    'IsForced': stream['isForced'] == true,
    'IsHearingImpaired': stream['isHearingImpaired'] == true,
    'IsExternal': stream['isExternal'] == true,
    'IsTextSubtitleStream':
        type == 'Subtitle' &&
        const {
          'subrip',
          'srt',
          'ass',
          'ssa',
          'webvtt',
          'vtt',
          'mov_text',
        }.contains(codec),
    'Width': ?_int(stream['width']),
    'Height': ?_int(stream['height']),
    'Channels': ?_int(stream['channels']),
    'SampleRate': ?_int(stream['sampleRate']),
    'BitRate': ?_int(stream['bitrate']),
    'BitDepth': ?_int(stream['bitDepth']),
    if (stream['frameRate'] case final num fps)
      'RealFrameRate': fps.toDouble(),
    if (jsonText(stream['hdr']) case final hdr?)
      'VideoRange': hdr == 'sdr' ? 'SDR' : 'HDR',
  };
}

List<String> _strings(Object? value) => value is List
    ? [
        for (final v in value) ?jsonText(v),
      ]
    : const [];

int? _int(Object? value) => value is num ? value.toInt() : null;

/// Maps a list of Stratos items, dropping the ones without an id.
List<Map<String, dynamic>> stratosItemsToBaseItems(
  Object? items, {
  StratosArtwork? artwork,
}) => [
  if (items is List)
    for (final raw in items)
      if (asJsonMap(raw) case final item?)
        ?stratosItemToBaseItemDto(item, artwork: artwork),
];
