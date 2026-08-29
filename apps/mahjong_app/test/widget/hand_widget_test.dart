import 'dart:async';

import 'package:flutter/material.dart' hide View, Action;
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/action.dart' as engine;
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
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
