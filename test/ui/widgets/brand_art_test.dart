// SPDX-License-Identifier: GPL-3.0-only
// Copyright (c) Stratos Contributors. See LICENSE in the project root.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/ui/widgets/brand_art.dart';

void main() {
  const types = [
    'Movie',
    'Trailer',
    'Series',
    'Season',
    'Episode',
    'Video',
    'MusicVideo',
    'MusicAlbum',
    'MusicArtist',
    'Audio',
    'AudioBook',
    'Book',
    'Person',
    'TvChannel',
    'LiveTvChannel',
    'Program',
    'LiveTvProgram',
    'Recording',
    'Photo',
  ];

  test('every item type with a plate has a bundled picture', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/images/stratos/'));

    final pictures = [
      for (final type in types) BrandArt.placeholderFor(type),
      BrandArt.emptyLibrary,
      BrandArt.noResults,
      BrandArt.noConnection,
      BrandArt.noAccess,
      BrandArt.somethingBroke,
    ];
    for (final picture in pictures) {
      expect(picture, isNotNull);
      expect(File(picture!).existsSync(), isTrue, reason: picture);
    }
  });

  test('folders, collections and genres keep their own placeholder', () {
    for (final type in ['Folder', 'CollectionFolder', 'BoxSet', 'Genre', null]) {
      expect(BrandArt.placeholderFor(type), isNull, reason: '$type');
    }
  });

  testWidgets('state art is shorter on a short screen and says nothing', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(800, 360)),
          child: Center(child: BrandStateArt(BrandArt.noResults)),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.height, 108);
    expect(image.excludeFromSemantics, isTrue);
  });
}
