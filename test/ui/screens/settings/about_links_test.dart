// SPDX-License-Identifier: GPL-3.0-only
// Copyright (c) Stratos Contributors. See LICENSE in the project root.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/screens/settings/settings_side_panel.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const upstream = 'https://github.com/Moonfin-Client/Moonfin-Core';
  final l10n = lookupAppLocalizations(const Locale('en'));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(UserPreferences(store))
      ..registerSingleton<DeviceInfo>(
        const DeviceInfo(
          id: 'device',
          name: 'Test device',
          appName: 'Stratos',
          appVersion: '1.0.0',
        ),
      );
  });

  tearDown(() async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await GetIt.instance.reset();
  });

  Future<void> pump(WidgetTester tester, InterfaceLayout layout) async {
    PlatformDetection.setInterfaceLayout(layout);
    // Tall enough that the list builds every tile.
    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: aboutSettingsScreenForTesting(),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final layout in [InterfaceLayout.desktop, InterfaceLayout.tv]) {
    testWidgets('About has no privacy, issue, Discord, source code, support '
        'or update entry (${layout.name})', (tester) async {
      await pump(tester, layout);

      for (final title in [
        l10n.settingsPrivacyPolicy,
        l10n.settingsReportAnIssue,
        l10n.settingsJoinDiscord,
        l10n.sourceCode,
        l10n.settingsSupportMoonfin,
        l10n.settingsCheckForUpdates,
      ]) {
        expect(find.text(title), findsNothing, reason: title);
      }
      expect(find.text(l10n.settingsLicenses), findsOneWidget);
      expect(find.text('Based on Moonfin'), findsOneWidget);
    });
  }

  // A TV shows a link as a QR code with the address under it, so it can be read.
  for (final (name, title, url) in [
    ('the upstream credit', 'Based on Moonfin', upstream),
    ('the licence', l10n.settingsLicenses, '$upstream/blob/main/LICENSE'),
  ]) {
    testWidgets('About keeps the link to $name', (tester) async {
      await pump(tester, InterfaceLayout.tv);

      await tester.tap(find.text(title));
      await tester.pumpAndSettle();

      expect(find.text(url), findsOneWidget);
    });
  }
}
