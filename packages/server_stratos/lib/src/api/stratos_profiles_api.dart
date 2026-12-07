import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import '../stratos_session.dart';

/// A profile of the signed-in account (`ProfileDto`), for Moonfin's
/// "who's watching" grid.
class StratosProfile {
  const StratosProfile({
    required this.id,
    required this.accountId,
    required this.name,
    required this.role,
    required this.hasPin,
    required this.isKid,
    this.avatarUrl,
  });

  final String id;
  final String accountId;
  final String name;

  /// `serverAdmin`, `accountAdmin` or `viewer`.
  final String role;
  final bool hasPin;
  final bool isKid;

  /// Server-relative, e.g. `/api/v1/avatars/256/ringed-ocean.webp`.
  final String? avatarUrl;

  bool get isServerAdmin => role == 'serverAdmin';

  static StratosProfile? fromJson(Map<String, dynamic>? json) {
    final id = jsonText(json?['id']);
    final accountId = jsonText(json?['accountId']);
    if (json == null || id == null || accountId == null) return null;
    return StratosProfile(
      id: id,
      accountId: accountId,
      name: jsonText(json['name']) ?? '',
      role: jsonText(json['role']) ?? 'viewer',
      hasPin: json['hasPin'] == true,
      isKid: json['isKid'] == true,
      avatarUrl: jsonText(json['avatarUrl']),
    );
  }
}

/// The answer of choosing a profile.
sealed class StratosProfileResult {
  const StratosProfileResult();
}

/// The profile is chosen; the session now acts as it.
class StratosProfileChosen extends StratosProfileResult {
  const StratosProfileChosen(this.tokens);
  final StratosTokens tokens;
}

/// The PIN (or start token) was wrong, or the profile needs one.
class StratosPinRejected extends StratosProfileResult {
  const StratosPinRejected({this.code});

  /// The problem's `code` (`pin.incorrect`, `pin.required`, …).
  final String? code;
}

/// Too many wrong PINs: entry is locked for a while.
class StratosPinLocked extends StratosProfileResult {
  const StratosPinLocked({this.retryAfter});
  final Duration? retryAfter;
}

/// `GET /api/v1/accounts/me` (the account with its profiles) and
/// `POST /api/v1/auth/profile` (choose one, with its PIN).
class StratosProfilesApi {
  StratosProfilesApi(this._dio, this._session, {this.onListed});

  final Dio _dio;
  final StratosSession _session;

  /// Sees every profile list read (the client registers the avatars).
  final void Function(List<StratosProfile> profiles)? onListed;

  /// The signed-in account's profiles, in the server's order.
  Future<List<StratosProfile>> list() async {
    final response = await _dio.get<dynamic>('/api/v1/accounts/me');
    final raw = asJsonMap(response.data)?['profiles'];
    final profiles = [
      if (raw is List)
        for (final p in raw) ?StratosProfile.fromJson(asJsonMap(p)),
    ];
    onListed?.call(profiles);
    return profiles;
  }

  /// Chooses [profileId] on this sign-in, with [pin] when it has one. On
  /// success the session holds the profile's access token.
  Future<StratosProfileResult> choose(String profileId, {String? pin}) async {
    try {
      final response = await _dio.post<dynamic>(
        '/api/v1/auth/profile',
        data: {'profileId': profileId, 'pin': ?pin},
        options: Options(extra: const {stratosNoRefreshExtra: true}),
      );
      final tokens = StratosTokens.fromResponse(
        asJsonMap(response.data),
        previous: _session.tokens,
        now: _session.now,
      );
      if (tokens == null) {
        throw StateError('The profile answer has no access token');
      }
      _session.applyProfileSwitch(tokens);
      return StratosProfileChosen(tokens);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final code = jsonText(asJsonMap(e.response?.data)?['code']);
      if (status == 429) {
        final after = int.tryParse(
          e.response?.headers.value('retry-after') ?? '',
        );
        return StratosPinLocked(
          retryAfter: after == null ? null : Duration(seconds: after),
        );
      }
      if ((status == 401 || status == 403 || status == 400) &&
          code != null &&
          code.startsWith('pin.')) {
        return code == 'pin.locked'
            ? const StratosPinLocked()
            : StratosPinRejected(code: code);
      }
      rethrow;
    }
  }
}
