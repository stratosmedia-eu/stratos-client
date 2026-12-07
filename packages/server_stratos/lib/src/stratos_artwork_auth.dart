import 'package:server_core/server_core.dart';

/// Stratos images need the bearer token (`/api/v1/items/{id}/images/…` is a
/// 401 without it), but Moonfin's artwork transport fetches plain URLs. Each
/// Stratos client registers here; the transport asks [headersFor] for every
/// artwork URL and adds the token only for a URL of a registered server.
abstract final class StratosArtworkAuth {
  static final List<ProfileAwareClient> _clients = [];
  static final Map<ProfileAwareClient, String Function()> _bases = {};

  static void register(ProfileAwareClient client, String Function() baseUrl) {
    _clients.add(client);
    _bases[client] = baseUrl;
  }

  static void unregister(ProfileAwareClient client) {
    _clients.remove(client);
    _bases.remove(client);
  }

  /// The headers [url] needs, or null when it is not a Stratos server's.
  static Map<String, String>? headersFor(String url) {
    for (final client in _clients.reversed) {
      final base = _bases[client]?.call();
      if (base == null || base.isEmpty) continue;
      final prefix = base.endsWith('/') ? base : '$base/';
      if (url.startsWith(prefix)) {
        final headers = client.authHeaders();
        return headers.isEmpty ? null : headers;
      }
    }
    return null;
  }
}
