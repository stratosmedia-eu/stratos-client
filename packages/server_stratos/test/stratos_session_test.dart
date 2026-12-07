import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:server_stratos/server_stratos.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';
import 'stratos_test_client.dart';

ResponseBody Function(RequestOptions) _tokens(String access, String refresh) =>
    FixtureServer.body({
      'accessToken': access,
      'expiresAt': '2026-11-22T15:15:00Z',
      'accountId': testAccountId,
      'role': 'serverAdmin',
      'profileId': testProfileId,
      'refreshToken': refresh,
      'refreshTokenExpiresAt': '2026-12-22T15:00:00Z',
    });

void main() {
  group('StratosTokens', () {
    test('fromResponse reads a recorded sign-in answer', () {
      final tokens = StratosTokens.fromResponse(
        stratosFixture('signin') as Map<String, dynamic>,
      )!;
      expect(tokens.accessToken, 'access-token');
      expect(tokens.refreshToken, 'refresh-token');
      expect(tokens.accountId, testAccountId);
      expect(tokens.profileId, isNull);
      expect(tokens.expiresAt.isUtc, isTrue);
    });

    test('a profile switch keeps the sign-in refresh token', () {
      final signIn = StratosTokens.fromResponse(
        stratosFixture('signin') as Map<String, dynamic>,
      );
      final profile = StratosTokens.fromResponse(
        stratosFixture('profile') as Map<String, dynamic>,
        previous: signIn,
      )!;
      expect(profile.refreshToken, 'refresh-token');
      expect(profile.profileId, testProfileId);
      expect(profile.role, 'serverAdmin');
      expect(profile.refreshTokenExpiresAt, signIn!.refreshTokenExpiresAt);
    });

    test('the stored form never holds the access token', () {
      final tokens = StratosTokens.fromResponse(
        stratosFixture('profile') as Map<String, dynamic>,
        previous: StratosTokens.fromResponse(
          stratosFixture('signin') as Map<String, dynamic>,
        ),
      )!;
      final stored = jsonEncode(tokens.toStoredJson());
      expect(stored, isNot(contains('access-token')));
      final restored = StratosTokens.fromStoredJson(
        jsonDecode(stored) as Map<String, dynamic>,
      )!;
      expect(restored.accessToken, isEmpty);
      expect(restored.refreshToken, 'refresh-token');
      expect(restored.profileId, testProfileId);
      expect(restored.needsRefresh(DateTime.now()), isTrue);
    });
  });

  group('StratosSession through the client', () {
    test('an expiring token is refreshed once before concurrent requests',
        () async {
      final server = FixtureServer({
        'POST /api/v1/auth/refresh': _tokens('access-2', 'refresh-2'),
        '/api/v1/libraries': FixtureServer.body([]),
      });
      final client = stratosTestClient(
        server,
        expiresAt: stratosTestNow.add(const Duration(seconds: 30)),
      );
      final saved = <StratosTokens>[];
      client.session.onTokensChanged = saved.add;

      await Future.wait([
        client.userViewsApi.getUserViews(),
        client.userViewsApi.getUserViews(),
      ]);

      expect(server.to('/api/v1/auth/refresh'), hasLength(1));
      final refreshBody = server.to('/api/v1/auth/refresh').single.data;
      expect(refreshBody, {'refreshToken': 'refresh-1'});
      expect(
        server.to('/api/v1/libraries').map((r) => r.headers['Authorization']),
        everyElement('Bearer access-2'),
      );
      expect(saved.single.refreshToken, 'refresh-2');
    });

    test('a 401 refreshes and replays the request once', () async {
      var calls = 0;
      final server = FixtureServer({
        'POST /api/v1/auth/refresh': _tokens('access-2', 'refresh-2'),
        '/api/v1/libraries': (options) {
          calls++;
          return options.headers['Authorization'] == 'Bearer access-2'
              ? FixtureServer.json(200, '[]')
              : FixtureServer.problem(401, 'unauthorized', 'expired');
        },
      });
      final client = stratosTestClient(server);

      final views = await client.userViewsApi.getUserViews();

      expect(views['Items'], isEmpty);
      expect(calls, 2);
      expect(client.accessToken, 'access-2');
    });

    test('a refused refresh ends the sign-in', () async {
      final server = FixtureServer({
        'POST /api/v1/auth/refresh': (_) =>
            FixtureServer.problem(401, 'unauthorized', 'revoked'),
        '/api/v1/libraries': (_) =>
            FixtureServer.problem(401, 'unauthorized', 'expired'),
      });
      final client = stratosTestClient(server);
      StratosSessionEnd? ended;
      client.session.onSessionEnded = (reason) => ended = reason;

      await expectLater(
        client.userViewsApi.getUserViews(),
        throwsA(isA<DioException>()),
      );
      expect(ended, StratosSessionEnd.rejected);
      expect(client.session.tokens, isNull);
    });

    test('sign-out ends the sign-in on the server and forgets it', () async {
      final server = FixtureServer({
        'POST /api/v1/auth/sign-out': (_) => FixtureServer.empty(204),
      });
      final client = stratosTestClient(server);
      var cleared = false;
      client.session.onCleared = () => cleared = true;

      await client.authApi.logout();

      final request = server.to('/api/v1/auth/sign-out').single;
      expect(request.headers['Authorization'], 'Bearer access-1');
      expect(client.session.tokens, isNull);
      expect(cleared, isTrue);
    });
  });
}
