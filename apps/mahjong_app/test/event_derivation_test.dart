import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/ui/display_view.dart';
import 'package:mahjong_app/ui/opponent_zones.dart';
import 'package:mahjong_app/ui/table_river_widget.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

void main() {
  group('riverTilesFromEvents', () {
    test('empty events produce an empty river', () {
      expect(riverTilesFromEvents(const []), isEmpty);
    });

    test('discards add tiles in order with their discarder', () {
      final river = riverTilesFromEvents([
        Discarded(Seat.east, Tile.man1),
        Discarded(Seat.south, Tile.pin5),
      ]);
      expect(river.length, 2);
      expect(river[0].tile, Tile.man1);
      expect(river[0].discarder, Seat.east);
      expect(river[1].tile, Tile.pin5);
      expect(river[1].discarder, Seat.south);
    });

    test('a claim picks the discarded tile off the river', () {
      final river = riverTilesFromEvents([
        Discarded(Seat.east, Tile.man1),
        ClaimMade(Seat.south, ClaimPung(Tile.man1)),
        Discarded(Seat.south, Tile.pin5),
      ]);
      expect(river.length, 1);
      expect(river.last.tile, Tile.pin5);
      expect(river.last.discarder, Seat.south);
    });

    test('a deal-in hu removes the winning tile; a self-draw hu does not', () {
      final afterDealIn = riverTilesFromEvents([
        Discarded(Seat.east, Tile.fa),
        HuDeclared(Seat.south, WinType.dealIn, Seat.east),
      ]);
      expect(afterDealIn, isEmpty);

      final afterSelfDraw = riverTilesFromEvents([
        Discarded(Seat.east, Tile.fa),
        HuDeclared(Seat.east, WinType.selfDraw, null),
      ]);
      expect(afterSelfDraw.length, 1);
      expect(afterSelfDraw.last.tile, Tile.fa);
    });
  });

  group('extractDealer', () {
    test('returns the dealer seat from the latest HandStarted event', () {
      final state = GameState(
        pendingView: null,
        events: [HandStarted(Seat.east, 0), HandStarted(Seat.west, 1)],
        phase: GamePhase.waiting,
      );
      expect(extractDealer(state), Seat.west);
    });

    test('defaults to east when no HandStarted event exists', () {
      final state = GameState(
        pendingView: null,
        events: const [TurnStarted(Seat.south)],
        phase: GamePhase.waiting,
      );
      expect(extractDealer(state), Seat.east);
    });
  });

  group('deriveDisplayView', () {
    View baseView({
      List<Tile> concealed = const [
        Tile.man1,
        Tile.man2,
        Tile.pin5,
        Tile.sou9,
      ],
      Map<Seat, List<Meld>> allMelds = const {},
    }) =>
        View(
          seat: Seat.east,
          concealed: concealed,
          melds: const [],
          flowers: const [],
          discards: const {
            Seat.east: [],
            Seat.south: [],
            Seat.west: [],
            Seat.north: [],
          },
          allMelds: allMelds,
          wallRemaining: 55,
          currentTurn: Seat.east,
          lastDrawnTile: Tile.pin5,
          isMyTurn: true,
        );

    test('own discard of the drawn tile removes it from the hand', () {
      final view = deriveDisplayView(
        baseView(),
        const [Discarded(Seat.east, Tile.pin5), TurnStarted(Seat.south)],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.man2, Tile.sou9]);
      expect(view.lastDrawnTile, isNull);
      expect(view.lastDiscard, Tile.pin5);
      expect(view.discarder, Seat.east);
      expect(view.discards[Seat.east], [Tile.pin5]);
      expect(view.currentTurn, Seat.south);
      expect(view.isMyTurn, isFalse);
      expect(view.wallRemaining, 55);
    });

    test('own discard clears the drawn-tile marker and fills the pile', () {
      final view = deriveDisplayView(
        baseView(),
        const [Discarded(Seat.east, Tile.man1)],
        mySeat: Seat.east,
      ).view;
      // The session consumes the drawn tile on any discard — the previously
      // drawn pin5 returns to the sorted line with no marker.
      expect(view.concealed, [Tile.man2, Tile.pin5, Tile.sou9]);
      expect(view.lastDrawnTile, isNull);
      expect(view.discards[Seat.east], [Tile.man1]);
      expect(view.lastDiscard, Tile.man1);
      expect(view.discarder, Seat.east);
    });

    test('a normal draw decrements the wall', () {
      final view = deriveDisplayView(
        baseView(),
        const [
          Discarded(Seat.east, Tile.pin5),
          TurnStarted(Seat.south),
          Drawn(Seat.south),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.wallRemaining, 54);
    });

    test('a draw at an exhausted wall does not go negative', () {
      final view = deriveDisplayView(
        baseView(),
        const [Drawn(Seat.south)],
        mySeat: Seat.east,
      ).view;
      expect(view.wallRemaining, 54);
      final exhausted = deriveDisplayView(
        View(
          seat: Seat.east,
          concealed: const [],
          melds: const [],
          flowers: const [],
          discards: const {},
          allMelds: const {},
          wallRemaining: 0,
          currentTurn: Seat.south,
        ),
        const [Drawn(Seat.south)],
        mySeat: Seat.east,
      ).view;
      expect(exhausted.wallRemaining, 0);
    });

    test('a kong replacement draw does not decrement the wall', () {
      // South already holds an exposed pung of pin5 (visible before the
      // captured view) and declares an added kong on it.
      final view = deriveDisplayView(
        baseView(allMelds: {
          Seat.south: [Meld.pung(Tile.pin5)],
        }),
        const [
          KongDeclared(Seat.south, Tile.pin5, KongVariant.added),
          Drawn(Seat.south),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.wallRemaining, 55);
      expect(
        view.allMelds[Seat.south],
        [Meld.kong(Tile.pin5, KongVariant.added)],
      );
    });

    test('flower replacement moves the flower to the flowers row', () {
      final view = deriveDisplayView(
        baseView(
          concealed: const [Tile.man1, Tile.spring, Tile.pin5, Tile.sou9],
        ),
        const [FlowerDrawn(Seat.east, Tile.spring), Drawn(Seat.east)],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.pin5, Tile.sou9]);
      expect(view.flowers, [Tile.spring]);
      // The flower swap itself draws from the dead wall (no event, no wall
      // change); the trailing Drawn is a normal live draw.
      expect(view.wallRemaining, 54);
    });

    test('opponent discards accumulate in their river pile', () {
      final view = deriveDisplayView(
        baseView(),
        const [Discarded(Seat.west, Tile.pin5)],
        mySeat: Seat.east,
      ).view;
      expect(view.discards[Seat.west], [Tile.pin5]);
      expect(view.lastDiscard, Tile.pin5);
      expect(view.discarder, Seat.west);
    });

    test('own pung claim removes both hand copies', () {
      final view = deriveDisplayView(
        baseView(
          concealed: const [Tile.man1, Tile.pin5, Tile.pin5, Tile.sou9],
        ),
        const [
          Discarded(Seat.north, Tile.pin5),
          ClaimMade(Seat.east, ClaimPung(Tile.pin5)),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.sou9]);
      expect(view.melds, [Meld.pung(Tile.pin5)]);
      // The claimed tile left the discarder's river pile.
      expect(view.discards[Seat.north], isEmpty);
    });

    test('own chow claim removes the two non-claimed tiles', () {
      final view = deriveDisplayView(
        baseView(
          concealed: const [
            Tile.man1,
            Tile.man2,
            Tile.pin4,
            Tile.pin6,
            Tile.sou9,
          ],
        ),
        [
          Discarded(Seat.south, Tile.pin5),
          ClaimMade(
              Seat.east,
              ClaimChow(Tile.pin5, [
                Tile.pin4,
                Tile.pin5,
                Tile.pin6,
              ])),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.man2, Tile.sou9]);
      expect(view.melds, [
        Meld.chow([Tile.pin4, Tile.pin5, Tile.pin6])
      ]);
    });

    test(
        'own kong claim removes all three copies; paired KongDeclared '
        'is a no-op', () {
      final view = deriveDisplayView(
        baseView(
          concealed: const [
            Tile.man1,
            Tile.pin5,
            Tile.pin5,
            Tile.pin5,
            Tile.sou9,
          ],
        ),
        const [
          Discarded(Seat.south, Tile.pin5),
          ClaimMade(Seat.east, ClaimKong(Tile.pin5)),
          KongDeclared(Seat.east, Tile.pin5, KongVariant.melded),
          Drawn(Seat.east),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.sou9]);
      expect(view.melds, [Meld.kong(Tile.pin5, KongVariant.melded)]);
      // The replacement draw came from the dead wall.
      expect(view.wallRemaining, 55);
    });

    test('opponent claims update allMelds without touching the hand', () {
      final view = deriveDisplayView(
        baseView(),
        const [
          Discarded(Seat.west, Tile.pin5),
          ClaimMade(Seat.south, ClaimPung(Tile.pin5)),
          KongDeclared(Seat.north, Tile.man1, KongVariant.concealed),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.man2, Tile.pin5, Tile.sou9]);
      expect(view.melds, isEmpty);
      expect(view.allMelds[Seat.south], [Meld.pung(Tile.pin5)]);
      expect(
        view.allMelds[Seat.north],
        [Meld.kong(Tile.man1, KongVariant.concealed)],
      );
    });

    test('opponent added kong promotes their pung meld', () {
      final view = deriveDisplayView(
        baseView(),
        const [
          Discarded(Seat.east, Tile.pin5),
          ClaimMade(Seat.south, ClaimPung(Tile.pin5)),
          KongDeclared(Seat.south, Tile.pin5, KongVariant.added),
        ],
        mySeat: Seat.east,
      ).view;
      expect(
        view.allMelds[Seat.south],
        [Meld.kong(Tile.pin5, KongVariant.added)],
      );
    });

    test(
        'own added kong promotes the own pung meld; replacement is a '
        'dead-wall draw', () {
      final view = deriveDisplayView(
        View(
          seat: Seat.east,
          concealed: const [Tile.man1, Tile.man2, Tile.pin5],
          melds: [Meld.pung(Tile.pin5)],
          flowers: const [],
          discards: const {
            Seat.east: [],
            Seat.south: [],
            Seat.west: [],
            Seat.north: [],
          },
          allMelds: const {},
          wallRemaining: 55,
          currentTurn: Seat.east,
          lastDrawnTile: Tile.pin5,
          isMyTurn: true,
        ),
        const [
          KongDeclared(Seat.east, Tile.pin5, KongVariant.added),
          Drawn(Seat.east),
        ],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.man1, Tile.man2]);
      expect(view.melds, [Meld.kong(Tile.pin5, KongVariant.added)]);
      expect(view.wallRemaining, 55);
    });

    test('own concealed kong moves all four copies into the melds row', () {
      final view = deriveDisplayView(
        baseView(
          concealed: const [
            Tile.man1,
            Tile.man1,
            Tile.man1,
            Tile.man1,
            Tile.sou9,
          ],
        ),
        const [KongDeclared(Seat.east, Tile.man1, KongVariant.concealed)],
        mySeat: Seat.east,
      ).view;
      expect(view.concealed, [Tile.sou9]);
      expect(view.melds, [Meld.kong(Tile.man1, KongVariant.concealed)]);
    });

    test('events delivered one push at a time keep the kong pairing', () {
      // Controllers push one event per snapshot, so the runtime never feeds
      // ClaimMade+KongDeclared+Drawn as a single batch.
      var derived = deriveDisplayView(
        baseView(
          concealed: const [
            Tile.man1,
            Tile.pin5,
            Tile.pin5,
            Tile.pin5,
            Tile.sou9,
          ],
        ),
        const [Discarded(Seat.south, Tile.pin5)],
        mySeat: Seat.east,
      );
      derived = deriveDisplayView(
        derived.view,
        const [ClaimMade(Seat.east, ClaimKong(Tile.pin5))],
        mySeat: Seat.east,
        afterKong: derived.afterKong,
      );
      derived = deriveDisplayView(
        derived.view,
        const [KongDeclared(Seat.east, Tile.pin5, KongVariant.melded)],
        mySeat: Seat.east,
        afterKong: derived.afterKong,
      );
      expect(derived.afterKong, isTrue,
          reason: 'the kong replacement Drawn follows in the next push');
      derived = deriveDisplayView(
        derived.view,
        const [Drawn(Seat.east)],
        mySeat: Seat.east,
        afterKong: derived.afterKong,
      );
      expect(derived.view.concealed, [Tile.man1, Tile.sou9]);
      expect(derived.view.melds, [Meld.kong(Tile.pin5, KongVariant.melded)]);
      expect(derived.view.wallRemaining, 55,
          reason: 'the replacement draw came from the dead wall');
      expect(derived.afterKong, isFalse);
    });
  });
}
