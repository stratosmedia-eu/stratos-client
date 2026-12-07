import 'json_body.dart';

/// Stratos's public, unauthenticated system info endpoint (native API).
const stratosSystemInfoPath = '/api/v1/system/info';

/// Whether [data] is the body of Stratos's `GET /api/v1/system/info`
/// (`ServerInfoDto`: `id`, `name`, `version` and the server's Ed25519
/// `publicKey`). The public key is what tells it apart from other servers
/// that happen to answer the same path.
bool isStratosSystemInfo(Map<String, dynamic>? data) =>
    data != null &&
    jsonText(data['id']) != null &&
    data['name'] is String &&
    jsonText(data['version']) != null &&
    jsonText(data['publicKey']) != null;

/// Folds Stratos's `ServerInfoDto` into the Jellyfin `PublicSystemInfo`
/// keys Moonfin reads (`Id`, `ServerName`, `Version`, `ProductName`,
/// `StartupWizardCompleted`). The native values stay under `Stratos*` keys.
Map<String, dynamic> stratosPublicInfoToJellyfinShape(
  Map<String, dynamic> info,
) {
  final setupRequired = info['setupRequired'];
  return {
    'Id': jsonText(info['id']),
    'ServerName': jsonText(info['name']) ?? 'Stratos',
    'Version': jsonText(info['version']) ?? '',
    'ProductName': 'Stratos',
    'StartupWizardCompleted': setupRequired is bool ? !setupRequired : true,
    'StratosPublicKey': info['publicKey'],
    if (info['localUrls'] is List) 'LocalAddresses': info['localUrls'],
  };
}
