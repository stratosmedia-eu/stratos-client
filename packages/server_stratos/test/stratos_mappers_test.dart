import 'package:server_stratos/server_stratos.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';

Map<String, dynamic> _json(String name) =>
    stratosFixture(name) as Map<String, dynamic>;

void main() {
  group('stratosItemToBaseItemDto', () {
    test('maps a film detail into a Jellyfin BaseItemDto', () {
      final artwork = StratosArtwork();
      final dto = stratosItemToBaseItemDto(
        _json('item-detail'),
        artwork: artwork,
      )!;

      expect(dto['Id'], '01a14589-dbb3-7d86-a9a5-2e0f84ef2e31');
      expect(dto['Name'], 'Zombieland Double Tap');
      expect(dto['Type'], 'Movie');
      expect(dto['MediaType'], 'Video');
      expect(dto['IsFolder'], isFalse);
      expect(dto['ProductionYear'], 2019);
      expect(dto['Genres'], ['Comedy']);
      expect(dto['RunTimeTicks'], 5941984 * 10000);
      expect(dto['Overview'], startsWith('Columbus, Tallahassee'));
      expect(dto['ImageTags'], {
        'Logo': 'e6e5da8f89e12ad365d44bd8dcb5b2b3',
        'Primary': '973f521ab3c522bed5502ccf8d5c1d4d',
      });
      expect(dto['BackdropImageTags'], [
        '38577bea7d7e372ee8a4d906c0613ba7',
        'feafa29ddb2ba9b6492361d26c0c4036',
        'a917db94791b13e9f471a8b0e54ab026',
      ]);
      expect(dto['UserData'], containsPair('Played', true));
      expect(dto['UserData'], containsPair('PlaybackPositionTicks', 0));
      expect(dto['_stratos'], isA<Map<String, dynamic>>());
    });

    test('cast gets synthetic ids whose photos are registered', () {
      final artwork = StratosArtwork();
      final dto = stratosItemToBaseItemDto(
        _json('item-detail'),
        artwork: artwork,
      )!;

      final people = (dto['People'] as List).cast<Map<String, dynamic>>();
      expect(people.map((p) => p['Name']), [
        'Jesse Eisenberg',
        'Woody Harrelson',
        'Emma Stone',
      ]);
      expect(people.first['Role'], 'Columbus');
      final id = people.first['Id'] as String;
      expect(id, startsWith('stratos-person:'));
      expect(
        artwork.urlFor(id),
        '/api/v1/items/01a14589-dbb3-7d86-a9a5-2e0f84ef2e31/people/0/image',
      );
    });

    test('streams become MediaStreams and one media source', () {
      final dto = stratosItemToBaseItemDto(_json('item-detail'))!;

      final streams = (dto['MediaStreams'] as List)
          .cast<Map<String, dynamic>>();
      expect(streams.map((s) => s['Type']), ['Video', 'Audio', 'Subtitle']);
      expect(streams.map((s) => s['Codec']), ['hevc', 'aac', 'subrip']);
      expect(streams.last['IsTextSubtitleStream'], isTrue);
      final sources = (dto['MediaSources'] as List)
          .cast<Map<String, dynamic>>();
      expect(sources.single['Id'], dto['Id']);
      expect(sources.single['RunTimeTicks'], dto['RunTimeTicks']);
    });

    test('an episode carries its series, season and numbers', () {
      final dto = stratosItemToBaseItemDto(_json('episode-detail'))!;

      expect(dto['Type'], 'Episode');
      expect(dto['SeriesId'], '01a14626-7387-7979-b9e5-fec207a77c72');
      expect(dto['SeriesName'], 'Young Sheldon');
      expect(dto['SeasonId'], '01a14626-73b7-7848-b696-d5a3ac06dcf7');
      expect(dto['ParentIndexNumber'], 3);
      expect(dto['IndexNumber'], 9);
    });

    test('a continue-watching entry keeps its position in ticks', () {
      final first = (stratosFixture('continue') as List).first
          as Map<String, dynamic>;
      final dto = stratosItemToBaseItemDto(first)!;

      final userData = dto['UserData'] as Map<String, dynamic>;
      expect(userData['PlaybackPositionTicks'], 1640957 * 10000);
      expect(userData['Played'], isFalse);
      expect(userData['PlayedPercentage'], closeTo(64.4, 0.1));
    });

    test('season numbers come from the title while the API has none', () {
      final seasons = stratosItemsToBaseItems(_json('seasons')['items']);

      expect(seasons.map((s) => s['Type']), everyElement('Season'));
      expect(seasons.map((s) => s['IndexNumber']), [1, 2, 3]);
      expect(seasons.first['SeriesName'], 'Young Sheldon');
    });

    test('an answer without an id maps to nothing', () {
      expect(stratosItemToBaseItemDto({'title': 'x'}), isNull);
      expect(stratosItemsToBaseItems([{'title': 'x'}, 'junk', null]), isEmpty);
    });

    test('kind filter keeps only kinds Stratos can filter by', () {
      expect(stratosKindFilter(['Movie', 'Series']), 'movie,series');
      expect(stratosKindFilter(['MusicAlbum']), isNull);
      expect(stratosKindFilter(null), isNull);
    });
  });

  group('library mapper', () {
    test('libraries become collection folders with their cover', () {
      final artwork = StratosArtwork();
      final views = stratosLibrariesToUserViews(
        stratosFixture('libraries'),
        artwork: artwork,
      );

      final items = (views['Items'] as List).cast<Map<String, dynamic>>();
      expect(views['TotalRecordCount'], 2);
      expect(items.map((i) => i['Name']), ['Movies', 'Series']);
      expect(items.map((i) => i['CollectionType']), ['movies', 'tvshows']);
      expect(items.first['Type'], 'CollectionFolder');
      expect(items.first['ImageTags'], contains('Primary'));
      expect(
        artwork.urlFor(items.first['Id'] as String),
        '/api/v1/libraries/01a14589-ce64-769d-9159-7092999dd363/cover',
      );
    });

    test('collection type falls back to the media type', () {
      expect(stratosCollectionType({'mediaType': 'music'}), 'music');
      expect(stratosCollectionType({'mediaType': 'ebook'}), 'books');
      expect(stratosCollectionType({'mediaType': 'unknown'}), isNull);
    });
  });
}
