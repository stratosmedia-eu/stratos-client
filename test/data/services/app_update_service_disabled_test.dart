// SPDX-License-Identifier: GPL-3.0-only
// Copyright (c) Stratos Contributors. See LICENSE in the project root.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/services/app_update_service.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/app_distribution.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late PreferenceStore store;
  late AppUpdateService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = PreferenceStore();
    await store.init();
    service = AppUpdateService(store, UserPreferences(store));
  });

  test('no distribution channel offers in-app updates', () {
    for (final channel in DistributionChannel.values) {
      expect(
        AppDistribution.supportsInAppUpdatesOn(channel),
        isFalse,
        reason: channel.name,
      );
    }
    expect(AppDistribution.supportsInAppUpdates, isFalse);
  });

  test('no check asks for a release or remembers one', () async {
    var clients = 0;

    await HttpOverrides.runZoned(
      () async {
        expect(await service.checkForUpdateIfDue(), isNull);
        expect(await service.checkForUpdateNow(), isNull);
        final detailed = await service.checkForUpdateNowDetailed();
        expect(detailed.status, DesktopUpdateCheckStatus.unsupportedPlatform);
        expect(detailed.update, isNull);
      },
      createHttpClient: (_) {
        clients++;
        throw StateError('an update check opened a connection');
      },
    );

    expect(clients, 0);
    expect(store.getInt('app_update_last_check_ms'), isNull);
    expect(store.getString('app_update_last_notified_version'), isNull);
  });
}
