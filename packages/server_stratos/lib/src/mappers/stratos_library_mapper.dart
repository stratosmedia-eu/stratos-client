import 'package:server_core/server_core.dart';

import 'stratos_item_mapper.dart';

/// Jellyfin's `CollectionType` for a Stratos library: by its `content`
/// (films, series, …) first, then its `mediaType`.
String? stratosCollectionType(Map<String, dynamic> library) {
  switch (jsonText(library['content'])) {
    case 'films':
      return 'movies';
    case 'series':
      return 'tvshows';
  }
  return switch (jsonText(library['mediaType'])) {
    'video' => 'movies',
    'music' => 'music',
    'audiobook' => 'books',
    'ebook' || 'comic' => 'books',
    'photo' => 'homevideos',
    _ => null,
  };
}

/// Maps a Stratos `LibraryDto` into a Jellyfin `CollectionFolder` user view.
/// Its cover is registered in [artwork] as the library's primary image.
Map<String, dynamic>? stratosLibraryToCollectionFolder(
  Map<String, dynamic> library, {
  StratosArtwork? artwork,
}) {
  final id = jsonText(library['id']);
  if (id == null) return null;
  final name = jsonText(library['name']) ?? '';
  final cover = jsonText(library['coverUrl']);
  artwork?.register(id, cover);
  return {
    'Id': id,
    'Name': name,
    'SortName': name,
    'Type': 'CollectionFolder',
    'IsFolder': true,
    'CollectionType': ?stratosCollectionType(library),
    // The cover URL has no version; its update time stands in for a tag.
    'ImageTags': {
      if (cover != null)
        'Primary': jsonText(library['updatedAt'])?.hashCode.toRadixString(16) ??
            'cover',
    },
    'BackdropImageTags': const <String>[],
    'UserData': const {
      'PlaybackPositionTicks': 0,
      'IsFavorite': false,
      'Played': false,
    },
    stratosOriginalKey: library,
  };
}

/// Maps `GET /api/v1/libraries` into Jellyfin's `UserViews` answer.
Map<String, dynamic> stratosLibrariesToUserViews(
  Object? libraries, {
  StratosArtwork? artwork,
}) {
  final items = [
    if (libraries is List)
      for (final raw in libraries)
        if (asJsonMap(raw) case final library?)
          ?stratosLibraryToCollectionFolder(library, artwork: artwork),
  ];
  return {'Items': items, 'TotalRecordCount': items.length, 'StartIndex': 0};
}
