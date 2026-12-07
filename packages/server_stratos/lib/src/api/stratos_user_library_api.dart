import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

/// Played state, resume position, "My list" (Moonfin's favourites) and the
/// Continue watching row on `/api/v1/accounts/me`.
class StratosUserLibraryApi implements UserLibraryApi, ResumeVisibilityApi {
  StratosUserLibraryApi(this._dio, this._getItem);

  final Dio _dio;
  final Future<Map<String, dynamic>> Function(String id) _getItem;

  static String _id(String id) => Uri.encodeComponent(id);

  @override
  bool get supportsNumericUserRatings => false;

  @override
  Future<void> markFavorite(String itemId) =>
      _dio.put<dynamic>('/api/v1/accounts/me/watchlist/${_id(itemId)}');

  @override
  Future<void> unmarkFavorite(String itemId) =>
      _dio.delete<dynamic>('/api/v1/accounts/me/watchlist/${_id(itemId)}');

  @override
  Future<void> markPlayed(String itemId) =>
      _dio.post<dynamic>('/api/v1/accounts/me/played/${_id(itemId)}');

  @override
  Future<void> unmarkPlayed(String itemId) =>
      _dio.delete<dynamic>('/api/v1/accounts/me/played/${_id(itemId)}');

  @override
  Future<void> updatePlayedPosition(
    String itemId, {
    required int positionTicks,
  }) => _dio.post<dynamic>(
    '/api/v1/accounts/me/progress',
    data: {
      'itemId': itemId,
      'positionMs': positionTicks ~/ 10000,
      'isPaused': true,
    },
  );

  /// Takes the item off the profile's Continue watching row, or puts it back.
  /// The resume position and played state stay; the server shows the item
  /// again on its own once the profile plays it after the hide.
  @override
  Future<void> setHiddenFromResume(String itemId, {required bool hidden}) {
    final path = '/api/v1/accounts/me/continue/${_id(itemId)}/hidden';
    return hidden ? _dio.put<dynamic>(path) : _dio.delete<dynamic>(path);
  }

  /// Thumbs up/down have no Stratos counterpart (it rates in stars).
  @override
  Future<void> updateUserRating(String itemId, {required bool likes}) async =>
      throw UnsupportedError('Stratos rates in stars, not likes');

  @override
  Future<void> updateNumericUserRating(
    String itemId, {
    required double rating,
  }) => _dio.put<dynamic>(
    '/api/v1/items/${_id(itemId)}/rating',
    // Moonfin's 0-10 scale onto Stratos's 0.5-5 stars in half steps.
    data: {'stars': ((rating / 2) * 2).round().clamp(1, 10) / 2},
  );

  @override
  Future<void> deleteUserRating(String itemId) =>
      _dio.delete<dynamic>('/api/v1/items/${_id(itemId)}/rating');

  @override
  Future<Map<String, dynamic>> getItem(String itemId) => _getItem(itemId);
}
