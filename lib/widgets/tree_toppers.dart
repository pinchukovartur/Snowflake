import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Each topper's picture: what can top a tree in the tree event, one for
/// each of its hills (see [treeHills]).
const _assets = {
  'bow': 'assets/SpiralTree/SpiralTree_Topper_Bow.png',
  'star': 'assets/SpiralTree/SpiralTree_Topper_Star5.png',
  'angel': 'assets/SpiralTree/SpiralTree_Topper_Angel.png',
  'spire': 'assets/SpiralTree/SpiralTree_Topper_Spire.png',
  'star2': 'assets/SpiralTree/SpiralTree_Topper_Star8.png',
};

/// The toppers' pictures, with how far down each its drawing starts and
/// ends (as shares of the picture's height), once [loadTopperImages] has run.
final _images = <String, ({ui.Image image, double top, double foot})>{};

/// Loads the toppers' pictures, and finds in each where its drawing starts
/// and ends, so it stands on its foot however much room is left round it.
Future<void> loadTopperImages() async {
  for (final MapEntry(key: kind, value: asset) in _assets.entries) {
    final codec = await ui.instantiateImageCodec((await rootBundle.load(asset)).buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    final px = (await image.toByteData())!;
    final w = image.width, h = image.height;
    bool row(int y) {
      for (var x = 0; x < w; x++) {
        if (px.getUint8((y * w + x) * 4 + 3) > 16) return true;
      }
      return false;
    }

    var top = 0, foot = h - 1;
    while (top < h - 1 && !row(top)) {
      top++;
    }
    while (foot > top && !row(foot)) {
      foot--;
    }
    _images[kind] = (image: image, top: top / h, foot: (foot + 1) / h);
  }
}

/// Draws topper [kind] (one of the toppers of [treeHills]), its drawing [h] tall,
/// standing on [foot].
void paintTopper(Canvas canvas, String kind, Offset foot, double h) {
  final t = _images[kind];
  if (t == null) return;
  final side = h / (t.foot - t.top);
  final src = Rect.fromLTWH(0, 0, t.image.width.toDouble(), t.image.height.toDouble());
  final dst = Rect.fromLTWH(foot.dx - side / 2, foot.dy - side * t.foot, side, side);
  canvas.drawImageRect(t.image, src, dst, Paint()..filterQuality = FilterQuality.medium);
}
