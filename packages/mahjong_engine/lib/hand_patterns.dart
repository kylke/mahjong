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