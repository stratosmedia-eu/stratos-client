import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import 'api/stratos_auth_api.dart';
import 'api/stratos_image_api.dart';
import 'api/stratos_items_api.dart';
import 'api/stratos_live_tv_api.dart';
import 'api/stratos_misc_apis.dart';
import 'api/stratos_playback_api.dart';
import 'api/stratos_profiles_api.dart';
import 'api/stratos_system_api.dart';
import 'api/stratos_user_library_api.dart';
import 'api/stratos_user_views_api.dart';
import 'api/stratos_users_api.dart';
import 'mappers/stratos_item_mapper.dart';
import 'stratos_artwork_auth.dart';
import 'stratos_session.dart';
import 'stratos_session_interceptor.dart';

/// What the app stores as a Stratos profile's access token. The real one
/// lives in memory only (security.md); the generic session code needs a
/// non-empty value, and this client ignores it when it is set back.
const stratosAccessTokenPlaceholder = 'stratos-session';

/// Moonfin's client for a Stratos Media Server, speaking only its native
/// `/api/v1` (a native token is refused on the Jellyfin-compatible routes,
/// and theirs here).
///
/// [baseUrl] is the server origin (plus any reverse-proxy prefix) without
/// `/api/v1`. A sign-in opens the account ([authApi]); Moonfin's user is the
/// profile chosen on it ([selectProfile]), so [userId] and [profileId] hold
/// the same id once one is chosen. Every request carries the bearer token,
/// renewed before it expires and after a 401.
class StratosMediaServerClient extends MediaServerClient
    implements ProfileAwareClient {
  StratosMediaServerClient({
    required String baseUrl,
    required this.deviceInfo,
    this.platform,
    HttpClientAdapter? httpClientAdapter,
    DateTime Function()? clock,
  }) : session = StratosSession(clock: clock),
       _dio = _newDio(baseUrl),
       _authDio = _newDio(baseUrl) {
    _baseUrl = baseUrl;
    for (final dio in [_dio, _authDio]) {
      configureServerDio(dio);
      if (httpClientAdapter != null) dio.httpClientAdapter = httpClientAdapter;
      dio.interceptors.add(redirectInterceptor(dio, sameOriginOnly: true));
    }
    _dio.interceptors.add(
      StratosSessionInterceptor(
        _dio,
        _authDio,
        session,
        beforeSend: _ensureWantedProfile,
      ),
    );
    for (final dio in [_dio, _authDio]) {
      dio.interceptors.add(_logging());
    }
    StratosArtworkAuth.register(this, () => _baseUrl);
  }

  static Dio _newDio(String baseUrl) => Dio(
    BaseOptions(
      baseUrl: baseUrl,
      followRedirects: false,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(minutes: 3),
      contentType: Headers.jsonContentType,
    ),
  );

  final Dio _dio;
  final Dio _authDio;

  @override
  final DeviceInfo deviceInfo;

  /// The platform the app runs on (`Android TV`, `Linux`, …), for picking
  /// the server's built-in device profile.
  final String? platform;

  /// The sign-in's tokens (see [StratosSession]).
  final StratosSession session;

  /// Artwork not at an item's image route (covers, avatars, cast photos).
  final StratosArtwork artwork = StratosArtwork();

  late String _baseUrl;
  String? _userId;
  String? _wantedProfileId;
  Future<void>? _choosingProfile;
  String? _wantedRefused;

  InterceptorsWrapper _logging() => InterceptorsWrapper(
    onRequest: (options, handler) {
      // The path only: stream and image URLs never pass through here, but a
      // query could still carry something that is not for a log.
      ServerLog.network('→ ${options.method} ${options.uri.path}');
      handler.next(options);
    },
    onResponse: (response, handler) {
      final options = response.requestOptions;
      ServerLog.network(
        '← ${response.statusCode} ${options.method} ${options.uri.path}',
      );
      handler.next(response);
    },
    onError: (error, handler) {
      final options = error.requestOptions;
      ServerLog.network(
        '✗ ${options.method} ${options.uri.path} '
        '(${error.response?.statusCode ?? error.type.name})',
        level: ServerLogLevel.error,
      );
      handler.next(error);
    },
  );

  /// This client's HTTP stack (bearer token and refresh included), for code
  /// that calls `/api/v1` routes no API class covers.
  Dio get dio => _dio;

  @override
  ServerType get serverType => ServerType.stratos;

  @override
  String get baseUrl => _baseUrl;

  @override
  set baseUrl(String url) {
    _baseUrl = url;
    _dio.options.baseUrl = url;
    _authDio.options.baseUrl = url;
  }

  /// The current access token (profile-scoped once a profile is chosen).
  /// Setting one from outside replaces the session with a token that cannot
  /// be refreshed; the app restores full sessions with
  /// [StratosSession.setTokens].
  @override
  String? get accessToken => session.accessToken;

  @override
  set accessToken(String? token) {
    if (token == null || token.isEmpty) {
      session.clear();
      return;
    }
    if (token == session.accessToken ||
        token == stratosAccessTokenPlaceholder) {
      return;
    }
    final current = session.tokens;
    session.setTokens(
      StratosTokens(
        accessToken: token,
        refreshToken: current?.refreshToken ?? '',
        expiresAt: _expiryOf(token) ?? DateTime.utc(9999),
        accountId: current?.accountId ?? '',
        role: current?.role ?? 'viewer',
        profileId: current?.profileId,
      ),
    );
  }

  @override
  String? get userId => _userId;

  @override
  set userId(String? id) => _userId = id;

  /// The profile requests act as: the one in the access token.
  @override
  String? get profileId => session.tokens?.profileId;

  /// Asks for [id] to be the sign-in's profile. Takes effect before the next
  /// request: a profile without a PIN is chosen then; one with a PIN must be
  /// chosen with [selectProfile] first.
  @override
  set profileId(String? id) {
    _wantedProfileId = id;
    _wantedRefused = null;
  }

  /// Stratos's start token is kept by the app, not sent on requests.
  @override
  String? get profileToken => null;

  @override
  set profileToken(String? token) {}

  /// The bearer token for requests outside this client's HTTP stack
  /// (artwork, bandwidth probes). Stream URLs carry their own token.
  @override
  Map<String, String> authHeaders() => {
    if (session.accessToken case final token?)
      'Authorization': 'Bearer $token',
  };

  /// Chooses [profileId] on this sign-in, with [pin] when it has one.
  Future<StratosProfileResult> selectProfile(
    String profileId, {
    String? pin,
  }) async {
    final result = await profilesApi.choose(profileId, pin: pin);
    if (result is StratosProfileChosen) {
      _wantedProfileId = profileId;
      _wantedRefused = null;
      _userId = profileId;
      userViewsApi.invalidateCache();
    }
    return result;
  }

  Future<void> _ensureWantedProfile() async {
    final wanted = _wantedProfileId;
    if (wanted == null || session.tokens == null) return;
    if (session.tokens?.profileId == wanted || _wantedRefused == wanted) {
      return;
    }
    // One switch for every request waiting. A PIN-locked profile answers
    // pin.required once; it is not asked again until a profile is set anew
    // (the app asks for the PIN and calls selectProfile).
    await (_choosingProfile ??= profilesApi
        .choose(wanted)
        .then(
          (result) {
            if (result is! StratosProfileChosen) _wantedRefused = wanted;
          },
          onError: (_) {
            _wantedRefused = wanted;
          },
        )
        .whenComplete(() => _choosingProfile = null));
  }

  /// Renews the access token now (for a restored session).
  Future<bool> refreshSession() => session.refresh(_authDio);

  /// The `DeviceInfoDto` of this device. Stratos wants a UUID device id;
  /// Moonfin's is a v4 UUID, anything else is turned into a stable one.
  Map<String, String> _device() => {
    'deviceId': _deviceUuid(deviceInfo.id),
    'name': deviceInfo.name,
    'client': deviceInfo.appName,
    'clientVersion': deviceInfo.appVersion,
  };

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String _deviceUuid(String id) {
    if (_uuid.hasMatch(id)) return id.toLowerCase();
    // FNV-1a over the id, spread to 128 bits; stable per device, not secret.
    var h1 = 0x811c9dc5, h2 = 0x01000193;
    final bytes = utf8.encode(id);
    final out = List<int>.filled(16, 0);
    for (var round = 0; round < 16; round++) {
      for (final b in bytes) {
        h1 = ((h1 ^ b) * 0x01000193) & 0xffffffff;
        h2 = ((h2 ^ (b + round)) * 0x01000193) & 0xffffffff;
      }
      out[round] = (h1 ^ (h2 >> 8)) & 0xff;
    }
    out[6] = (out[6] & 0x0f) | 0x50;
    out[8] = (out[8] & 0x3f) | 0x80;
    final hex = out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static DateTime? _expiryOf(String jwt) {
    final parts = jwt.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = payload is Map ? payload['exp'] : null;
      return exp is num
          ? DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000, isUtc: true)
          : null;
    } on FormatException {
      return null;
    }
  }

  /// The server's built-in device profile for this platform.
  String _deviceProfileName() => switch (platform) {
    'Android TV' || 'Android' => 'android-tv-media3',
    'Tizen' => 'samsung-tizen',
    _ => 'desktop-mpv',
  };

  @override
  late final StratosAuthApi authApi = StratosAuthApi(
    _authDio,
    session,
    device: _device,
  );

  /// The account's profiles and choosing one (no Moonfin interface).
  late final StratosProfilesApi profilesApi = StratosProfilesApi(
    _dio,
    session,
    onListed: (profiles) {
      for (final p in profiles) {
        artwork.register(p.id, p.avatarUrl);
      }
    },
  );

  @override
  late final StratosUsersApi usersApi = StratosUsersApi(
    profilesApi,
    session,
    artwork,
  );

  @override
  late final StratosSystemApi systemApi = StratosSystemApi(_authDio);

  @override
  late final StratosUserViewsApi userViewsApi = StratosUserViewsApi(
    _dio,
    artwork,
  );

  @override
  late final StratosItemsApi itemsApi = StratosItemsApi(
    _dio,
    artwork,
    () => userViewsApi,
  );

  @override
  late final UserLibraryApi userLibraryApi = StratosUserLibraryApi(
    _dio,
    itemsApi.getItem,
  );

  @override
  late final StratosPlaybackApi playbackApi = StratosPlaybackApi(
    _dio,
    baseUrl: () => _baseUrl,
    deviceProfileName: _deviceProfileName,
  );

  @override
  late final ImageApi imageApi = StratosImageApi(() => _baseUrl, artwork);

  @override
  final SessionApi sessionApi = const StratosSessionApi();

  @override
  final LiveTvApi liveTvApi = const StratosLiveTvApi();

  @override
  final InstantMixApi instantMixApi = const StratosInstantMixApi();

  @override
  final DisplayPreferencesApi displayPreferencesApi =
      StratosDisplayPreferencesApi();

  // Stratos is administered from SSM, not Moonfin's Jellyfin admin pages
  // (FeatureDetector.supportsAdmin is off for it).
  static Never _noAdmin() =>
      throw UnsupportedError('Admin is not supported on Stratos');

  @override
  AdminSystemApi get adminSystemApi => _noAdmin();

  @override
  AdminUsersApi get adminUsersApi => _noAdmin();

  @override
  AdminLibraryApi get adminLibraryApi => _noAdmin();

  @override
  AdminEnvironmentApi get adminEnvironmentApi => _noAdmin();

  @override
  AdminTasksApi get adminTasksApi => _noAdmin();

  @override
  AdminPluginsApi get adminPluginsApi => _noAdmin();

  @override
  AdminDevicesApi get adminDevicesApi => _noAdmin();

  @override
  AdminApiKeysApi get adminApiKeysApi => _noAdmin();

  @override
  AdminBackupApi get adminBackupApi => _noAdmin();

  @override
  AdminLiveTvApi get adminLiveTvApi => _noAdmin();

  @override
  AdminItemsApi get adminItemsApi => _noAdmin();

  @override
  void dispose() {
    StratosArtworkAuth.unregister(this);
    _dio.close();
    _authDio.close();
  }
}
