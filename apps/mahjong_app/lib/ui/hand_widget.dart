import 'package:flutter/material.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/tiles.dart';

import 'tile_image.dart';

/// Renders the player's concealed hand as tappable tile images, grouped by
/// suit then honors — mirrors `CliView.renderHand` in
/// `mahjong_cli/lib/cli_view.dart`.
///
/// The drawn tile is separated by a gap and tinted (per `view.md` §4, the
/// image-era replacement for the `*` text marker). The selected tile gets a
/// secondary border (tap-to-select interaction, per `view.md` §8). Melds and
/// flowers render as smaller tile images.
class HandWidget extends StatelessWidget {
  final List<Tile> concealed;
  final List<Meld> melds;
  final List<Tile> flowers;
  final Tile? drawnTile;
  final Tile? selectedTile;
  final bool enabled;
  final ValueChanged<Tile> onTileTap;

  const HandWidget({
    super.key,
    required this.concealed,
    this.melds = const [],
    this.flowers = const [],
    this.drawnTile,
    this.selectedTile,
    this.enabled = true,
    required this.onTileTap,
  });

  @override
  Widget build(BuildContext context) {
    final manzu = concealed
        .where((t) => t.isSuit && t.suit == Suit.manzu)
        .toList()
      ..sort();
    final pinzu = concealed
        .where((t) => t.isSuit && t.suit == Suit.pinzu)
        .toList()
      ..sort();
    final souzu = concealed
        .where((t) => t.isSuit && t.suit == Suit.souzu)
        .toList()
      ..sort();
    final honors = concealed.where((t) => t.isHonor).toList()..sort();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (manzu.isNotEmpty)
            _SuitRow(
                label: '萬',
                tiles: manzu,
                drawnTile: drawnTile,
                selectedTile: selectedTile,
                enabled: enabled,
                onTap: onTileTap),
          if (pinzu.isNotEmpty)
            _SuitRow(
                label: '筒',
                tiles: pinzu,
                drawnTile: drawnTile,
                selectedTile: selectedTile,
                enabled: enabled,
                onTap: onTileTap),
          if (souzu.isNotEmpty)
            _SuitRow(
                label: '條',
                tiles: souzu,
                drawnTile: drawnTile,
                selectedTile: selectedTile,
                enabled: enabled,
                onTap: onTileTap),
          if (honors.isNotEmpty)
            _SuitRow(
                label: '字',
                tiles: honors,
                drawnTile: drawnTile,
                selectedTile: selectedTile,
                enabled: enabled,
                onTap: onTileTap),
          if (melds.isNotEmpty) ...[
            const SizedBox(height: 4),
            _MeldsRow(melds: melds),
          ],
          if (flowers.isNotEmpty) ...[
            const SizedBox(height: 4),
            _FlowersRow(flowers: flowers),
          ],
        ],
      ),
    );
  }
}

class _SuitRow extends StatelessWidget {
  final String label;
  final List<Tile> tiles;
  final Tile? drawnTile;
  final Tile? selectedTile;
  final bool enabled;
  final ValueChanged<Tile> onTap;

  const _SuitRow({
    required this.label,
    required this.tiles,
    required this.drawnTile,
    required this.selectedTile,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Tile equality is by id, so with two copies of the drawn kind both
    // would match; mark only the rightmost copy — it reads as "just drawn"
    // (separated at the end of the row), matching table convention.
    var drawnIndex = -1;
    if (drawnTile != null) {
      for (var i = 0; i < tiles.length; i++) {
        if (tiles[i] == drawnTile) drawnIndex = i;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        spacing: 2,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 24,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          for (var i = 0; i < tiles.length; i++)
            HandTile(
              tile: tiles[i],
              isDrawn: i == drawnIndex,
              isSelected: selectedTile != null && tiles[i] == selectedTile,
              enabled: enabled,
              onTap: () => onTap(tiles[i]),
            ),
        ],
      ),
    );
  }
}

class _MeldsRow extends StatelessWidget {
  final List<Meld> melds;

  const _MeldsRow({required this.melds});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Melds',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        ...melds.map(
          (meld) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < meld.tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 1),
                TileImage(tile: meld.tiles[i], width: 30),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FlowersRow extends StatelessWidget {
  final List<Tile> flowers;

  const _FlowersRow({required this.flowers});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 2,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '花',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        ...flowers.map(
          (tile) => TileImage(tile: tile, width: 26),
        ),
      ],
    );
  }
}
