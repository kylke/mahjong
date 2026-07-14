import 'dart:async';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/local_game_controller.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('LocalGameController', () {
    test('hand completes, events flow, stream reaches ended', () async {
      final controller = LocalGameController(seed: 42);
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final autoResponder = Timer.periodic(
        const Duration(milliseconds: 20),
        (_) => _autoRespond(controller, states),
      );
      addTearDown(autoResponder.cancel);

      final result = await controller.start().timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw TimeoutException('Hand did not complete'),
          );

      expect(
        result.winType,
        anyOf(
          equals(WinType.selfDraw),
          equals(WinType.dealIn),
          equals(WinType.draw),
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(states, isNotEmpty);
      expect(states.last.phase, GamePhase.ended);
      expect(states.last.result, isNotNull);
      expect(states.last.result!.winType, result.winType);

      final endedEvents =
          states.expand((s) => s.events).whereType<HandEnded>().toList();
      expect(endedEvents, hasLength(1));
    });

    test('submitAction throws when no action is pending', () async {
      final controller = LocalGameController(seed: 42);
      addTearDown(controller.dispose);

      expect(
        () => controller.submitAction(const Pass()),
        throwsA(isA<StateError>()),
      );
    });

    test('myTurn state carries the pending view', () async {
      final controller = LocalGameController(seed: 42);
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final autoResponder = Timer.periodic(
        const Duration(milliseconds: 20),
        (_) => _autoRespond(controller, states),
      );
      addTearDown(autoResponder.cancel);

      await controller.start().timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw TimeoutException('Hand did not complete'),
          );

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
          final controller = LocalGameController(seed: 42);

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
  });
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
