import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/tiles.dart';

import 'tile_image.dart';

/// Renders the player's concealed hand as a **single sorted line** of
/// tappable tile images — melds and flowers each render as a single line
/// above it. Sort order follows `Tile.compareTo` (萬 1-9 → 筒 1-9 → 條 1-9 →
/// winds → dragons); the drawn tile is detached from the sort and rendered
/// at the far-right end with a gap + tint (per `view.md` §4). No suit
/// labels — the artwork is self-identifying.
///
/// Each line is centered when narrower than the available width, and
/// scrolls horizontally when wider; the whole widget scrolls vertically as
/// a fallback when the stacked lines exceed the south zone's height.
/// Opponent hands are never rendered (hidden) — this widget is only for the
/// local player.
class HandWidget extends StatelessWidget {
  final List<Tile> concealed;
  final List<Meld> melds;
  final List<Tile> flowers;
  final Tile? drawnTile;
  final Tile? selectedTile;
  final bool enabled;
  final ValueChanged<Tile> onTileTap;
  final AppSettings settings;

  const HandWidget({
    super.key,
    required this.concealed,
    this.melds = const [],
    this.flowers = const [],
    this.drawnTile,
    this.selectedTile,
    this.enabled = true,
    required this.onTileTap,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    // Detach one instance of the drawn kind from the sorted line — the
    // copies are indistinguishable, so the rightmost-drawn convention is
    // free to pull any of them to the end.
    final line = [...concealed]..sort();
    Tile? drawn;
    if (drawnTile != null) {
      final idx = line.indexOf(drawnTile!);
      if (idx >= 0) {
        drawn = line.removeAt(idx);
      } else {
        drawn = drawnTile;
      }
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (melds.isNotEmpty) _MeldsRow(melds: melds, settings: settings),
          if (flowers.isNotEmpty)
            _FlowersRow(flowers: flowers, settings: settings),
          _HandLine(
            tiles: line,
            drawnTile: drawn,
            selectedTile: selectedTile,
            enabled: enabled,
            onTap: onTileTap,
          ),
        ],
      ),
    );
  }
}

/// One hand-area line: centered when it fits, horizontally scrollable when
/// it overflows.
class _CenteredLine extends StatelessWidget {
  final Widget child;

  const _CenteredLine({required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          // The minWidth lets the inner Row's MainAxisAlignment.center
          // center content narrower than the viewport; wider content ignores
          // it and the scroll view scrolls instead.
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: child,
        ),
      ),
    );
  }
}

/// The concealed hand: one centered (scrollable) line, drawn tile last.
class _HandLine extends StatelessWidget {
  final List<Tile> tiles;
  final Tile? drawnTile;
  final Tile? selectedTile;
  final bool enabled;
  final ValueChanged<Tile> onTap;

  const _HandLine({
    required this.tiles,
    required this.drawnTile,
    required this.selectedTile,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _CenteredLine(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tile in tiles)
            HandTile(
              tile: tile,
              isSelected: selectedTile != null && tile == selectedTile,
              enabled: enabled,
              onTap: () => onTap(tile),
            ),
          if (drawnTile != null)
            HandTile(
              tile: drawnTile!,
              isDrawn: true,
              isSelected: selectedTile != null && drawnTile == selectedTile,
              enabled: enabled,
              onTap: () => onTap(drawnTile!),
            ),
        ],
      ),
    );
  }
}

/// Revealed melds: one centered (scrollable) line of bordered groups.
class _MeldsRow extends StatelessWidget {
  final List<Meld> melds;
  final AppSettings settings;

  const _MeldsRow({required this.melds, required this.settings});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: _CenteredLine(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              settings.meldsLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
            for (var i = 0; i < melds.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var j = 0; j < melds[i].tiles.length; j++) ...[
                    if (j > 0) const SizedBox(width: 1),
                    TileImage(tile: melds[i].tiles[j], width: 30),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Flowers: one centered (scrollable) line of mini tiles.
class _FlowersRow extends StatelessWidget {
  final List<Tile> flowers;
  final AppSettings settings;

  const _FlowersRow({required this.flowers, required this.settings});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: _CenteredLine(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              settings.flowersLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
            for (final tile in flowers)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: TileImage(tile: tile, width: 26),
              ),
          ],
        ),
      ),
    );
  }
}
