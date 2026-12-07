import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';

import '../mappers/stratos_item_mapper.dart';
import 'stratos_misc_apis.dart';

/// Playback on Stratos behind Moonfin's Jellyfin-shaped [PlaybackApi].
///
/// [getPlaybackInfo] asks `POST /api/v1/items/{id}/playback-info` with one of
/// the server's built-in device profiles ([deviceProfileName]; Moonfin's
/// Jellyfin profile is not sent, the shapes differ) and answers a Jellyfin
/// `PlaybackInfoResponse` with one media source:
/// - direct play: `SupportsDirectPlay`, and [getStreamUrl] answers the plan's
///   URL;
/// - remux or transcode: the plan's HLS URL as `TranscodingUrl`.
///
/// The plan's URL carries Stratos's short-lived stream token (D-40), so the
/// player needs no header; it is never logged.
///
/// Progress goes to `POST /api/v1/accounts/me/progress` in milliseconds.
class StratosPlaybackApi extends PlaybackApi {
  StratosPlaybackApi(
    this._dio, {
    required this.baseUrl,
    required this.deviceProfileName,
  });

  final Dio _dio;
  final String Function() baseUrl;

  /// A built-in profile of the server (`android-tv-media3`, `desktop-mpv`,
  /// `samsung-tizen`).
  final String Function() deviceProfileName;

  Map<String, dynamic>? _profile;
  String? _profileName;
  final Map<String, String> _streamUrls = {};

  Future<Map<String, dynamic>> _deviceProfile() async {
    final name = deviceProfileName();
    if (_profile != null && _profileName == name) return _profile!;
    final response = await _dio.get<dynamic>(
      '/api/v1/device-profiles/${Uri.encodeComponent(name)}',
    );
    final profile = asJsonMap(response.data);
    if (profile == null) throw StateError('No device profile $name');
    _profileName = name;
    return _profile = profile;
  }

  static int? _ticksToMs(Object? ticks) =>
      ticks is num ? ticks.toInt() ~/ 10000 : null;

  @override
  Future<Map<String, dynamic>> getPlaybackInfo(
    String itemId, {
    Map<String, dynamic>? requestBody,
    String? userId,
    int? startTimeTicks,
    bool waitForMediaProbe = false,
  }) async {
    final body = <String, dynamic>{
      'deviceProfile': await _deviceProfile(),
      'startPositionMs': ?_ticksToMs(startTimeTicks),
      'audioStreamIndex': ?requestBody?['AudioStreamIndex'],
      'subtitleStreamIndex': ?requestBody?['SubtitleStreamIndex'],
      'maxBitrate': ?requestBody?['MaxStreamingBitrate'],
    };
    final response = await _dio.post<dynamic>(
      '/api/v1/items/${Uri.encodeComponent(itemId)}/playback-info',
      data: body,
    );
    final plan = asJsonMap(response.data);
    if (plan == null) throw StateError('No playback plan for $itemId');
    return stratosPlanToPlaybackInfo(
      plan,
      itemId: itemId,
      remember: (url) => _streamUrls[itemId] = url,
      baseUrl: baseUrl(),
    );
  }

  /// The direct-play URL of the last plan for [itemId].
  @override
  String getStreamUrl(
    String itemId, {
    String? mediaSourceId,
    String? audioStreamIndex,
    String? subtitleStreamIndex,
    String? liveStreamId,
  }) => _streamUrls[itemId] ?? '';

  Future<void> _report(Map<String, dynamic> info, {required bool paused}) =>
      _dio.post<dynamic>(
        '/api/v1/accounts/me/progress',
        data: {
          'itemId': info['ItemId'],
          'positionMs': _ticksToMs(info['PositionTicks']) ?? 0,
          'isPaused': paused,
        },
      );

  @override
  Future<void> reportPlaybackStart(Map<String, dynamic> info) =>
      _report(info, paused: info['IsPaused'] == true);

  @override
  Future<void> reportPlaybackProgress(Map<String, dynamic> info) =>
      _report(info, paused: info['IsPaused'] == true);

  /// Reports the last position, then ends the server's remux or transcode
  /// session (`DELETE /sessions/{id}`) when the plan had one.
  @override
  Future<void> reportPlaybackStopped(Map<String, dynamic> info) async {
    await _report(info, paused: true);
    final session = info['PlaySessionId'];
    if (session is String && session.isNotEmpty) {
      try {
        await _dio.delete<dynamic>(
          '/api/v1/sessions/${Uri.encodeComponent(session)}',
        );
      } on DioException {
        // The server ends idle sessions itself.
      }
    }
  }

  @override
  Future<void> closeLiveStream(String liveStreamId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      stratosUnsupported('PlaybackApi', invocation);
}

/// Folds a Stratos `PlaybackInfoResponse` into Jellyfin's, with one media
/// source. [remember] receives the absolute direct-play URL.
Map<String, dynamic> stratosPlanToPlaybackInfo(
  Map<String, dynamic> plan, {
  required String itemId,
  required String baseUrl,
  void Function(String url)? remember,
}) {
  final method = jsonText(plan['method']) ?? 'transcode';
  final url = jsonText(plan['streamUrl']) ?? '';
  final absolute = Uri.parse(baseUrl).resolve(url).toString();
  // Jellyfin's resolver prefixes the base URL to TranscodingUrl itself.
  final parsed = Uri.parse(absolute);
  final relative =
      '${parsed.path}${parsed.hasQuery ? '?${parsed.query}' : ''}';
  final direct = method == 'directPlay';
  if (direct) remember?.call(absolute);
  final durationMs = plan['durationMs'];
  final streams = plan['streams'];
  final mapped = stratosItemToBaseItemDto({
    'id': itemId,
    'kind': 'movie',
    'title': '',
    'durationMs': ?durationMs,
    'streams': streams is List ? streams : const [],
  });
  return {
    'MediaSources': [
      {
        'Id': itemId,
        'Protocol': 'Http',
        'Name': '',
        'Container': direct ? null : 'm3u8',
        'Bitrate': ?plan['bitrate'],
        if (durationMs is num) 'RunTimeTicks': durationMs.toInt() * 10000,
        'SupportsDirectPlay': direct,
        'SupportsDirectStream': false,
        'SupportsTranscoding': !direct,
        if (!direct) 'TranscodingUrl': relative,
        if (!direct) 'TranscodingSubProtocol': 'hls',
        if (!direct) 'TranscodingContainer': 'mp4',
        'TranscodingReasons': [
          if (plan['reasons'] case final List reasons)
            for (final r in reasons) ?jsonText(r),
        ],
        'DefaultAudioStreamIndex': ?plan['audioStreamIndex'],
        'DefaultSubtitleStreamIndex': ?plan['subtitleStreamIndex'],
        'MediaStreams': ?mapped?['MediaStreams'],
      },
    ],
    'PlaySessionId': ?jsonText(plan['sessionId']),
  };
}
