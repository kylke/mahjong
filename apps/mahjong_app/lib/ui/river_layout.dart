import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// One settled table-river tile: its position in the center section and
/// the random tilt it landed with.
class RiverCell {
  final Rect rect;

  /// Random tilt in radians, within ±[RiverLayout.maxTilt].
  final double rotation;

  const RiverCell({required this.rect, required this.rotation});

  /// [rotation] converted for `AnimatedRotation.turns`.
  double get turns => rotation / (2 * math.pi);
}

/// Layout for the table river — the small thrown discards scattered around
/// the big latest-discard tile in the center section.
///
/// Cells are handed out by discard order (a claimed tile never shifts the
/// tiles around it); positions and tilts are seeded by the hand number, so
/// the scatter is stable within a hand and view-local only.
class RiverLayout {
  static const double centerTileWidth = 60.0;
  static const double centerTileHeight = 84.0;
  static const double tileWidth = 26.0;
  static const double tileHeight = 36.4;
  static const double maxTilt = math.pi / 4;
  static const double labelGap = 6.0;

  /// Top edge of the "discarded by" label: a small gap below the big tile's
  /// bordered box (tile + 10px chrome), clamped to stay on-screen. Shared by
  /// the label widget in game_view and the label exclusion zone.
  static double labelTop(double h) => math.min(
      math.max(4, h / 2 + (centerTileHeight + 10) / 2 + labelGap), h - 18);

  /// Areas small river tiles must avoid: the big latest-discard tile with
  /// its highlight border (plus breathing room for tilted corners) and the
  /// "discarded by" label under it.
  static List<Rect> exclusionRects(double w, double h) {
    final bigTile = Rect.fromCenter(
      center: Offset(w / 2, h / 2),
      width: centerTileWidth + 10,
      height: centerTileHeight + 10,
    ).inflate(12);
    final labelLeft = math.max(0, (w - 200) / 2);
    final top = labelTop(h);
    return [
      bigTile,
      Rect.fromLTWH(labelLeft - 4, top - 4, 208, 26),
    ];
  }

  static List<RiverCell> compute(double w, double h, int handNumber) {
    final cols = math.max(2, ((w - 8) / (tileWidth + 6)).floor());
    final rows = math.max(2, ((h - 8) / (tileHeight + 6)).floor());
    final cellW = math.max(tileWidth, (w - 8) / cols);
    final cellH = math.max(tileHeight, (h - 8) / rows);
    final rng = math.Random(handNumber * 977 + 13);
    final excluded = exclusionRects(w, h);
    final cells = <RiverCell>[];
    final fallback = <RiverCell>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final jx = rng.nextDouble() * math.max(0, cellW - tileWidth);
        final jy = rng.nextDouble() * math.max(0, cellH - tileHeight);
        final rotation = (rng.nextDouble() * 2 - 1) * maxTilt;
        final rect = Rect.fromLTWH(
            4 + c * cellW + jx, 4 + r * cellH + jy, tileWidth, tileHeight);
        final cell = RiverCell(rect: rect, rotation: rotation);
        fallback.add(cell);
        if (!excluded.any((e) => e.overlaps(rect))) cells.add(cell);
      }
    }
    if (cells.isEmpty) {
      fallback.shuffle(math.Random(handNumber * 977 + 7));
      return fallback;
    }
    cells.shuffle(math.Random(handNumber * 977 + 7));
    return cells;
  }
}