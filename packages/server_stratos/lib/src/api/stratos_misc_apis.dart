import 'package:server_core/server_core.dart';

/// Throws for a member of a Moonfin API that Stratos has no counterpart for
/// yet, so an unexpected call is a readable error naming the member. A class
/// answers its whole interface this way from `noSuchMethod`.
Never stratosUnsupported(String api, Invocation invocation) {
  final name = invocation.memberName
      .toString()
      .replaceFirst('Symbol("', '')
      .replaceFirst('")', '')
      .replaceFirst('=', '');
  throw UnsupportedError('$api.$name is not supported on Stratos');
}

/// Other devices' sessions and remote control: not on Stratos yet.
class StratosSessionApi implements SessionApi {
  const StratosSessionApi();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      stratosUnsupported('SessionApi', invocation);
}

/// Instant Mix: always empty (Stratos has no music radio yet).
class StratosInstantMixApi implements InstantMixApi {
  const StratosInstantMixApi();

  @override
  Future<Map<String, dynamic>> getInstantMix(
    String itemId, {
    int? limit,
  }) async => {'Items': <Map<String, dynamic>>[], 'TotalRecordCount': 0};
}

/// Display preferences kept in memory for the session (Stratos stores no
/// per-client view settings yet).
class StratosDisplayPreferencesApi implements DisplayPreferencesApi {
  final Map<String, DisplayPreferences> _saved = {};

  static String _key(String id, String? client) => '$id:${client ?? ''}';

  @override
  Future<DisplayPreferences> getDisplayPreferences(
    String id, {
    String? client,
  }) async => _saved[_key(id, client)] ?? DisplayPreferences(id: id);

  @override
  Future<void> saveDisplayPreferences(
    String id,
    DisplayPreferences prefs, {
    String? client,
  }) async {
    _saved[_key(id, client)] = prefs;
  }
}
