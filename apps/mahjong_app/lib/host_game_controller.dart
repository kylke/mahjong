import 'dart:async';

import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

import 'game_controller.dart';

/// [GameController] for hosting a networked game: the local player (always
/// East/dealer) plus a mix of remote humans (over [HostServer]) and
/// heuristic bots.
///
/// Mirrors CLI host mode (`dart run bin/mahjong_cli.dart host`): starts a
/// [HostServer] on `0.0.0.0`, waits for [humanCount] - 1 remote clients to
/// connect (seats assigned South → West → North in connection order), then
/// assembles a [HostedGame] with [LocalHumanSeat] for the host +
/// [RemoteHumanSeat]/[BotSeat] for the others and runs the turn loop.
/// The host's port is shown in the status message so players can connect
/// manually via IP + port.
///
/// Disconnect handling (client→bot substitution) is inherited from
/// [HostedGame] — no extra wiring in this controller. When a remote client
/// disconnects mid-hand, a [HeuristicBot] takes over and the hand continues.
///
/// The UI never touches the engine or networking directly — it renders
/// [GameState] snapshots from [stateStream] (including "Waiting for N
/// player(s)…" / "X connected" status messages during setup) and forwards
/// the user's picks via [submitAction].
///
/// Lifecycle:
/// 1. Construct with a [seed], [humanCount] (1–4), and optional [port].
///    [botDelay]/[botMaxDelay] set the think pacing of bot-filled seats
///    (per action: uniform random in `[botDelay, botMaxDelay]`).
/// 2. The UI subscribes to [stateStream] in `initState`.
/// 3. Call [start] to bind the server, wait for clients, and run the hand.
/// 4. The UI calls [submitAction] on each user action.
/// 5. Call [dispose] when the widget is torn down.
class HostGameController extends GameController {
  @override
  final Seat mySeat = Seat.east;

  final int _seed;
  final int _humanCount;
  final int? _port;
  final Duration? _botDelay;
  final Duration? _botMaxDelay;
  final AppSettings _settings;

  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<GameEvent> _events = [];

  Completer<Action>? _pendingAction;

  HostServer? _host;
  StreamSubscription<HostConnection>? _connectionSub;
  int _connectedCount = 0;

  bool _disposed = false;

  /// The bound host port. Available after [start] binds the [HostServer].
  int get hostPort => _host?.port ?? 0;

  HostGameController({
    required int seed,
    required int humanCount,
    int? port,
    Duration? botDelay,
    Duration? botMaxDelay,
    AppSettings? settings,
  })  : _seed = seed,
        _humanCount = humanCount,
        _port = port,
        _botDelay = botDelay,
        _botMaxDelay = botMaxDelay,
        _settings = settings ?? AppSettings() {
    if (humanCount < 1 || humanCount > 4) {
      throw ArgumentError('humanCount must be 1-4, got $humanCount');
    }
  }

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
    if (_humanCount < 1 || _humanCount > 4) {
      throw ArgumentError('humanCount must be 1-4, got $_humanCount');
    }

    final remoteCount = _humanCount - 1;

    _host = HostServer();
    await _host!.start(
      port: _port ?? 0,
      wsPort: 0,
    );

    _pushStatus(_settings.hostingStatus(_host!.port, _host!.wsPort));

    final remoteSeats = <Seat, HostConnection>{};
    if (remoteCount > 0) {
      final seats = [Seat.south, Seat.west, Seat.north].take(remoteCount);
      final completer = Completer<void>();

      _connectionSub = _host!.onConnection.listen((connection) {
        if (_disposed) {
          connection.close();
          return;
        }
        if (_connectedCount >= remoteCount) {
          connection.close();
          return;
        }
        final host = _host;
        if (host == null) {
          connection.close();
          return;
        }
        final seat = seats.elementAt(_connectedCount);
        host.assignSeat(seat, connection);
        remoteSeats[seat] = connection;
        _connectedCount++;
        _pushStatus(_settings.playerConnectedStatus(
            seat, _connectedCount, remoteCount));
        if (_connectedCount >= remoteCount && !completer.isCompleted) {
          completer.complete();
        }
      });

      try {
        await completer.future.timeout(
          const Duration(minutes: 5),
          onTimeout: () => throw TimeoutException(
            'Only $_connectedCount of $remoteCount remote players connected',
          ),
        );
      } on Object catch (e) {
        if (!_disposed && !_stateController.isClosed) {
          _stateController.addError(e);
        }
        rethrow;
      } finally {
        await _connectionSub?.cancel();
        _connectionSub = null;
      }
    }

    if (_disposed) {
      await _cleanup();
      throw StateError('disposed during setup');
    }

    final seats = <Seat, SeatConfig>{
      mySeat: LocalHumanSeat(_handleRequestAction, _handleEvent),
    };
    final botSeats = [Seat.south, Seat.west, Seat.north];
    for (var i = 0; i < 3; i++) {
      final seat = botSeats[i];
      if (remoteSeats.containsKey(seat)) {
        seats[seat] = const RemoteHumanSeat();
      } else {
        seats[seat] = BotSeat(
          _seed + i + 1,
          delay: _botDelay,
          maxDelay: _botMaxDelay,
        );
      }
    }

    final game = HostedGame(seats: seats, hostServer: _host);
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
  void continueToNextHand() {
    throw UnsupportedError('Multi-hand chaining is not supported in Host mode');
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
    await _connectionSub?.cancel();
    _connectionSub = null;
    await _cleanup();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }

  Future<void> _cleanup() async {
    await _host?.close();
    _host = null;
  }

  Future<Action> _handleRequestAction(View view) {
    if (_disposed) {
      return Future.error(StateError('disposed'));
    }
    final phase = view.isClaimWindow ? GamePhase.claimWindow : GamePhase.myTurn;
    _pendingAction = Completer<Action>();
    _pushState(GameState(
      pendingView: view,
      events: _events,
      phase: phase,
    ));
    return _pendingAction!.future;
  }

  void _handleEvent(GameEvent event) {
    _events.add(event);
    if (event is HandEnded) {
      _pushState(GameState(
        pendingView: null,
        events: _events,
        phase: GamePhase.ended,
        result: event.result,
      ));
      return;
    }
    _pushState(GameState.waiting(events: _events));
  }

  void _pushStatus(String message) {
    _pushState(GameState.waiting(events: _events, statusMessage: message));
  }

  void _pushState(GameState state) {
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(state);
    }
  }
}
