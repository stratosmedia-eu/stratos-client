import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/util/app_folder.dart';

void main() {
  late Directory base;

  setUp(() => base = Directory.systemTemp.createTempSync('app_folder'));
  tearDown(() => base.deleteSync(recursive: true));

  test('a new install gets a Stratos folder, not yet created', () async {
    expect(await appFolderPath(base.path), '${base.path}/Stratos');
    expect(base.listSync(), isEmpty);
  });

  test('keeps the folder an earlier build made', () async {
    Directory('${base.path}/Moonfin').createSync();

    expect(await appFolderPath(base.path), '${base.path}/Moonfin');
  });

  test('a file of that name is not an earlier folder', () async {
    File('${base.path}/Moonfin').createSync();

    expect(await appFolderPath(base.path), '${base.path}/Stratos');
  });
}
