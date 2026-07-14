import 'dart:async';

import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/view.dart';

import 'app_screen.dart';
import 'action_timer_widget.dart';
import 'claim_dialog.dart';
import 'discard_piles_widget.dart';
import 'event_log_widget.dart';
import 'hand_widget.dart';
import 'kong_dialog.dart';
import 'result_widget.dart';

/// Main game screen — composes sub-widgets into the vertical layout per
/// `blocks.md:509-528`:
///
/// ```
/// Status bar → Opponent melds → Discard piles → Event log → Hand + Actions
/// ```
///
/// Subscribes to [GameController.stateStream], renders [GameState], and
/// routes button taps to [GameController.submitAction]. No tile images —
/// text labels only.
class GameView extends StatefulWidget {
  final GameController controller;
  final Future<GameController> Function()? controllerFactory;

  const GameView({
    super.key,
    required this.controller,
    this.controllerFactory,
  });

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  late GameController _controller;
  GameState? _state;
  Seat? _mySeat;
  StreamSubscription<GameState>? _subscription;
  bool _claimDialogShown = false;
  bool _isRestarting = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller;
    _subscription = _controller.stateStream.listen(
      _onState,
      onError: (Object e) {
        if (mounted) {
          setState(() => _state = GameState(
                pendingView: null,
                events: const [],
                phase: GamePhase.ended,
                statusMessage: 'Error: $e',
              ));
        }
      },
    );
    _start();
  }

  void _onState(GameState state) {
    if (state.pendingView != null) {
      _mySeat = state.pendingView!.seat;
    }
    setState(() => _state = state);
    if (state.phase == GamePhase.claimWindow && !_claimDialogShown) {
      _claimDialogShown = true;
      _showClaimDialog(state);
    } else if (state.phase != GamePhase.claimWindow) {
      _claimDialogShown = false;
    }
  }

  Future<void> _showClaimDialog(GameState state) async {
    final view = state.pendingView;
    if (view == null || !view.isClaimWindow) return;
    final action = await showClaimDialog(context, view: view);
    if (mounted) {
      try {
        _controller.submitAction(action);
      } on StateError {
        // Action may have been superseded; ignore.
      }
    }
  }

  Future<void> _start() async {
    try {
      await _controller.start();
    } catch (e) {
      if (mounted) {
        setState(() => _state = GameState(
              pendingView: null,
              events: _state?.events ?? [],
              phase: GamePhase.ended,
              statusMessage: 'Error: $e',
            ));
      }
    }
  }

  Future<void> _playAgain() async {
    if (_isRestarting) return;
    final factory = widget.controllerFactory;
    if (factory == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    _isRestarting = true;
    _subscription?.cancel();
    unawaited(_controller.dispose().catchError((_) {}));
    setState(() {
      _state = null;
      _mySeat = null;
      _claimDialogShown = false;
    });
    try {
      _controller = await factory();
    } catch (e) {
      _isRestarting = false;
      if (mounted) {
        setState(() => _state = GameState(
              pendingView: null,
              events: const [],
              phase: GamePhase.ended,
              statusMessage: 'Error: $e',
            ));
      }
      return;
    }
    _isRestarting = false;
    if (!mounted) return;
    _subscription = _controller.stateStream.listen(
      _onState,
      onError: (Object e) {
        if (mounted) {
          setState(() => _state = GameState(
                pendingView: null,
                events: const [],
                phase: GamePhase.ended,
                statusMessage: 'Error: $e',
              ));
        }
      },
    );
    _start();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    unawaited(_controller.dispose().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final title = _phaseLabel(state?.phase);

    return AppScreen(
      title: title,
      onBack: () => Navigator.of(context).pop(),
      body: state == null
          ? const Center(child: CircularProgressIndicator())
          : state.phase == GamePhase.ended
              ? _buildEnded(state)
              : _buildBody(state),
    );
  }

  Widget _buildBody(GameState state) {
    final view = state.pendingView;
    return Column(
      children: [
        _buildStatusBar(state),
        if (state.statusMessage != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              state.statusMessage!,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        const Divider(height: 1),
        if (view != null) ...[
          _buildOpponentMelds(view),
          const Divider(height: 1),
        ],
        Expanded(
          flex: 2,
          child: view != null
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child: DiscardPilesWidget(
                      discards: view.discards, mySeat: view.seat),
                )
              : const Center(child: Text('Waiting…')),
        ),
        const Divider(height: 1),
        Expanded(
          flex: 1,
          child: EventLogWidget(events: state.events, mySeat: _mySeat),
        ),
        const Divider(height: 1),
        if (view != null) _buildHandAndActions(view),
      ],
    );
  }

  Widget _buildStatusBar(GameState state) {
    final view = state.pendingView;
    final wall = view?.wallRemaining ?? 0;
    final turn = view?.currentTurn;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        children: [
          Icon(_phaseIcon(state.phase), size: 18),
          const SizedBox(width: 8),
          Text(
            turn != null
                ? '${turn.name} turn | Wall: $wall'
                : '${_phaseLabel(state.phase)} | Wall: $wall',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const Spacer(),
          if (view != null && view.lastDiscard != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(
                'Last: ${view.discarder?.name} ${view.lastDiscard!.shortName}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          if (state.phase == GamePhase.myTurn ||
              state.phase == GamePhase.claimWindow)
            ActionTimerWidget(
              key: ValueKey(
                  '${state.phase}-${state.events.length}-${view?.actionTimeoutSeconds ?? 0}'),
              totalSeconds: view?.actionTimeoutSeconds,
            ),
        ],
      ),
    );
  }

  Widget _buildOpponentMelds(View view) {
    final otherMelds = view.allMelds.entries
        .where((e) => e.key != view.seat && e.value.isNotEmpty)
        .toList();
    if (otherMelds.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Melds', style: Theme.of(context).textTheme.labelSmall),
          ...otherMelds.map((entry) {
            final meldStr = entry.value
                .map((m) => '(${m.tiles.map((t) => t.shortName).join(' ')})')
                .join(' ');
            return Text('${entry.key.name}: $meldStr',
                style: Theme.of(context).textTheme.bodySmall);
          }),
        ],
      ),
    );
  }

  Widget _buildHandAndActions(View view) {
    final canHu = const HuDetector().isWinning(view.hand);
    final canKong = _hasKong(view);

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HandWidget(
            concealed: view.concealed,
            melds: view.melds,
            flowers: view.flowers,
            drawnTile: view.lastDrawnTile,
            enabled: view.isMyTurn,
            onTileTap: (tile) {
              try {
                _controller.submitAction(Discard(tile));
              } on StateError {
                // Not our turn or action superseded; ignore.
              }
            },
          ),
          const SizedBox(height: 8),
          if (view.isMyTurn) _buildOwnTurnActions(view, canHu, canKong),
        ],
      ),
    );
  }

  Widget _buildOwnTurnActions(View view, bool canHu, bool canKong) {
    return Wrap(
      spacing: 8,
      children: [
        if (canHu)
          FilledButton.icon(
            onPressed: () => _controller.submitAction(const Hu()),
            icon: const Icon(Icons.emoji_events, size: 18),
            label: const Text('Hu'),
          ),
        if (canKong)
          OutlinedButton.icon(
            onPressed: () => _showKongDialog(view),
            icon: const Text('K'),
            label: const Text('Kong'),
          ),
      ],
    );
  }

  Future<void> _showKongDialog(View view) async {
    final action = await showKongDialog(context, view: view);
    if (mounted) {
      try {
        _controller.submitAction(action);
      } on StateError {
        // Action superseded; ignore.
      }
    }
  }

  bool _hasKong(View view) {
    for (final t in view.concealed) {
      if (canDeclareKong(view.hand, t) || canAddKong(view.hand, t)) return true;
    }
    return false;
  }

  Widget _buildEnded(GameState state) {
    return ResultWidget(
      result: state.result,
      statusMessage: state.statusMessage,
      onPlayAgain: _playAgain,
      onBackToMenu: () => Navigator.of(context).pop(),
    );
  }

  String _phaseLabel(GamePhase? phase) {
    switch (phase) {
      case null:
        return 'Starting…';
      case GamePhase.waiting:
        return 'Waiting';
      case GamePhase.myTurn:
        return 'Your Turn';
      case GamePhase.claimWindow:
        return 'Claim';
      case GamePhase.ended:
        return 'Game Over';
    }
  }

  IconData _phaseIcon(GamePhase phase) {
    switch (phase) {
      case GamePhase.waiting:
        return Icons.hourglass_empty;
      case GamePhase.myTurn:
        return Icons.front_hand;
      case GamePhase.claimWindow:
        return Icons.pan_tool;
      case GamePhase.ended:
        return Icons.flag;
    }
  }
}
