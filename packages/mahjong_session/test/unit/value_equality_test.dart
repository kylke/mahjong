import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

View _riverView() => View(
      seat: Seat.south,
      concealed: const [Tile.man1, Tile.pin5, Tile.zhong],
      melds: [
        Meld.pung(Tile.fa),
        Meld.chow([Tile.sou1, Tile.sou2, Tile.sou3]),
      ],
      flowers: const [Tile.spring, Tile.plum],
      discards: {
        Seat.east: [Tile.man9],
        Seat.south: [],
        Seat.west: [Tile.pin3],
        Seat.north: [],
      },
      allMelds: {
        Seat.east: [Meld.pung(Tile.bai)],
        Seat.south: [],
        Seat.west: [Meld.kong(Tile.zhong, KongVariant.concealed)],
        Seat.north: [],
      },
      wallRemaining: 42,
      currentTurn: Seat.west,
      lastDiscard: Tile.pin3,
      discarder: Seat.west,
      claims: ClaimOptions(
        canChow: true,
        chowMelds: [
          [Tile.man7, Tile.man8, Tile.man9],
          [Tile.man2, Tile.man3, Tile.man4],
        ],
        canPung: false,
        canKong: false,
        canHu: false,
      ),
      lastDrawnTile: null,
      isMyTurn: false,
      isClaimWindow: true,
      actionTimeoutSeconds: 30,
    );

View _minimalView() => View(
      seat: Seat.north,
      concealed: const [],
      melds: const [],
      flowers: const [],
      discards: const {},
      allMelds: const {},
      wallRemaining: 0,
      currentTurn: Seat.north,
    );

HandResult _winResult({int tai = 2}) => HandResult(
      winner: Seat.east,
      winType: WinType.selfDraw,
      scoreResult: ScoreResult(
        taiBreakdown: {'自摸': 1, '門清': 1},
        totalTai: tai,
        payments: const {
          Seat.east: 24,
          Seat.south: -8,
          Seat.west: -8,
          Seat.north: -8,
        },
      ),
      nextDealer: Seat.east,
      nextLianZhuangTai: 1,
    );

HandResult _drawResult() => HandResult(
      winner: null,
      winType: WinType.draw,
      scoreResult: null,
      nextDealer: Seat.east,
      nextLianZhuangTai: 1,
    );

void main() {
  group('GameEvent value equality', () {
    test('HandStarted', () {
      const a = HandStarted(Seat.east, 2);
      const b = HandStarted(Seat.east, 2);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(const HandStarted(Seat.south, 2))));
      expect(a, isNot(equals(const HandStarted(Seat.east, 3))));
    });

    test('TurnStarted', () {
      const a = TurnStarted(Seat.west);
      const b = TurnStarted(Seat.west);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(const TurnStarted(Seat.north))));
    });

    test('Drawn', () {
      const a = Drawn(Seat.west);
      const b = Drawn(Seat.west);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(const Drawn(Seat.north))));
    });

    test('Discarded', () {
      const a = Discarded(Seat.east, Tile.man1);
      const b = Discarded(Seat.east, Tile.man1);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(const Discarded(Seat.south, Tile.man1))));
      expect(a, isNot(equals(const Discarded(Seat.east, Tile.man2))));
    });

    test('ClaimMade', () {
      const a = ClaimMade(Seat.east, ClaimPung(Tile.zhong));
      const b = ClaimMade(Seat.east, ClaimPung(Tile.zhong));
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(
          a, isNot(equals(const ClaimMade(Seat.east, ClaimKong(Tile.zhong)))));
      expect(
          a, isNot(equals(const ClaimMade(Seat.south, ClaimPung(Tile.zhong)))));
    });

    test('FlowerDrawn', () {
      const a = FlowerDrawn(Seat.south, Tile.spring);
      const b = FlowerDrawn(Seat.south, Tile.spring);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(const FlowerDrawn(Seat.south, Tile.plum))));
    });

    test('KongDeclared', () {
      const a = KongDeclared(Seat.west, Tile.fa, KongVariant.added);
      const b = KongDeclared(Seat.west, Tile.fa, KongVariant.added);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(
          a,
          isNot(equals(
              const KongDeclared(Seat.west, Tile.fa, KongVariant.melded))));
      expect(
          a,
          isNot(equals(
              const KongDeclared(Seat.west, Tile.bai, KongVariant.added))));
    });

    test('HuDeclared', () {
      final a = HuDeclared(Seat.east, WinType.dealIn, Seat.south);
      final b = HuDeclared(Seat.east, WinType.dealIn, Seat.south);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(HuDeclared(Seat.east, WinType.selfDraw, null))));
      expect(
          a, isNot(equals(HuDeclared(Seat.east, WinType.dealIn, Seat.west))));
      final c = HuDeclared(Seat.east, WinType.selfDraw, null);
      final d = HuDeclared(Seat.east, WinType.selfDraw, null);
      expect(c, equals(d));
      expect(c.hashCode, d.hashCode);
      expect(c, isNot(equals(HuDeclared(Seat.west, WinType.selfDraw, null))));
    });

    test('ClaimMade with ClaimChow delegates to the action equality', () {
      final a = ClaimMade(
          Seat.east, ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3]));
      final b = ClaimMade(
          Seat.east, ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3]));
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(equals(ClaimMade(Seat.east,
            ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man4])))),
      );
    });

    test('HandEnded', () {
      final a = HandEnded(_winResult());
      final b = HandEnded(_winResult());
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(HandEnded(_winResult(tai: 3)))));
      expect(a, isNot(equals(HandEnded(_drawResult()))));
    });
  });

  group('View value equality', () {
    test('equal views built separately are equal', () {
      final a = _riverView();
      final b = _riverView();
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });

    test('each field independently affects equality', () {
      final base = _riverView();
      void expectNotEqual(View other, String field) {
        expect(base, isNot(equals(other)), reason: field);
        expect(_riverView(), equals(_riverView()), reason: 'sanity');
      }

      expectNotEqual(
          _riverView().copyWith(concealed: const [Tile.man2]), 'concealed');
      expectNotEqual(_riverView().copyWith(seat: Seat.east), 'seat');
      expectNotEqual(_riverView().copyWith(melds: const []), 'melds');
      expectNotEqual(_riverView().copyWith(flowers: const []), 'flowers');
      expectNotEqual(_riverView().copyWith(discards: const {}), 'discards');
      expectNotEqual(_riverView().copyWith(allMelds: const {}), 'allMelds');
      expectNotEqual(_riverView().copyWith(wallRemaining: 41), 'wallRemaining');
      expectNotEqual(
          _riverView().copyWith(currentTurn: Seat.east), 'currentTurn');
      expectNotEqual(
          _riverView().copyWith(lastDiscard: Tile.sou1), 'lastDiscard');
      expectNotEqual(_riverView().copyWith(discarder: Seat.east), 'discarder');
      expectNotEqual(
          _riverView().copyWith(
            claims: ClaimOptions(
              canChow: false,
              chowMelds: const [],
              canPung: false,
              canKong: false,
              canHu: false,
            ),
          ),
          'claims');
      expectNotEqual(
          _riverView().copyWith(lastDrawnTile: Tile.man5), 'lastDrawnTile');
      expectNotEqual(_riverView().copyWith(isMyTurn: true), 'isMyTurn');
      expectNotEqual(
          _riverView().copyWith(isClaimWindow: false), 'isClaimWindow');
      expectNotEqual(_riverView().copyWith(actionTimeoutSeconds: 31),
          'actionTimeoutSeconds');
      expect(base, isNot(equals(_minimalView())), reason: 'minimal view');
    });
  });
}

extension _ViewCopy on View {
  View copyWith({
    Seat? seat,
    List<Tile>? concealed,
    List<Meld>? melds,
    List<Tile>? flowers,
    Map<Seat, List<Tile>>? discards,
    Map<Seat, List<Meld>>? allMelds,
    int? wallRemaining,
    Seat? currentTurn,
    Tile? lastDiscard,
    Seat? discarder,
    ClaimOptions? claims,
    Tile? lastDrawnTile,
    bool? isMyTurn,
    bool? isClaimWindow,
    int? actionTimeoutSeconds,
  }) =>
      View(
        seat: seat ?? this.seat,
        concealed: concealed ?? this.concealed,
        melds: melds ?? this.melds,
        flowers: flowers ?? this.flowers,
        discards: discards ?? this.discards,
        allMelds: allMelds ?? this.allMelds,
        wallRemaining: wallRemaining ?? this.wallRemaining,
        currentTurn: currentTurn ?? this.currentTurn,
        lastDiscard: lastDiscard ?? this.lastDiscard,
        discarder: discarder ?? this.discarder,
        claims: claims ?? this.claims,
        lastDrawnTile: lastDrawnTile ?? this.lastDrawnTile,
        isMyTurn: isMyTurn ?? this.isMyTurn,
        isClaimWindow: isClaimWindow ?? this.isClaimWindow,
        actionTimeoutSeconds: actionTimeoutSeconds ?? this.actionTimeoutSeconds,
      );
}
