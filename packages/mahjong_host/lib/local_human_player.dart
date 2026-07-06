import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';

/// A [Player] adapter that delegates to callback functions provided by a
/// local UI controller (CLI, Flutter app, etc.).
///
/// The action callback receives the current [View] and must resolve with the
/// player's chosen [Action]. The event callback receives [GameEvent]s for
/// display or logging.
class LocalHumanPlayer implements Player {
  @override
  final Seat seat;
  final Future<Action> Function(View) _requestAction;
  final void Function(GameEvent) _onEvent;

  LocalHumanPlayer({
    required this.seat,
    required Future<Action> Function(View) requestAction,
    required void Function(GameEvent) onEvent,
  })  : _requestAction = requestAction,
        _onEvent = onEvent;

  @override
  Future<Action> requestAction(View view) => _requestAction(view);

  @override
  void notify(GameEvent event) => _onEvent(event);
}
