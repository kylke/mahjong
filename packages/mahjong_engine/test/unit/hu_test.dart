import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

Hand _winningHandAllConcealed() {
  // 5 melds + 1 pair, all in concealed area: 17 tiles.
  // m1-m2-m3, m4-m5-m6, p1-p2-p3, s1-s2-s3, 中-中-中, 將眼: 發-發
  // That's 3+3+3+3+3+2 = 17. Good.
  return Hand(Seat.east, concealed: [
    Tile.man1, Tile.man2, Tile.man3,
    Tile.man4, Tile.man5, Tile.man6,
    Tile.pin1, Tile.pin2, Tile.pin3,
    Tile.sou1, Tile.sou2, Tile.sou3,
    Tile.zhong, Tile.zhong, Tile.zhong,
    Tile.fa, Tile.fa,
  ]);
}

void main() {
  final detector = const HuDetector();

  group('HuDetector', () {
    test('detects a fully concealed winning hand', () {
      final h = _winningHandAllConcealed();
      expect(h.concealed.length, 17);
      expect(detector.isWinning(h), isTrue);
      final decomps = detector.decompositions(h);
      expect(decomps, isNotEmpty);
      expect(decomps.first.melds.length, 5);
      expect(decomps.first.pair, Pair(Tile.fa));
    });

    test('rejects an incomplete hand', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa, // missing one
      ]);
      expect(detector.isWinning(h), isFalse);
    });

    test('rejects a hand with 4 melds + bad pair', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa, Tile.bai, // not a pair
      ]);
      expect(detector.isWinning(h), isFalse);
    });

    test('hand with melded pung + concealed completion', () {
      // 1 melded pung (zhong) + 4 concealed melds + pair = 5 melds + 1 pair.
      // concealed: 4*3 + 2 = 14 tiles.
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.fa, Tile.fa,
          ],
          melds: [Meld.pung(Tile.zhong)]);
      expect(detector.isWinning(h), isTrue);
      final d = detector.decompositions(h).first;
      expect(d.melds.length, 5); // 4 concealed + 1 melded
      expect(d.pair, Pair(Tile.fa));
    });

    test('hand with too many melds is rejected', () {
      // 6 melds would exceed 5 slots.
      final h = Hand(Seat.east, melds: [
        Meld.pung(Tile.zhong),
        Meld.pung(Tile.fa),
        Meld.pung(Tile.bai),
        Meld.pung(Tile.man1),
        Meld.pung(Tile.man2),
        Meld.pung(Tile.man3),
      ], concealed: [
        Tile.east, Tile.east,
      ]);
      expect(detector.isWinning(h), isFalse);
    });

    test('all-pungs hand is a valid standard win', () {
      // 5 pungs + 1 pair = 17 tiles, all concealed.
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man1, Tile.man1,
        Tile.man2, Tile.man2, Tile.man2,
        Tile.man3, Tile.man3, Tile.man3,
        Tile.man4, Tile.man4, Tile.man4,
        Tile.man5, Tile.man5, Tile.man5,
        Tile.fa, Tile.fa,
      ]);
      expect(detector.isWinning(h), isTrue);
      final d = detector.decompositions(h).first;
      expect(d.melds.every((m) => m.kind == MeldKind.pung), isTrue);
    });

    test('mixed chow + pung + pair', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.pin4, Tile.pin5, Tile.pin6,
        Tile.sou7, Tile.sou8, Tile.sou9,
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.east, Tile.east, Tile.east,
        Tile.fa, Tile.fa,
      ]);
      expect(detector.isWinning(h), isTrue);
    });

    test('multiple decompositions possible', () {
      // Ambiguity: man1-man1-man1-man2-man3 can be pung(man1)+chow(1-2-3) or
      // chow(1-2-3)+pung(??) — actually pung(man1) + chow(man1,2,3) needs two
      // man1s beyond the pung... Let's use man2-man2-man2-man1-man3 so:
      //   path A: pung(man2) leaves man1,man3 which can't form a meld alone.
      //   path B: chow(man1,2,3) leaves man2,man2 → pair? need to slot the pair
      //           elsewhere. This is getting tricky; build a cleaner one.
      //
      // Classic: 1-1-1-2-3-4-5-6-7-8-9-9-9 + pair. The man suit has 13 tiles
      // which can decompose as pung(1)+chow(2,3,4)+chow(5,6,7)+chow(7,8,9)?
      // No — need exactly 4 melds + 1 pair from concealed (5 melds + pair total
      // with no melded melds). Let's do a 17-tile all-concealed hand:
      //   man1 man1 man1 man2 man3 man4 man5 man6 man7 man8 man9 man9 man9
      //   fa fa fa  east east   → 5 melds + pair: (1-1-1)(9-9-9)(fa-fa-fa)(east-east)
      //   and sequences from 2..8 = 7 tiles, can be (2-3-4)(5-6-7) + leftover 8
      //   which doesn't fit. So that's not it either.
      //
      // Simplest known multi-decomp: all one suit with overlaps.
      //   man1 man2 man3 man2 man3 man4 man3 man4 man5
      //   pin1 pin2 pin3 sou1 sou2 sou3 fa fa fa  east east
      // man part (9 tiles): can be (1-2-3)(2-3-4)(3-4-5) uniquely under greedy.
      // To get multiple decomps we need a pung option vs chow option. Try:
      //   man3 man3 man3 man3 man4 man5 man6 man7 man8
      // 9 tiles, can be: pung(3)+chow(3,4,5)+chow(6,7,8) — but we only have
      // one meld slot worth (3 tiles) per pung, and 9 tiles = 3 melds.
      // Actually (3-3-3)(3-4-5)(6-7-8) vs (3-3-3)(4-5-6)(7-8-?need 9) no.
      // Try (3-4-5)(3-4-5)(3-6-? ) no. The unique decomp is (3-3-3)(3-4-5)(6-7-8).
      //
      // OK, use the canonical example: 2-3-3-3-4-4-4-5-5-5-6-6-6 (12 tiles)
      // = 4 melds. Decomps: (2-3-4)(3-4-5)(4-5-6)(3-6-? ) no. Try
      // (3-3-3)(4-4-4)(5-5-5)(2-?-?)... no. Hmm.
      // The well-known multi-decomp: 1-1-2-2-3-3-4-4-5-5-6-6 (12 tiles)
      // decomps: (1-2-3)(1-2-3)(4-5-6)(4-5-6) — unique under greedy? yes.
      //
      // Let me just construct one that genuinely has 2 decomps:
      //   man1 man1 man2 man2 man3 man3 man4 man4 man5 man5 man6 man6
      // 12 tiles, 4 melds. Decomps:
      //   (1-2-3)(1-2-3)(4-5-6)(4-5-6)  ← greedy finds this
      //   (1-1-?)(2-2-?)(3-3-?)(4-4-?)(5-5-?)(6-6-?) — too many pairs, invalid
      // So only one. The greedy lowest-first approach may inherently produce
      // only one decomposition when chows are the only option.
      //
      // True multi-decomp needs pung vs chow choice on the same tile:
      //   man3 man3 man3 man4 man4 man4 man5 man5 man5  (9 tiles, 3 melds)
      // Decomps: (3-3-3)(4-4-4)(5-5-5)  OR  (3-4-5)(3-4-5)(3-4-5)
      // Greedy picks pung(3) first → (3-3-3)(4-4-4)(5-5-5). Then also tries
      // chow starting at 3 → (3-4-5)(3-4-5)(3-4-5). Both should be found.
      final h = Hand(Seat.east, concealed: [
        Tile.man3, Tile.man3, Tile.man3,
        Tile.man4, Tile.man4, Tile.man4,
        Tile.man5, Tile.man5, Tile.man5,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.fa, Tile.fa,
      ]);
      final decomps = detector.decompositions(h);
      expect(decomps.length, greaterThan(1));
    });

    test('decompositions are equal for identical hands', () {
      final h1 = _winningHandAllConcealed();
      final h2 = _winningHandAllConcealed();
      expect(detector.decompositions(h1), detector.decompositions(h2));
    });

    test('hand with 2 kongs (concealed + melded) is detected', () {
      // 2 melded kongs (zhong concealed, fa melded) + 3 concealed melds + pair.
      // meldedCount=2, remainingSlots=3, expectedConcealed=3*3+2=11.
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.pin4, Tile.pin5, Tile.pin6,
            Tile.sou7, Tile.sou8, Tile.sou9,
            Tile.east, Tile.east,
          ],
          melds: [
            Meld.kong(Tile.zhong, KongVariant.concealed),
            Meld.kong(Tile.fa, KongVariant.melded),
          ]);
      expect(h.concealed.length, 11);
      expect(h.melds.length, 2);
      expect(h.kongCount, 2);
      expect(detector.isWinning(h), isTrue);
      final d = detector.decompositions(h).first;
      expect(d.melds.length, 5); // 3 concealed + 2 melded
      expect(d.pair, Pair(Tile.east));
    });

    test('hand with 2 concealed kongs is detected', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.pin4, Tile.pin5, Tile.pin6,
            Tile.sou7, Tile.sou8, Tile.sou9,
            Tile.east, Tile.east,
          ],
          melds: [
            Meld.kong(Tile.zhong, KongVariant.concealed),
            Meld.kong(Tile.fa, KongVariant.concealed),
          ]);
      expect(detector.isWinning(h), isTrue);
      // Both kongs are concealed → hand.isConcealed should be true.
      expect(h.isConcealed, isTrue);
    });
  });

  group('Hand effectiveSize with kongs', () {
    test('waiting hand: effectiveSize == 16 + kongCount', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.fa, Tile.fa,
          ],
          melds: [Meld.kong(Tile.zhong, KongVariant.concealed)]);
      // 14 concealed + 4 kong = 18. Waiting: 16 + 1 kong = 17... wait.
      // After a kong + replacement draw, the hand has 17 effective (16+1 kong).
      // Then after discarding, back to 16+1=17? No:
      // Baseline 16, +1 for kong = 17. Waiting = 17 (not 16+1=17, same thing).
      // Let's be precise: 14 concealed + 4 kong = 18 is "after draw" state.
      // Waiting (after discard) = 13 concealed + 4 kong = 17 = 16 + 1.
      expect(h.effectiveSize, 18); // after draw, before discard
      expect(h.kongCount, 1);
      // After discarding one:
      h.remove(Tile.fa);
      expect(h.effectiveSize, 17); // 16 + kongCount
    });

    test('winning hand: effectiveSize == 17 + kongCount', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.fa, Tile.fa,
          ],
          melds: [Meld.kong(Tile.zhong, KongVariant.concealed)]);
      // 14 concealed + 4 kong = 18 = 17 + 1 kong → winning size.
      expect(h.effectiveSize, 17 + h.kongCount);
      expect(detector.isWinning(h), isTrue);
    });
  });
}