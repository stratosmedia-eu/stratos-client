import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import '../stratos_session.dart';

/// The sign-in answer key holding the account id (on the `User` map).
const stratosAccountIdKey = 'StratosAccountId';

/// Stratos's auth routes behind Moonfin's [AuthApi].
///
/// A sign-in opens the **account** (e-mail and password); profiles are
/// chosen after it ([StratosProfilesApi]). The answer is shaped like
/// Jellyfin's `AuthenticationResult` so the generic code can read it, with
/// the account id under [stratosAccountIdKey]. Quick Connect has no Stratos
/// counterpart yet (Stratos's device sign-in is a different flow).
class StratosAuthApi implements AuthApi {
  StratosAuthApi(this._authDio, this._session, {required this.device});

  final Dio _authDio;
  final StratosSession _session;

  /// `DeviceInfoDto` sent with the sign-in.
  final Map<String, String> Function() device;

  @override
  Future<Map<String, dynamic>> authenticateByName(
    String username,
    String password,
  ) async {
    final response = await _authDio.post<dynamic>(
      '/api/v1/auth/sign-in',
      data: {'email': username.trim(), 'password': password, 'device': device()},
      options: Options(
        extra: const {stratosNoAuthExtra: true, stratosNoRefreshExtra: true},
      ),
    );
    final tokens = StratosTokens.fromResponse(
      asJsonMap(response.data),
      now: _session.now,
    );
    if (tokens == null || tokens.refreshToken.isEmpty) {
      throw StateError('The sign-in answer has no tokens');
    }
    _session.setTokens(tokens);
    return {
      'AccessToken': tokens.accessToken,
      'ServerId': null,
      'User': {
        'Id': tokens.accountId,
        'Name': username.trim(),
        stratosAccountIdKey: tokens.accountId,
      },
    };
  }

  /// Ends this device's sign-in on the server, then forgets the tokens here
  /// whatever the server answered.
  @override
  Future<void> logout() async {
    final token = _session.accessToken;
    try {
      if (token != null) {
        await _authDio.post<dynamic>(
          '/api/v1/auth/sign-out',
          options: Options(
            headers: {'Authorization': 'Bearer $token'},
            extra: const {stratosNoAuthExtra: true, stratosNoRefreshExtra: true},
          ),
        );
      }
    } on DioException {
      // Offline or already ended: the device forgets it either way.
    } finally {
      _session.clear();
    }
  }

  static Never _noQuickConnect() =>
      throw const QuickConnectUnavailableError('Stratos has no Quick Connect');

  @override
  Future<Map<String, dynamic>> initiateQuickConnect() async =>
      _noQuickConnect();

  @override
  Future<Map<String, dynamic>> checkQuickConnect(String secret) async =>
      _noQuickConnect();

  @override
  Future<bool> authorizeQuickConnect(String code, {String? userId}) async =>
      _noQuickConnect();

  @override
  Future<Map<String, dynamic>> authenticateWithQuickConnect(
    String secret,
  ) async => _noQuickConnect();
}
