import 'package:server_core/server_core.dart';
import 'package:server_stratos/server_stratos.dart';

import 'fixture_server.dart';

final stratosTestNow = DateTime.utc(2026, 11, 22, 15);

const stratosTestDevice = DeviceInfo(
  id: '0b5e1a62-5d1c-4f43-9a51-6b0c2f3e7a11',
  name: 'Test',
  appName: 'Stratos Media Player',
  appVersion: '0.1.0',
);

const testProfileId = '01a14444-781e-7b4e-87c3-22652add3dd0';
const testAccountId = '01a14444-781f-7414-b39e-03c2f8843f65';

/// A client signed in as the test account, acting as profile
/// [testProfileId], answering from [server].
StratosMediaServerClient stratosTestClient(
  FixtureServer server, {
  String? profileId = testProfileId,
  DateTime? expiresAt,
}) =>
    StratosMediaServerClient(
        baseUrl: 'https://stratos.example',
        deviceInfo: stratosTestDevice,
        httpClientAdapter: server,
        clock: () => stratosTestNow,
      )
      ..session.setTokens(
        StratosTokens(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          expiresAt: expiresAt ?? stratosTestNow.add(const Duration(minutes: 15)),
          accountId: testAccountId,
          role: 'serverAdmin',
          profileId: profileId,
        ),
      );
