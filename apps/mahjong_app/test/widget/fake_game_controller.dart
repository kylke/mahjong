import 'dart:async';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_engine/action.dart' as engine;
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/hand_result.dart';

/// Scriptable [GameController] for widget tests: pushes hand-built
/// [GameState] snapshots and records submitted actions.
class FakeGameController extends GameController {
  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<engine.Action> submittedActions = [];

  /// When true, [submitAction] throws `StateError` (simulating a superseded
  /// action) without recording it.
  bool throwOnSubmit = false;

  void pushState(GameState state) => _stateController.add(state);

  @override
  Seat get mySeat => Seat.east;

  @override
  Stream<GameState> get stateStream => _stateController.stream;

  @override
  void submitAction(engine.Action action) {
    if (throwOnSubmit) throw StateError('action superseded');
    submittedActions.add(action);
  }

  final Completer<HandResult> _handComplete = Completer<HandResult>();

  @override
  void continueToNextHand() {}

  @override
  Future<HandResult> start() => _handComplete.future;

  @override
  Future<void> dispose() async {
    await _stateController.close();
  }
}
