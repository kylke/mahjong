import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/seat.dart';

import 'tile_image.dart';

/// Compact opponent zone widget — renders a seat's label and melds in a
/// compact layout suitable for the West/East side columns or the North top
/// zone. Discarded tiles live on the table river (the center of the middle
/// section), not in the player sections.
///
/// Per `context/view.md` §4:
/// - North: full width, melds left
/// - West/East: narrow side column, melds stacked vertically
class OpponentZoneWidget extends StatelessWidget {
  final Seat seat;
  final bool isDealer;
  final bool isActive;
  final bool isThinking;
  final List<Meld> melds;
  final bool isHorizontal;
  final AppSettings settings;

  const OpponentZoneWidget({
    super.key,
    required this.seat,
    required this.isDealer,
    required this.isActive,
    required this.isThinking,
    required this.melds,
    this.isHorizontal = false,
    required this.settings,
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
        if (melds.isNotEmpty) _buildMelds(context),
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
      ],
    );
  }

  Widget _buildSeatLabel(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            _seatLabel(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              color: isActive ? theme.colorScheme.primary : null,
            ),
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
              settings.dealerBadge,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onPrimary,
                fontSize: 9,
              ),
            ),
          ),
        ],
        if (isThinking) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              settings.thinkingLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMelds(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: melds.map((meld) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).dividerColor,
              width: 0.5,
            ),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < meld.tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 1),
                TileImage(tile: meld.tiles[i], width: 24),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  String _seatLabel() {
    return settings.seatLabel(seat);
  }
}
