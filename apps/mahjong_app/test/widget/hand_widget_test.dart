import 'dart:async';

import 'package:flutter/material.dart' hide View, Action;
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/action.dart' as engine;
import 'package:mahjong_engine/hand.dart';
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

    testWidgets('meld and flowers lines center when narrower than the viewport',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                child: HandWidget(
                  concealed: const [Tile.man1],
                  melds: [Meld.pung(Tile.sou5)],
                  flowers: [Tile.flowerTiles.first],
                  onTileTap: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      // The flowers line is centered: equal gaps on both sides of its
      // label + tile.
      final flowerLeft = tester.getTopLeft(find.text('花')).dx;
      final flowerRight =
          tester.getTopRight(tileImage(Tile.flowerTiles.first)).dx;
      expect(flowerLeft, greaterThan(0));
      // Matches _FlowersRow's per-flower trailing EdgeInsets.only(right: 2).
      const flowerTrailingPadding = 2.0;
      expect(400 - flowerRight - flowerTrailingPadding,
          moreOrLessEquals(flowerLeft, epsilon: 1));

      // The melds line is centered too: equal gaps around label + tiles
      // (a pung renders 3 copies — the group's right edge is the last one).
      final meldLeft = tester.getTopLeft(find.text('Melds')).dx;
      final meldRight = tester.getTopRight(tileImage(Tile.sou5).last).dx;
      expect(meldLeft, greaterThan(0));
      expect(400 - meldRight, moreOrLessEquals(meldLeft, epsilon: 1));
    });

    testWidgets('hand line centers when narrower than the viewport',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                child: HandWidget(
                  concealed: const [Tile.man1, Tile.man2],
                  onTileTap: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      // Two tiles centered in a 400px viewport: equal gaps on both sides.
      final left = tester.getTopLeft(tileImage(Tile.man1)).dx;
      final right = tester.getTopRight(tileImage(Tile.man2)).dx;
      expect(left, greaterThan(0));
      expect(400 - right, moreOrLessEquals(left, epsilon: 1));
    });

    testWidgets('hand line scrolls when it overflows the viewport',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                child: HandWidget(
                  concealed: Tile.allKinds.take(20).toList(),
                  onTileTap: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      // Overflowing content starts at the left edge (nothing to center).
      // Measured on the HandTile box — the TileImage inside carries a
      // small marker padding.
      final first = tester.getTopLeft(find.byType(HandTile).first);
      expect(first.dx, 0);

      await tester.drag(find.byType(HandWidget), const Offset(-200, 0));
      await tester.pump();
      expect(tester.getTopLeft(find.byType(HandTile).first).dx,
          lessThan(first.dx),
          reason: 'the line must scroll horizontally when it overflows');
    });
  });

  group('GameView waiting-phase discard visibility', () {
    testWidgets('a fresh discard appears on the river during the waiting phase',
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

      // With no pending view anymore (waiting), the freshly discarded tile
      // must appear on the river — derived from events, not a stale view.
      final waitingState = GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
      ]);
      fakeController.pushState(waitingState);
      await tester.pumpAndSettle();

      // One discard: it renders big on its river cell (river index 0) —
      // the top bar mirrors it. No small river tiles yet.
      expect(tileImage(Tile.sou3), findsNWidgets(2),
          reason: 'center + top bar must show the fresh discard');
      expect(find.byKey(const ValueKey('center-s3')), findsOneWidget);
      expect(find.byKey(const ValueKey('river-0')), findsOneWidget);
    });

    testWidgets(
        'claimed-away discards leave the river during the waiting phase',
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

      // South discards, west claims it — the claimed tile must leave the
      // river (the river-0 cell must stay empty after the replay).
      final waitingState = GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
        const ClaimMade(Seat.west, engine.ClaimPung(Tile.sou3)),
      ]);
      fakeController.pushState(waitingState);
      await tester.pumpAndSettle();

      // The claimed tile leaves the table entirely: no river cell, no
      // top-bar mention — nothing to claim anymore.
      expect(find.byKey(const ValueKey('river-0')), findsNothing);
      expect(tileImage(Tile.sou3), findsNothing);
    });

    testWidgets('river positions are stable when later discards arrive',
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

      // First discard: south's sou3 (big on its river cell, index 0).
      fakeController.pushState(GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
      ]));
      await tester.pumpAndSettle();

      // West discards too: sou3 shrinks to small on its river cell, and
      // west's pin8 becomes the newest big tile.
      fakeController.pushState(GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
        const TurnStarted(Seat.west),
        const Drawn(Seat.west),
        const Discarded(Seat.west, Tile.pin8),
      ]));
      await tester.pumpAndSettle();

      // The settled tile's position must not move when new discards arrive
      // (cells are assigned by discard order).
      expect(find.byKey(const ValueKey('river-0')), findsOneWidget);
      final settledPos =
          tester.getTopLeft(find.byKey(const ValueKey('river-0')));

      fakeController.pushState(GameState.waiting(events: [
        const HandStarted(Seat.east, 0),
        const TurnStarted(Seat.south),
        const Drawn(Seat.south),
        const Discarded(Seat.south, Tile.sou3),
        const TurnStarted(Seat.west),
        const Drawn(Seat.west),
        const Discarded(Seat.west, Tile.pin8),
        const TurnStarted(Seat.north),
        const Drawn(Seat.north),
        const Discarded(Seat.north, Tile.sou9),
      ]));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('river-0')), findsOneWidget);
      expect(
          tester.getTopLeft(find.byKey(const ValueKey('river-0'))), settledPos,
          reason: 'earlier river tiles must keep their cell when the pile '
              'grows');
      expect(find.byKey(const ValueKey('river-1')), findsOneWidget,
          reason: 'the second discard has settled to small size');
      expect(find.byKey(const ValueKey('center-s9')), findsOneWidget,
          reason: 'the newest discard renders big on its river cell');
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

      // Selecting a tile shows the hint but must not shift the hand —
      // the hint lives in the header row, outside the hand's width.
      final handBefore = tester.getTopLeft(find.byType(HandTile).first);

      await tester.tap(tileImage(Tile.man1));
      await tester.pump();
      expect(find.textContaining('Press again to discard'), findsOneWidget);
      expect(tester.getTopLeft(find.byType(HandTile).first), handBefore,
          reason: 'selecting a tile must not move the hand line');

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
