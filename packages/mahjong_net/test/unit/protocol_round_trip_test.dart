import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

Action decodeAction(Action action) =>
    (decodeClientAction(encodeClientAction(ActionMessage(action)))
            as ActionMessage)
        .action;

GameEvent decodeGameEvent(GameEvent event) =>
    (decodeServerEvent(encode(GameEventMessage(event))) as GameEventMessage)
        .event;

View decodeView(View view) =>
    (decodeServerEvent(encode(ViewEvent(view))) as ViewEvent).view;

void expectMeldFields(Meld out, Meld original, String reason) {
  expect(out.kind, original.kind, reason: '$reason kind');
  expect(out.concealed, original.concealed, reason: '$reason concealed');
  expect(out.tiles, original.tiles, reason: '$reason tiles');
}

void expectEventFields(GameEvent original) {
  final out = decodeGameEvent(original);
  expect(out.runtimeType, original.runtimeType);
  switch (original) {
    case HandStarted(:final dealerSeat, :final lianZhuangTai):
      final d = out as HandStarted;
      expect(d.dealerSeat, dealerSeat);
      expect(d.lianZhuangTai, lianZhuangTai);
    case TurnStarted(:final seat):
      expect((out as TurnStarted).seat, seat);
    case Drawn(:final seat):
      expect((out as Drawn).seat, seat);
    case Discarded(:final seat, :final tile):
      final d = out as Discarded;
      expect(d.seat, seat);
      expect(d.tile, tile);
    case ClaimMade(:final seat, :final claim):
      final d = out as ClaimMade;
      expect(d.seat, seat);
      expect(d.claim, claim);
    case FlowerDrawn(:final seat, :final flower):
      final d = out as FlowerDrawn;
      expect(d.seat, seat);
      expect(d.flower, flower);
    case KongDeclared(:final seat, :final tile, :final variant):
      final d = out as KongDeclared;
      expect(d.seat, seat);
      expect(d.tile, tile);
      expect(d.variant, variant);
    case HuDeclared(:final seat, :final winType, :final discarder):
      final d = out as HuDeclared;
      expect(d.seat, seat);
      expect(d.winType, winType);
      expect(d.discarder, discarder);
    case HandEnded(:final result):
      expect((out as HandEnded).result, result);
  }
}

HandResult _winResult() => HandResult(
      winner: Seat.east,
      winType: WinType.selfDraw,
      scoreResult: ScoreResult(
        taiBreakdown: {'自摸': 1, '門清': 1},
        totalTai: 2,
        payments: {
          Seat.east: 24,
          Seat.south: -8,
          Seat.west: -8,
          Seat.north: -8,
        },
      ),
      nextDealer: Seat.east,
      nextLianZhuangTai: 1,
    );

View _fullView() {
  final melds = [
    Meld.chow([Tile.man1, Tile.man2, Tile.man3]),
    Meld.pung(Tile.zhong, concealed: false),
    Meld.pung(Tile.fa, concealed: true),
    Meld.kong(Tile.bai, KongVariant.concealed),
    Meld.kong(Tile.man5, KongVariant.melded),
    Meld.kong(Tile.pin3, KongVariant.added),
  ];
  return View(
    seat: Seat.south,
    concealed: [Tile.man9, Tile.sou1, Tile.zhong],
    melds: melds,
    flowers: [Tile.spring, Tile.plum],
    discards: {
      Seat.east: [Tile.man5],
      Seat.south: [],
      Seat.west: [Tile.sou1, Tile.pin3],
      Seat.north: [],
    },
    allMelds: {
      Seat.east: melds.sublist(0, 2),
      Seat.south: [],
      Seat.west: melds,
      Seat.north: [melds.first],
    },
    wallRemaining: 42,
    currentTurn: Seat.west,
    lastDiscard: Tile.pin3,
    discarder: Seat.west,
    claims: ClaimOptions(
      canChow: true,
      chowMelds: [
        [Tile.man1, Tile.man2, Tile.man3],
        [Tile.man2, Tile.man3, Tile.man4],
      ],
      canPung: true,
      canKong: true,
      canHu: true,
    ),
    lastDrawnTile: Tile.zhong,
    isMyTurn: true,
    isClaimWindow: false,
    actionTimeoutSeconds: 60,
  );
}

void main() {
  group('action round-trip', () {
    test('Draw', () {
      final out = decodeAction(const Draw()) as Draw;
      expect(out.tag, 'Draw');
      expect(out, const Draw());
    });

    test('Discard', () {
      const a = Discard(Tile.man1);
      final out = decodeAction(a) as Discard;
      expect(out.tag, 'Discard');
      expect(out.tile, a.tile);
    });

    test('ClaimChow', () {
      final a = ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3]);
      final out = decodeAction(a) as ClaimChow;
      expect(out.tag, 'ClaimChow');
      expect(out.tile, a.tile);
      expect(out.meld, a.meld);
    });

    test('ClaimPung', () {
      const a = ClaimPung(Tile.zhong);
      final out = decodeAction(a) as ClaimPung;
      expect(out.tag, 'ClaimPung');
      expect(out.tile, a.tile);
    });

    test('ClaimKong', () {
      const a = ClaimKong(Tile.fa);
      final out = decodeAction(a) as ClaimKong;
      expect(out.tag, 'ClaimKong');
      expect(out.tile, a.tile);
    });

    test('DeclareKong', () {
      const a = DeclareKong(Tile.bai);
      final out = decodeAction(a) as DeclareKong;
      expect(out.tag, 'DeclareKong');
      expect(out.tile, a.tile);
    });

    test('AddKong', () {
      const a = AddKong(Tile.man5);
      final out = decodeAction(a) as AddKong;
      expect(out.tag, 'AddKong');
      expect(out.tile, a.tile);
    });

    test('Hu', () {
      final out = decodeAction(const Hu());
      expect(out.tag, 'Hu');
      expect(out, const Hu());
    });

    test('Pass', () {
      final out = decodeAction(const Pass());
      expect(out.tag, 'Pass');
      expect(out, const Pass());
    });
  });

  group('game event round-trip', () {
    test('HandStarted', () {
      expectEventFields(const HandStarted(Seat.east, 2));
    });

    test('TurnStarted', () {
      expectEventFields(const TurnStarted(Seat.south));
    });

    test('Drawn', () {
      expectEventFields(const Drawn(Seat.west));
    });

    test('Discarded', () {
      expectEventFields(const Discarded(Seat.north, Tile.man5));
    });

    test('ClaimMade with ClaimPung', () {
      expectEventFields(const ClaimMade(Seat.east, ClaimPung(Tile.zhong)));
    });

    test('ClaimMade with ClaimChow', () {
      expectEventFields(ClaimMade(
          Seat.east, ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3])));
    });

    test('FlowerDrawn', () {
      expectEventFields(const FlowerDrawn(Seat.south, Tile.spring));
    });

    test('KongDeclared', () {
      expectEventFields(
          const KongDeclared(Seat.west, Tile.fa, KongVariant.added));
    });

    test('HuDeclared dealIn', () {
      expectEventFields(HuDeclared(Seat.east, WinType.dealIn, Seat.south));
    });

    test('HuDeclared selfDraw', () {
      expectEventFields(HuDeclared(Seat.east, WinType.selfDraw, null));
    });

    test('HandEnded', () {
      expectEventFields(HandEnded(_winResult()));
    });
  });

  group('meld round-trip', () {
    test('five Meld variants survive a View round-trip; added kong is lossy',
        () {
      final melds = [
        Meld.chow([Tile.man1, Tile.man2, Tile.man3]),
        Meld.pung(Tile.zhong, concealed: false),
        Meld.pung(Tile.fa, concealed: true),
        Meld.kong(Tile.bai, KongVariant.concealed),
        Meld.kong(Tile.man5, KongVariant.melded),
        Meld.kong(Tile.pin3, KongVariant.added),
      ];
      final view = View(
        seat: Seat.east,
        concealed: const [Tile.man9],
        melds: melds,
        flowers: const [],
        discards: const {},
        allMelds: {Seat.east: melds},
        wallRemaining: 0,
        currentTurn: Seat.east,
      );
      final out = decodeView(view);
      final outMelds = out.allMelds[Seat.east]!;
      expect(outMelds.length, melds.length);
      for (var i = 0; i < melds.length; i++) {
        expectMeldFields(outMelds[i], melds[i], 'meld $i');
      }
      expect(outMelds[5].kind, MeldKind.kong);
      expect(outMelds[5].concealed, isFalse,
          reason: 'added kong decodes as melded (lossy, documented in '
              '_decodeMeld)');
      expect(outMelds[5].tiles, melds[5].tiles);
    });
  });

  group('view round-trip', () {
    test('full view survives field-by-field', () {
      final out = decodeView(_fullView());
      _expectViewFields(out, _fullView());
    });

    test('minimal view (nulls, no timeout) survives field-by-field', () {
      final view = View(
        seat: Seat.north,
        concealed: const [],
        melds: const [],
        flowers: const [],
        discards: const {},
        allMelds: const {},
        wallRemaining: 0,
        currentTurn: Seat.north,
      );
      final out = decodeView(view);
      expect(out.lastDiscard, isNull);
      expect(out.discarder, isNull);
      expect(out.claims, isNull);
      expect(out.lastDrawnTile, isNull);
      expect(out.isMyTurn, isFalse);
      expect(out.isClaimWindow, isFalse);
      expect(out.actionTimeoutSeconds, isNull);
      _expectViewFields(out, view);
    });
  });

  group('server event round-trip', () {
    test('ViewEvent', () {
      final view = _fullView();
      final out = decodeServerEvent(encode(ViewEvent(view))) as ViewEvent;
      expect(out.type, 'view');
      _expectViewFields(out.view, view);
    });

    test('GameEventMessage', () {
      const e = GameEventMessage(Discarded(Seat.north, Tile.man5));
      final out = decodeServerEvent(encode(e)) as GameEventMessage;
      expect(out.type, 'event');
      expect(out.event.runtimeType, Discarded);
      final d = out.event as Discarded;
      expect(d.seat, Seat.north);
      expect(d.tile, Tile.man5);
    });

    test('ResultEvent', () {
      final e = ResultEvent(_winResult());
      final out = decodeServerEvent(encode(e)) as ResultEvent;
      expect(out.type, 'result');
      expect(out.result, e.result);
      expect(out.result.winner, Seat.east);
      expect(out.result.winType, WinType.selfDraw);
      expect(out.result.scoreResult!.totalTai, 2);
      expect(out.result.nextLianZhuangTai, 1);
    });

    test('RejectedEvent', () {
      const e = RejectedEvent('test reason');
      final out = decodeServerEvent(encode(e)) as RejectedEvent;
      expect(out.type, 'rejected');
      expect(out.reason, 'test reason');
      expect(out, e);
    });

    test('ActionMessage', () {
      const e = ActionMessage(Discard(Tile.man1));
      final out = decodeClientAction(encodeClientAction(e)) as ActionMessage;
      expect(out.type, 'action');
      expect(out.action, const Discard(Tile.man1));
    });
  });

  group('net message value equality', () {
    test('ViewEvent — equal views, distinct instances', () {
      final a = ViewEvent(_fullView());
      final b = ViewEvent(_fullView());
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(equals(ViewEvent(_fullView().withTimeoutSeconds(61)))),
      );
    });

    test('GameEventMessage equality', () {
      const a =
          GameEventMessage(KongDeclared(Seat.west, Tile.fa, KongVariant.added));
      const b =
          GameEventMessage(KongDeclared(Seat.west, Tile.fa, KongVariant.added));
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(const GameEventMessage(Drawn(Seat.west)))));
    });
  });
}

void _expectViewFields(View out, View v) {
  expect(out.seat, v.seat);
  expect(out.concealed, v.concealed);
  expect(out.flowers, v.flowers);
  expect(out.wallRemaining, v.wallRemaining);
  expect(out.currentTurn, v.currentTurn);
  expect(out.lastDiscard, v.lastDiscard);
  expect(out.discarder, v.discarder);
  expect(out.lastDrawnTile, v.lastDrawnTile);
  expect(out.isMyTurn, v.isMyTurn);
  expect(out.isClaimWindow, v.isClaimWindow);
  expect(out.actionTimeoutSeconds, v.actionTimeoutSeconds);
  expect(out.melds.length, v.melds.length);
  for (var i = 0; i < v.melds.length; i++) {
    expectMeldFields(out.melds[i], v.melds[i], 'melds[$i]');
  }
  for (final seat in v.discards.keys) {
    expect(out.discards[seat], v.discards[seat], reason: 'discards[$seat]');
  }
  for (final seat in v.allMelds.keys) {
    final expected = v.allMelds[seat]!;
    final actual = out.allMelds[seat]!;
    expect(actual.length, expected.length, reason: 'allMelds[$seat] length');
    for (var i = 0; i < expected.length; i++) {
      expectMeldFields(actual[i], expected[i], 'allMelds[$seat][$i]');
    }
  }
  if (v.claims == null) {
    expect(out.claims, isNull);
  } else {
    expect(out.claims!.canChow, v.claims!.canChow);
    expect(out.claims!.chowMelds, v.claims!.chowMelds);
    expect(out.claims!.canPung, v.claims!.canPung);
    expect(out.claims!.canKong, v.claims!.canKong);
    expect(out.claims!.canHu, v.claims!.canHu);
  }
}
