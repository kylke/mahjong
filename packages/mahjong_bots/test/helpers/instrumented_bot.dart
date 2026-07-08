import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';
import 'package:mahjong_bots/heuristic_bot.dart';

/// Shared event log that reconstructs per-seat concealed-tile counts and
/// wall accounting from the broadcast [GameEvent] stream.
///
/// The session is encapsulated (private hands and wall are not exposed), so
/// the fuzz harness derives full state from two observable sources:
///   - per-seat [View]s (own concealed, all melds, all discards, wall remaining)
///   - all [GameEvent]s (every player receives every broadcast event)
///
/// The concealed-count formula couples to the session's exact event emission
/// order (see `game_session.dart`). If the session changes its event
/// sequence, this formula must be updated — the fuzz test is a contract on
/// that sequence.
class EventLog {
  final Seat dealer;

  final List<GameEvent> events = [];

  /// Per-seat counts derived from events.
  /// drawn[s]      = count of `Drawn(s)` events (live + kong-replacement)
  /// discarded[s]  = count of `Discarded(s, _)` events
  /// claimChow[s]  = count of `ClaimMade(s, ClaimChow)` events
  /// claimPung[s]  = count of `ClaimMade(s, ClaimPung)` events
  /// claimKong[s]  = count of `ClaimMade(s, ClaimKong)` events
  /// kongConcealed[s] = count of `KongDeclared(s, _, concealed)` events
  /// kongAdded[s]     = count of `KongDeclared(s, _, added)` events
  /// kongMelded[s]    = count of `KongDeclared(s, _, melded)` events
  /// flowers[s]    = list of `FlowerDrawn(s, f)` tiles
  final Map<Seat, int> drawn = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> discarded = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> claimChow = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> claimPung = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> claimKong = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> kongConcealed = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> kongAdded = {for (final s in Seat.values) s: 0};
  final Map<Seat, int> kongMelded = {for (final s in Seat.values) s: 0};
  final Map<Seat, List<Tile>> flowers = {
    for (final s in Seat.values) s: []
  };

  EventLog({required this.dealer});

  void record(GameEvent event) {
    events.add(event);
    switch (event) {
      case Drawn(seat: final s):
        drawn[s] = drawn[s]! + 1;
      case Discarded(seat: final s, tile: _):
        discarded[s] = discarded[s]! + 1;
      case ClaimMade(seat: final s, claim: final action):
        switch (action) {
          case ClaimChow():
            claimChow[s] = claimChow[s]! + 1;
          case ClaimPung():
            claimPung[s] = claimPung[s]! + 1;
          case ClaimKong():
            claimKong[s] = claimKong[s]! + 1;
          case _:
            break;
        }
      case KongDeclared(seat: final s, tile: _, variant: final v):
        switch (v) {
          case KongVariant.concealed:
            kongConcealed[s] = kongConcealed[s]! + 1;
          case KongVariant.added:
            kongAdded[s] = kongAdded[s]! + 1;
          case KongVariant.melded:
            kongMelded[s] = kongMelded[s]! + 1;
        }
      case FlowerDrawn(seat: final s, flower: final f):
        flowers[s]!.add(f);
      case HandStarted():
      case TurnStarted():
      case HuDeclared():
      case HandEnded():
        break;
    }
  }

  /// Concealed tile count for seat [s], derived from the event sequence.
  ///
  /// Initial: 16 tiles (dealt) + 1 if dealer (17th tile).
  /// The initial deal and dealer's 17th tile do NOT emit `Drawn` events.
  ///
  ///     concealed = 16 + (1 if s == dealer)
  ///       + drawn[s]              // live draws + kong-replacement draws
  ///       - discarded[s]
  ///       - 2·claimChow[s]        // 2 tiles leave → meld (3rd is claimed tile)
  ///       - 2·claimPung[s]
  ///       - 3·claimKong[s]
  ///       - 4·kongConcealed[s]    // DeclareKong: 4 leave → meld
  ///       - 1·kongAdded[s]        // AddKong: 1 leaves, pung→kong
  ///       // kongMelded already counted via claimKong — don't double-count
  ///       // FlowerDrawn: net 0 (flower out, replacement in, no Drawn event)
  int concealedCount(Seat s) {
    return 16 +
        (s == dealer ? 1 : 0) +
        drawn[s]! -
        discarded[s]! -
        2 * claimChow[s]! -
        2 * claimPung[s]! -
        3 * claimKong[s]! -
        4 * kongConcealed[s]! -
        kongAdded[s]!;
  }

  /// Total `Drawn` events across all seats.
  int get totalDrawn => drawn.values.fold(0, (s, v) => s + v);

  /// Total `KongDeclared` events across all seats (all variants).
  int get totalKongDeclared {
    var total = 0;
    for (final s in Seat.values) {
      total += kongConcealed[s]! + kongAdded[s]! + kongMelded[s]!;
    }
    return total;
  }

  /// Total `FlowerDrawn` events across all seats.
  int get totalFlowerDrawn =>
      flowers.values.fold(0, (s, list) => s + list.length);

  /// Expected live-wall remaining count.
  ///
  /// Initial live wall: 128 tiles. The deal consumes 65 (64 + dealer's 17th),
  /// with no `Drawn` events emitted. Each `Drawn` event consumes one live
  /// tile, except kong-replacement draws (which draw from the dead wall but
  /// still emit `Drawn`). So:
  ///
  ///   wallRemaining = 128 - 65 - (totalDrawn - totalKongDeclared)
  ///                = 63 - totalDrawn + totalKongDeclared
  int expectedWallRemaining() => 63 - totalDrawn + totalKongDeclared;

  /// Expected dead-wall remaining count.
  ///
  /// Initial dead wall: 16 tiles. Each `FlowerDrawn` and `KongDeclared`
  /// consumes one dead-wall tile (replacement draw). The last dead-wall
  /// tile is permanently reserved (never drawn).
  int expectedDeadRemaining() => 16 - totalFlowerDrawn - totalKongDeclared;
}

/// A [HeuristicBot] decorator that runs fuzz invariants on every [View]
/// received and records all events in a shared [EventLog].
///
/// Bot behavior is unchanged — all decisions delegate to the wrapped
/// [HeuristicBot]. The decorator only adds invariant checks.
class InstrumentedBot implements Player {
  @override
  final Seat seat;
  final HeuristicBot _bot;
  final EventLog _log;
  final void Function(View, EventLog) _checkView;

  InstrumentedBot({
    required this.seat,
    required int seed,
    required EventLog log,
    required void Function(View, EventLog) checkView,
    this.isRecorder = false,
  })  : _bot = HeuristicBot(seat, seed: seed),
        _log = log,
        _checkView = checkView;

  /// Whether this bot is the designated event recorder for the shared
  /// [EventLog]. Since all 4 players receive the same broadcast events,
  /// only one bot should record to avoid quadruple-counting.
  final bool isRecorder;

  @override
  Future<Action> requestAction(View view) async {
    _checkView(view, _log);
    return _bot.requestAction(view);
  }

  @override
  void notify(GameEvent event) {
    if (isRecorder) _log.record(event);
    _bot.notify(event);
  }

  /// The wrapped bot's received events (for inspection in tests if needed).
  List<GameEvent> get botEvents => _bot.receivedEvents;
}

/// Runs all fuzz invariants on a [view] given the shared [log].
///
/// Throws a [StateError] with a descriptive message on any violation.
void checkViewInvariants(View view, EventLog log) {
  final seat = view.seat;
  final when = 'seat=$seat, turn=${view.currentTurn}, '
      'events=${log.events.length}';

  // ---- Invariant 1: Wall accounting -----------------------------------
  final expWall = log.expectedWallRemaining();
  if (view.wallRemaining != expWall) {
    throw StateError(
        'Wall mismatch $when: view.wallRemaining=${view.wallRemaining}, '
        'expected=$expWall (drawn=${log.totalDrawn}, '
        'kongDeclared=${log.totalKongDeclared})');
  }

  final expDead = log.expectedDeadRemaining();
  if (expDead < 1) {
    throw StateError(
        'Dead wall exhausted $when: expected remaining=$expDead '
        '(flowers=${log.totalFlowerDrawn}, kongDeclared=${log.totalKongDeclared})');
  }

  // ---- Invariant 2: Per-seat concealed count >= 0 ---------------------
  for (final s in Seat.values) {
    final c = log.concealedCount(s);
    if (c < 0) {
      throw StateError(
          'Negative concealed count $when: seat=$s has $c '
          '(drawn=${log.drawn[s]}, discarded=${log.discarded[s]}, '
          'chow=${log.claimChow[s]}, pung=${log.claimPung[s]}, '
          'kongClaim=${log.claimKong[s]}, '
          'kongConcealed=${log.kongConcealed[s]}, '
          'kongAdded=${log.kongAdded[s]})');
    }
  }

  // ---- Invariant 3: Total tile conservation = 144 ---------------------
  // own concealed (from view) + other concealed (from formula) + all melds
  // + all discards + all flowers + live wall + dead wall == 144
  final ownConcealed = view.concealed.length;
  var otherConcealed = 0;
  for (final s in Seat.values) {
    if (s != seat) otherConcealed += log.concealedCount(s);
  }

  var meldTiles = 0;
  for (final s in Seat.values) {
    for (final m in view.allMelds[s] ?? <Meld>[]) {
      meldTiles += m.size;
    }
  }

  var discardTiles = 0;
  for (final s in Seat.values) {
    discardTiles += view.discards[s]?.length ?? 0;
  }

  final flowerTiles = log.totalFlowerDrawn;

  final liveWall = view.wallRemaining;
  final deadWall = log.expectedDeadRemaining();

  final total = ownConcealed +
      otherConcealed +
      meldTiles +
      discardTiles +
      flowerTiles +
      liveWall +
      deadWall;

  if (total != 144) {
    throw StateError(
        'Tile conservation violated $when: total=$total (expected 144). '
        'ownConcealed=$ownConcealed, otherConcealed=$otherConcealed, '
        'melds=$meldTiles, discards=$discardTiles, flowers=$flowerTiles, '
        'liveWall=$liveWall, deadWall=$deadWall)');
  }

  // ---- Invariant 4: Per-tile-identity non-duplication ------------------
  // Count each tile kind in observable state: own concealed + all melds +
  // all discards + all flowers. Must not exceed max copies.
  final counts = <Tile, int>{};
  void add(Tile t) => counts[t] = (counts[t] ?? 0) + 1;

  for (final t in view.concealed) {
    add(t);
  }
  for (final s in Seat.values) {
    for (final m in view.allMelds[s] ?? <Meld>[]) {
      for (final t in m.tiles) {
        add(t);
      }
    }
    for (final t in view.discards[s] ?? <Tile>[]) {
      add(t);
    }
  }
  for (final s in Seat.values) {
    for (final t in log.flowers[s]!) {
      add(t);
    }
  }

  for (final kind in Tile.allKinds) {
    final maxCopies = kind.isFlower ? 1 : 4;
    final c = counts[kind] ?? 0;
    if (c > maxCopies) {
      throw StateError(
          'Tile duplication $when: ${kind.shortName} appears $c times '
          '(max $maxCopies)');
    }
  }
}

/// Runs hand-end invariants on a [HandResult].
void checkHandEndInvariants(HandResult r, int seed) {
  // Invariant 5: Valid result
  final isDraw = r.winType == WinType.draw;
  if (isDraw != (r.winner == null) || isDraw != (r.scoreResult == null)) {
    throw StateError(
        'Invalid result (seed=$seed): winType=${r.winType}, '
        'winner=${r.winner}, scoreResult=${r.scoreResult}');
  }

  if (r.winner != null && r.scoreResult != null) {
    // Invariant 6: Payments sum to zero
    final sum = r.scoreResult!.payments.values.fold(0, (s, v) => s + v);
    if (sum != 0) {
      throw StateError(
          'Payments do not sum to zero (seed=$seed): sum=$sum, '
          'payments=${r.scoreResult!.payments}');
    }

    // Invariant 7: Tai <= 10
    if (r.scoreResult!.totalTai > 10) {
      throw StateError(
          'Tai exceeds cap (seed=$seed): totalTai=${r.scoreResult!.totalTai}');
    }
  }
}