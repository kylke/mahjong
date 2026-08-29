import 'dart:async';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/local_game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('LocalGameController', () {
    test('hand completes, events flow, stream reaches ended', () async {
      final controller = LocalGameController(seed: 42, settings: AppSettings());
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final autoResponder = Timer.periodic(
        const Duration(milliseconds: 20),
        (_) => _autoRespond(controller, states),
      );
      addTearDown(autoResponder.cancel);

      // start() now runs a multi-hand loop. Start it in the background
      // and wait for the first hand to end.
      final startFuture = controller.start();

      // Wait for the ended state.
      await _waitForPhase(states, GamePhase.ended,
          timeout: const Duration(seconds: 30));

      final result = states.last.result!;
      expect(
        result.winType,
        anyOf(
          equals(WinType.selfDraw),
          equals(WinType.dealIn),
          equals(WinType.draw),
        ),
      );

      expect(states, isNotEmpty);
      expect(states.last.phase, GamePhase.ended);
      expect(states.last.result, isNotNull);
      expect(states.last.result!.winType, result.winType);

      final endedEvents =
          states.expand((s) => s.events).whereType<HandEnded>().toList();
      expect(endedEvents, hasLength(1));

      // Dispose to break the multi-hand loop.
      await controller.dispose();
      unawaited(startFuture.catchError(
        (_) => HandResult(
          winner: null,
          winType: WinType.draw,
          nextDealer: Seat.east,
          nextLianZhuangTai: 0,
        ),
      ));
    });

    test('submitAction throws when no action is pending', () async {
      final controller = LocalGameController(seed: 42, settings: AppSettings());
      addTearDown(controller.dispose);

      expect(
        () => controller.submitAction(const Pass()),
        throwsA(isA<StateError>()),
      );
    });

    test('myTurn state carries the pending view', () async {
      final controller = LocalGameController(seed: 42, settings: AppSettings());
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final autoResponder = Timer.periodic(
        const Duration(milliseconds: 20),
        (_) => _autoRespond(controller, states),
      );
      addTearDown(autoResponder.cancel);

      final startFuture = controller.start();

      // Wait for the ended state.
      await _waitForPhase(states, GamePhase.ended,
          timeout: const Duration(seconds: 30));

      final myTurnStates =
          states.where((s) => s.phase == GamePhase.myTurn).toList();
      expect(myTurnStates, isNotEmpty);
      for (final s in myTurnStates) {
        expect(s.pendingView, isNotNull);
        expect(s.pendingView!.isMyTurn, isTrue);
      }

      final claimStates =
          states.where((s) => s.phase == GamePhase.claimWindow).toList();
      for (final s in claimStates) {
        expect(s.pendingView, isNotNull);
        expect(s.pendingView!.isClaimWindow, isTrue);
      }

      await controller.dispose();
      unawaited(startFuture.catchError(
        (_) => HandResult(
          winner: null,
          winType: WinType.draw,
          nextDealer: Seat.east,
          nextLianZhuangTai: 0,
        ),
      ));
    });

    test('own discard is broadcast in the next waiting state immediately',
        () async {
      final controller = LocalGameController(seed: 42, settings: AppSettings());
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final startFuture = controller.start();
      unawaited(startFuture.catchError(
        (_) => HandResult(
          winner: null,
          winType: WinType.draw,
          nextDealer: Seat.east,
          nextLianZhuangTai: 0,
        ),
      ));

      await _waitForPhase(states, GamePhase.myTurn,
          timeout: const Duration(seconds: 30));
      final myTurnIdx = states.length - 1;
      final tile = states.last.pendingView!.concealed.first;

      controller.submitAction(Discard(tile));

      // The discard must surface in a waiting (pendingView == null) state
      // directly after the myTurn state — before the seat is asked to act
      // again. The UI renders the center tile and discard piles from these
      // events; a full round of bot activity must not be required first.
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      var discardIdx = -1;
      while (DateTime.now().isBefore(deadline)) {
        discardIdx = states.indexWhere(
          (s) => s.events.any((e) =>
              e is Discarded && e.seat == controller.mySeat && e.tile == tile),
          myTurnIdx + 1,
        );
        if (discardIdx != -1) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(discardIdx, greaterThan(myTurnIdx),
          reason: 'own Discarded event must appear in a pushed waiting state; '
              'states seen: ${states.length}');

      final discardState = states[discardIdx];
      expect(discardState.phase, GamePhase.waiting);
      expect(discardState.pendingView, isNull);
      expect(states[myTurnIdx].phase, GamePhase.myTurn);

      // No new request state between our discard and its broadcast — the
      // discard is not held back until the next pendingView arrives.
      final inBetween = states.sublist(myTurnIdx + 1, discardIdx);
      expect(
        inBetween.any((s) =>
            s.phase == GamePhase.myTurn || s.phase == GamePhase.claimWindow),
        isFalse,
      );

      await controller.dispose();
    });

    test('dispose mid-hand does not leak an unhandled exception', () async {
      // When dispose() fires completeError on the pending completer, the
      // error propagates through two paths:
      // 1. runHand -> start() -> startFuture (expected — aborts the hand)
      // 2. The completer's own future, if no handler is attached (the bug)
      // Path 2 creates an unhandled async exception. The fix attaches a
      // .catchError so path 2 is swallowed. This test verifies that the
      // zone catches at most 1 error (from path 1), not 2 (path 1 + path 2).
      final zoneErrors = <Object>[];
      Object? startError;

      await runZonedGuarded(
        () async {
          final controller =
              LocalGameController(seed: 42, settings: AppSettings());

          final states = <GameState>[];
          final sub = controller.stateStream.listen(states.add);

          final startFuture = controller.start();

          await Future<void>.delayed(const Duration(milliseconds: 100));

          expect(states, isNotEmpty);
          expect(
            states.last.phase,
            anyOf(equals(GamePhase.myTurn), equals(GamePhase.claimWindow)),
          );

          await controller.dispose();
          await sub.cancel();

          try {
            await startFuture;
          } catch (e) {
            startError = e;
          }
        },
        (error, stack) {
          zoneErrors.add(error);
        },
      );

      expect(startError, isA<StateError>(),
          reason: 'start() should throw StateError after dispose');
      expect(
        zoneErrors.length,
        lessThanOrEqualTo(1),
        reason: 'dispose() leaked an unhandled async exception from the '
            'completer (zone caught ${zoneErrors.length} errors: $zoneErrors)',
      );
    });

    test('multi-hand chaining: continueToNextHand starts next hand', () async {
      final controller = LocalGameController(seed: 42, settings: AppSettings());
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final autoResponder = Timer.periodic(
        const Duration(milliseconds: 20),
        (_) => _autoRespond(controller, states),
      );
      addTearDown(autoResponder.cancel);

      final startFuture = controller.start();

      // Wait for hand 1 to end.
      await _waitForPhase(states, GamePhase.ended,
          timeout: const Duration(seconds: 30));
      final hand1Result = states.last.result!;
      final hand1Number = states.last.handNumber;
      expect(hand1Number, 1);

      // Continue to hand 2.
      controller.continueToNextHand();

      // Wait for hand 2 to end.
      states.clear();
      await _waitForPhase(states, GamePhase.ended,
          timeout: const Duration(seconds: 30));
      final hand2Result = states.last.result!;
      final hand2Number = states.last.handNumber;
      expect(hand2Number, 2);

      // Different seeds should produce different results.
      expect(hand2Result, isNot(equals(hand1Result)),
          reason: 'different seed should produce a different result');

      // Dispose to break the loop.
      await controller.dispose();
      unawaited(startFuture.catchError(
        (_) => HandResult(
          winner: null,
          winType: WinType.draw,
          nextDealer: Seat.east,
          nextLianZhuangTai: 0,
        ),
      ));
    });
  });
}

Future<void> _waitForPhase(
  List<GameState> states,
  GamePhase phase, {
  required Duration timeout,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (states.isEmpty || states.last.phase != phase) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Did not reach $phase within $timeout. '
          'Last state: ${states.isNotEmpty ? states.last : "none"}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void _autoRespond(LocalGameController controller, List<GameState> states) {
  if (states.isEmpty) return;
  final state = states.last;
  if (state.phase != GamePhase.myTurn && state.phase != GamePhase.claimWindow) {
    return;
  }
  final view = state.pendingView;
  if (view == null) return;
  controller.submitAction(_decideAction(view));
}

Action _decideAction(View view) {
  if (view.isClaimWindow) {
    if (view.claims != null && view.claims!.canHu) {
      return const Hu();
    }
    return const Pass();
  }
  if (const HuDetector().isWinning(view.hand)) {
    return const Hu();
  }
  if (view.concealed.isEmpty) return const Pass();
  return Discard(view.concealed.first);
}
