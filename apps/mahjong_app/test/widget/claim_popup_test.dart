import 'dart:async';

import 'package:flutter/material.dart' hide Action, View;
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/action.dart' as engine;
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_app/ui/claim_popup.dart';
import 'package:mahjong_app/ui/game_view.dart';
import 'package:mahjong_app/ui/tile_image.dart';

/// Finds every rendered [TileImage] for [tile].
Finder tileImage(Tile tile) =>
    find.byWidgetPredicate((w) => w is TileImage && w.tile == tile);

View _claimView({
  bool canHu = false,
  Seat seat = Seat.east,
}) {
  return View(
    seat: seat,
    concealed: const [Tile.man1, Tile.man2, Tile.man3],
    melds: [],
    flowers: [],
    discards: {},
    allMelds: {},
    wallRemaining: 60,
    currentTurn: Seat.south,
    isMyTurn: false,
    lastDiscard: Tile.pin5,
    discarder: Seat.north,
    isClaimWindow: true,
    claims: ClaimOptions(
      canChow: true,
      chowMelds: [
        [Tile.pin4, Tile.pin5, Tile.pin6],
        [Tile.pin5, Tile.pin6, Tile.pin7],
      ],
      canPung: true,
      canKong: true,
      canHu: canHu,
    ),
  );
}

class _FakeGameController extends GameController {
  final StreamController<GameState> _stateController =
      StreamController<GameState>.broadcast();
  final List<engine.Action> submittedActions = [];

  /// When true, [submitAction] throws `StateError` (simulating a superseded
  /// action) without recording it.
  bool throwOnSubmit = false;

  void pushState(GameState state) => _stateController.add(state);

  @override
  Seat get mySeat => Seat.east;

  @override
  Stream<GameState> get stateStream => _stateController.stream;

  @override
  void submitAction(engine.Action action) {
    if (throwOnSubmit) throw StateError('action superseded');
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

void main() {
  group('ClaimPopup', () {
    late ClaimOptions claims;

    setUp(() {
      claims = ClaimOptions(
        canChow: true,
        chowMelds: [
          [Tile.pin4, Tile.pin5, Tile.pin6],
          [Tile.pin5, Tile.pin6, Tile.pin7],
        ],
        canPung: true,
        canKong: true,
        canHu: false,
      );
    });

    testWidgets('renders option rows, no letter prefixes', (tester) async {
      var actions = <engine.Action>[];
      await tester.pumpWidget(MaterialApp(
        home: ClaimPopup(
          claims: claims,
          tile: Tile.pin5,
          settings: AppSettings(),
          onAction: actions.add,
        ),
      ));

      expect(find.text('Pung'), findsOneWidget);
      expect(find.text('Kong'), findsOneWidget);
      expect(find.text('Chow'), findsNWidgets(2));
      expect(find.text('Hu'), findsNothing);
      expect(find.text('Skip'), findsOneWidget);
      // No letter prefixes (regression from the CLI menu style).
      expect(find.text('P'), findsNothing);
      expect(find.text('K'), findsNothing);
      expect(find.text('C0'), findsNothing);
      // Each row shows its combination: pung 3 copies, kong 4 copies of
      // the claimed tile; each chow its 3 meld tiles (the actual tile
      // renders big right above the popup in the game screen).
      final pungRow =
          find.ancestor(of: find.text('Pung'), matching: find.byType(Wrap));
      expect(pungRow, findsOneWidget);
      expect(find.descendant(of: pungRow, matching: tileImage(Tile.pin5)),
          findsNWidgets(3));
      final kongRow =
          find.ancestor(of: find.text('Kong'), matching: find.byType(Wrap));
      expect(kongRow, findsOneWidget);
      expect(find.descendant(of: kongRow, matching: tileImage(Tile.pin5)),
          findsNWidgets(4));
      final chowRows =
          find.ancestor(of: find.text('Chow'), matching: find.byType(Wrap));
      expect(chowRows, findsNWidgets(2));
      expect(find.descendant(of: chowRows, matching: tileImage(Tile.pin4)),
          findsOneWidget);
      expect(find.descendant(of: chowRows, matching: tileImage(Tile.pin7)),
          findsOneWidget);
      expect(find.descendant(of: chowRows, matching: tileImage(Tile.pin5)),
          findsNWidgets(2), reason: 'pin5 sits in both chow melds');
      expect(actions, isEmpty);
    });

    testWidgets('Hu row appears when canHu', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ClaimPopup(
          claims: _claimView(canHu: true).claims!,
          tile: Tile.pin5,
          settings: AppSettings(),
          onAction: (_) {},
        ),
      ));

      expect(find.text('Hu'), findsOneWidget);
      expect(find.byIcon(Icons.emoji_events), findsOneWidget);
      final huRow =
          find.ancestor(of: find.text('Hu'), matching: find.byType(Wrap));
      expect(huRow, findsOneWidget);
      expect(find.descendant(of: huRow, matching: tileImage(Tile.pin5)),
          findsOneWidget,
          reason: 'the Hu row shows the winning tile');
    });

    testWidgets('chinese mode shows characters only', (tester) async {
      final zhSettings = AppSettings()..setLanguage(AppLanguage.zh);
      await tester.pumpWidget(MaterialApp(
        home: ClaimPopup(
          claims: _claimView(canHu: true).claims!,
          tile: Tile.pin5,
          settings: zhSettings,
          onAction: (_) {},
        ),
      ));

      expect(find.text('胡'), findsOneWidget);
      expect(find.text('碰'), findsOneWidget);
      expect(find.text('槓'), findsOneWidget);
      expect(find.text('吃'), findsNWidgets(2));
      expect(find.text('過'), findsOneWidget);
      expect(find.text('Pung'), findsNothing);
      expect(find.text('Skip'), findsNothing);
    });

    testWidgets('tapping rows reports the corresponding actions',
        (tester) async {
      final actions = <engine.Action>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ClaimPopup(
            claims: claims,
            tile: Tile.pin5,
            settings: AppSettings(),
            onAction: actions.add,
          ),
        ),
      ));

      // ClaimPopup is a stateless presenter — it does not dismiss itself
      // on selection; dismissal is the parent's responsibility (GameView
      // removes the overlay in _onClaimAction). Each row stays tappable.
      await tester.tap(find.text('Pung'));
      await tester.pump();
      await tester.tap(find.text('Chow').first);
      await tester.pump();
      await tester.tap(find.text('Kong'));
      await tester.pump();
      await tester.tap(find.text('Skip'));
      await tester.pump();

      expect(actions.length, 4);
      expect(actions[0], isA<engine.ClaimPung>());
      expect((actions[0] as engine.ClaimPung).tile, Tile.pin5);
      expect(actions[1], isA<engine.ClaimChow>());
      expect((actions[1] as engine.ClaimChow).meld,
          [Tile.pin4, Tile.pin5, Tile.pin6]);
      expect(actions[2], isA<engine.ClaimKong>());
      expect(actions.last, isA<engine.Pass>());
    });
  });

  group('GameView claim popup', () {
    testWidgets('claim window shows the popup below the tile; choice submits',
        (tester) async {
      final fakeController = _FakeGameController();

      await tester.pumpWidget(MaterialApp(
        home: GameView(
          controller: fakeController,
          settings: AppSettings(),
        ),
      ));

      fakeController.pushState(GameState(
        pendingView: _claimView(),
        events: [
          const HandStarted(Seat.east, 0),
          const TurnStarted(Seat.north),
          const Drawn(Seat.north),
          const Discarded(Seat.north, Tile.pin5),
        ],
        phase: GamePhase.claimWindow,
      ));
      await tester.pump();
      // Second pump: the popup is inserted in a post-frame callback (its
      // LayerLink target must be built first), then rendered in the next.
      await tester.pump();

      // The big discard + the anchored popup are both present.
      // NOTE: showGeneralDialog creates a modal barrier — the rest of the
      // screen is visible but not tappable during the claim window.
      expect(find.byKey(const ValueKey('center-p5')), findsOneWidget);
      expect(find.text('Pung'), findsOneWidget);

      await tester.tap(find.text('Pung'));
      await tester.pump();

      expect(fakeController.submittedActions.length, 1);
      expect(fakeController.submittedActions.first, isA<engine.ClaimPung>());

      // The popup closed with the choice (before the session's next push).
      expect(find.text('Pung'), findsNothing);
    });

    testWidgets('superseded submit closes the popup without recording',
        (tester) async {
      final fakeController = _FakeGameController()..throwOnSubmit = true;

      await tester.pumpWidget(MaterialApp(
        home: GameView(
          controller: fakeController,
          settings: AppSettings(),
        ),
      ));

      fakeController.pushState(GameState(
        pendingView: _claimView(),
        events: [
          const HandStarted(Seat.east, 0),
          const TurnStarted(Seat.north),
          const Drawn(Seat.north),
          const Discarded(Seat.north, Tile.pin5),
        ],
        phase: GamePhase.claimWindow,
      ));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Pung'));
      await tester.pump();

      // The submit threw StateError (superseded) — nothing recorded, the
      // popup closed, and the next state push re-opens it if the claim
      // window is still active.
      expect(fakeController.submittedActions, isEmpty);
      expect(find.text('Pung'), findsNothing);

      fakeController.pushState(GameState(
        pendingView: _claimView(),
        events: [
          const HandStarted(Seat.east, 0),
          const TurnStarted(Seat.north),
          const Drawn(Seat.north),
          const Discarded(Seat.north, Tile.pin5),
        ],
        phase: GamePhase.claimWindow,
      ));
      await tester.pump();
      await tester.pump();
      expect(find.text('Pung'), findsOneWidget,
          reason: 'the popup re-opens for the still-active claim window');
    });

    testWidgets('popup is compact and centered below the big tile',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeController = _FakeGameController();

      await tester.pumpWidget(MaterialApp(
        home: GameView(
          controller: fakeController,
          settings: AppSettings(),
        ),
      ));

      fakeController.pushState(GameState(
        pendingView: _claimView(),
        events: [
          const HandStarted(Seat.east, 0),
          const TurnStarted(Seat.north),
          const Drawn(Seat.north),
          const Discarded(Seat.north, Tile.pin5),
        ],
        phase: GamePhase.claimWindow,
      ));
      await tester.pump();
      await tester.pump();

      // Regression: the overlay forces full-screen tight constraints on
      // its entries — the popup must stay a compact 240px card centered
      // below the big tile, not stretched over the screen.
      final popupRect = tester.getRect(find.byType(ClaimPopup));
      expect(popupRect.width, 240);
      final anchorRect = tester.getRect(find.byKey(const ValueKey('river-0')));
      expect(popupRect.top, moreOrLessEquals(anchorRect.bottom + 6, epsilon: 2));
      expect(popupRect.center.dx,
          moreOrLessEquals(anchorRect.center.dx, epsilon: 2));
    });

    testWidgets('popup disappears when the claim window ends',
        (tester) async {
      final fakeController = _FakeGameController();

      await tester.pumpWidget(MaterialApp(
        home: GameView(
          controller: fakeController,
          settings: AppSettings(),
        ),
      ));

      // First show the popup in the claim window.
      fakeController.pushState(GameState(
        pendingView: _claimView(),
        events: [
          const HandStarted(Seat.east, 0),
          const TurnStarted(Seat.north),
          const Drawn(Seat.north),
          const Discarded(Seat.north, Tile.pin5),
        ],
        phase: GamePhase.claimWindow,
      ));
      await tester.pump();
      await tester.pump(); // post-frame callback inserts the overlay
      expect(find.text('Pung'), findsOneWidget);

      // Then the window ends (someone claimed) — the popup must be removed.
      fakeController.pushState(GameState(
        pendingView: _claimView(),
        events: [
          const HandStarted(Seat.east, 0),
          const TurnStarted(Seat.north),
          const Drawn(Seat.north),
          const Discarded(Seat.north, Tile.pin5),
          const ClaimMade(Seat.east, engine.ClaimPung(Tile.pin5)),
        ],
        phase: GamePhase.waiting,
      ));
      await tester.pump();
      // Second pump: the stream event is delivered between frames, so the
      // overlay removal rebuilds in this frame.
      await tester.pump();

      expect(find.text('Pung'), findsNothing);
    });
  });
}