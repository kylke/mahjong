import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

/// A seat occupant — human, bot, scripted, or remote.
///
/// The only async seam in the system. The session calls [requestAction] when
/// it needs a decision from this player and [notify] to broadcast events.
abstract class Player {
  Seat get seat;

  /// Called when the player must choose an action (draw, discard, claim, etc.).
  /// The [view] contains all information visible to this seat.
  Future<Action> requestAction(View view);

  /// One-way broadcast of game events. Called for every event that occurs,
  /// including events for other seats (with public info only in the [event]).
  void notify(GameEvent event);
}
