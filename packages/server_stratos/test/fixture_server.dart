import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// The text of `test/fixtures/<name>`.
String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// The JSON of fixture `stratos/<name>.json` (recorded from a Stratos test
/// server; tokens, e-mail and share addresses replaced).
Object? stratosFixture(String name) =>
    jsonDecode(fixture('stratos/$name.json'));

/// Answers requests by path from [routes] (`METHOD /path` or `/path`), and
/// records every request.
class FixtureServer implements HttpClientAdapter {
  FixtureServer(this.routes);

  final Map<String, ResponseBody Function(RequestOptions)> routes;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final route =
        routes['${options.method} ${options.uri.path}'] ??
        routes[options.uri.path];
    if (route != null) return route(options);
    return problem(404, 'not-found', 'No route for ${options.uri.path}');
  }

  @override
  void close({bool force = false}) {}

  /// Requests to [path].
  List<RequestOptions> to(String path) =>
      requests.where((r) => r.uri.path == path).toList();

  static ResponseBody Function(RequestOptions) file(String name) =>
      (_) => json(200, fixture('stratos/$name.json'));

  static ResponseBody Function(RequestOptions) body(Object value) =>
      (_) => json(200, jsonEncode(value));

  static ResponseBody json(int status, String body) => ResponseBody.fromString(
    body,
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  static ResponseBody empty(int status) => ResponseBody.fromString('', status);

  static ResponseBody problem(
    int status,
    String type,
    String detail, {
    String? code,
  }) => ResponseBody.fromString(
    jsonEncode({
      'type': 'https://stratosmedia.eu/errors/$type',
      'title': type,
      'status': status,
      'detail': detail,
      'code': ?code,
    }),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/problem+json'],
    },
  );
}
