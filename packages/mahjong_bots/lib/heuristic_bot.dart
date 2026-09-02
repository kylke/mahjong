import 'dart:collection';
import 'dart:math';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_engine/wall.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';

/// A rule-based bot that picks actions via simple heuristics.
///
/// Deterministic given a [seed] — the only source of entropy for decisions
/// is the internal [Rng], used for tie-breaks when multiple tiles have the
/// same isolation score. Same seed + same view → same action.
///
/// Pacing: [delay] is the minimum think time per action; when [maxDelay] is
/// also set, each action waits a uniform random duration in
/// `[delay, maxDelay]`. That jitter is drawn from its own [Random]
/// ([delayRng], unseeded by default) — deliberately NOT the seeded game
/// [Rng] — so pacing never perturbs decisions, replays, or recorded games.
class HeuristicBot implements Player {
  @override
  final Seat seat;
  final Rng _rng;
  final Duration? delay;
  final Duration? maxDelay;

  final List<GameEvent> _receivedEvents = [];

  /// Events broadcast to this bot so far (read-only view).
  List<GameEvent> get receivedEvents =>
      UnmodifiableListView<GameEvent>(_receivedEvents);

  final Random _sleepRng;

  HeuristicBot(
    this.seat, {
    required int seed,
    this.delay,
    this.maxDelay,
    Random? delayRng,
  })  : assert(
          maxDelay == null || delay == null || maxDelay >= delay,
          'maxDelay must be >= delay',
        ),
        _rng = Rng(seed),
        _sleepRng = delayRng ?? Random();

  /// Per-action think delay: uniform in `[delay, maxDelay]` when both are
  /// set, the fixed [delay] otherwise, zero when no delay is configured.
  Duration get _actionDelay {
    final min = delay;
    if (min == null) return Duration.zero;
    return randomBetween(min, maxDelay ?? min, _sleepRng);
  }

  /// Uniform random duration in `[min, max]` (inclusive, millisecond grid).
  static Duration randomBetween(Duration min, Duration max, Random rng) {
    if (max <= min) return min;
    final span = max.inMilliseconds - min.inMilliseconds;
    return min + Duration(milliseconds: rng.nextInt(span + 1));
  }

  @override
  Future<Action> requestAction(View view) async {
    final d = _actionDelay;
    if (d > Duration.zero) {
      await Future<void>.delayed(d);
    }
    // ---- Claim window: decide whether to claim a discard ----
    if (view.isClaimWindow) {
      return _decideClaim(view);
    }

    // ---- Own turn: decide whether to hu, kong, or discard ----

    // 1. Self-draw hu: check if the current hand is winning.
    if (const HuDetector().isWinning(view.hand)) {
      return const Hu();
    }

    // 2. AddKong: if we have a melded pung and just drew the 4th tile.
    for (final t in view.concealed) {
      if (canAddKong(view.hand, t)) {
        return AddKong(t);
      }
    }

    // 3. DeclareKong: if we hold 4 of a kind and it's a dragon or own seat wind.
    for (final t in view.concealed) {
      if (canDeclareKong(view.hand, t)) {
        if (t.isDragon || t.matchesSeat(seat)) {
          return DeclareKong(t);
        }
      }
    }

    // 4. Discard the most isolated tile.
    final discard = _pickDiscard(view.concealed);
    return Discard(discard);
  }

  @override
  void notify(GameEvent event) {
    _receivedEvents.add(event);
  }

  // ---- Claim decision ----------------------------------------------------

  Action _decideClaim(View view) {
    final claims = view.claims;
    if (claims == null) return const Pass();

    final tile = view.lastDiscard!;

    // 1. Hu — always take it.
    if (claims.canHu) {
      return const Hu();
    }

    // 2. ClaimKong — if tile is dragon or own seat wind.
    if (claims.canKong && (tile.isDragon || tile.matchesSeat(seat))) {
      return ClaimKong(tile);
    }

    // 3. ClaimPung — if tile is dragon, own seat wind, or we already hold a pair.
    if (claims.canPung) {
      if (tile.isDragon || tile.matchesSeat(seat)) {
        return ClaimPung(tile);
      }
      // Check if we already hold 2+ copies (completing a triplet).
      final heldCount = view.concealed.where((t) => t == tile).length;
      if (heldCount >= 2) {
        return ClaimPung(tile);
      }
    }

    // 4. ClaimChow — only when both hand tiles the meld consumes are loose
    //    (isolation score <= 1: at most one same-suit neighbor each, never
    //    keepers or pairs). Otherwise the claim would break a connected
    //    structure and we pass.
    if (claims.canChow) {
      final counts = <Tile, int>{};
      for (final t in view.concealed) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
      ClaimChow? bestChow;
      var bestCost = double.infinity;
      for (final meld in claims.chowMelds) {
        // Score contributors against the post-claim hand: the two hand
        // tiles this meld consumes no longer count as each other's (or
        // anyone else's) neighbors once removed — chow tiles are always
        // adjacent, so raw counts would overstate their connectivity.
        final consumed = meld.where((t) => t != tile).toList();
        final adjustedCounts = Map<Tile, int>.from(counts);
        for (final t in consumed) {
          final c = adjustedCounts[t] ?? 0;
          if (c <= 1) {
            adjustedCounts.remove(t);
          } else {
            adjustedCounts[t] = c - 1;
          }
        }
        var allLoose = true;
        var cost = 0.0;
        for (final t in consumed) {
          final v = _isolationScore(t, adjustedCounts);
          if (v > _chowContributorMaxScore) {
            allLoose = false;
            break;
          }
          cost += v;
        }
        if (allLoose && cost < bestCost) {
          bestCost = cost;
          bestChow = ClaimChow(tile, meld);
        }
      }
      if (bestChow != null) {
        return bestChow;
      }
    }

    return const Pass();
  }

  // ---- Chow gate ---------------------------------------------------------

  /// A chow's hand tiles may carry at most this isolation score to be worth
  /// claiming — i.e. at most one same-suit neighbor each. Keepers and pairs
  /// score +infinity via [_isolationScore] and never qualify.
  static const double _chowContributorMaxScore = 1.0;

  // ---- Discard selection -------------------------------------------------

  /// Pick the most "isolated" tile to discard.
  ///
  /// Isolation score for a tile = negative count of same-suit neighbors
  /// within ±2. Lower score = more isolated = more likely to discard.
  /// Honors are treated as isolated unless they are own wind or dragon
  /// (those are keepers).
  Tile _pickDiscard(List<Tile> concealed) {
    if (concealed.isEmpty) {
      throw StateError('Cannot pick discard from empty hand');
    }

    final counts = <Tile, int>{};
    for (final t in concealed) {
      counts[t] = (counts[t] ?? 0) + 1;
    }

    final sorted = [...concealed]..sort();
    var bestTile = sorted.first;
    var bestScore = double.infinity;

    for (final t in sorted) {
      final score = _isolationScore(t, counts);
      if (score < bestScore) {
        bestScore = score;
        bestTile = t;
      } else if (score == bestScore) {
        if (_rng.nextInt(2) == 0) {
          bestTile = t;
        }
      }
    }

    return bestTile;
  }

  /// Isolation score for a single tile. Lower = more isolated.
  ///
  /// - Suit tiles: count neighbors within ±2 in the same suit. The more
  ///   neighbors, the less isolated (higher score = keep).
  /// - Honor tiles: isolated unless own wind or dragon (keepers get high
  ///   score so they're not discarded).
  /// - Pairs/triplets already in hand: non-isolated (high score = keep).
  double _isolationScore(Tile t, Map<Tile, int> counts) {
    // Keepers: own seat wind and dragons are always kept (high score).
    if (t.isDragon || t.matchesSeat(seat)) {
      return double.infinity;
    }

    // Pairs / triplets: tiles we hold 2+ of are not isolated.
    final ownCount = counts[t] ?? 0;
    if (ownCount >= 2) {
      return double.infinity;
    }

    if (t.isSuit) {
      // Count neighbors within ±2 in the same suit.
      final base = _suitBase(t.suit);
      final n = t.number;
      var neighborCount = 0;
      for (var offset = -2; offset <= 2; offset++) {
        if (offset == 0) continue;
        final neighborN = n + offset;
        if (neighborN < 1 || neighborN > 9) continue;
        final neighbor = Tile.playTiles[base + neighborN - 1];
        neighborCount += counts[neighbor] ?? 0;
      }
      // Higher neighbor count = less isolated = higher score (keep).
      // Return neighborCount as the score (we pick the lowest = most isolated).
      return neighborCount.toDouble();
    }

    // Honor tiles (not own wind, not dragon): isolated.
    return -1.0;
  }

  int _suitBase(Suit s) {
    switch (s) {
      case Suit.manzu:
        return 0;
      case Suit.pinzu:
        return 9;
      case Suit.souzu:
        return 18;
    }
  }
}
