import 'package:server_core/server_core.dart';
import 'package:server_stratos/server_stratos.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';
import 'stratos_test_client.dart';

void main() {
  test('authenticateByName signs in with e-mail, password and device',
      () async {
    final server = FixtureServer({
      'POST /api/v1/auth/sign-in': FixtureServer.file('signin'),
    });
    final client = StratosMediaServerClient(
      baseUrl: 'https://stratos.example',
      deviceInfo: stratosTestDevice,
      httpClientAdapter: server,
    );

    final result = await client.authApi.authenticateByName(
      ' viewer@example.com ',
      'secret',
    );

    final request = server.to('/api/v1/auth/sign-in').single;
    expect(request.headers['Authorization'], isNull);
    expect(request.data, {
      'email': 'viewer@example.com',
      'password': 'secret',
      'device': {
        'deviceId': stratosTestDevice.id,
        'name': 'Test',
        'client': 'Stratos Media Player',
        'clientVersion': '0.1.0',
      },
    });
    expect(result['AccessToken'], 'access-token');
    expect(result['User'], containsPair(stratosAccountIdKey, testAccountId));
    expect(client.session.tokens?.refreshToken, 'refresh-token');
    expect(client.profileId, isNull);
  });

  test('a device id that is not a UUID is sent as a stable UUID', () async {
    final server = FixtureServer({
      'POST /api/v1/auth/sign-in': FixtureServer.file('signin'),
    });
    StratosMediaServerClient client() => StratosMediaServerClient(
      baseUrl: 'https://stratos.example',
      deviceInfo: const DeviceInfo(
        id: 'android-tv-1234',
        name: 'TV',
        appName: 'Stratos Media Player',
        appVersion: '0.1.0',
      ),
      httpClientAdapter: server,
    );
    await client().authApi.authenticateByName('a@example.com', 'x');
    await client().authApi.authenticateByName('a@example.com', 'x');

    final ids = [
      for (final r in server.to('/api/v1/auth/sign-in'))
        ((r.data as Map)['device'] as Map)['deviceId'],
    ];
    expect(
      ids.first,
      matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
    );
    expect(ids.last, ids.first);
  });

  test('Quick Connect is unavailable', () async {
    final client = stratosTestClient(FixtureServer({}));
    await expectLater(
      client.authApi.initiateQuickConnect(),
      throwsA(isA<QuickConnectUnavailableError>()),
    );
  });
}
