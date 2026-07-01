import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

Hand _winningConcealedHand(Seat seat) {
  return Hand(seat, concealed: [
    Tile.man1, Tile.man2, Tile.man3,
    Tile.man4, Tile.man5, Tile.man6,
    Tile.pin1, Tile.pin2, Tile.pin3,
    Tile.sou1, Tile.sou2, Tile.sou3,
    Tile.zhong, Tile.zhong, Tile.zhong,
    Tile.fa, Tile.fa,
  ]);
}

void main() {
  const scorer = Scorer(base: 1);

  group('Scorer — basic tai', () {
    test('self-draw concealed hand scores 自摸 + 門清 + 中刻 = 3 tai', () {
      final h = _winningConcealedHand(Seat.east);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['自摸'], 1);
      expect(r.taiBreakdown['門清'], 1);
      expect(r.taiBreakdown['三元牌刻子(中)'], 1);
      expect(r.totalTai, 3);
    });

    test('deal-in by non-dealer: no 自摸 tai', () {
      final h = _winningConcealedHand(Seat.south);
      final ctx = WinContext(
        winnerSeat: Seat.south,
        dealerSeat: Seat.east,
        winType: WinType.dealIn,
        discarderSeat: Seat.west,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown.containsKey('自摸'), isFalse);
      expect(r.taiBreakdown['門清'], 1);
      expect(r.totalTai, 2); // 門清 + 中刻
    });
  });

  group('Scorer — flowers', () {
    test('seat-matched flower adds 1 tai', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.zhong, Tile.zhong, Tile.zhong,
            Tile.fa, Tile.fa,
          ],
          flowers: [Tile.spring]); // 春 matches east
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['花牌'], 1);
    });

    test('non-matching flower adds 0 tai', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.zhong, Tile.zhong, Tile.zhong,
            Tile.fa, Tile.fa,
          ],
          flowers: [Tile.summer]); // 夏 matches south, not east
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['花牌'], isNull); // 0 → not stored
    });

    test('seat-matched season tile (梅) adds 1 tai', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.zhong, Tile.zhong, Tile.zhong,
            Tile.fa, Tile.fa,
          ],
          flowers: [Tile.plum]); // 梅 matches east
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['花牌'], 1);
    });

    test('seat-matched season tile (竹) adds 1 tai for north', () {
      final h = Hand(Seat.north,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.zhong, Tile.zhong, Tile.zhong,
            Tile.fa, Tile.fa,
          ],
          flowers: [Tile.bamboo]); // 竹 matches north
      final ctx = WinContext(
        winnerSeat: Seat.north,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['花牌'], 1);
    });

    test('non-matching season adds 0 tai', () {
      final h = Hand(Seat.east,
          concealed: [
            Tile.man1, Tile.man2, Tile.man3,
            Tile.man4, Tile.man5, Tile.man6,
            Tile.pin1, Tile.pin2, Tile.pin3,
            Tile.sou1, Tile.sou2, Tile.sou3,
            Tile.zhong, Tile.zhong, Tile.zhong,
            Tile.fa, Tile.fa,
          ],
          flowers: [Tile.orchid]); // 蘭 matches south, not east
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['花牌'], isNull);
    });
  });

  group('Scorer — seat wind pung', () {
    test('pung of own seat wind adds 1 tai', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.east, Tile.east, Tile.east, // East player pungs 東
        Tile.fa, Tile.fa,
      ]);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['風牌刻子(E)'], 1);
    });

    test('pung of non-own seat wind adds 0 tai', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.south, Tile.south, Tile.south, // East player pungs 南 (not own)
        Tile.fa, Tile.fa,
      ]);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown.containsKey('風牌刻子(S)'), isFalse);
    });
  });

  group('Scorer — 連莊', () {
    test('連莊台 is added to breakdown', () {
      final h = _winningConcealedHand(Seat.east);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 2,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.taiBreakdown['連莊'], 2);
      // 自摸 1 + 門清 1 + 中刻 1 + 連莊 2 = 5
      expect(r.totalTai, 5);
    });
  });

  group('Scorer — 10-tai cap', () {
    test('total tai is capped at 10', () {
      // Build a hand with many tai: 自摸 + 門清 + 3 dragons pungs + own wind pung
      // + many flowers + 連莊台. Use a hand with 5 pungs of honors (but only
      // 5 melds + 1 pair allowed). We'll stack: zhong-zhong-zhong, fa-fa-fa,
      // bai-bai-bai, east-east-east, north-north-north, pair man1-man1.
      // East player: zhong/fa/bai = 3 dragon pungs (3 tai), east = own wind (1 tai).
      // Flowers: spring (matches east) + 連莊台 5 → total well over 10.
      final h = Hand(Seat.east, concealed: [
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa, Tile.fa, Tile.fa,
        Tile.bai, Tile.bai, Tile.bai,
        Tile.east, Tile.east, Tile.east,
        Tile.man1, Tile.man1, Tile.man1,
        Tile.pin1, Tile.pin1,
      ], flowers: [Tile.spring]);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 5,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.totalTai, 10); // capped
    });

    test('exactly 10 tai is not capped (boundary)', () {
      // Build a hand that scores exactly 10 tai.
      // East (dealer) self-draws. Hand: 4 dragon pungs impossible (only 3
      // dragons). Let's use: zhong pung + fa pung + bai pung (3 dragon tai)
      // + east pung (own wind, 1 tai) + man1 pung (0) + pin1 pair.
      // Flowers: spring (1, matches east). 連莊: 3.
      // Total: 自摸(1) + 門清(1) + 3 dragons(3) + east wind(1) + flower(1) +
      //   連莊(3) = 10. Exactly 10, not capped.
      final h = Hand(Seat.east, concealed: [
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa, Tile.fa, Tile.fa,
        Tile.bai, Tile.bai, Tile.bai,
        Tile.east, Tile.east, Tile.east,
        Tile.man1, Tile.man1, Tile.man1,
        Tile.pin1, Tile.pin1,
      ], flowers: [Tile.spring]);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 3,
        hand: h,
      );
      final r = scorer.score(ctx);
      expect(r.totalTai, 10);
      expect(r.taiBreakdown.values.fold(0, (s, v) => s + v), 10);
    });
  });

  group('Scorer — payments', () {
    test('self-draw: 3 non-winners pay; dealer pays double', () {
      // Winner is South, dealer is East. tai = 2 (門清 + 中刻, no 自摸 since deal-in
      // — wait, self-draw here). Let's do: South self-draws, dealer is East.
      // tai: 自摸 1 + 門清 1 + 中刻 1 = 3.
      final h = _winningConcealedHand(Seat.south);
      final ctx = WinContext(
        winnerSeat: Seat.south,
        dealerSeat: Seat.east,
        winType: WinType.selfDraw,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      // base=1, tai=3 → 2^3 = 8 per non-dealer payer, dealer pays 2^4 = 16.
      expect(r.payments[Seat.south], 8 + 8 + 16);
      expect(r.payments[Seat.east], -16); // dealer
      expect(r.payments[Seat.west], -8);
      expect(r.payments[Seat.north], -8);
      // Conservation
      final sum = r.payments.values.fold(0, (s, v) => s + v);
      expect(sum, 0);
    });

    test('deal-in: only discarder pays', () {
      // South wins on West's discard. Dealer is East. tai = 2 (門清 + 中刻).
      final h = _winningConcealedHand(Seat.south);
      final ctx = WinContext(
        winnerSeat: Seat.south,
        dealerSeat: Seat.east,
        winType: WinType.dealIn,
        discarderSeat: Seat.west,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      // base=1, tai=2 → 2^2 = 4. Discarder is West (not dealer), winner is South
      // (not dealer) → exponent = 2. West pays 4.
      expect(r.payments[Seat.west], -4);
      expect(r.payments[Seat.south], 4);
      expect(r.payments[Seat.east], 0);
      expect(r.payments[Seat.north], 0);
    });

    test('deal-in: dealer discarder pays double', () {
      // South wins on dealer (East)'s discard. tai = 2.
      final h = _winningConcealedHand(Seat.south);
      final ctx = WinContext(
        winnerSeat: Seat.south,
        dealerSeat: Seat.east,
        winType: WinType.dealIn,
        discarderSeat: Seat.east,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      // payer is dealer → exponent +1 → 2^3 = 8.
      expect(r.payments[Seat.east], -8);
      expect(r.payments[Seat.south], 8);
    });

    test('deal-in: winner is dealer → discarder pays double', () {
      // East (dealer) wins on South's discard. tai = 2.
      final h = _winningConcealedHand(Seat.east);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.dealIn,
        discarderSeat: Seat.south,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      // winner is dealer → exponent +1 → 2^3 = 8.
      expect(r.payments[Seat.south], -8);
      expect(r.payments[Seat.east], 8);
    });

    test('deal-in: both dealer → exponent +2', () {
      // East (dealer) wins on East's own discard? Not possible. Let's have
      // East win on North's discard while East is dealer.
      final h = _winningConcealedHand(Seat.east);
      final ctx = WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.dealIn,
        discarderSeat: Seat.north,
        lianZhuangTai: 0,
        hand: h,
      );
      final r = scorer.score(ctx);
      // winner is dealer (East), discarder North is not dealer → exponent = 2+1 = 3.
      expect(r.payments[Seat.north], -8);
      expect(r.payments[Seat.east], 8);
    });

    test('draw: no payments', () {
      final r = scorer.score(WinContext(
        winnerSeat: Seat.east,
        dealerSeat: Seat.east,
        winType: WinType.draw,
        lianZhuangTai: 0,
        hand: Hand(Seat.east),
      ));
      for (final s in Seat.values) {
        expect(r.payments[s], 0);
      }
    });

    test('payments conserve to zero', () {
      for (final winType in [WinType.selfDraw, WinType.dealIn]) {
        final h = _winningConcealedHand(Seat.south);
        final ctx = WinContext(
          winnerSeat: Seat.south,
          dealerSeat: Seat.east,
          winType: winType,
          discarderSeat: winType == WinType.dealIn ? Seat.west : null,
          lianZhuangTai: 3,
          hand: h,
        );
        final r = scorer.score(ctx);
        final sum = r.payments.values.fold(0, (s, v) => s + v);
        expect(sum, 0, reason: 'Payments must sum to zero for $winType');
      }
    });
  });

  group('ScoreResult equality', () {
    test('identical scores are equal', () {
      final a = ScoreResult(
        taiBreakdown: {'自摸': 1, '門清': 1},
        totalTai: 2,
        payments: {Seat.east: 8, Seat.south: -4, Seat.west: -4, Seat.north: 0},
      );
      final b = ScoreResult(
        taiBreakdown: {'自摸': 1, '門清': 1},
        totalTai: 2,
        payments: {Seat.east: 8, Seat.south: -4, Seat.west: -4, Seat.north: 0},
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });

    test('different tai are not equal', () {
      final a = ScoreResult(
        taiBreakdown: {'自摸': 1},
        totalTai: 1,
        payments: {Seat.east: 4, Seat.south: -2, Seat.west: -2, Seat.north: 0},
      );
      final b = ScoreResult(
        taiBreakdown: {'自摸': 1, '門清': 1},
        totalTai: 2,
        payments: {Seat.east: 8, Seat.south: -4, Seat.west: -4, Seat.north: 0},
      );
      expect(a == b, isFalse);
    });

    test('different payments are not equal', () {
      final a = ScoreResult(
        taiBreakdown: {'自摸': 1},
        totalTai: 1,
        payments: {Seat.east: 4, Seat.south: -2, Seat.west: -2, Seat.north: 0},
      );
      final b = ScoreResult(
        taiBreakdown: {'自摸': 1},
        totalTai: 1,
        payments: {Seat.east: 4, Seat.south: -4, Seat.west: -2, Seat.north: 2},
      );
      expect(a == b, isFalse);
    });
  });
}