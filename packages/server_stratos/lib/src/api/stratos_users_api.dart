import 'package:server_core/server_core.dart';

import '../mappers/stratos_item_mapper.dart';
import '../stratos_session.dart';
import 'stratos_profiles_api.dart';

/// Moonfin's "current user" is the chosen Stratos profile.
class StratosUsersApi implements UsersApi {
  StratosUsersApi(this._profiles, this._session, this._artwork);

  final StratosProfilesApi _profiles;
  final StratosSession _session;
  final StratosArtwork _artwork;

  UserConfiguration _configuration = const UserConfiguration();

  /// Maps a profile into the `UserDto` shape. Avatars are registered under
  /// the profile id, which is what Moonfin asks [ImageApi] for.
  ServerUser toServerUser(StratosProfile profile) {
    _artwork.register(profile.id, profile.avatarUrl);
    return ServerUser(
      id: profile.id,
      name: profile.name,
      primaryImageTag: profile.avatarUrl?.hashCode.toRadixString(16),
      hasPassword: profile.hasPin,
      // Stratos is administered from SSM, never from Jellyfin's admin pages
      // (FeatureDetector.supportsAdmin is off), so no Jellyfin admin right.
      policy: const UserPolicy(),
      configuration: _configuration,
      raw: {
        'Id': profile.id,
        'Name': profile.name,
        'StratosRole': profile.role,
        'StratosIsKid': profile.isKid,
      },
    );
  }

  @override
  Future<ServerUser> getCurrentUser() async {
    final profiles = await _profiles.list();
    final current = _session.tokens?.profileId;
    final profile = profiles.where((p) => p.id == current).firstOrNull;
    if (profile == null) {
      // Signed in, no profile chosen yet: the account stands in.
      final accountId = _session.tokens?.accountId ?? '';
      return ServerUser(id: accountId, name: '', policy: const UserPolicy());
    }
    return toServerUser(profile);
  }

  @override
  Future<List<AccessSchedule>?> getAccessSchedules(String userId) async =>
      null;

  @override
  Future<UserConfiguration> getUserConfiguration() async => _configuration;

  /// Kept in memory only: Stratos has no Jellyfin-style user configuration.
  @override
  Future<void> updateUserConfiguration(UserConfiguration config) async {
    _configuration = config;
  }
}
