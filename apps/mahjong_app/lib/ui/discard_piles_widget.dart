import 'package:flutter/material.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

/// Renders 4 columns of discarded tile labels, one per seat — mirrors the
/// CLI's discard pile display. Each column shows the seat name and a
/// wrapped list of discarded tile short names.
///
/// No tile images — text labels only (`Tile.shortName`).
class DiscardPilesWidget extends StatelessWidget {
  final Map<Seat, List<Tile>> discards;
  final Seat? mySeat;

  const DiscardPilesWidget({
    super.key,
    required this.discards,
    this.mySeat,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: Seat.values.map((seat) {
        final pile = discards[seat] ?? [];
        final isMe = seat == mySeat;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? '${seat.name} (you)' : seat.name,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color:
                            isMe ? Theme.of(context).colorScheme.primary : null,
                      ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: pile.map((tile) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 3, vertical: 1),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                          width: 0.5,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        tile.shortName,
                        style: const TextStyle(fontSize: 11),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
