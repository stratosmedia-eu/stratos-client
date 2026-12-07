// SPDX-License-Identifier: GPL-3.0-only
// Copyright (c) Stratos Contributors. See LICENSE in the project root.

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Stratos brand v3 pictures for missing art and empty states (CAPI-23). The
/// files are copies of `export/apps/` in the brand folder under `docs/media`.
abstract final class BrandArt {
  static const _dir = 'assets/images/stratos';

  static const emptyLibrary = '$_dir/stratos-state-empty-library.png';
  static const noResults = '$_dir/stratos-state-no-results.png';
  static const noConnection = '$_dir/stratos-state-no-connection.png';
  static const noAccess = '$_dir/stratos-state-no-access.png';
  static const somethingBroke = '$_dir/stratos-state-something-broke.png';

  /// Where a plate sits in a card whose shape differs from the picture's: its
  /// symbol is in the upper third, so a crop keeps that part.
  static const placeholderAlignment = Alignment(0, -0.4);

  /// The plate for an item of [itemType] that has no art, or null where there
  /// is none (folders, collections, genres, studios).
  static String? placeholderFor(String? itemType) {
    final name = switch (itemType) {
      'Movie' || 'Trailer' => 'placeholder-movie',
      'Series' => 'placeholder-show',
      'Season' => 'placeholder-season',
      'Episode' => 'placeholder-episode',
      'Video' || 'MusicVideo' => 'placeholder-video',
      'MusicAlbum' => 'placeholder-album',
      'MusicArtist' => 'placeholder-artist',
      'Audio' => 'placeholder-track',
      'AudioBook' => 'placeholder-audiobook',
      'Book' => 'placeholder-ebook',
      'Person' => 'placeholder-person',
      'TvChannel' || 'LiveTvChannel' => 'placeholder-channel',
      'Program' || 'LiveTvProgram' => 'placeholder-programme',
      'Recording' => 'placeholder-recording',
      'Photo' => 'fallback-photo',
      _ => null,
    };
    return name == null ? null : '$_dir/stratos-$name.png';
  }
}

/// The picture above the text of an empty or error state. Decorative: the text
/// beside it says what happened.
class BrandStateArt extends StatelessWidget {
  /// One of the state pictures in [BrandArt].
  final String asset;

  const BrandStateArt(this.asset, {super.key});

  @override
  Widget build(BuildContext context) {
    // Short screens (a phone on its side) leave room for the text and button.
    final height = math.min(240.0, MediaQuery.sizeOf(context).height * 0.3);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.asset(
        asset,
        height: height,
        width: height * 4 / 3,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    );
  }
}
