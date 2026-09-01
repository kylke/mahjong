import 'package:flutter/material.dart';
import 'package:mahjong_engine/tiles.dart';

/// Face artwork asset basenames (under `assets/tiles/`) indexed by
/// [Tile.id] — order mirrors the engine's tile ids; files are rasterized
/// from the samoheen/mahjong-tiles Hong Kong set (CC0), see
/// `tool/make_tile_assets.sh` and `assets/tiles/CREDITS.md`.
const List<String> _tileAssetNames = [
  'm1',
  'm2',
  'm3',
  'm4',
  'm5',
  'm6',
  'm7',
  'm8',
  'm9',
  'p1',
  'p2',
  'p3',
  'p4',
  'p5',
  'p6',
  'p7',
  'p8',
  'p9',
  's1',
  's2',
  's3',
  's4',
  's5',
  's6',
  's7',
  's8',
  's9',
  'E',
  'S',
  'W',
  'N',
  'zhong',
  'fa',
  'bai',
  'spring',
  'summer',
  'autumn',
  'winter',
  'plum',
  'orchid',
  'bamboo',
  'chrysanthemum',
];

/// The artwork asset basename for [tile] (inside `assets/tiles/`).
String tileAssetName(Tile tile) {
  if (tile.id < 0 || tile.id >= _tileAssetNames.length) {
    throw RangeError.range(tile.id, 0, _tileAssetNames.length - 1, 'tile.id');
  }
  return _tileAssetNames[tile.id];
}

/// Full asset path of the face artwork for [tile].
String tileAssetPath(Tile tile) => 'assets/tiles/${tileAssetName(tile)}.png';

/// Renders a mahjong tile: a rounded ivory body with the face artwork
/// layered on top.
///
/// The Hong Kong-set artwork is face-only (transparent background), so this
/// widget draws the physical tile body itself — consistent across themes and
/// sizes. Height derives from [width] at the artwork's native 5:7 ratio.
///
/// No default key: identical tile kinds can legitimately appear multiple
/// times as siblings (hand copies, pungs, discard piles), which would trip
/// Flutter's duplicate-key assertion. Callers that need to locate a tile
/// pass an explicit context-unique [key] (e.g. `ValueKey('center-<name>')`);
/// tests find hand tiles via `find.byWidgetPredicate` on [tile].
class TileImage extends StatelessWidget {
  final Tile tile;
  final double width;
  final double height;
  final bool elevated;

  const TileImage({
    super.key,
    required this.tile,
    required this.width,
    this.elevated = false,
  }) : height = width * 1.4;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tile.displayName,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFDFCF7), Color(0xFFEFE9D8)],
          ),
          border: Border.all(color: const Color(0xFFB8B2A0)),
          boxShadow: elevated
              ? const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 3,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
        padding: EdgeInsets.all(width * 0.08),
        child: Image.asset(
          tileAssetPath(tile),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

/// A hand tile: [TileImage] with the tap-to-select / drawn-tile states from
/// `context/view.md` §8 — selection draws a secondary-color border, the
/// drawn tile gets a tinted background and is separated from the hand by a
/// gap (replacing the v1 `*` text marker).
class HandTile extends StatelessWidget {
  final Tile tile;
  final bool isDrawn;
  final bool isSelected;
  final bool enabled;
  final double width;
  final VoidCallback onTap;

  const HandTile({
    super.key,
    required this.tile,
    required this.onTap,
    this.isDrawn = false,
    this.isSelected = false,
    this.enabled = true,
    this.width = 46,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = TileImage(tile: tile, width: width, elevated: true);
    final marker = Container(
      key: isDrawn ? ValueKey('tile-drawn-${tile.shortName}') : null,
      padding: EdgeInsets.all(width * 0.05),
      decoration: BoxDecoration(
        color: isSelected
            ? scheme.secondaryContainer
            : isDrawn
                ? scheme.primaryContainer
                : null,
        borderRadius: BorderRadius.circular(width * 0.16),
      ),
      // Painted on top instead of a decoration border: a border would grow
      // the tile by its width and shift the centered hand line on select.
      foregroundDecoration: isSelected
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(width * 0.16),
              border: Border.all(color: scheme.secondary, width: 2),
            )
          : null,
      child: body,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: EdgeInsets.only(left: isDrawn ? width * 0.18 : 0),
        child: marker,
      ),
    );
  }
}
