/// Which Stratos app this build is, chosen at build time with
/// `--dart-define=STRATOS_APP=player|manager` (default: player).
///
/// The Media Player has no server-management features; the Server Manager is
/// the same code with the admin entry points switched on (SPK-06).
abstract final class StratosApp {
  static const String _variant =
      String.fromEnvironment('STRATOS_APP', defaultValue: 'player');

  /// True in the Stratos Server Manager build.
  static const bool isManager = _variant == 'manager';

  /// True in the Stratos Media Player build.
  static const bool isPlayer = !isManager;

  /// The product name shown to the user.
  static const String displayName =
      isManager ? 'Stratos Server Manager' : 'Stratos Media Player';
}
