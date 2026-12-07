import 'dart:async';

import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

/// Request `extra` key: send without the bearer token (sign-in, refresh).
const stratosNoAuthExtra = 'stratos.noAuth';

/// Request `extra` key: never refresh or replay this request (the refresh
/// itself, sign-out).
const stratosNoRefreshExtra = 'stratos.noRefresh';

/// One Stratos sign-in on this device: the account's refresh token and the
/// current access token, which belongs to the profile chosen on it.
///
/// Mirrors `AuthSession` of the TV web client and `Stratos.Client.Core`: the
/// refresh token rotates on every refresh and is the only part that is
/// stored (by the app, in its secure credential store); the access token
/// lives in memory and is renewed a minute before it expires and after the
/// server rejected it. A profile switch answers without a refresh token: the
/// sign-in's token stays.
class StratosTokens {
  const StratosTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.accountId,
    required this.role,
    this.profileId,
    this.refreshTokenExpiresAt,
  });

  /// Empty when only the stored part was restored: the first request
  /// refreshes before it is sent.
  final String accessToken;
  final String refreshToken;

  /// When [accessToken] stops working (UTC, by the server's answer).
  final DateTime expiresAt;
  final String accountId;

  /// `serverAdmin`, `accountAdmin` or `viewer` (of the chosen profile).
  final String role;

  /// The profile the access token acts as, or null before one is chosen.
  final String? profileId;
  final DateTime? refreshTokenExpiresAt;

  /// Reads a `TokenResponse` (sign-in, refresh or profile switch). An answer
  /// without a refresh token keeps [previous]'s (profile switch).
  static StratosTokens? fromResponse(
    Map<String, dynamic>? json, {
    StratosTokens? previous,
    DateTime? now,
  }) {
    if (json == null) return null;
    final access = jsonText(json['accessToken']);
    final accountId = jsonText(json['accountId']) ?? previous?.accountId;
    final refresh = jsonText(json['refreshToken']) ?? previous?.refreshToken;
    if (access == null || accountId == null || refresh == null) return null;
    final issued = (now ?? DateTime.now()).toUtc();
    final expires =
        DateTime.tryParse(jsonText(json['expiresAt']) ?? '')?.toUtc() ??
        issued.add(const Duration(minutes: 5));
    final refreshExpires = jsonText(json['refreshToken']) != null
        ? DateTime.tryParse(jsonText(json['refreshTokenExpiresAt']) ?? '')
        : previous?.refreshTokenExpiresAt;
    return StratosTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expires,
      accountId: accountId,
      role: jsonText(json['role']) ?? previous?.role ?? 'viewer',
      profileId: jsonText(json['profileId']),
      refreshTokenExpiresAt: refreshExpires?.toUtc(),
    );
  }

  /// Whether the access token should be renewed before the next request.
  bool needsRefresh(DateTime now) =>
      accessToken.isEmpty ||
      expiresAt.difference(now.toUtc()) <= const Duration(minutes: 1);

  /// The part kept between app starts. Never the access token (security.md:
  /// memory only).
  Map<String, dynamic> toStoredJson() => {
    'refreshToken': refreshToken,
    'accountId': accountId,
    'role': role,
    'profileId': ?profileId,
    if (refreshTokenExpiresAt != null)
      'refreshTokenExpiresAt': refreshTokenExpiresAt!.toIso8601String(),
  };

  /// Reads [toStoredJson]. The access token is empty: the first request
  /// refreshes.
  static StratosTokens? fromStoredJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final refresh = jsonText(json['refreshToken']);
    final accountId = jsonText(json['accountId']);
    if (refresh == null || accountId == null) return null;
    return StratosTokens(
      accessToken: '',
      refreshToken: refresh,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      accountId: accountId,
      role: jsonText(json['role']) ?? 'viewer',
      profileId: jsonText(json['profileId']),
      refreshTokenExpiresAt: DateTime.tryParse(
        jsonText(json['refreshTokenExpiresAt']) ?? '',
      )?.toUtc(),
    );
  }

  @override
  String toString() =>
      'StratosTokens(account: $accountId, profile: $profileId, '
      'expires: $expiresAt)';
}

/// Why a sign-in ended without the person signing out.
enum StratosSessionEnd {
  /// The server refused the refresh token (revoked, reused or expired).
  rejected,
}

/// The token state of one client and the single-flight refresh.
class StratosSession {
  StratosSession({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  StratosTokens? _tokens;
  Future<bool>? _refreshing;
  int _identity = 0;

  /// Changes whenever the sign-in or the profile changes, so requests that
  /// started under the old one are not replayed under the new one.
  int get identity => _identity;

  /// Called with every new token pair, to store [StratosTokens.toStoredJson].
  void Function(StratosTokens tokens)? onTokensChanged;

  /// Called when the server refused the refresh token.
  void Function(StratosSessionEnd reason)? onSessionEnded;

  StratosTokens? get tokens => _tokens;

  /// The access token, or null when none is usable yet.
  String? get accessToken {
    final token = _tokens?.accessToken;
    return token == null || token.isEmpty ? null : token;
  }

  DateTime get now => _clock();

  bool get needsRefresh => _tokens?.needsRefresh(_clock()) ?? false;

  bool get canRefresh => _tokens?.refreshToken.isNotEmpty ?? false;

  /// Replaces the tokens (sign-in, restore, sign-out with null).
  void setTokens(StratosTokens? tokens, {bool notify = false}) {
    _tokens = tokens;
    _identity++;
    if (notify && tokens != null) _notify(tokens);
  }

  /// Applies a profile switch's answer (same sign-in, new access token).
  void applyProfileSwitch(StratosTokens tokens) {
    _tokens = tokens;
    _identity++;
    _notify(tokens);
  }

  void _notify(StratosTokens tokens) {
    try {
      onTokensChanged?.call(tokens);
    } catch (_) {
      // Storing failed: the session in memory still works; the next cold
      // start meets the old stored token and signs in again.
    }
  }

  /// Renews the access token with the refresh token through [authDio] (no
  /// session interceptor). One refresh at a time: refresh tokens rotate, and
  /// a token shown twice ends the whole sign-in on the server.
  Future<bool> refresh(Dio authDio) =>
      _refreshing ??= _refresh(authDio).whenComplete(() => _refreshing = null);

  Future<bool> _refresh(Dio dio) async {
    final current = _tokens;
    final identity = _identity;
    if (current == null || current.refreshToken.isEmpty) return false;
    Response<dynamic> response;
    try {
      response = await _post(dio, current.refreshToken);
    } on DioException catch (e) {
      if (_isTransient(e)) {
        // The server may have rotated the token without the answer arriving;
        // the old one still works within its grace window.
        try {
          response = await _post(dio, current.refreshToken);
        } on DioException catch (e2) {
          return _failed(e2, current, identity);
        }
      } else {
        return _failed(e, current, identity);
      }
    }
    final next = StratosTokens.fromResponse(
      asJsonMap(response.data),
      previous: current,
      now: _clock(),
    );
    if (next == null) return false;
    // A refresh that lost a race with a sign-out or a new sign-in must not
    // bring the old one back.
    if (_identity != identity || !identical(_tokens, current)) return false;
    _tokens = next;
    _notify(next);
    return true;
  }

  static Future<Response<dynamic>> _post(Dio dio, String refreshToken) =>
      dio.post<dynamic>(
        '/api/v1/auth/refresh',
        data: {'refreshToken': refreshToken},
        options: Options(
          extra: const {stratosNoAuthExtra: true, stratosNoRefreshExtra: true},
        ),
      );

  static bool _isTransient(DioException e) =>
      e.response == null &&
      (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError);

  bool _failed(DioException e, StratosTokens current, int identity) {
    if (e.response?.statusCode == 401 &&
        _identity == identity &&
        identical(_tokens, current)) {
      _tokens = null;
      _identity++;
      try {
        onSessionEnded?.call(StratosSessionEnd.rejected);
      } catch (_) {}
    }
    // Offline, 5xx, 429: whether the sign-in still works is unknown, so it
    // is kept for later.
    return false;
  }

  /// Called when the tokens are forgotten on purpose (sign-out), so the
  /// stored sign-in goes too.
  void Function()? onCleared;

  /// Forgets the tokens (sign-out).
  void clear() {
    final had = _tokens != null;
    setTokens(null);
    if (had) {
      try {
        onCleared?.call();
      } catch (_) {}
    }
  }
}
