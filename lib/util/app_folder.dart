import 'dart:io';

/// The app's folder under [base], where the database and downloads go.
///
/// Installs from before the rebrand already have a "Moonfin" folder, and the
/// files in it must stay found, so it stays in use. Everyone else gets
/// "Stratos".
Future<String> appFolderPath(String base) async {
  final earlier = '$base/Moonfin';
  return await Directory(earlier).exists() ? earlier : '$base/Stratos';
}
