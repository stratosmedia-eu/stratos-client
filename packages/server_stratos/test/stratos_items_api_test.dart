import 'package:server_stratos/server_stratos.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';
import 'stratos_test_client.dart';

void main() {
  test('library list reads /libraries', () async {
    final server = FixtureServer({
      '/api/v1/libraries': FixtureServer.file('libraries'),
    });
    final client = stratosTestClient(server);

    final views = await client.userViewsApi.getUserViews();

    expect((views['Items'] as List), hasLength(2));
    expect(
      server.to('/api/v1/libraries').single.headers['Authorization'],
      'Bearer access-1',
    );
  });

  test('home rows: resume, next up and latest per library', () async {
    final server = FixtureServer({
      '/api/v1/accounts/me/continue': FixtureServer.file('continue'),
      '/api/v1/accounts/me/next-up': FixtureServer.file('next-up'),
      '/api/v1/items/latest': FixtureServer.file('latest'),
    });
    final client = stratosTestClient(server);

    final resume = await client.itemsApi.getResumeItems(limit: 10);
    final nextUp = await client.itemsApi.getNextUp(limit: 10);
    final latest = await client.itemsApi.getLatestItems(
      parentId: '01a14589-ce64-769d-9159-7092999dd363',
      limit: 16,
    );

    expect(resume['Items'], hasLength(5));
    expect(nextUp['Items'], hasLength(1));
    expect(latest['Items'], hasLength(3));
    final latestQuery = server.to('/api/v1/items/latest').single.uri;
    expect(latestQuery.queryParameters, {
      'libraryId': '01a14589-ce64-769d-9159-7092999dd363',
      'limit': '16',
    });
  });

  test('next up for one series asks the server, no client filter', () async {
    final server = FixtureServer({
      '/api/v1/accounts/me/next-up': FixtureServer.file('next-up'),
    });
    final client = stratosTestClient(server);

    // The fixture's item is of another series: it is still returned, since
    // the server decides, the client does not filter.
    final page = await client.itemsApi.getNextUp(seriesId: 'any-series');

    expect(page['Items'], hasLength(1));
    final request = server.to('/api/v1/accounts/me/next-up').single;
    expect(request.uri.queryParameters, {'seriesId': 'any-series'});
  });

  test('next up for a series the server 404s is empty', () async {
    final server = FixtureServer({});
    final client = stratosTestClient(server);

    final page = await client.itemsApi.getNextUp(seriesId: 'gone');

    expect(page['Items'], isEmpty);
  });

  test('getItems pages through /items with mapped sort and kind', () async {
    final server = FixtureServer({
      '/api/v1/items': FixtureServer.file('items-page'),
    });
    final client = stratosTestClient(server);

    final page = await client.itemsApi.getItems(
      parentId: 'lib',
      recursive: true,
      includeItemTypes: ['Movie'],
      sortBy: 'SortName',
      sortOrder: 'Ascending',
      startIndex: 0,
      limit: 3,
    );

    expect(page['TotalRecordCount'], 488);
    expect(page['Items'], hasLength(3));
    expect(server.requests.single.uri.queryParameters, {
      'parentId': 'lib',
      'recursive': 'true',
      'type': 'movie',
      'sort': 'title',
      'order': 'asc',
      'page': '1',
      'pageSize': '3',
    });
  });

  test('Jellyfin sort names map onto the API keys; unknown ones send none', () async {
    const expected = {
      'SortName': 'title',
      'Name': 'title',
      'DateCreated,SortName': 'dateAdded',
      'ProductionYear': 'year',
      'PremiereDate,SortName': 'year',
      'IndexNumber': 'indexNumber',
      'DatePlayed,SortName': 'lastPlayed',
      'Random': 'random',
      'CommunityRating,SortName': null,
      'CriticRating': null,
      'Runtime': null,
      'PlayCount': null,
      'OfficialRating': null,
      'DateLastContentAdded': null,
    };
    for (final entry in expected.entries) {
      final server = FixtureServer({
        '/api/v1/items': FixtureServer.file('items-page'),
      });
      final client = stratosTestClient(server);
      await client.itemsApi.getItems(sortBy: entry.key, limit: 3);
      expect(
        server.requests.single.uri.queryParameters['sort'],
        entry.value,
        reason: entry.key,
      );
    }
  });

  test('a window that crosses a page boundary reads two pages', () async {
    final server = FixtureServer({
      '/api/v1/items': FixtureServer.file('items-page'),
    });
    final client = stratosTestClient(server);

    final page = await client.itemsApi.getItems(startIndex: 4, limit: 3);

    expect(server.requests.map((r) => r.uri.queryParameters['page']), [
      '2',
      '3',
    ]);
    expect(page['StartIndex'], 4);
    expect(page['Items'], hasLength(3));
  });

  test('a filter Stratos cannot apply answers empty, not unfiltered',
      () async {
    final server = FixtureServer({});
    final client = stratosTestClient(server);

    final byGenre = await client.itemsApi.getItems(genres: ['Comedy']);
    final music = await client.itemsApi.getItems(
      includeItemTypes: ['MusicAlbum'],
    );

    expect(byGenre['Items'], isEmpty);
    expect(music['Items'], isEmpty);
    expect(server.requests, isEmpty);
  });

  test('a search term goes to /search', () async {
    final server = FixtureServer({
      '/api/v1/search': FixtureServer.file('items-page'),
    });
    final client = stratosTestClient(server);

    await client.itemsApi.getItems(searchTerm: ' bond ', limit: 20);

    expect(server.requests.single.uri.queryParameters['q'], 'bond');
  });

  test('seasons and episodes come from the children of a series', () async {
    final server = FixtureServer({
      '/api/v1/items': FixtureServer.file('seasons'),
    });
    final client = stratosTestClient(server);

    final seasons = await client.itemsApi.getSeasons('series-1');

    expect(seasons['Items'], hasLength(3));
    expect(server.requests.single.uri.queryParameters, {
      'parentId': 'series-1',
      'sort': 'indexNumber',
      'order': 'asc',
      'page': '1',
      'pageSize': '100',
    });
  });

  test('an item detail and a library id both answer', () async {
    final server = FixtureServer({
      '/api/v1/libraries': FixtureServer.file('libraries'),
      '/api/v1/items/01a14589-dbb3-7d86-a9a5-2e0f84ef2e31':
          FixtureServer.file('item-detail'),
    });
    final client = stratosTestClient(server);
    await client.userViewsApi.getUserViews();

    final film = await client.itemsApi.getItem(
      '01a14589-dbb3-7d86-a9a5-2e0f84ef2e31',
    );
    final library = await client.itemsApi.getItem(
      '01a14589-ce64-769d-9159-7092999dd363',
    );

    expect(film['Type'], 'Movie');
    expect(library['Type'], 'CollectionFolder');
  });

  test('missing features answer empty instead of failing', () async {
    final client = stratosTestClient(FixtureServer({}));

    expect((await client.itemsApi.getSimilarItems('x'))['Items'], isEmpty);
    expect((await client.itemsApi.getGenres())['Items'], isEmpty);
    expect((await client.itemsApi.getPlaylists())['Items'], isEmpty);
    expect(await client.itemsApi.getSpecialFeatures('x'), isEmpty);
    expect((await client.liveTvApi.getChannels())['Items'], isEmpty);
  });

  group('images', () {
    test('item images use the native image route with the tag', () {
      final client = stratosTestClient(FixtureServer({}));
      final images = client.imageApi;

      expect(
        images.getPrimaryImageUrl('item-1', maxWidth: 300, tag: 'abc'),
        'https://stratos.example/api/v1/items/item-1/images/primary?maxWidth=300&tag=abc',
      );
      expect(
        images.getBackdropImageUrl('item-1', index: 2, tag: 't'),
        'https://stratos.example/api/v1/items/item-1/images/backdrop?index=2&tag=t',
      );
      expect(
        images.getLogoImageUrl('item-1'),
        'https://stratos.example/api/v1/items/item-1/images/logo',
      );
      expect(images.getChapterImageUrl('item-1', index: 1), isEmpty);
    });

    test('artwork requests carry the bearer token for this server only',
        () async {
      // Its own address: other tests' clients stay registered.
      const base = 'https://artwork.example';
      final client = StratosMediaServerClient(
        baseUrl: base,
        deviceInfo: stratosTestDevice,
        httpClientAdapter: FixtureServer({}),
      )..session.setTokens(
          StratosTokens(
            accessToken: 'access-9',
            refreshToken: 'refresh-9',
            expiresAt: DateTime.now().add(const Duration(minutes: 15)),
            accountId: testAccountId,
            role: 'viewer',
            profileId: testProfileId,
          ),
        );
      const image = '$base/api/v1/items/x/images/primary';

      expect(
        StratosArtworkAuth.headersFor(image),
        containsPair('Authorization', 'Bearer access-9'),
      );
      expect(StratosArtworkAuth.headersFor('https://other.example/a.jpg'),
          isNull);
      client.dispose();
      expect(StratosArtworkAuth.headersFor(image), isNull);
    });
  });
}
