// Play with the engine interactively.
// Run: dart run example/scratch.dart
//
// This builds a near-complete hand, draws the winning tile, checks hu,
// and prints the full score. Modify freely to try different scenarios.

import 'package:mahjong_engine/rules_engine.dart';

void main() {
  // 1. Build a wall and look at the first few tiles.
  final wall = Wall(Rng(42));
  print('Wall: ${wall.remaining} live + ${wall.deadRemaining} dead tiles');
  print('First 5 draws: ');
  for (var i = 0; i < 5; i++) {
    print('  ${wall.draw()}');
  }
  print('Remaining: ${wall.remaining}\n');

  // 2. Construct a hand that's one tile away from winning.
  //    5 melds + 1 pair = 17 tiles. Hold 16, draw the 17th.
  final hand = Hand(Seat.east, concealed: [
    Tile.man1, Tile.man2, Tile.man3,   // chow
    Tile.man4, Tile.man5, Tile.man6,   // chow
    Tile.pin1, Tile.pin2, Tile.pin3,   // chow
    Tile.sou1, Tile.sou2, Tile.sou3,   // chow
    Tile.zhong, Tile.zhong, Tile.zhong, // pung of 中
    Tile.fa,                            // waiting for 發 to pair
  ]);
  print('Hand before win (${hand.concealed.length} tiles):');
  print('  ${hand.concealed}\n');

  // 3. Draw the winning tile.
  final winningTile = Tile.fa;
  hand.add(winningTile);
  print('Drew: $winningTile');
  print('Hand now (${hand.concealed.length} tiles): ${hand.concealed}\n');

  // 4. Check if it's a winning hand.
  final detector = const HuDetector();
  final decomps = detector.decompositions(hand);
  print('Winning? ${detector.isWinning(hand)}');
  print('Decompositions found: ${decomps.length}');
  for (final d in decomps) {
    print('  $d');
  }
  print('');

  // 5. Score it.
  const scorer = Scorer(base: 1);
  final ctx = WinContext(
    winnerSeat: Seat.east,
    dealerSeat: Seat.east,   // East is dealer and winner
    winType: WinType.selfDraw,
    lianZhuangTai: 0,
    hand: hand,
    decomposition: decomps.isEmpty
        ? throw StateError('No winning decompositions found for this hand')
        : decomps.first,
  );
  final result = scorer.score(ctx);
  print('Score:');
  print('  tai breakdown: ${result.taiBreakdown}');
  print('  total tai: ${result.totalTai} (cap ${Scorer.taiCap})');
  print('  payments:');
  for (final s in Seat.values) {
    final p = result.payments[s]!;
    final sign = p >= 0 ? '+' : '';
    print('    ${s.name.padRight(6)} $sign$p');
  }
  final sum = result.payments.values.fold(0, (s, v) => s + v);
  print('  sum (should be 0): $sum');
}