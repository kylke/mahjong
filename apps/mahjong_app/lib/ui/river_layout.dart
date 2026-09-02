import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// One table-river tile: its scatter position and the random tilt it
/// landed with.
class RiverCell {
  final Rect rect;

  /// Random tilt in radians, within ±[RiverLayout.maxTilt].
  final double rotation;

  const RiverCell({required this.rect, required this.rotation});

  /// [rotation] converted for `AnimatedRotation.turns`.
  double get turns => rotation / (2 * math.pi);
}

/// Layout for the table river — discards thrown onto the middle section.
///
/// Every discard takes the next cell of a jittered grid (a claimed tile
/// never shifts the tiles around it); positions and tilts are seeded by the
/// hand number, so the scatter is stable within a hand and view-local only.
/// There is no fixed center area anymore: the newest discard renders
/// enlarged on its own cell (see game_view), so no cells are excluded.
class RiverLayout {
  static const double centerTileWidth = 60.0;
  static const double centerTileHeight = 84.0;
  static const double tileWidth = 26.0;
  static const double tileHeight = 36.4;
  static const double maxTilt = math.pi / 4;

  static List<RiverCell> compute(double w, double h, int handNumber) {
    final cols = math.max(2, ((w - 8) / (tileWidth + 6)).floor());
    final rows = math.max(2, ((h - 8) / (tileHeight + 6)).floor());
    final cellW = math.max(tileWidth, (w - 8) / cols);
    final cellH = math.max(tileHeight, (h - 8) / rows);
    final rng = math.Random(handNumber * 977 + 13);
    final cells = <RiverCell>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final jx = rng.nextDouble() * math.max(0, cellW - tileWidth);
        final jy = rng.nextDouble() * math.max(0, cellH - tileHeight);
        final rotation = (rng.nextDouble() * 2 - 1) * maxTilt;
        cells.add(RiverCell(
          rect: Rect.fromLTWH(
              4 + c * cellW + jx, 4 + r * cellH + jy, tileWidth, tileHeight),
          rotation: rotation,
        ));
      }
    }
    cells.shuffle(math.Random(handNumber * 977 + 7));
    return cells;
  }
}
