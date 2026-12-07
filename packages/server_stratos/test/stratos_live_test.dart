/// Runs against a real Stratos server when `STRATOS_TEST_URL`,
/// `STRATOS_TEST_USER` and `STRATOS_TEST_PASSWORD` are set; skipped
/// otherwise. Nothing of the server, account or tokens is printed.
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:server_core/server_core.dart';
import 'package:server_stratos/server_stratos.dart';
import 'package:test/test.dart';

final _url = Platform.environment['STRATOS_TEST_URL'];
final _user = Platform.environment['STRATOS_TEST_USER'];
final _password = Platform.environment['STRATOS_TEST_PASSWORD'];
final _skip = [_url, _user, _password].any((v) => v == null || v.isEmpty)
    ? 'STRATOS_TEST_URL, STRATOS_TEST_USER and STRATOS_TEST_PASSWORD not set'
    : null;

void main() {
  test(
    'probe, sign in, list profiles, read home rows, sign out',
    () async {
      final probe = await probeServerPublicInfo(Dio(), _url!);
      expect(probe?.serverType, ServerType.stratos);

      final client = StratosMediaServerClient(
        baseUrl: probe!.resolvedBaseUrl,
        deviceInfo: const DeviceInfo(
          id: '5a0d9a8e-31f4-4c55-9e0e-6b1f8f7c2d10',
          name: 'server_stratos live test',
          appName: 'Stratos Media Player',
          appVersion: '0.0.0-test',
        ),
      );
      try {
        await client.authApi.authenticateByName(_user!, _password!);
        expect(client.session.tokens?.refreshToken, isNotEmpty);

        final profiles = await client.profilesApi.list();
        expect(profiles, isNotEmpty);
        final open = profiles.where((p) => !p.hasPin).toList();
        if (open.isNotEmpty) {
          final chosen = await client.selectProfile(open.first.id);
          expect(chosen, isA<StratosProfileChosen>());
          expect(client.profileId, open.first.id);
        }

        final views = await client.userViewsApi.getUserViews();
        expect(views['Items'], isA<List>());
        await client.itemsApi.getResumeItems(limit: 5);
        await client.itemsApi.getNextUp(limit: 5);
        final items = views['Items'] as List;
        if (items.isNotEmpty) {
          final id = (items.first as Map)['Id'] as String;
          final latest = await client.itemsApi.getLatestItems(
            parentId: id,
            limit: 5,
          );
          final first = (latest['Items'] as List).firstOrNull;
          if (first is Map) {
            final detail = await client.itemsApi.getItem(first['Id'] as String);
            expect(detail['Id'], first['Id']);
          }
        }

        // A refresh rotates the token and keeps the sign-in working.
        final before = client.session.tokens!.refreshToken;
        expect(await client.refreshSession(), isTrue);
        expect(client.session.tokens!.refreshToken, isNot(before));
      } finally {
        await client.authApi.logout();
        client.dispose();
      }
      expect(client.session.tokens, isNull);
    },
    skip: _skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
