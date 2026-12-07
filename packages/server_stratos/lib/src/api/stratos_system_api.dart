import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import '../stratos_session.dart';

/// `GET /api/v1/system/info` behind Moonfin's [SystemApi], folded into
/// Jellyfin's `PublicSystemInfo` keys.
class StratosSystemApi implements SystemApi {
  StratosSystemApi(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> _info({Duration? timeout}) async {
    final response = await _dio.get<dynamic>(
      stratosSystemInfoPath,
      options: Options(
        extra: const {stratosNoAuthExtra: true},
        receiveTimeout: timeout,
      ),
    );
    final info = asJsonMap(response.data);
    if (!isStratosSystemInfo(info)) {
      throw StateError('Not a Stratos system info answer');
    }
    return stratosPublicInfoToJellyfinShape(info!);
  }

  @override
  Future<Map<String, dynamic>> getPublicSystemInfo() => _info();

  @override
  Future<Map<String, dynamic>> getSystemInfo() => _info();

  @override
  Future<bool> ping() async {
    try {
      await _info(timeout: SystemApi.pingTimeout);
      return true;
    } catch (e) {
      return pingAnsweredDespite(e);
    }
  }

  /// `GET /api/v1/system/capabilities`: the feature names this server has
  /// on. Clients check names, never versions.
  Future<Set<String>> capabilities() async {
    final response = await _dio.get<dynamic>(
      '/api/v1/system/capabilities',
      options: Options(extra: const {stratosNoAuthExtra: true}),
    );
    final names = asJsonMap(response.data)?['capabilities'];
    return {
      if (names is List)
        for (final n in names) ?jsonText(n),
    };
  }
}
