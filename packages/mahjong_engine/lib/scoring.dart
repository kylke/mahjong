import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hand_patterns.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

/// How the winning tile was obtained.
enum WinType { selfDraw, dealIn, draw }

/// Context needed to score a winning hand.
class WinContext {
  final Seat winnerSeat;
  final Seat dealerSeat;
  final WinType winType;
  final Seat? discarderSeat; // for dealIn
  final int lianZhuangTai; // 連莊台 carried into this hand
  final Hand hand;
  final HandDecomposition? decomposition;

  const WinContext({
    required this.winnerSeat,
    required this.dealerSeat,
    required this.winType,
    this.discarderSeat,
    required this.lianZhuangTai,
    required this.hand,
    this.decomposition,
  });
}

/// The score of a winning hand.
class ScoreResult {
  /// Breakdown of tai by pattern name (e.g. {'自摸': 1, '門清': 1, ...}).
  ///
  /// NOTE: [taiBreakdown] reports raw (pre-cap) tai values. [totalTai] is
  /// post-cap. Consumers should rely on [totalTai], not sum(breakdown.values).
  final Map<String, int> taiBreakdown;

  /// Total tai after summing all contributions and applying the 10-tai cap.
  final int totalTai;

  /// Net payment for each seat (winner positive, payers negative).
  final Map<Seat, int> payments;

  ScoreResult({
    required Map<String, int> taiBreakdown,
    required this.totalTai,
    required Map<Seat, int> payments,
  })  : taiBreakdown = Map.unmodifiable(Map.from(taiBreakdown)),
        payments = Map.unmodifiable(Map.from(payments));

  @override
  bool operator ==(Object other) =>
      other is ScoreResult &&
      totalTai == other.totalTai &&
      _mapEq(taiBreakdown, other.taiBreakdown) &&
      _mapEq(payments, other.payments);

  @override
  int get hashCode => Object.hash(
      totalTai,
      Object.hashAllUnordered(
          taiBreakdown.entries.map((e) => Object.hash(e.key, e.value))),
      Object.hashAllUnordered(
          payments.entries.map((e) => Object.hash(e.key, e.value))));

  static bool _mapEq<K, V>(Map<K, V> a, Map<K, V> b) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (b[key] != a[key]) return false;
    }
    return true;
  }

  @override
  String toString() => 'ScoreResult(tai=$totalTai, breakdown=$taiBreakdown, '
      'payments=$payments)';
}

/// Scores a winning hand using the 台 (tai) system, capped at 10 台.
///
/// Payment model (per `mahjong_rules.md §8.1`):
///   - Self-draw (自摸): all 3 other seats pay. Each payer pays
///     `base * 2^(tai + dealerFactor)` where `dealerFactor` is +1 if the
///     payer is the dealer, +1 if the winner is the dealer, or +2 if both.
///   - Deal-in (放槍): only the discarder pays `base * 2^(tai + dealerFactor)`,
///     with the same dealerFactor rules (discarder-is-dealer +1,
///     winner-is-dealer +1, both +2).
///
/// The 10-tai cap is applied to [totalTai] before computing payments.
class Scorer {
  final int base;
  final HuDetector _huDetector;

  const Scorer({this.base = 1, HuDetector? huDetector})
      : _huDetector = huDetector ?? const HuDetector();

  static const int taiCap = 10;

  ScoreResult score(WinContext ctx) {
    final breakdown = <String, int>{};
    void add(String name, int tai) {
      if (tai > 0) breakdown[name] = (breakdown[name] ?? 0) + tai;
    }

    final hand = ctx.hand;

    // Draw (流局): no winner, no tai, no payments.
    if (ctx.winType == WinType.draw) {
      final payments = <Seat, int>{};
      for (final s in Seat.values) {
        payments[s] = 0;
      }
      return ScoreResult(
        taiBreakdown: const {},
        totalTai: 0,
        payments: payments,
      );
    }

    // Check for 七對 (seven pairs) — a special win pattern that doesn't
    // use the standard 5-melds + 1-pair decomposition.
    final sevenPairs = const SevenPairsPattern();
    final isSevenPairs = sevenPairs.matches(hand);

    // Use the provided decomposition, or compute one if omitted.
    // For 七對, a standard decomposition may not exist (seven pairs don't
    // partition into 5 melds + 1 pair in general). We allow scoring without
    // a decomposition in that case.
    final decomp =
        ctx.decomposition ?? _huDetector.decompositions(hand).firstOrNull;

    if (decomp == null && !isSevenPairs) {
      throw StateError('No valid hand decomposition found for winning hand');
    }

    // Collect all triplet tiles from the decomposition (which includes both
    // melded melds and concealed melds — don't double-count by iterating
    // hand.melds separately).
    final tripletTiles = <Tile>[];
    if (decomp != null) {
      for (final m in decomp.melds) {
        if (m.isTriplet) tripletTiles.add(m.tripletTile!);
      }
    }

    // --- Per-tile / per-situation tai (from mahjong_rules.md §8.2) --------

    if (ctx.winType == WinType.selfDraw) {
      add('自摸', 1);
    }

    if (hand.isConcealed) {
      add('門清', 1);
    }

    // Flowers matching the winner's seat wind.
    int flowerTai = 0;
    for (final f in hand.flowers) {
      if (f.flowerMatchesSeat(ctx.winnerSeat)) flowerTai += 1;
    }
    add('花牌', flowerTai);

    // Seat-wind pung and dragon pung (across melded + concealed).
    for (final t in tripletTiles) {
      if (t.isWind && t.matchesSeat(ctx.winnerSeat)) {
        add('風牌刻子(${t.shortName})', 1);
      }
      if (t.isDragon) {
        add('三元牌刻子(${t.shortName})', 1);
      }
    }

    // 連莊台
    if (ctx.lianZhuangTai > 0) {
      add('連莊', ctx.lianZhuangTai);
    }

    // --- Hand-pattern tai (from mahjong_rules.md §8.3) -------------------
    //
    // Each pattern checks the decomposition + win context and awards tai
    // if it matches. Multiple patterns can stack (all contribute to the
    // total before the 10-tai cap).

    // 七對 (seven pairs) is a special case — it doesn't use the standard
    // decomposition, so it's checked separately.
    if (isSevenPairs) {
      add('七對', sevenPairs.tai);
    }

    // Standard patterns require a decomposition.
    if (decomp != null) {
      for (final pattern in handPatterns) {
        if (pattern.applies(ctx, decomp)) {
          add(pattern.name, pattern.tai);
        }
      }
    }

    final rawTai = breakdown.values.fold(0, (s, v) => s + v);
    final cappedTai = rawTai > taiCap ? taiCap : rawTai;

    final payments = _payments(ctx, cappedTai);

    return ScoreResult(
      taiBreakdown: breakdown,
      totalTai: cappedTai,
      payments: payments,
    );
  }

  Map<Seat, int> _payments(WinContext ctx, int tai) {
    final unit = base; // per-tai base stake
    final payments = <Seat, int>{};
    for (final s in Seat.values) {
      payments[s] = 0;
    }

    final winner = ctx.winnerSeat;
    final dealer = ctx.dealerSeat;

    int unitFor(bool payerIsDealer, bool winnerIsDealer) {
      var exponent = tai;
      if (payerIsDealer) exponent += 1;
      if (winnerIsDealer) exponent += 1;
      // winner and payer are always different seats, so both flags
      // are never simultaneously true; dealerFactor maxes at +1.
      return unit * (1 << exponent);
    }

    switch (ctx.winType) {
      case WinType.selfDraw:
        for (final s in Seat.values) {
          if (s == winner) continue;
          final amount = unitFor(s == dealer, winner == dealer);
          payments.update(s, (v) => v - amount);
          payments.update(winner, (v) => v + amount);
        }
        break;
      case WinType.dealIn:
        final discarder = ctx.discarderSeat;
        if (discarder == null) {
          throw StateError('dealIn win requires a discarderSeat');
        }
        final amount = unitFor(discarder == dealer, winner == dealer);
        payments.update(discarder, (v) => v - amount);
        payments.update(winner, (v) => v + amount);
        break;
      case WinType.draw:
        // No payments on a draw.
        break;
    }

    return payments;
  }
}
