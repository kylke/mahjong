import 'package:flutter/material.dart' hide Action, View;
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_app/ui/game_view.dart';
import 'package:mahjong_app/ui/hand_widget.dart';

import 'fake_game_controller.dart';
import 'test_finders.dart';

View _myTurnView() {
  return View(
    seat: Seat.east,
    concealed: const [Tile.man1, Tile.man2, Tile.pin5, Tile.sou9],
    melds: const [],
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
  );
}

void main() {
  testWidgets('discarded tile leaves the hand during the waiting stretch',
      (tester) async {
    final fakeController = FakeGameController();

    await tester.pumpWidget(MaterialApp(
      home: GameView(
        controller: fakeController,
        settings: AppSettings(),
      ),
    ));

    fakeController.pushState(GameState(
      pendingView: _myTurnView(),
      events: const [
        HandStarted(Seat.east, 0),
        TurnStarted(Seat.east),
        Drawn(Seat.east),
      ],
      phase: GamePhase.myTurn,
    ));
    await tester.pump();

    // The drawn pin5 renders detached at the end of the hand line.
    expect(
      find.descendant(
          of: find.byType(HandWidget), matching: tileImage(Tile.pin5)),
      findsOneWidget,
    );

    // Discard pin5; south pungs it and the turn moves on. While the bots
    // play (waiting phase, no new view), the hand must already be without
    // the discarded tile, south's pung meld visible, and the wall count
    // ticked down by west's draw.
    fakeController.pushState(GameState(
      pendingView: null,
      events: const [
        HandStarted(Seat.east, 0),
        TurnStarted(Seat.east),
        Drawn(Seat.east),
        Discarded(Seat.east, Tile.pin5),
        ClaimMade(Seat.south, ClaimPung(Tile.pin5)),
        TurnStarted(Seat.south),
        Discarded(Seat.south, Tile.man9),
        TurnStarted(Seat.west),
        Drawn(Seat.west),
      ],
      phase: GamePhase.waiting,
    ));
    await tester.pump();

    expect(
      find.descendant(
          of: find.byType(HandWidget), matching: tileImage(Tile.pin5)),
      findsNothing,
      reason: 'the discarded tile must leave the hand immediately',
    );
    // pin5 now lives only in south's exposed pung (3 copies).
    expect(tileImage(Tile.pin5), findsNWidgets(3));
    // West drew once after the captured view — the wall shows 54.
    expect(find.text('Wall: 54'), findsOneWidget);
  });

  testWidgets('after discarding another tile the hand stays current',
      (tester) async {
    final fakeController = FakeGameController();

    await tester.pumpWidget(MaterialApp(
      home: GameView(
        controller: fakeController,
        settings: AppSettings(),
      ),
    ));

    fakeController.pushState(GameState(
      pendingView: _myTurnView(),
      events: const [
        HandStarted(Seat.east, 0),
        TurnStarted(Seat.east),
        Drawn(Seat.east),
      ],
      phase: GamePhase.myTurn,
    ));
    await tester.pump();

    fakeController.pushState(GameState(
      pendingView: null,
      events: const [
        HandStarted(Seat.east, 0),
        TurnStarted(Seat.east),
        Drawn(Seat.east),
        Discarded(Seat.east, Tile.man1),
        TurnStarted(Seat.south),
        Drawn(Seat.south),
      ],
      phase: GamePhase.waiting,
    ));
    await tester.pump();

    expect(
      find.descendant(
          of: find.byType(HandWidget), matching: tileImage(Tile.man1)),
      findsNothing,
    );
    // The previously drawn pin5 is still in hand — now in the sorted line
    // with no drawn marker (the session consumes the marker on any discard).
    expect(
      find.descendant(
          of: find.byType(HandWidget), matching: tileImage(Tile.pin5)),
      findsOneWidget,
    );
    expect(find.text('Wall: 54'), findsOneWidget);
  });
}
