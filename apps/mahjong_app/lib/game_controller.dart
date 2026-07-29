import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

/// Phases of the game lifecycle from the local player's perspective.
///
/// The UI renders different action surfaces depending on [phase]:
/// - [waiting] — not our turn; show events log + opponent activity only.
/// - [myTurn] — we must discard / declare kong / call hu; show hand + actions.
/// - [claimWindow] — an opponent discarded a claimable tile; show claim dialog.
/// - [ended] — the hand is over; show the result screen.
enum GamePhase { waiting, myTurn, claimWindow, ended }

/// An immutable snapshot of game state for the UI to render.
///
/// Pushed through [GameController.stateStream] whenever the controller observes
/// a change: a new [View] arrives (our turn / claim window), a [GameEvent] is
/// broadcast, or the hand ends. The UI listens to the stream and calls
/// `setState` with the latest snapshot — never calls `setState` during build.
///
/// The same [events] list accumulates across the hand; each snapshot carries a
/// fresh reference so the UI can diff on identity if desired.
class GameState {
  /// The view requiring an action from us, or `null` when we're waiting.
  ///
  /// Non-null iff [phase] is [GamePhase.myTurn] or [GamePhase.claimWindow].
  /// The UI reads [pendingView] to render the hand, discards, and available
  /// actions; button taps call [GameController.submitAction] with an [Action]
  /// derived from this view.
  final View? pendingView;

  /// Accumulated broadcast events for the event log, in arrival order.
  final List<GameEvent> events;

  /// The hand result, non-null when [phase] is [GamePhase.ended] and the hand
  /// terminated with a win or draw.
  final HandResult? result;

  /// Current phase — drives which action surface the UI shows.
  final GamePhase phase;

  /// Human-readable status line for the UI (e.g. "Connecting…",
  /// "Waiting for 2 player(s)…", "Host IP: 192.168.1.5:54321",
  /// "Host disconnected"). Null when there's no special status to show.
  final String? statusMessage;

  /// The 1-based hand number in a multi-hand session. Starts at 1.
  final int handNumber;

  const GameState._({
    required this.pendingView,
    required this.events,
    required this.phase,
    this.result,
    this.statusMessage,
    this.handNumber = 1,
  });

  /// Wraps [events] in an unmodifiable list so callers can't mutate the
  /// snapshot after construction. Use [GameState.waiting] or this factory
  /// when constructing from a mutable list.
  factory GameState({
    required View? pendingView,
    required List<GameEvent> events,
    required GamePhase phase,
    HandResult? result,
    String? statusMessage,
    int handNumber = 1,
  }) =>
      GameState._(
        pendingView: pendingView,
        events: List.unmodifiable(List.of(events)),
        phase: phase,
        result: result,
        statusMessage: statusMessage,
        handNumber: handNumber,
      );

  /// Convenience for a "nothing to act on yet" state.
  static GameState waiting({
    required List<GameEvent> events,
    String? statusMessage,
    int handNumber = 1,
  }) =>
      GameState._(
        pendingView: null,
        events: List.unmodifiable(List.of(events)),
        phase: GamePhase.waiting,
        statusMessage: statusMessage,
        handNumber: handNumber,
      );

  @override
  String toString() => 'GameState($phase, events=${events.length}, '
      'hasView=${pendingView != null}, result=${result?.winner})';
}

/// The seam between the Flutter UI and the game engine.
///
/// A thin controller that exposes game state as a [Stream<GameState>] and
/// receives the player's chosen [Action] via [submitAction]. The UI never
/// touches the engine, session, or networking directly — it only renders
/// snapshots and forwards taps.
///
/// Three implementations (see `blocks.md` "Flutter app skeleton"):
/// - [LocalGameController] — 1 human + 3 bots, in-process (no networking).
/// - [HostGameController] — hosts a networked game (local human + remote +
///   bots) via [HostServer].
/// - [ClientGameController] — joins a remote host via [ClientTransport].
///
/// The controller is **pure Dart** (no Flutter import) so it can be tested
/// with `dart test` and run inside `./tool/check.sh` without a Flutter SDK.
abstract class GameController {
  /// The seat this controller plays as.
  Seat get mySeat;

  /// Stream of [GameState] snapshots for the UI to render.
  ///
  /// The stream is broadcast (multi-listener safe). The UI subscribes in
  /// `initState` and unsubscribes in `dispose`. Each emission reflects the
  /// latest observable state; emissions are not replayed to late subscribers.
  Stream<GameState> get stateStream;

  /// Called by the UI when the user picks an action (button tap, tile tap).
  ///
  /// Completes the pending `requestAction` future the controller holds from
  /// the engine/session. Throws [StateError] if no action is currently
  /// pending (i.e. [GameState.phase] is not [GamePhase.myTurn] or
  /// [GamePhase.claimWindow]).
  void submitAction(Action action);

  /// Start the game. Returns the [HandResult] when the session ends.
  ///
  /// For [LocalGameController], this runs a multi-hand loop: after each
  /// hand, it pushes `GameState(ended)` and waits for [continueToNextHand]
  /// before starting the next hand with the correct dealer + 連莊台.
  /// The returned future completes when the user stops playing (dispose
  /// or no more hands).
  ///
  /// For [HostGameController] and [ClientGameController], a single hand
  /// is played (multi-hand chaining is deferred for networked modes).
  Future<HandResult> start();

  /// Continue to the next hand after the current hand ends.
  ///
  /// Called by the UI when the user taps "Play Again" on the result
  /// screen. Only meaningful for [LocalGameController] (multi-hand
  /// chaining). Other controllers throw [UnsupportedError].
  void continueToNextHand();

  /// Cancel/abort the game (user navigated away, app closed).
  ///
  /// Releases all held resources: stream subscriptions, network sockets,
  /// stream controllers. After [dispose], the controller
  /// must not be reused.
  Future<void> dispose();
}
