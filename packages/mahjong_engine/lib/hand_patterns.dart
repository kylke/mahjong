import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/tiles.dart';

/// A hand-pattern tai rule (from `mahjong_rules.md §8.3`).
///
/// Each pattern checks whether a winning hand matches a specific
/// configuration and, if so, awards a fixed number of 台 (tai).
class HandPattern {
  final String name;
  final int tai;
  final bool Function(WinContext ctx, HandDecomposition decomp) applies;

  const HandPattern({
    required this.name,
    required this.tai,
    required this.applies,
  });
}

/// Pattern that checks seven pairs (七對) — not a standard 5-melds+1-pair
/// decomposition, so it needs a separate detection path.
class SevenPairsPattern {
  final String name;
  final int tai;

  const SevenPairsPattern()
      : name = '七對',
        tai = 5;

  bool matches(Hand hand) {
    if (hand.melds.isNotEmpty) return false;
    // The hand includes the winning tile (17 tiles for a standard hand,
    // or 16 + kongCount). For 七對, there are no kongs, so exactly 17.
    if (hand.concealed.length != 17) return false;
    final counts = <Tile, int>{};
    for (final t in hand.concealed) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    // Exactly 7 pairs + 1 extra tile (the winning tile makes one pair into
    // a triple, OR the winning tile completes the 8th pair). Actually, 七對
    // requires 8 distinct pairs of 16 tiles. At scoring time (17 tiles),
    // one tile appears 3 times (the pair + the winning tile) OR one tile
    // appears 1 time (a new pair formed by the winning tile).
    // Simplest check: 16 tiles form 8 pairs. Remove one copy of the
    // most frequent tile and check if the rest is all pairs.
    if (counts.length != 8) return false;
    // One tile must appear 3 times (7×2 + 1×3 = 17) and the rest 2 each.
    return counts.values.any((n) => n == 3) &&
        counts.values.where((n) => n == 2).length == 7;
  }
}

/// All hand-pattern tai rules (from `mahjong_rules.md §8.3`).
///
/// These are checked by [Scorer] after the per-tile/per-situation tai.
/// Multiple patterns can match on the same hand — all matching patterns
/// contribute their tai to the total (before the 10-tai cap).
const List<HandPattern> handPatterns = [
  HandPattern(
    name: '對對胡',
    tai: 4,
    applies: _isAllPungs,
  ),
  HandPattern(
    name: '平胡',
    tai: 2,
    applies: _isAllChows,
  ),
  HandPattern(
    name: '清一色',
    tai: 5,
    applies: _isFullFlush,
  ),
  HandPattern(
    name: '混一色',
    tai: 3,
    applies: _isHalfFlush,
  ),
  HandPattern(
    name: '字一色',
    tai: 7,
    applies: _isAllHonors,
  ),
  HandPattern(
    name: '三暗刻',
    tai: 2,
    applies: _isThreeConcealedPungs,
  ),
  HandPattern(
    name: '四暗刻',
    tai: 5,
    applies: _isFourConcealedPungs,
  ),
  HandPattern(
    name: '五門齊',
    tai: 2,
    applies: _isAllFiveTypes,
  ),
  HandPattern(
    name: '全求人',
    tai: 1,
    applies: _isFullyMelded,
  ),
  HandPattern(
    name: '半求人',
    tai: 1,
    applies: _isHalfMelded,
  ),
  HandPattern(
    name: '三同刻',
    tai: 5,
    applies: _isSameNumberTriplePungs,
  ),
  HandPattern(
    name: '三步高',
    tai: 4,
    applies: _isConsecutivePungs,
  ),
  HandPattern(
    name: '一色三同順',
    tai: 5,
    applies: _isOneSuitThreeIdenticalChows,
  ),
  HandPattern(
    name: '三色三同順',
    tai: 4,
    applies: _isThreeSuitsSameChow,
  ),
];

// ---- Pattern detection functions -------------------------------------------

bool _isAllPungs(WinContext ctx, HandDecomposition decomp) {
  // All 5 melds must be triplets (pung or kong); no chows.
  return decomp.melds.every((m) => m.isTriplet);
}

bool _isAllChows(WinContext ctx, HandDecomposition decomp) {
  // All 5 melds must be chows; no triplets. Pair must be a suit tile
  // (not honors). This is the 平胡 definition: 全順子、無字牌、無刻子.
  if (!decomp.melds.every((m) => m.kind == MeldKind.chow)) return false;
  return decomp.pair.tile.isSuit;
}

bool _isFullFlush(WinContext ctx, HandDecomposition decomp) {
  // All tiles (melds + pair) in one suit, no honors.
  final allTiles = [
    ...decomp.melds.expand((m) => m.tiles),
    decomp.pair.tile,
  ];
  if (allTiles.any((t) => !t.isSuit)) return false;
  final suit = allTiles.first.suit;
  return allTiles.every((t) => t.suit == suit);
}

bool _isHalfFlush(WinContext ctx, HandDecomposition decomp) {
  // One suit + honor tiles (at least one of each). Must NOT be full flush
  // (which has no honors) or all honors.
  final allTiles = [
    ...decomp.melds.expand((m) => m.tiles),
    decomp.pair.tile,
  ];
  final suitTiles = allTiles.where((t) => t.isSuit).toList();
  final honorTiles = allTiles.where((t) => t.isHonor).toList();
  if (suitTiles.isEmpty || honorTiles.isEmpty) return false;
  final suit = suitTiles.first.suit;
  return suitTiles.every((t) => t.suit == suit);
}

bool _isAllHonors(WinContext ctx, HandDecomposition decomp) {
  // All tiles are honor tiles (winds + dragons).
  final allTiles = [
    ...decomp.melds.expand((m) => m.tiles),
    decomp.pair.tile,
  ];
  return allTiles.every((t) => t.isHonor);
}

bool _isThreeConcealedPungs(WinContext ctx, HandDecomposition decomp) {
  // Three pungs formed without claiming. A meld is "concealed" if it was
  // formed from the player's own tiles (not claimed). Pungs in hand.melds
  // with concealed=true count; pungs from the concealed partition also
  // count (they're always concealed=true in the partition).
  final handMelds = ctx.hand.melds;
  final concealedPartitionMelds = decomp.melds.skip(handMelds.length);
  final concealedPungs = concealedPartitionMelds.where(
      (m) => m.isTriplet);
  final concealedHandPungs = handMelds.where((m) => m.isTriplet && m.concealed);
  return concealedPungs.length + concealedHandPungs.length >= 3;
}

bool _isFourConcealedPungs(WinContext ctx, HandDecomposition decomp) {
  // Four concealed pungs.
  final handMelds = ctx.hand.melds;
  final concealedPartitionMelds = decomp.melds.skip(handMelds.length);
  final concealedPungs = concealedPartitionMelds.where(
      (m) => m.isTriplet);
  final concealedHandPungs = handMelds.where((m) => m.isTriplet && m.concealed);
  return concealedPungs.length + concealedHandPungs.length >= 4;
}

bool _isAllFiveTypes(WinContext ctx, HandDecomposition decomp) {
  // 萬筒條風三元 all present (五門齊: 萬筒條風五色齊全 — the rules say
  // "萬筒條風五色齊全" which means manzu + pinzu + souzu + winds + dragons).
  final allTiles = [
    ...decomp.melds.expand((m) => m.tiles),
    decomp.pair.tile,
  ];
  final hasManzu = allTiles.any((t) => t.isSuit && t.suit == Suit.manzu);
  final hasPinzu = allTiles.any((t) => t.isSuit && t.suit == Suit.pinzu);
  final hasSouzu = allTiles.any((t) => t.isSuit && t.suit == Suit.souzu);
  final hasWind = allTiles.any((t) => t.isWind);
  final hasDragon = allTiles.any((t) => t.isDragon);
  return hasManzu && hasPinzu && hasSouzu && hasWind && hasDragon;
}

bool _isFullyMelded(WinContext ctx, HandDecomposition decomp) {
  // All 5 melds are exposed (claimed from others). The pair must be
  // completed by a discard win (deal-in), not self-draw.
  // A meld is "exposed" if it's in hand.melds and not concealed.
  if (ctx.winType != WinType.dealIn) return false;
  return ctx.hand.melds.length == 5 &&
      ctx.hand.melds.every((m) => !m.concealed);
}

bool _isHalfMelded(WinContext ctx, HandDecomposition decomp) {
  // At least 2 melds claimed (exposed); win by self-draw.
  if (ctx.winType != WinType.selfDraw) return false;
  final exposedCount = ctx.hand.melds.where((m) => !m.concealed).length;
  return exposedCount >= 2;
}

bool _isSameNumberTriplePungs(WinContext ctx, HandDecomposition decomp) {
  // 三同刻: three pungs of the same number across the three suits
  // (e.g. m5-pung, p5-pung, s5-pung).
  final pungs = decomp.melds.where((m) => m.isTriplet).toList();
  if (pungs.length < 3) return false;

  // Group suit-tile pungs by their number.
  final pungsByNumber = <int, Set<Suit>>{};
  for (final p in pungs) {
    final tile = p.tripletTile!;
    if (!tile.isSuit) continue;
    pungsByNumber.putIfAbsent(tile.number, () => {}).add(tile.suit);
  }

  // Check if any number has pungs in all 3 suits.
  return pungsByNumber.values.any((suits) => suits.length == 3);
}

bool _isConsecutivePungs(WinContext ctx, HandDecomposition decomp) {
  // 三步高: three pungs with consecutive numbers in different suits
  // (e.g. m3-pung, p4-pung, s5-pung).
  final pungs = decomp.melds.where((m) => m.isTriplet).toList();
  if (pungs.length < 3) return false;

  // Extract (number, suit) for each suit-tile pung.
  final suitPungs = <({int number, Suit suit})>[];
  for (final p in pungs) {
    final tile = p.tripletTile!;
    if (tile.isSuit) {
      suitPungs.add((number: tile.number, suit: tile.suit));
    }
  }
  if (suitPungs.length < 3) return false;

  // Try all combinations of 3 pungs — check for consecutive numbers
  // with each from a different suit.
  for (var i = 0; i < suitPungs.length - 2; i++) {
    for (var j = i + 1; j < suitPungs.length - 1; j++) {
      for (var k = j + 1; k < suitPungs.length; k++) {
        final a = suitPungs[i], b = suitPungs[j], c = suitPungs[k];
        final numbers = [a.number, b.number, c.number]..sort();
        final suits = {a.suit, b.suit, c.suit};
        if (suits.length == 3 &&
            numbers[1] == numbers[0] + 1 &&
            numbers[2] == numbers[1] + 1) {
          return true;
        }
      }
    }
  }
  return false;
}

bool _isOneSuitThreeIdenticalChows(WinContext ctx, HandDecomposition decomp) {
  // 一色三同順: three identical chows in the same suit.
  final chows = decomp.melds.where((m) => m.kind == MeldKind.chow).toList();
  if (chows.length < 3) return false;

  // Group chows by their starting tile (first tile determines the chow).
  final chowCounts = <Tile, int>{};
  for (final c in chows) {
    final first = c.tiles.first;
    chowCounts[first] = (chowCounts[first] ?? 0) + 1;
  }

  return chowCounts.values.any((count) => count >= 3);
}

bool _isThreeSuitsSameChow(WinContext ctx, HandDecomposition decomp) {
  // 三色三同順: same chow sequence across three suits
  // (e.g. m1-2-3, p1-2-3, s1-2-3).
  final chows = decomp.melds.where((m) => m.kind == MeldKind.chow).toList();
  if (chows.length < 3) return false;

  // Group chows by their number (starting number), then check if any
  // number has chows in all 3 suits.
  final chowsByNumber = <int, Set<Suit>>{};
  for (final c in chows) {
    final first = c.tiles.first;
    chowsByNumber.putIfAbsent(first.number, () => {}).add(first.suit);
  }

  return chowsByNumber.values.any((suits) => suits.length == 3);
}