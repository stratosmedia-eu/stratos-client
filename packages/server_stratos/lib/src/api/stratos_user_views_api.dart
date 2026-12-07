import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import '../mappers/stratos_item_mapper.dart';
import '../mappers/stratos_library_mapper.dart';

/// `GET /api/v1/libraries` (the libraries this profile may see) as
/// Moonfin's user views.
class StratosUserViewsApi implements UserViewsApi {
  StratosUserViewsApi(this._dio, this._artwork);

  final Dio _dio;
  final StratosArtwork _artwork;

  Map<String, dynamic>? _cached;

  /// The last answer, for looking up a library by id without a request.
  Map<String, dynamic>? viewById(String id) {
    final items = _cached?['Items'];
    if (items is! List) return null;
    for (final item in items) {
      if (item is Map<String, dynamic> && item['Id'] == id) return item;
    }
    return null;
  }

  void invalidateCache() => _cached = null;

  @override
  Future<Map<String, dynamic>> getUserViews({bool includeHidden = false}) async {
    final response = await _dio.get<dynamic>('/api/v1/libraries');
    return _cached = stratosLibrariesToUserViews(
      response.data,
      artwork: _artwork,
    );
  }
}
