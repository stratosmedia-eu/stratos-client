import 'package:dio/dio.dart';

import 'stratos_session.dart';

/// Keeps requests signed: renews the access token shortly before it expires
/// and once after the server rejected it (401), then replays the request.
/// The refresh goes through a separate Dio without this interceptor.
class StratosSessionInterceptor extends Interceptor {
  StratosSessionInterceptor(
    this._dio,
    this._authDio,
    this._session, {
    this.beforeSend,
  });

  final Dio _dio;
  final Dio _authDio;
  final StratosSession _session;

  /// Runs before an authenticated request is sent, after the refresh (the
  /// client uses it to put the wanted profile on the sign-in).
  final Future<void> Function()? beforeSend;

  static const _retriedExtra = 'stratos.retried';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[stratosNoAuthExtra] != true) {
      if (_session.needsRefresh) await _session.refresh(_authDio);
      if (options.extra[stratosNoRefreshExtra] != true) {
        await beforeSend?.call();
      }
      final token = _session.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final eligible =
        err.response?.statusCode == 401 &&
        options.extra[stratosNoAuthExtra] != true &&
        options.extra[stratosNoRefreshExtra] != true &&
        options.extra[_retriedExtra] != true &&
        _session.canRefresh;
    if (!eligible) return handler.next(err);

    final sent = options.headers['Authorization'];
    final alreadyFresh =
        _session.accessToken != null &&
        sent != 'Bearer ${_session.accessToken}';
    final refreshed = alreadyFresh || await _session.refresh(_authDio);
    if (!refreshed) return handler.next(err);
    try {
      final replay = options.copyWith(
        headers: Map.of(options.headers)..remove('Authorization'),
        extra: {...options.extra, _retriedExtra: true},
      );
      handler.resolve(await _dio.fetch<dynamic>(replay));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
