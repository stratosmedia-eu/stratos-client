import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/util/server_url.dart';
import 'package:playback_jellyfin/playback_jellyfin.dart';
import 'package:server_core/server_core.dart';

class _FakeClient extends Fake implements MediaServerClient {
  _FakeClient(this.serverType);

  @override
  final ServerType serverType;

  @override
  String get baseUrl => 'https://media.example.org';

  @override
  String? get accessToken => 'secret-access-token';
}

void main() {
  const url = 'https://media.example.org/api/v1/items/1/images/primary?w=300';

  test('tokenAuthedUrl leaves a Stratos URL without any token', () {
    final result = tokenAuthedUrl(_FakeClient(ServerType.stratos), url)!;
    expect(result, url);
    final lower = result.toLowerCase();
    expect(lower, isNot(contains('apikey')));
    expect(lower, isNot(contains('api_key')));
    expect(lower, isNot(contains('secret-access-token')));
  });

  test('tokenAuthedUrl keeps Jellyfin, Emby and Plex URL auth', () {
    expect(tokenAuthedUrl(_FakeClient(ServerType.jellyfin), url),
        '$url&ApiKey=secret-access-token');
    expect(tokenAuthedUrl(_FakeClient(ServerType.emby), url),
        '$url&api_key=secret-access-token');
  });

  test('only Stratos refuses the token in a URL', () {
    for (final type in ServerType.values) {
      expect(type.acceptsTokenInUrl, type != ServerType.stratos);
    }
  });

  test('the stream resolver keeps a Stratos plan URL exactly as given', () {
    const planUrl =
        'https://media.example.org/api/v1/items/1/stream?token=AgEBoU';
    final stratos = JellyfinMediaStreamResolver.authorizeUrl(
      _FakeClient(ServerType.stratos),
      planUrl,
    );
    expect(stratos, planUrl);
    expect(stratos.toLowerCase(), isNot(contains('apikey')));
    expect(stratos, isNot(contains('secret-access-token')));
    expect(
      JellyfinMediaStreamResolver.authorizeUrl(
        _FakeClient(ServerType.jellyfin),
        'https://media.example.org/Videos/1/stream',
      ),
      'https://media.example.org/Videos/1/stream?ApiKey=secret-access-token',
    );
  });
}
