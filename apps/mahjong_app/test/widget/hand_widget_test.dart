import 'dart:async';

import 'package:flutter/material.dart' hide View, Action;
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/action.dart' as engine;
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_app/ui/hand_widget.dart';
import 'package:mahjong_app/ui/game_view.dart';
import 'package:mahjong_app/ui/tile_image.dart';

/// Finds every rendered [TileImage] for [tile] — robust against the same
/// tile kind appearing multiple times (hand copies, melds, discards).
Finder tileImage(Tile tile) =>
    find.byWidgetPredicate((w) => w is TileImage && w.tile == tile);

void main() {
  group('HandWidget', () {
    testWidgets('tap selects tile, tap again calls onTileTap with discard',
        (tester) async {
      final taps = <Tile>[];
      Tile? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return HandWidget(
                  concealed: [Tile.man1, Tile.man2, Tile.man3],
                  selectedTile: selected,
                  enabled: true,
                  onTileTap: (tile) {
                    taps.add(tile);
                    setState(() {
                      if (selected == tile) {
                        selected = null;
                      } else {
                        selected = tile;
                      }
                    });
                  },
                );
              },
            ),
          ),
        ),
      );

      expect(tileImage(Tile.man1), findsOneWidget);

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();
      expect(taps, [Tile.man1]);
      expect(selected, Tile.man1);

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();
      expect(taps, [Tile.man1, Tile.man1]);
      expect(selected, isNull);
    });

    testWidgets('tapping a different tile switches selection', (tester) async {
      final taps = <Tile>[];
      Tile? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return HandWidget(
                  concealed: [Tile.man1, Tile.man2],
                  selectedTile: selected,
                  enabled: true,
                  onTileTap: (tile) {
                    taps.add(tile);
                    setState(() => selected = tile);
                  },
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();
      expect(selected, Tile.man1);

      await tester.tap(tileImage(Tile.man2));
      await tester.pump();
      expect(taps, [Tile.man1, Tile.man2]);
      expect(selected, Tile.man2);
    });

    testWidgets('duplicate tile kinds do not collide', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HandWidget(
              concealed: [Tile.man1, Tile.man1, Tile.man2],
              enabled: true,
              onTileTap: (_) {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tileImage(Tile.man1), findsNWidgets(2));
    });

    testWidgets(
        'hand is a single sorted line without suit labels; drawn tile last',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HandWidget(
              concealed: [Tile.man2, Tile.pin1, Tile.man1, Tile.sou3],
              drawnTile: Tile.sou3,
              enabled: false,
              onTileTap: (_) {},
            ),
          ),
        ),
      );

      // No suit-group labels in the single-line layout.
      expect(find.text('萬'), findsNothing);
      expect(find.text('筒'), findsNothing);

      // Sorted 萬→筒→條 with the drawn tile detached at the far right.
      final handTiles =
          tester.widgetList<HandTile>(find.byType(HandTile)).toList();
      expect(handTiles.map((h) => h.tile).toList(),
          [Tile.man1, Tile.man2, Tile.pin1, Tile.sou3]);
      expect(handTiles.last.isDrawn, isTrue);
      expect(handTiles.take(3).map((h) => h.isDrawn), everyElement(isFalse));
    });

    testWidgets('disabled widget does not respond to taps', (tester) async {
      final taps = <Tile>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HandWidget(
              concealed: [Tile.man1],
              enabled: false,
              onTileTap: taps.add,
            ),
          ),
        ),
      );

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();
      expect(taps, isEmpty);
    });

    testWidgets('drawn tile is highlighted and separated', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HandWidget(
              concealed: [Tile.man1, Tile.man2],
              drawnTile: Tile.man2,
              enabled: false,
              onTileTap: (_) {},
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('tile-drawn-m2')), findsOneWidget);
      expect(find.byKey(const ValueKey('tile-drawn-m1')), findsNothing);
    });
  });

  group('GameView waiting-phase discard visibility', () {
    testWidgets(
        'opponent discard piles update from events during the waiting phase',
        (tester) async {
      final fakeController = _FakeGameController();
      final view = _makeView(); // my seat east, hand m1/m2/m3, no discards

      await tester.pumpWidget(
        MaterialApp(
          home: GameView(
            controller: fakeController,
            settings: AppSettings(),
          ),
        ),
      );

      fakeController.pushState(GameState(
        pendingView: view,
        events: [],
        phase: GamePhase.myTurn,
      ));
      await tester.pump();

      // Right zone = the seat before us in turn order. With no pending
      // view anymore (waiting), a south-seat discard must still appear in
      // the corresponding pile — derived from events, not a stale view.
      final waitingState = GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
      ]);
      fakeController.pushState(waitingState);
      await tester.pump();

      // South zone renders to our left (_mySeat.next); the tile also shows
      // in the center and the top bar — 3 renders total.
      expect(tileImage(Tile.sou3), findsNWidgets(3),
          reason: 'pile + center + top bar must all show the fresh discard');
      expect(find.byKey(const ValueKey('center-s3')), findsOneWidget);
    });

    testWidgets('claimed-away discards leave the pile during the waiting phase',
        (tester) async {
      final fakeController = _FakeGameController();
      final view = _makeView();

      await tester.pumpWidget(
        MaterialApp(
          home: GameView(
            controller: fakeController,
            settings: AppSettings(),
          ),
        ),
      );

      fakeController.pushState(GameState(
        pendingView: view,
        events: [],
        phase: GamePhase.myTurn,
      ));
      await tester.pump();

      // South discards, west claims it — the pile must NOT keep the
      // claimed tile after the waiting-state replay.
      final waitingState = GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
        const ClaimMade(Seat.west, engine.ClaimPung(Tile.sou3)),
      ]);
      fakeController.pushState(waitingState);
      await tester.pump();

      // The claimed sou3 survives only as the center's last-discard image
      // plus the top-bar mini tile (opponent melds still render from views).
      expect(tileImage(Tile.sou3), findsNWidgets(2));
    });
  });

  group('GameView tap-to-discard', () {
    testWidgets('tap tile selects, tap again discards via submitAction',
        (tester) async {
      final fakeController = _FakeGameController();
      final view = _makeView();

      await tester.pumpWidget(
        MaterialApp(
          home: GameView(
            controller: fakeController,
            settings: AppSettings(),
          ),
        ),
      );

      fakeController.pushState(GameState(
        pendingView: view,
        events: [],
        phase: GamePhase.myTurn,
      ));
      await tester.pump();

      expect(tileImage(Tile.man1), findsOneWidget);

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();
      expect(find.textContaining('Tap m1 again to discard'), findsOneWidget);

      expect(fakeController.submittedActions, isEmpty);

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();

      expect(fakeController.submittedActions.length, 1);
      expect(fakeController.submittedActions.first, isA<engine.Discard>());
      expect((fakeController.submittedActions.first as engine.Discard).tile,
          Tile.man1);
    });
  });
}

View _makeView({
  List<Tile> concealed = const [Tile.man1, Tile.man2, Tile.man3],
  Seat seat = Seat.east,
  Seat currentTurn = Seat.east,
}) {
  return View(
    seat: seat,
    concealed: concealed,
    melds: [],
    flowers: [],
    discards: {},
    allMelds: {},
    wallRemaining: 60,
    currentTurn: currentTurn,
    isMyTurn: true,
  );
}

class _FakeGameController extends GameController {
  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<engine.Action> submittedActions = [];

  void pushState(GameState state) => _stateController.add(state);

  @override
  Seat get mySeat => Seat.east;

  @override
  Stream<GameState> get stateStream => _stateController.stream;

  @override
  void submitAction(engine.Action action) {
    submittedActions.add(action);
  }

  final Completer<HandResult> _handComplete = Completer<HandResult>();

  @override
  void continueToNextHand() {}

  @override
  Future<HandResult> start() => _handComplete.future;

  @override
  Future<void> dispose() async {
    await _stateController.close();
  }
}
