import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';

const _info = {
  'id': '01a14444-7000-7000-8000-000000000001',
  'name': 'Living room',
  'version': '0.1.0',
  'publicKey': 'MCowBQYDK2VwAyEA',
  'setupRequired': false,
};

void main() {
  test('a server answering /api/v1/system/info as Stratos is Stratos',
      () async {
    final server = FixtureServer({
      '/api/v1/system/info': FixtureServer.body(_info),
      // Its Jellyfin-compatible routes answer too; the native API wins.
      '/System/Info/Public': FixtureServer.body({
        'Id': 'x',
        'ServerName': 'Living room',
        'Version': '10.11.0',
        'ProductName': 'Jellyfin Server',
      }),
    });
    final dio = Dio()..httpClientAdapter = server;

    final result = await probeServerPublicInfo(dio, 'https://stratos.example/');

    expect(result, isNotNull);
    expect(result!.serverType, ServerType.stratos);
    expect(result.resolvedBaseUrl, 'https://stratos.example');
    expect(result.info['ServerName'], 'Living room');
    expect(result.info['Version'], '0.1.0');
    expect(result.info['ProductName'], 'Stratos');
    expect(result.info['StartupWizardCompleted'], isTrue);
    expect(server.to('/System/Info/Public'), isEmpty);
  });

  test('an answer without a public key is not Stratos', () {
    expect(isStratosSystemInfo({..._info}..remove('publicKey')), isFalse);
    expect(isStratosSystemInfo({'id': 'x'}), isFalse);
    expect(isStratosSystemInfo(_info), isTrue);
  });

  test('a plain Jellyfin server stays Jellyfin', () async {
    final server = FixtureServer({
      '/System/Info/Public': FixtureServer.body({
        'Id': 'abc',
        'ServerName': 'Jelly',
        'Version': '10.11.0',
        'ProductName': 'Jellyfin Server',
      }),
    });
    final dio = Dio()..httpClientAdapter = server;

    final result = await probeServerPublicInfo(dio, 'https://jelly.example');

    expect(result?.serverType, ServerType.jellyfin);
  });

  test('ServerType knows Stratos', () {
    expect(ServerType.stratos.productName, 'Stratos');
    expect(ServerType.detect('Stratos', '0.1.0'), ServerType.stratos);
  });
}
