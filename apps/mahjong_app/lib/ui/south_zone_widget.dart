import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

import 'hand_widget.dart';

/// South zone (you, full width): header, hand line, and action buttons.
class SouthZoneWidget extends StatelessWidget {
  final View view;
  final Seat? mySeat;
  final bool isActivePhase;
  final Tile? selectedTile;
  final AppSettings settings;
  final void Function(Tile tile) onTileTap;
  final VoidCallback onHu;
  final VoidCallback onKong;

  const SouthZoneWidget({
    super.key,
    required this.view,
    required this.mySeat,
    required this.isActivePhase,
    required this.selectedTile,
    required this.settings,
    required this.onTileTap,
    required this.onHu,
    required this.onKong,
  });

  @override
  Widget build(BuildContext context) {
    final canHu = const HuDetector().isWinning(view.hand);
    final canKong = _hasKong();
    final isActive = isActivePhase;

    return AnimatedOpacity(
      opacity: isActive ? 1.0 : 0.6,
      duration: const Duration(milliseconds: 200),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: isActive
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor.withValues(alpha: 0.3),
            width: isActive ? 2 : 1,
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(6),
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context),
                  const SizedBox(height: 4),
                  Expanded(
                    child: HandWidget(
                      concealed: view.concealed,
                      melds: view.melds,
                      flowers: view.flowers,
                      drawnTile: view.lastDrawnTile,
                      enabled: isActivePhase,
                      selectedTile: selectedTile,
                      onTileTap: onTileTap,
                      settings: settings,
                    ),
                  ),
                ],
              ),
            ),
            if (isActivePhase) ...[
              const SizedBox(width: 8),
              _buildActions(canHu, canKong),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${settings.seatLabel(mySeat ?? view.seat)} — ${settings.youLabel}',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: isActivePhase ? FontWeight.bold : FontWeight.normal,
            color: isActivePhase ? theme.colorScheme.primary : null,
          ),
        ),
        if (selectedTile != null) ...[
          const SizedBox(width: 8),
          Text(
            settings.discardHint,
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.secondary),
          ),
        ],
      ],
    );
  }

  Widget _buildActions(bool canHu, bool canKong) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canHu) ...[
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: onHu,
            icon: const Icon(Icons.emoji_events, size: 18),
            label: Text(settings.huLabel),
          ),
        ],
        if (canKong) ...[
          const SizedBox(height: 4),
          OutlinedButton(
            onPressed: onKong,
            child: Text(settings.kongLabel),
          ),
        ],
      ],
    );
  }

  bool _hasKong() {
    for (final t in view.concealed) {
      if (canDeclareKong(view.hand, t) || canAddKong(view.hand, t)) return true;
    }
    return false;
  }
}
