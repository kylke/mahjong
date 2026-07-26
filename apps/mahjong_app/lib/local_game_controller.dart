import 'dart:async';

import 'package:mahjong_engine/action.dart';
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
/// Mirrors CLI local mode (`dart run bin/mahjong_cli.dart [seed]`): builds a
/// [LocalGame] with a [LocalHumanSeat] for [mySeat] and [BotSeat]s for the
/// other three seats, then drives the turn loop. The UI never touches the
/// engine directly — it renders [GameState] snapshots from [stateStream] and
/// forwards the user's picks via [submitAction].
///
/// Lifecycle:
/// 1. Construct with a [seed] (and optional [mySeat]).
/// 2. The UI subscribes to [stateStream] in `initState`.
/// 3. Call [start] to kick off the hand; it returns when the hand ends.
/// 4. The UI calls [submitAction] on each user action.
/// 5. Call [dispose] when the widget is torn down.
class LocalGameController extends GameController {
  @override
  final Seat mySeat;

  final int _seed;
  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<GameEvent> _events = [];

  Completer<Action>? _pendingAction;

  bool _disposed = false;

  LocalGameController({
    required int seed,
    this.mySeat = Seat.east,
  }) : _seed = seed;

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
  Future<HandResult> start() async {
    if (_disposed) {
      throw StateError('Cannot start a disposed controller');
    }
    final seats = <Seat, SeatConfig>{
      mySeat: LocalHumanSeat(_handleRequestAction, _handleEvent),
    };
    final botSeats = Seat.values.where((s) => s != mySeat).toList();
    for (var i = 0; i < botSeats.length; i++) {
      seats[botSeats[i]] = BotSeat(_seed + i + 1);
    }

    final game = LocalGame(seats: seats);
    try {
      return await game.runHand(
        dealerSeat: mySeat,
        lianZhuangTai: 0,
        seed: _seed,
      );
    } catch (e) {
      if (!_disposed && !_stateController.isClosed) {
        _stateController.addError(e);
      }
      rethrow;
    }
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
        ));
      }
      return;
    }
    if (!_disposed) {
      _stateController.add(GameState.waiting(events: _events));
    }
  }
}
