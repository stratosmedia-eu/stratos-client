import 'package:dio/dio.dart';
import 'package:server_stratos/server_stratos.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';
import 'stratos_test_client.dart';

void main() {
  test('list reads the account profiles and registers their avatars',
      () async {
    final server = FixtureServer({
      '/api/v1/accounts/me': FixtureServer.file('me'),
    });
    final client = stratosTestClient(server, profileId: null);

    final profiles = await client.profilesApi.list();

    expect(profiles.map((p) => p.name), ['Andrej', 'Amelie']);
    expect(profiles.first.hasPin, isTrue);
    expect(profiles.first.isServerAdmin, isTrue);
    expect(profiles.last.isKid, isTrue);
    expect(
      client.imageApi.getUserImageUrl(profiles.first.id),
      'https://stratos.example/api/v1/avatars/256/ringed-ocean.webp',
    );
  });

  test('selectProfile sends the PIN and acts as the profile', () async {
    final server = FixtureServer({
      'POST /api/v1/auth/profile': FixtureServer.file('profile'),
    });
    final client = stratosTestClient(server, profileId: null);

    final result = await client.selectProfile(testProfileId, pin: '1234');

    expect(result, isA<StratosProfileChosen>());
    expect(server.to('/api/v1/auth/profile').single.data, {
      'profileId': testProfileId,
      'pin': '1234',
    });
    expect(client.profileId, testProfileId);
    expect(client.userId, testProfileId);
    // The sign-in's refresh token stays.
    expect(client.session.tokens?.refreshToken, 'refresh-1');
    expect(client.accessToken, 'access-token');
  });

  test('a wrong PIN is rejected without a refresh or replay', () async {
    final server = FixtureServer({
      'POST /api/v1/auth/profile': (_) => FixtureServer.problem(
        401,
        'unauthorized',
        'The PIN is incorrect.',
        code: 'pin.incorrect',
      ),
    });
    final client = stratosTestClient(server, profileId: null);

    final result = await client.selectProfile(testProfileId, pin: '0000');

    expect(result, isA<StratosPinRejected>());
    expect((result as StratosPinRejected).code, 'pin.incorrect');
    expect(server.to('/api/v1/auth/refresh'), isEmpty);
    expect(server.to('/api/v1/auth/profile'), hasLength(1));
    expect(client.profileId, isNull);
  });

  test('too many wrong PINs read as locked', () async {
    final server = FixtureServer({
      'POST /api/v1/auth/profile': (_) => ResponseBody.fromString(
        '{"status":429}',
        429,
        headers: {
          'retry-after': ['900'],
          Headers.contentTypeHeader: ['application/problem+json'],
        },
      ),
    });
    final client = stratosTestClient(server, profileId: null);

    final result = await client.selectProfile(testProfileId, pin: '0000');

    expect(result, isA<StratosPinLocked>());
    expect((result as StratosPinLocked).retryAfter, const Duration(minutes: 15));
  });

  test('a wanted profile without a PIN is chosen before the next request',
      () async {
    final server = FixtureServer({
      'POST /api/v1/auth/profile': FixtureServer.file('profile'),
      '/api/v1/libraries': FixtureServer.file('libraries'),
    });
    final client = stratosTestClient(server, profileId: null)
      ..profileId = testProfileId;

    await client.userViewsApi.getUserViews();

    expect(server.requests.map((r) => r.uri.path), [
      '/api/v1/auth/profile',
      '/api/v1/libraries',
    ]);
    expect(
      server.to('/api/v1/libraries').single.headers['Authorization'],
      'Bearer access-token',
    );
  });

  test('a wanted profile that needs a PIN is asked for once', () async {
    final server = FixtureServer({
      'POST /api/v1/auth/profile': (_) => FixtureServer.problem(
        403,
        'forbidden',
        'PIN required',
        code: 'pin.required',
      ),
      '/api/v1/libraries': FixtureServer.file('libraries'),
    });
    final client = stratosTestClient(server, profileId: null)
      ..profileId = testProfileId;

    await client.userViewsApi.getUserViews();
    await client.userViewsApi.getUserViews();

    expect(server.to('/api/v1/auth/profile'), hasLength(1));
  });
}
