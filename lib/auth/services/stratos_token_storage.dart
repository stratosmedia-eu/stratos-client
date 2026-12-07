import 'dart:convert';

import 'package:server_core/server_core.dart';
import 'package:server_stratos/server_stratos.dart';

import '../../data/offline/connectivity_aware_media_server_client.dart';
import '../models/user.dart';
import '../store/authentication_store.dart';
import '../store/credential_store.dart';

/// The Stratos client inside [client] (which may be the app's connectivity
/// wrapper), or null for any other server.
StratosMediaServerClient? stratosClientOf(MediaServerClient client) {
  final online = client is ConnectivityAwareMediaServerClient
      ? client.onlineClient
      : client;
  return online is StratosMediaServerClient ? online : null;
}

/// Keeps a Stratos sign-in between app starts: the refresh token, account,
/// role and chosen profile ([StratosTokens.toStoredJson]) in Moonfin's
/// [CredentialStore], which is `flutter_secure_storage` (Android Keystore,
/// Keychain, libsecret, DPAPI), never the plain preferences that hold
/// Moonfin's other server state. The access token is never stored.
///
/// Every profile of the account shares the one sign-in, as Silo's household
/// does: the profiles are stored as users with the account id in
/// [PrivateUser.siloAccountId] and their PIN flag in
/// [PrivateUser.siloHasPin], so the server's user grid is the "who's
/// watching" picker.
class StratosTokenStorage {
  StratosTokenStorage(this._credentials);

  final CredentialStore _credentials;

  static String _key(String serverId, String accountId) =>
      'stratos.$serverId.$accountId';

  Future<StratosTokens?> read(String serverId, String accountId) async {
    final raw = await _credentials.getToken(_key(serverId, accountId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      return StratosTokens.fromStoredJson(
        json is Map<String, dynamic> ? json : null,
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> save(String serverId, String accountId, StratosTokens tokens) =>
      _credentials.saveToken(
        _key(serverId, accountId),
        jsonEncode(tokens.toStoredJson()),
      );

  Future<void> delete(String serverId, String accountId) =>
      _credentials.deleteToken(_key(serverId, accountId));

  /// Keeps the stored sign-in current: every refresh and profile switch is
  /// saved, and a sign-in the server refused or the person ended is deleted.
  void bind({
    required StratosMediaServerClient client,
    required String serverId,
    required String accountId,
    void Function()? onEnded,
  }) {
    client.session.onTokensChanged = (tokens) {
      save(serverId, accountId, tokens).ignore();
    };
    client.session.onSessionEnded = (_) {
      delete(serverId, accountId).ignore();
      onEnded?.call();
    };
    client.session.onCleared = () {
      delete(serverId, accountId).ignore();
    };
  }

  /// Whether [user] (a Stratos profile) needs its PIN before it can be used:
  /// it has one, and neither the live session nor the stored sign-in already
  /// acts as it (a refresh keeps the sign-in's profile, so a profile chosen
  /// once stays open across app starts).
  Future<bool> needsPin(PrivateUser user, MediaServerClient? client) async {
    if (!user.siloHasPin) return false;
    final accountId = user.siloAccountId;
    if (accountId == null) return false;
    final live = client == null ? null : stratosClientOf(client);
    final liveTokens = live?.session.tokens;
    if (liveTokens != null && liveTokens.accountId == accountId) {
      return liveTokens.profileId != user.id;
    }
    final stored = await read(user.serverId, accountId);
    return stored?.profileId != user.id;
  }

  /// Puts [user]'s account sign-in on [client] (from memory when it already
  /// holds it, else from storage) and, with [chooseProfile], asks for the
  /// user's profile before the next request. False when nothing is stored.
  Future<bool> restore({
    required MediaServerClient client,
    required PrivateUser user,
    bool chooseProfile = true,
    void Function()? onEnded,
  }) async {
    final stratos = stratosClientOf(client);
    final accountId = user.siloAccountId;
    if (stratos == null || accountId == null) return false;
    if (stratos.session.tokens?.accountId != accountId ||
        !stratos.session.canRefresh) {
      final stored = await read(user.serverId, accountId);
      if (stored == null) return false;
      stratos.session.setTokens(stored);
    }
    if (chooseProfile) {
      stratos.profileId = user.id;
      stratos.userId = user.id;
    }
    bind(
      client: stratos,
      serverId: user.serverId,
      accountId: accountId,
      onEnded: onEnded,
    );
    return true;
  }
}

/// Stores a Stratos account's profiles as the server's users.
class StratosHousehold {
  StratosHousehold(this._store);

  final AuthenticationStore _store;

  static final neverUsed = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  Future<List<PrivateUser>> store({
    required String serverId,
    required String accountId,
    required List<StratosProfile> profiles,
  }) async {
    final stored = {
      for (final user in _store.getUsers(serverId))
        if (user.siloAccountId == accountId) user.id: user,
    };
    final users = <PrivateUser>[];
    for (final profile in profiles) {
      final existing = stored[profile.id];
      final user = PrivateUser(
        id: profile.id,
        name: profile.name,
        serverId: serverId,
        accessToken: stratosAccessTokenPlaceholder,
        lastUsed: existing?.lastUsed ?? neverUsed,
        imageTag: profile.avatarUrl?.hashCode.toRadixString(16),
        // Stratos is administered from SSM; Moonfin's Jellyfin admin pages
        // stay off for it either way.
        isAdministrator: false,
        canDownload: false,
        siloAccountId: accountId,
        siloHasPin: profile.hasPin,
      );
      if (existing == null ||
          jsonEncode(existing.toJson()) != jsonEncode(user.toJson())) {
        await _store.putUser(user);
      }
      users.add(user);
    }
    final listed = {for (final p in profiles) p.id};
    for (final id in stored.keys) {
      if (!listed.contains(id)) await _store.removeUser(serverId, id);
    }
    return users;
  }
}
