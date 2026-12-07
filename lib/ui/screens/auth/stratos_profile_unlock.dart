import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:server_silo/server_silo.dart'
    show SiloPinAccepted, SiloPinLocked, SiloPinRejected;
import 'package:server_stratos/server_stratos.dart';

import '../../../auth/models/server.dart';
import '../../../auth/models/user.dart';
import '../../../auth/services/stratos_token_storage.dart';
import '../../../auth/store/credential_store.dart';
import '../../../data/services/media_server_client_factory.dart';
import 'silo_profile_unlock.dart' show SiloPinDialog;

/// Asks for a Stratos profile's PIN when it has one and the sign-in does not
/// already act as it, then chooses the profile on the sign-in
/// (`POST /api/v1/auth/profile`). True when the profile may be used.
///
/// Uses Moonfin's Silo PIN dialog (a hidden text field): Stratos PINs are 4
/// to 8 digits and the profile does not say how long, while Moonfin's
/// numeric keypad (`PinEntryDialog`) submits at a fixed length. The dialog
/// runs in its digits mode (number pad, at most 8) without the "remember"
/// box: a chosen profile stays on the sign-in across app starts anyway.
Future<bool> unlockStratosProfileIfNeeded(
  BuildContext context, {
  required Server server,
  required PrivateUser user,
}) async {
  final storage = StratosTokenStorage(GetIt.instance<CredentialStore>());
  final client = GetIt.instance<MediaServerClientFactory>().getClient(
    serverId: server.id,
    serverType: server.serverType,
    baseUrl: server.address,
  );
  final stratos = stratosClientOf(client);
  if (stratos == null) return true;
  if (!await storage.needsPin(user, client)) return true;
  if (!await storage.restore(
    client: client,
    user: user,
    chooseProfile: false,
  )) {
    // Nothing stored: the person signs in again from the login screen.
    return false;
  }
  if (!context.mounted) return false;
  return SiloPinDialog.show(
    context,
    profileName: user.name,
    digitsOnly: true,
    maxDigits: 8,
    showRemember: false,
    onSubmit: (pin, _) async {
      final result = await stratos.selectProfile(user.id, pin: pin);
      return switch (result) {
        StratosProfileChosen() => const SiloPinAccepted('stratos'),
        StratosPinLocked(:final retryAfter) => SiloPinLocked(retryAfter),
        StratosPinRejected() => const SiloPinRejected(),
      };
    },
  );
}
