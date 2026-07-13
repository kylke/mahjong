import 'package:flutter/material.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/tiles.dart';

/// Renders the player's concealed hand as tappable tile labels, grouped by
/// suit then honors — mirrors `CliView.renderHand` in
/// `mahjong_cli/lib/cli_view.dart`.
///
/// The drawn tile is highlighted with `*` (per `blocks.md:524`). Tapping a
/// tile calls [onTileTap] with that tile — the parent uses this to call
/// `submitAction(Discard(tile))`.
///
/// No tile images — text labels only (`Tile.shortName`).
class HandWidget extends StatelessWidget {
  final List<Tile> concealed;
  final List<Meld> melds;
  final List<Tile> flowers;
  final Tile? drawnTile;
  final bool enabled;
  final ValueChanged<Tile> onTileTap;

  const HandWidget({
    super.key,
    required this.concealed,
    this.melds = const [],
    this.flowers = const [],
    this.drawnTile,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (manzu.isNotEmpty)
          _SuitRow(
              label: '萬',
              tiles: manzu,
              drawnTile: drawnTile,
              enabled: enabled,
              onTap: onTileTap),
        if (pinzu.isNotEmpty)
          _SuitRow(
              label: '筒',
              tiles: pinzu,
              drawnTile: drawnTile,
              enabled: enabled,
              onTap: onTileTap),
        if (souzu.isNotEmpty)
          _SuitRow(
              label: '條',
              tiles: souzu,
              drawnTile: drawnTile,
              enabled: enabled,
              onTap: onTileTap),
        if (honors.isNotEmpty)
          _SuitRow(
              label: '字',
              tiles: honors,
              drawnTile: drawnTile,
              enabled: enabled,
              onTap: onTileTap),
        if (melds.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Melds: ${melds.map((m) => '(${m.tiles.map((t) => t.shortName).join(' ')})').join(' ')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (flowers.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            '花: ${flowers.map((t) => t.shortName).join(' ')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (drawnTile != null) ...[
          const SizedBox(height: 2),
          Text(
            '(* = tile you just drew)',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ],
    );
  }
}

class _SuitRow extends StatelessWidget {
  final String label;
  final List<Tile> tiles;
  final Tile? drawnTile;
  final bool enabled;
  final ValueChanged<Tile> onTap;

  const _SuitRow({
    required this.label,
    required this.tiles,
    required this.drawnTile,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          ...tiles.map((tile) {
            final isDrawn = drawnTile != null && tile == drawnTile;
            return Padding(
              padding: const EdgeInsets.only(right: 2),
              child: _TileChip(
                label: tile.shortName,
                isDrawn: isDrawn,
                enabled: enabled,
                onTap: () => onTap(tile),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _TileChip extends StatelessWidget {
  final String label;
  final bool isDrawn;
  final bool enabled;
  final VoidCallback onTap;

  const _TileChip({
    required this.label,
    required this.isDrawn,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = isDrawn ? '$label*' : label;
    return OutlinedButton(
      onPressed: enabled ? onTap : null,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        minimumSize: const Size(36, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor:
            isDrawn ? Theme.of(context).colorScheme.primaryContainer : null,
      ),
      child: Text(text, style: const TextStyle(fontSize: 14)),
    );
  }
}
