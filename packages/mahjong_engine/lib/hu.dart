import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hand_patterns.dart';
import 'package:mahjong_engine/tiles.dart';

/// A decomposition of a winning hand into 5 melds + 1 pair.
class HandDecomposition {
  final List<Meld> melds;
  final Pair pair;

  const HandDecomposition(this.melds, this.pair);

  @override
  String toString() => 'HandDecomposition($melds + $pair)';

  @override
  bool operator ==(Object other) =>
      other is HandDecomposition &&
      _meldListEq(melds, other.melds) &&
      pair == other.pair;

  @override
  int get hashCode => Object.hash(Object.hashAll(melds), pair);

  static bool _meldListEq(List<Meld> a, List<Meld> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Detect whether [hand] (at 17 effective tiles) is a winning hand under the
/// **standard 5 melds + 1 pair** rule.
///
/// Special patterns (對對胡, 七對, etc.) are reserved for later; this function
/// only returns standard decompositions.
class HuDetector {
  const HuDetector();

  /// All valid standard decompositions, or empty if none.
  ///
  /// Melds already exposed (in [hand.melds]) are included verbatim in each
  /// decomposition; the concealed tiles are partitioned to fill the remaining
  /// meld slots + the pair.
  ///
  /// Tile-count invariant: kongs occupy 1 meld slot but contribute 4 tiles,
  /// so a winning hand with K kongs has an effective size of 17 + K tiles.
  /// Since all kongs live in [hand.melds], the concealed area must hold
  /// exactly `(5 - meldedCount) * 3 + 2` tiles (3 per remaining meld slot
  /// + 2 for the pair).
  List<HandDecomposition> decompositions(Hand hand) {
    final meldedCount = hand.melds.length;
    if (meldedCount > 5) return const [];

    final remainingSlots = 5 - meldedCount;
    final expectedConcealed = remainingSlots * 3 + 2;
    if (hand.concealed.length != expectedConcealed) return const [];

    final counts = _countMap(hand.concealed);
    final results = <HandDecomposition>[];
    _partition(counts, remainingSlots, [], results);

    // Prepend the melded melds to each decomposition.
    if (hand.melds.isNotEmpty) {
      final merged = <HandDecomposition>[];
      for (final d in results) {
        merged.add(HandDecomposition([...hand.melds, ...d.melds], d.pair));
      }
      return merged;
    }
    return results;
  }

  /// True iff [hand] is a winning hand.
  bool isWinning(Hand hand) =>
      decompositions(hand).isNotEmpty ||
      const SevenPairsPattern().matches(hand);
}

/// Recursively partition [counts] into [meldsRemaining] 3-tile melds and
/// leave exactly one pair.
///
/// Strategy: at each level, pick the lowest available tile. It must be part
/// of either a pung, a chow, or the pair. The pair may be extracted at any
/// recursion depth (not just the top level); once extracted, the remainder
/// is partitioned into melds only via [_partitionMeldsOnly]. The
/// lowest-tile-first strategy ensures each decomposition is generated exactly
/// once without factorial blow-up (depth ≤ 5, branching ≤ 3).
void _partition(
  Map<Tile, int> counts,
  int meldsRemaining,
  List<Meld> accum,
  List<HandDecomposition> results,
) {
  if (meldsRemaining == 0) {
    // The remaining tiles must form a single pair.
    final remaining = <Tile>[];
    counts.forEach((t, n) {
      for (var i = 0; i < n; i++) {
        remaining.add(t);
      }
    });
    if (remaining.length == 2 && remaining[0] == remaining[1]) {
      results.add(HandDecomposition(List.of(accum), Pair(remaining[0])));
    }
    return;
  }

  // Pick the lowest tile still available to avoid duplicate work.
  final lowest = _lowestTile(counts);
  if (lowest == null) return;

  // Option A: pung of `lowest`.
  if ((counts[lowest] ?? 0) >= 3) {
    _use(counts, lowest, 3);
    accum.add(Meld.pung(lowest, concealed: true));
    _partition(counts, meldsRemaining - 1, accum, results);
    accum.removeLast();
    _restore(counts, lowest, 3);
  }

  // Option B: chow starting at `lowest` (same suit, n, n+1, n+2).
  if (lowest.isSuit && lowest.number <= 7) {
    final t2 = Tile.playTiles[lowest.id + 1];
    final t3 = Tile.playTiles[lowest.id + 2];
    if (t2.suit == lowest.suit &&
        t3.suit == lowest.suit &&
        (counts[t2] ?? 0) > 0 &&
        (counts[t3] ?? 0) > 0) {
      _use(counts, lowest, 1);
      _use(counts, t2, 1);
      _use(counts, t3, 1);
      accum.add(Meld.chow([lowest, t2, t3]));
      _partition(counts, meldsRemaining - 1, accum, results);
      accum.removeLast();
      _restore(counts, lowest, 1);
      _restore(counts, t2, 1);
      _restore(counts, t3, 1);
    }
  }

  // Option C: `lowest` is the pair. Extract it and partition the rest into
  // melds only (all `meldsRemaining` melds must come from the remaining tiles;
  // the pair is a separate slot, not a meld).
  if ((counts[lowest] ?? 0) >= 2) {
    _use(counts, lowest, 2);
    final pair = Pair(lowest);
    _partitionMeldsOnly(counts, meldsRemaining, accum, pair, results);
    _restore(counts, lowest, 2);
  }
}

/// Partition [counts] into exactly [meldsRemaining] 3-tile melds with the
/// [pair] already fixed. No pair extraction here.
void _partitionMeldsOnly(
  Map<Tile, int> counts,
  int meldsRemaining,
  List<Meld> accum,
  Pair pair,
  List<HandDecomposition> results,
) {
  if (meldsRemaining == 0) {
    // All tiles must be consumed.
    final remaining = <Tile>[];
    counts.forEach((t, n) {
      for (var i = 0; i < n; i++) {
        remaining.add(t);
      }
    });
    if (remaining.isEmpty) {
      results.add(HandDecomposition(List.of(accum), pair));
    }
    return;
  }

  final lowest = _lowestTile(counts);
  if (lowest == null) return;

  // Option A: pung of `lowest`.
  if ((counts[lowest] ?? 0) >= 3) {
    _use(counts, lowest, 3);
    accum.add(Meld.pung(lowest, concealed: true));
    _partitionMeldsOnly(counts, meldsRemaining - 1, accum, pair, results);
    accum.removeLast();
    _restore(counts, lowest, 3);
  }

  // Option B: chow starting at `lowest`.
  if (lowest.isSuit && lowest.number <= 7) {
    final t2 = Tile.playTiles[lowest.id + 1];
    final t3 = Tile.playTiles[lowest.id + 2];
    if (t2.suit == lowest.suit &&
        t3.suit == lowest.suit &&
        (counts[t2] ?? 0) > 0 &&
        (counts[t3] ?? 0) > 0) {
      _use(counts, lowest, 1);
      _use(counts, t2, 1);
      _use(counts, t3, 1);
      accum.add(Meld.chow([lowest, t2, t3]));
      _partitionMeldsOnly(counts, meldsRemaining - 1, accum, pair, results);
      accum.removeLast();
      _restore(counts, lowest, 1);
      _restore(counts, t2, 1);
      _restore(counts, t3, 1);
    }
  }
}

Tile? _lowestTile(Map<Tile, int> counts) {
  Tile? lowest;
  for (final entry in counts.entries) {
    if (entry.value > 0) {
      if (lowest == null || entry.key.id < lowest.id) {
        lowest = entry.key;
      }
    }
  }
  return lowest;
}

void _use(Map<Tile, int> counts, Tile t, int n) {
  counts[t] = (counts[t] ?? 0) - n;
}

void _restore(Map<Tile, int> counts, Tile t, int n) {
  counts[t] = (counts[t] ?? 0) + n;
}

Map<Tile, int> _countMap(List<Tile> tiles) {
  final m = <Tile, int>{};
  for (final t in tiles) {
    m[t] = (m[t] ?? 0) + 1;
  }
  return m;
}
