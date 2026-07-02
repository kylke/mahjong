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
      // Construct a hand with two valid decompositions:
      //   (3-3-3)(4-4-4)(5-5-5) — all pungs
      //   (3-4-5)(3-4-5)(3-4-5) — all chows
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
    test('after-draw state with kong: effectiveSize == 17 + kongCount', () {
      // 14 concealed + 1 kong = 18 = 17 + 1 kong (after draw, before discard).
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.fa, Tile.fa,
          ],
          melds: [Meld.kong(Tile.zhong, KongVariant.concealed)]);
      expect(h.effectiveSize, 18);
      expect(h.kongCount, 1);
      // After discarding one: 13 + 4 = 17 = 16 + kongCount.
      h.remove(Tile.fa);
      expect(h.effectiveSize, 16 + h.kongCount);
    });

    test('winning hand: effectiveSize == 17 + kongCount', () {
      // 14 concealed (4 melds + pair) + 1 kong = winning hand.
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.fa, Tile.fa,
          ],
          melds: [Meld.kong(Tile.zhong, KongVariant.concealed)]);
      expect(h.effectiveSize, 17 + h.kongCount);
      expect(detector.isWinning(h), isTrue);
    });
  });
}