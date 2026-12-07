/// Build-time distribution channel. Set via
/// `--dart-define=DISTRIBUTION_CHANNEL=<value>` when building.
///
/// Supported values:
///   apk            : Android sideload APK (phones, tablets and TVs)
///   aab            : Android App Bundle / Play Store
///   macos_dmg      : macOS DMG (GitHub direct download)
///   macos_pkg      : macOS App Store PKG
///   windows        : Windows installer EXE
///   msstore        : Microsoft Store MSIX (updates through the Store)
///   linux          : Linux direct download (opens browser)
///   linux_aur      : Linux AUR package (no in-app updater)
///   ios_signed     : Signed IPA (App Store)
///   ios_unsigned   : Unsigned IPA (sideload)
library;

import 'dart:io';
import 'package:flutter/foundation.dart';

enum DistributionChannel {
  apk,
  aab,
  macosDmg,
  macosPkg,
  windows,
  microsoftStore,
  linux,
  linuxAur,
  iosSigned,
  iosUnsigned,
  unknown,
}

class AppDistribution {
  const AppDistribution._();

  static const _raw =
      String.fromEnvironment('DISTRIBUTION_CHANNEL');

  static DistributionChannel get channel {
    switch (_raw.toLowerCase().trim()) {
      case 'apk':
        return DistributionChannel.apk;
      case 'aab':
        return DistributionChannel.aab;
      case 'macos_dmg':
        return DistributionChannel.macosDmg;
      case 'macos_pkg':
        return DistributionChannel.macosPkg;
      case 'windows':
        return DistributionChannel.windows;
      case 'msstore':
        return DistributionChannel.microsoftStore;
      case 'linux':
        return DistributionChannel.linux;
      case 'linux_aur':
        return DistributionChannel.linuxAur;
      case 'ios_signed':
        return DistributionChannel.iosSigned;
      case 'ios_unsigned':
        return DistributionChannel.iosUnsigned;
      default:
        if (!kIsWeb && Platform.isWindows) {
          return DistributionChannel.windows;
        }
        return DistributionChannel.unknown;
    }
  }

  // TODO(CAPI-23): set this to true again once Stratos publishes its own
  // releases, and point AppUpdateService at them. The releases it reads today
  // are the upstream project's.
  /// While false, no build checks for a release or shows an update notice or
  /// setting.
  static const bool updateChecksEnabled = false;

  /// Whether this build prompts about updates (linking to the releases page).
  static bool get supportsInAppUpdates => supportsInAppUpdatesOn(channel);

  /// [supportsInAppUpdates] for a given [channel]. Always false while
  /// [updateChecksEnabled] is off, and for store/managed distributions (AAB,
  /// AUR, PKG, Microsoft Store, signed IPA), which update through their store.
  @visibleForTesting
  static bool supportsInAppUpdatesOn(DistributionChannel channel) {
    if (!updateChecksEnabled) return false;
    switch (channel) {
      case DistributionChannel.apk:
      case DistributionChannel.macosDmg:
      case DistributionChannel.windows:
      case DistributionChannel.linux:
        return true;
      default:
        return false;
    }
  }
}
