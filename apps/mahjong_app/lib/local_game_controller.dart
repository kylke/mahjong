import 'dart:async';

import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/local_game.dart';
import 'package:mahjong_host/seat_config.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

import 'game_controller.dart';

/// [GameController] for local play: 1 human (this seat, default East) + 3
/// heuristic bots, all in-process. No networking.
///
/// Runs a multi-hand loop: after each hand ends, pushes `GameState(ended)`
/// and waits for [continueToNextHand] before starting the next hand with
/// the correct dealer + 連莊台 carried over from the previous hand's
/// [HandResult]. Each hand uses a different seed (`_seed + handIndex`).
///
/// Lifecycle:
/// 1. Construct with a [seed] (and optional [mySeat]).
/// 2. The UI subscribes to [stateStream] in `initState`.
/// 3. Call [start] to begin the first hand.
/// 4. The UI calls [submitAction] on each user action.
/// 5. When the hand ends, the UI shows the result screen. "Play Again"
///    calls [continueToNextHand] to start the next hand.
/// 6. Call [dispose] when the widget is torn down.
class LocalGameController extends GameController {
  @override
  final Seat mySeat;

  final int _seed;
  final AppSettings _settings;
  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<GameEvent> _events = [];

  Completer<Action>? _pendingAction;
  Completer<void>? _playAgainCompleter;

  bool _disposed = false;
  int _handNumber = 0;
  Seat _dealerSeat;
  int _lianZhuangTai = 0;

  LocalGameController({
    required int seed,
    this.mySeat = Seat.east,
    required AppSettings settings,
  })  : _seed = seed,
        _settings = settings,
        _dealerSeat = Seat.east;

  @override
  Stream<GameState> get stateStream => _stateController.stream;

  @override
  void submitAction(Action action) {
    final pending = _pendingAction;
    if (pending == null) {
      throw StateError(
        'No action pending — submitAction called outside myTurn/claimWindow',
      );
    }
    _pendingAction = null;
    pending.complete(action);
  }

  @override
  void continueToNextHand() {
    final completer = _playAgainCompleter;
    if (completer != null && !completer.isCompleted) {
      _playAgainCompleter = null;
      completer.complete();
    }
  }

  @override
  Future<HandResult> start() async {
    if (_disposed) {
      throw StateError('Cannot start a disposed controller');
    }

    HandResult? lastResult;

    while (!_disposed) {
      _handNumber++;
      _events.clear();

      final seats = <Seat, SeatConfig>{
        mySeat: LocalHumanSeat(_handleRequestAction, _handleEvent),
      };
      final botSeats = Seat.values.where((s) => s != mySeat).toList();
      final botDelay = _settings.botSpeed.delay;
      final botMaxDelay = _settings.botSpeed.maxDelay;
      for (var i = 0; i < botSeats.length; i++) {
        seats[botSeats[i]] =
            BotSeat(_seed + i + 1, delay: botDelay, maxDelay: botMaxDelay);
      }

      final game = LocalGame(seats: seats);
      try {
        lastResult = await game.runHand(
          dealerSeat: _dealerSeat,
          lianZhuangTai: _lianZhuangTai,
          seed: _seed + _handNumber - 1,
        );
      } catch (e) {
        if (!_disposed && !_stateController.isClosed) {
          _stateController.addError(e);
        }
        rethrow;
      }

      if (_disposed) break;

      _dealerSeat = lastResult.nextDealer;
      _lianZhuangTai = lastResult.nextLianZhuangTai;

      _playAgainCompleter = Completer<void>();
      try {
        await _playAgainCompleter!.future;
      } on StateError {
        // dispose() was called while waiting for Play Again.
        break;
      }
    }

    return lastResult ??
        HandResult(
          winner: null,
          winType: WinType.draw,
          nextDealer: _dealerSeat,
          nextLianZhuangTai: _lianZhuangTai,
        );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final pending = _pendingAction;
    if (pending != null) {
      _pendingAction = null;
      if (!pending.isCompleted) {
        unawaited(pending.future.catchError((_) => const Pass()));
        pending.completeError(StateError('disposed'));
      }
    }
    final playAgain = _playAgainCompleter;
    if (playAgain != null && !playAgain.isCompleted) {
      _playAgainCompleter = null;
      playAgain.completeError(StateError('disposed'));
    }
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }

  Future<Action> _handleRequestAction(View view) {
    if (_disposed) {
      return Future.error(StateError('disposed'));
    }
    final phase = view.isClaimWindow ? GamePhase.claimWindow : GamePhase.myTurn;
    _pendingAction = Completer<Action>();
    _stateController.add(GameState(
      pendingView: view,
      events: _events,
      phase: phase,
      handNumber: _handNumber,
    ));
    return _pendingAction!.future;
  }

  void _handleEvent(GameEvent event) {
    _events.add(event);
    if (event is HandEnded) {
      if (!_disposed) {
        _stateController.add(GameState(
          pendingView: null,
          events: _events,
          phase: GamePhase.ended,
          result: event.result,
          handNumber: _handNumber,
        ));
      }
      return;
    }
    if (!_disposed) {
      _stateController.add(GameState.waiting(
        events: _events,
        handNumber: _handNumber,
      ));
    }
  }
}
