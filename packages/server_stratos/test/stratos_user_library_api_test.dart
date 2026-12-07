import 'package:server_core/server_core.dart';
import 'package:test/test.dart';

import 'fixture_server.dart';
import 'stratos_test_client.dart';

void main() {
  const itemId = '01a14626-5f0e-7981-99c4-850e33f64bb0';
  const path = '/api/v1/accounts/me/continue/$itemId/hidden';

  test('a Stratos server hides from Continue watching on its own', () {
    final client = stratosTestClient(FixtureServer({}));

    expect(client.userLibraryApi, isA<ResumeVisibilityApi>());
  });

  test('hiding puts the item on the native hidden route, nothing else', () async {
    final server = FixtureServer({'PUT $path': (_) => FixtureServer.empty(204)});
    final api = stratosTestClient(server).userLibraryApi as ResumeVisibilityApi;

    await api.setHiddenFromResume(itemId, hidden: true);

    final request = server.requests.single;
    expect(request.method, 'PUT');
    expect(request.uri.path, path);
    expect(request.headers['Authorization'], 'Bearer access-1');
  });

  test('showing again deletes the hidden mark', () async {
    final server = FixtureServer({
      'DELETE $path': (_) => FixtureServer.empty(204),
    });
    final api = stratosTestClient(server).userLibraryApi as ResumeVisibilityApi;

    await api.setHiddenFromResume(itemId, hidden: false);

    expect(server.requests.single.method, 'DELETE');
    expect(server.requests.single.uri.path, path);
  });
}
