import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

import 'action_timer_widget.dart';
import 'tile_image.dart';

/// Compact top bar: turn indicator, wall count, last discard, action timer.
class GameTopBar extends StatelessWidget {
  final GameState state;
  final View? view;
  final List<({Tile tile, Seat discarder})> river;
  final Seat? currentTurn;
  final AppSettings settings;

  const GameTopBar({
    super.key,
    required this.state,
    required this.view,
    required this.river,
    required this.currentTurn,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final wall = view?.wallRemaining ?? 0;
    final turn = currentTurn;
    final last = river.isEmpty ? null : river.last;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        children: [
          if (turn != null) ...[
            Text(_turnArrow(turn), style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 4),
            Text(
              settings.turnLabel(turn),
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            settings.wallLabel(wall),
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const Spacer(),
          if (last != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    settings.lastDiscardLabel(last.discarder),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(width: 4),
                  TileImage(
                    key: ValueKey('topbar-${last.tile.shortName}'),
                    tile: last.tile,
                    width: 14,
                  ),
                ],
              ),
            ),
          if (state.phase == GamePhase.myTurn ||
              state.phase == GamePhase.claimWindow)
            ActionTimerWidget(
              key: ValueKey(
                  '${state.phase}-${state.events.length}-${view?.actionTimeoutSeconds ?? 0}'),
              totalSeconds: view?.actionTimeoutSeconds,
              settings: settings,
            ),
        ],
      ),
    );
  }

  String _turnArrow(Seat currentTurn) {
    switch (currentTurn) {
      case Seat.east:
        return '▶';
      case Seat.south:
        return '▼';
      case Seat.west:
        return '◀';
      case Seat.north:
        return '▲';
    }
  }
}
