import 'dart:async';

import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';

import 'game_controller.dart';

/// [GameController] for joining a remote host over [ClientTransport].
///
/// Mirrors CLI client mode (`dart run bin/mahjong_cli.dart join`): connects to
/// a host, listens for [ServerEvent]s, renders [GameState] snapshots, and sends
/// the user's [Action]s back via [submitAction]. No local rules authority — the
/// host owns the session; this controller only proposes actions and renders
/// the host's responses.
///
/// The [seat] is auto-detected from the first [ViewEvent] if not provided
/// (mirrors `CliClientSession`). Host disconnect is handled gracefully:
/// [stateStream] emits a [GameState] with [GamePhase.ended] and a
/// "Host disconnected" [GameState.statusMessage] (mirrors `CliClientSession`'s
/// friendly message), then [start]'s future completes with a [StateError]
/// describing the disconnection — callers should catch it to avoid unhandled
/// async exceptions.
///
/// Lifecycle:
/// 1. Construct with a connected [ClientTransport] (and optional [seat]).
/// 2. The UI subscribes to [stateStream] in `initState`.
/// 3. Call [start] to run the event loop; it returns when the hand ends or
///    the host disconnects.
/// 4. The UI calls [submitAction] on each user action.
/// 5. Call [dispose] when the widget is torn down.
class ClientGameController extends GameController {
  @override
  Seat get mySeat {
    final s = _seat;
    if (s == null) {
      throw StateError('Seat not yet assigned — call start() first');
    }
    return s;
  }

  Seat? _seat;
  final ClientTransport _transport;
  final AppSettings _settings;
  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<GameEvent> _events = [];

  Completer<Action>? _pendingAction;
  Completer<HandResult>? _handComplete;
  StreamSubscription<ServerEvent>? _subscription;

  bool _disposed = false;
  bool _ended = false;

  ClientGameController({
    required ClientTransport transport,
    Seat? seat,
    AppSettings? settings,
  })  : _transport = transport,
        _seat = seat,
        _settings = settings ?? AppSettings();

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
    _transport.send(ActionMessage(action));
    pending.complete(action);
  }

  @override
  Future<HandResult> start() async {
    if (_disposed) {
      throw StateError('Cannot start a disposed controller');
    }
    _handComplete = Completer<HandResult>();

    _subscription = _transport.events.listen(
      _onEvent,
      onError: (Object e) => _onDisconnect(_settings.connectionLostStatus(e)),
      onDone: () => _onDisconnect(_settings.connectionClosedStatus),
    );

    return _handComplete!.future;
  }

  @override
  void continueToNextHand() {
    throw UnsupportedError(
        'Multi-hand chaining is not supported in Client mode');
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
    await _subscription?.cancel();
    _subscription = null;
    await _transport.close();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }

  void _onEvent(ServerEvent event) {
    switch (event) {
      case ViewEvent(:final view):
        _seat ??= view.seat;
        final oldPending = _pendingAction;
        if (oldPending != null && !oldPending.isCompleted) {
          oldPending.completeError(
            StateError('Superseded by a new ViewEvent before action submitted'),
          );
        }
        final phase =
            view.isClaimWindow ? GamePhase.claimWindow : GamePhase.myTurn;
        _pendingAction = Completer<Action>();
        _pushState(GameState(
          pendingView: view,
          events: _events,
          phase: phase,
        ));
      case GameEventMessage(:final event):
        _events.add(event);
        if (event is HandEnded) {
          _finish(event.result);
        } else {
          _pushState(GameState.waiting(events: _events));
        }
      case RejectedEvent(:final reason):
        _pushState(GameState.waiting(
          events: _events,
          statusMessage: _settings.actionRejectedStatus(reason),
        ));
      case ResultEvent(:final result):
        _finish(result);
    }
  }

  void _finish(HandResult result) {
    if (_ended) return;
    _ended = true;
    _pushState(GameState(
      pendingView: null,
      events: _events,
      phase: GamePhase.ended,
      result: result,
    ));
    final c = _handComplete;
    if (c != null && !c.isCompleted) c.complete(result);
  }

  void _onDisconnect(String message) {
    if (_ended || _disposed) return;
    _ended = true;
    _pushState(GameState(
      pendingView: null,
      events: _events,
      phase: GamePhase.ended,
      statusMessage: message,
    ));
    final c = _handComplete;
    if (c != null && !c.isCompleted) {
      c.completeError(StateError(message));
    }
  }

  void _pushState(GameState state) {
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(state);
    }
  }
}
