import 'package:flutter/material.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

/// Compact opponent zone widget — renders a seat's label, melds, and discards
/// in a compact layout suitable for the West/East side columns or the North
/// top zone.
///
/// Per `context/view.md` §4:
/// - North: full width, melds left + discards right
/// - West/East: narrow side column, melds + discards stacked vertically
class OpponentZoneWidget extends StatelessWidget {
  final Seat seat;
  final bool isDealer;
  final bool isActive;
  final bool isThinking;
  final List<Meld> melds;
  final List<Tile> discards;
  final bool isHorizontal;

  const OpponentZoneWidget({
    super.key,
    required this.seat,
    required this.isDealer,
    required this.isActive,
    required this.isThinking,
    required this.melds,
    required this.discards,
    this.isHorizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = isActive
        ? theme.colorScheme.primary
        : theme.dividerColor.withValues(alpha: 0.3);

    return AnimatedOpacity(
      opacity: isActive ? 1.0 : 0.6,
      duration: const Duration(milliseconds: 200),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: borderColor,
            width: isActive ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(6),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.all(6),
        child:
            isHorizontal ? _buildHorizontal(context) : _buildVertical(context),
      ),
    );
  }

  Widget _buildHorizontal(BuildContext context) {
    return Row(
      children: [
        _buildSeatLabel(context),
        const SizedBox(width: 8),
        if (melds.isNotEmpty) ...[
          _buildMelds(context),
          const SizedBox(width: 8),
        ],
        Expanded(child: _buildDiscards(context)),
      ],
    );
  }

  Widget _buildVertical(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSeatLabel(context),
        if (melds.isNotEmpty) ...[
          const SizedBox(height: 4),
          _buildMelds(context),
        ],
        const SizedBox(height: 4),
        _buildDiscards(context),
      ],
    );
  }

  Widget _buildSeatLabel(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _seatLabel(),
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            color: isActive ? theme.colorScheme.primary : null,
          ),
        ),
        if (isDealer) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              '莊',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onPrimary,
                fontSize: 9,
              ),
            ),
          ),
        ],
        if (isThinking) ...[
          const SizedBox(width: 6),
          Text(
            '思考中...',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMelds(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children: melds.map((meld) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).dividerColor,
              width: 0.5,
            ),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            '(${meld.tiles.map((t) => t.shortName).join(' ')})',
            style: const TextStyle(fontSize: 11),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDiscards(BuildContext context) {
    if (discards.isEmpty) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 2,
      runSpacing: 2,
      children: discards.map((tile) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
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
    );
  }

  String _seatLabel() {
    switch (seat) {
      case Seat.east:
        return '東 (East)';
      case Seat.south:
        return '南 (South)';
      case Seat.west:
        return '西 (West)';
      case Seat.north:
        return '北 (North)';
    }
  }
}
