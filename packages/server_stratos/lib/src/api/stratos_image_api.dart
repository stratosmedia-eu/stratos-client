import 'package:server_core/server_core.dart';

import '../mappers/stratos_item_mapper.dart';

/// Image URLs at `/api/v1/items/{id}/images/{type}`.
///
/// Stratos images need the bearer token (an `<img>`-style request without it
/// is a 401), so the app's artwork transport adds the client's
/// `authHeaders()` for URLs of this server. Library covers, avatars and cast
/// photos come from [StratosArtwork].
class StratosImageApi implements ImageApi {
  StratosImageApi(this._baseUrl, this._artwork);

  final String Function() _baseUrl;
  final StratosArtwork _artwork;

  String _url(
    String itemId,
    String type, {
    int? maxWidth,
    int? maxHeight,
    int? index,
    String? tag,
  }) {
    final query = <String, String>{
      if (index != null && index > 0) 'index': '$index',
      if (maxWidth != null) 'maxWidth': '$maxWidth',
      if (maxHeight != null) 'maxHeight': '$maxHeight',
      'tag': ?tag,
    };
    final path =
        '/api/v1/items/${Uri.encodeComponent(itemId)}/images/$type';
    return Uri.parse(
      '${_baseUrl()}$path',
    ).replace(queryParameters: query.isEmpty ? null : query).toString();
  }

  String? _registered(String id, {int? maxWidth}) {
    final url = _artwork.urlFor(id);
    if (url == null) return null;
    final absolute = Uri.parse(_baseUrl()).resolve(url);
    if (maxWidth == null) return absolute.toString();
    return absolute
        .replace(
          queryParameters: {
            ...absolute.queryParameters,
            'maxWidth': '$maxWidth',
          },
        )
        .toString();
  }

  @override
  String getPrimaryImageUrl(
    String itemId, {
    int? maxWidth,
    int? maxHeight,
    String? tag,
  }) =>
      _registered(itemId, maxWidth: maxWidth) ??
      _url(itemId, 'primary', maxWidth: maxWidth, maxHeight: maxHeight, tag: tag);

  @override
  String getBackdropImageUrl(
    String itemId, {
    int? maxWidth,
    int? index,
    String? tag,
  }) => _url(itemId, 'backdrop', maxWidth: maxWidth, index: index, tag: tag);

  @override
  String getLogoImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      _url(itemId, 'logo', maxWidth: maxWidth, tag: tag);

  /// Stratos has no banner; the thumb is the nearest wide image.
  @override
  String getBannerImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      _url(itemId, 'thumb', maxWidth: maxWidth, tag: tag);

  @override
  String getThumbImageUrl(String itemId, {int? maxWidth, String? tag}) =>
      _url(itemId, 'thumb', maxWidth: maxWidth, tag: tag);

  /// No chapter images on Stratos yet.
  @override
  String getChapterImageUrl(
    String itemId, {
    required int index,
    int? maxWidth,
    String? tag,
  }) => '';

  /// A profile's avatar, registered when the profiles were read.
  @override
  String getUserImageUrl(String userId) => _registered(userId) ?? '';

  /// Trickplay tiles are not mapped yet.
  @override
  String getTrickplayTileImageUrl(
    String itemId, {
    required int width,
    required int index,
    String? mediaSourceId,
  }) => '';
}
