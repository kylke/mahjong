import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';

import 'river_layout.dart';
import 'tile_image.dart';

/// Tiles currently lying on the table — the **table river** — in discard
/// order, with the discarder of each. Replayed from broadcast events (the
/// river is public information, so this works in every phase): claimed
/// and deal-in-won tiles leave the river; everything else stays.
List<({Tile tile, Seat discarder})> riverTilesFromEvents(
    List<GameEvent> events) {
  final river = <({Tile tile, Seat discarder})>[];
  for (final e in events) {
    switch (e) {
      case Discarded(:final seat, :final tile):
        river.add((tile: tile, discarder: seat));
        break;
      case ClaimMade():
        // A claim picks up the discarded tile — it leaves the river.
        if (river.isNotEmpty) river.removeLast();
        break;
      case HuDeclared(:final winType):
        // Deal-in: the winner takes the winning tile into their hand (the
        // session removes it from the discarder's pile before
        // broadcasting). Self-draw has no pending discard.
        if (winType == WinType.dealIn && river.isNotEmpty) {
          river.removeLast();
        }
        break;
      default:
        break;
    }
  }
  return river;
}

/// The center section: every discard rendered on its jittered scatter cell.
class TableRiverWidget extends StatefulWidget {
  final List<({Tile tile, Seat discarder})> river;
  final int handNumber;

  /// Anchored to the big newest discard so the claim popup (rendered in an
  /// overlay by `GameView`) can position itself just below the tile.
  final LayerLink claimLink;

  const TableRiverWidget({
    super.key,
    required this.river,
    required this.handNumber,
    required this.claimLink,
  });

  @override
  State<TableRiverWidget> createState() => _TableRiverWidgetState();
}

class _TableRiverWidgetState extends State<TableRiverWidget> {
  static const double _centerTileWidth = RiverLayout.centerTileWidth;
  static const double _centerTileHeight = RiverLayout.centerTileHeight;
  static const Duration _riverSettle = Duration(milliseconds: 250);

  /// River cells (position + tilt), cached per container size and hand.
  /// Positions are handed out by discard order, with per-cell jitter and
  /// tilt, so a claimed tile never shifts the tiles around it. All grid
  /// cells are used (no exclusion zones); the newest discard renders
  /// enlarged on its own cell (see build).
  List<RiverCell>? _riverCellData;
  double? _riverCellsW;
  double? _riverCellsH;
  int? _riverCellsHand;

  List<RiverCell> _riverCellsFor(double w, double h, int handNumber) {
    if (_riverCellData != null &&
        _riverCellsW == w &&
        _riverCellsH == h &&
        _riverCellsHand == handNumber) {
      return _riverCellData!;
    }
    _riverCellData = RiverLayout.compute(w, h, handNumber);
    _riverCellsW = w;
    _riverCellsH = h;
    _riverCellsHand = handNumber;
    return _riverCellData!;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final cells = _riverCellsFor(w, h, widget.handNumber);
          final river = widget.river;
          final children = <Widget>[];

          // Every discard lands directly on its scatter cell with the
          // random tilt it keeps for its whole life on the table. The
          // newest discard renders enlarged on its own cell (clamped so it
          // never leaves the section) and shrinks back onto that cell —
          // centered throughout — as soon as the next discard arrives
          // (AnimatedPositioned/AnimatedRotation on the shared river key).
          for (var i = 0; i < river.length; i++) {
            // Beyond the grid, tiles wrap around and share cells (rare,
            // late hand) — they never disappear.
            final cell = cells[i % cells.length];
            final isLatest = i == river.length - 1;
            final width = isLatest ? _centerTileWidth : cell.rect.width;
            final height = isLatest ? _centerTileHeight : cell.rect.height;
            children.add(AnimatedPositioned(
              key: ValueKey('river-$i'),
              left: isLatest
                  ? _centeredIn(cell.rect.center.dx, width, w)
                  : cell.rect.left,
              top: isLatest
                  ? _centeredIn(cell.rect.center.dy, height, h)
                  : cell.rect.top,
              width: width,
              height: height,
              duration: _riverSettle,
              curve: Curves.easeOut,
              child: AnimatedRotation(
                turns: cell.turns,
                duration: _riverSettle,
                curve: Curves.easeOut,
                child: FittedBox(
                  fit: BoxFit.contain,
                  // Only the newest tile is a LayerLink leader — a link
                  // allows exactly one leader per frame. The claim popup
                  // follower uses showWhenUnlinked: false, so it stays
                  // hidden until this target is built and laid out.
                  child: isLatest
                      ? CompositedTransformTarget(
                          link: widget.claimLink,
                          child: TileImage(
                            key: ValueKey(
                                'center-${river[i].tile.shortName}'),
                            tile: river[i].tile,
                            width: _centerTileWidth,
                          ),
                        )
                      : TileImage(tile: river[i].tile, width: _centerTileWidth),
                ),
              ),
            ));
          }
          return Stack(children: children);
        },
      ),
    );
  }

  /// Left/top for a box of [size] centered at [center], clamped so the box
  /// never leaves the section (the big newest discard overflows its small
  /// cell near the edges).
  double _centeredIn(double center, double size, double max) =>
      (center - size / 2).clamp(0.0, math.max(0.0, max - size)).toDouble();
}
