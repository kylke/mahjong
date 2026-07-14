import 'dart:async';
import 'dart:io' as io;

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/mdns.dart';
import 'package:mahjong_net/network_util.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

import 'game_controller.dart';

/// [GameController] for hosting a networked game: the local player (always
/// East/dealer) plus a mix of remote humans (over [HostServer] + mDNS) and
/// heuristic bots.
///
/// Mirrors CLI host mode (`dart run bin/mahjong_cli.dart host`): starts a
/// [HostServer] on `0.0.0.0`, advertises it via mDNS with [getLocalLanIp],
/// waits for [humanCount] - 1 remote clients to connect (seats assigned
/// South → West → North in connection order), then assembles a [HostedGame]
/// with [LocalHumanSeat] for the host + [RemoteHumanSeat]/[BotSeat] for the
/// others and runs the turn loop.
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
/// 2. The UI subscribes to [stateStream] in `initState`.
/// 3. Call [start] to bind the server, advertise, wait for clients, and run
///    the hand; it returns when the hand ends.
/// 4. The UI calls [submitAction] on each user action.
/// 5. Call [dispose] when the widget is torn down.
class HostGameController extends GameController {
  @override
  final Seat mySeat = Seat.east;

  final int _seed;
  final int _humanCount;
  final int? _port;

  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<GameEvent> _events = [];

  Completer<Action>? _pendingAction;

  HostServer? _host;
  MdnsAdvertiser? _advertiser;
  StreamSubscription<io.Socket>? _connectionSub;
  int _connectedCount = 0;

  bool _disposed = false;

  /// The bound host port. Available after [start] binds the [HostServer].
  /// Tests use this to connect a loopback client; the UI reads the port from
  /// [GameState.statusMessage] instead.
  int get hostPort => _host?.port ?? 0;

  HostGameController({
    required int seed,
    required int humanCount,
    int? port,
  })  : _seed = seed,
        _humanCount = humanCount,
        _port = port {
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
      address: io.InternetAddress.anyIPv4,
    );

    _pushStatus('Host IP: 0.0.0.0:${_host!.port}');

    if (remoteCount > 0) {
      final lanIp = await getLocalLanIp();
      if (lanIp != null) {
        _advertiser = MdnsAdvertiser();
        await _advertiser!.advertise(
          '_mahjong._tcp',
          _host!.port,
          hostIp: lanIp,
        );
        _pushStatus('Advertising on LAN at $lanIp:${_host!.port} — '
            'waiting for $remoteCount player(s)…');
      } else {
        _pushStatus('No LAN IP found; clients must connect manually to '
            '${_host!.port}');
      }
    }

    final remoteSeats = <Seat, io.Socket>{};
    if (remoteCount > 0) {
      final seats = [Seat.south, Seat.west, Seat.north].take(remoteCount);
      final completer = Completer<void>();

      _connectionSub = _host!.onConnection.listen((socket) {
        if (_disposed) {
          socket.destroy();
          return;
        }
        if (_connectedCount >= remoteCount) {
          socket.destroy();
          return;
        }
        final host = _host;
        if (host == null) {
          socket.destroy();
          return;
        }
        final seat = seats.elementAt(_connectedCount);
        host.assignSeat(seat, socket);
        remoteSeats[seat] = socket;
        _connectedCount++;
        _pushStatus('${seat.name} connected '
            '($_connectedCount/$remoteCount)');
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
        seats[seat] = BotSeat(_seed + i + 1);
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
    _advertiser?.stop();
    _advertiser = null;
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
