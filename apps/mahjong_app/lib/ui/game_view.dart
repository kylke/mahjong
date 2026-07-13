import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_engine/action.dart';

/// Placeholder game screen — step 8 will replace this with the full game UI
/// (hand, discards, event log, action buttons, claim/kong dialogs).
///
/// This minimal version subscribes to [GameController.stateStream], calls
/// [GameController.start], and renders the [GameState] as text so the
/// controller wiring is verifiable end-to-end.
class GameView extends StatefulWidget {
  final GameController controller;

  const GameView({
    super.key,
    required this.controller,
  });

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  late GameController _controller;
  GameState? _state;
  StreamSubscription<GameState>? _subscription;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller;
    _subscription = _controller.stateStream.listen(
      (state) => setState(() => _state = state),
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

  @override
  void dispose() {
    _subscription?.cancel();
    unawaited(_controller.dispose().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return Scaffold(
      appBar: AppBar(
        title: Text(_phaseLabel(state?.phase)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: state == null
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(state),
    );
  }

  Widget _buildBody(GameState state) {
    if (state.phase == GamePhase.ended) {
      return _buildEnded(state);
    }
    return Column(
      children: [
        if (state.statusMessage != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              state.statusMessage!,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Phase: ${_phaseLabel(state.phase)}',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (state.pendingView != null) ...[
                Text(
                  'Your hand: ${state.pendingView!.concealed.map((t) => t.shortName).join(' ')}',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Wall remaining: ${state.pendingView!.wallRemaining}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                _buildActions(state),
              ],
              const SizedBox(height: 16),
              Text('Events (${state.events.length}):',
                  style: Theme.of(context).textTheme.titleSmall),
              ...state.events.reversed.take(10).map((e) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('  • $e',
                        style: Theme.of(context).textTheme.bodySmall),
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActions(GameState state) {
    final view = state.pendingView;
    if (view == null) return const SizedBox.shrink();

    if (view.isClaimWindow) {
      return Wrap(
        spacing: 8,
        children: [
          if (view.claims?.canHu ?? false)
            FilledButton(
              onPressed: () => _controller.submitAction(const Hu()),
              child: const Text('Hu'),
            ),
          if (view.claims?.canPung ?? false)
            FilledButton(
              onPressed: () =>
                  _controller.submitAction(ClaimPung(view.lastDiscard!)),
              child: const Text('Pung'),
            ),
          if (view.claims?.canKong ?? false)
            FilledButton(
              onPressed: () =>
                  _controller.submitAction(ClaimKong(view.lastDiscard!)),
              child: const Text('Kong'),
            ),
          OutlinedButton(
            onPressed: () => _controller.submitAction(const Pass()),
            child: const Text('Skip'),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 8,
      children: [
        ...view.concealed.map((tile) => OutlinedButton(
              onPressed: () => _controller.submitAction(Discard(tile)),
              child: Text(tile.shortName),
            )),
      ],
    );
  }

  Widget _buildEnded(GameState state) {
    final result = state.result;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            result?.winner != null ? Icons.emoji_events : Icons.handshake,
            size: 48,
          ),
          const SizedBox(height: 16),
          if (result?.winner != null)
            Text('Winner: ${result!.winner!.name}',
                style: Theme.of(context).textTheme.headlineSmall)
          else if (state.statusMessage != null)
            Text(state.statusMessage!,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center)
          else
            Text('流局 (Draw)', style: Theme.of(context).textTheme.headlineSmall),
          if (result?.scoreResult != null) ...[
            const SizedBox(height: 8),
            Text('Tai: ${result!.scoreResult!.totalTai}'),
            const SizedBox(height: 4),
            ...result.scoreResult!.payments.entries.map((e) => Text(
                  '${e.key.name}: ${e.value >= 0 ? '+' : ''}${e.value}',
                )),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Back to Menu'),
          ),
        ],
      ),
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
}
