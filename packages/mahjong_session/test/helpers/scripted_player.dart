import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';

/// A test double [Player] that replays a scripted list of actions.
///
/// Actions are matched in order regardless of the [View] content. This is a
/// **real Player implementation with real behavior** — not a mock. If the
/// script runs out of actions before the hand ends, the next
/// [requestAction] call throws.
class ScriptedPlayer implements Player {
  @override
  final Seat seat;
  final List<Action> _script;
  int _index = 0;
  final List<GameEvent> receivedEvents = [];

  ScriptedPlayer(this.seat, List<Action> script)
      : _script = List.unmodifiable(script);

  @override
  Future<Action> requestAction(View view) async {
    if (_index >= _script.length) {
      throw StateError(
          'ScriptedPlayer($seat) ran out of actions at index $_index');
    }
    final action = _script[_index++];
    return action;
  }

  @override
  void notify(GameEvent event) {
    receivedEvents.add(event);
  }

  int get actionsConsumed => _index;
  bool get hasMoreActions => _index < _script.length;
}
