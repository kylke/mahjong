import 'dart:async';
import 'dart:io';

import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/host_game_controller.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('HostGameController', () {
    test('loopback: host + 1 remote client plays a full hand to ended',
        () async {
      final controller = HostGameController(
        seed: 42,
        humanCount: 2,
        port: 0,
      );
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

      while (controller.hostPort == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      final client = ClientTransport();
      addTearDown(client.close);
      await client.connect('127.0.0.1', controller.hostPort);

      final clientSub = client.events.listen((event) {
        if (event is ViewEvent) {
          client.send(ActionMessage(_decideAction(event.view)));
        }
      });
      addTearDown(clientSub.cancel);

      final result = await startFuture.timeout(
        const Duration(seconds: 60),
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

      expect(controller.mySeat, Seat.east);
    });

    test('client disconnect mid-hand -> bot substitution, hand completes',
        () async {
      await runZonedGuarded(
        () async {
          final controller = HostGameController(
            seed: 42,
            humanCount: 2,
            port: 0,
          );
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

          while (controller.hostPort == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }

          final client = ClientTransport();
          addTearDown(client.close);
          await client.connect('127.0.0.1', controller.hostPort);

          final clientSub = client.events.listen((event) {
            if (event is ViewEvent) {
              client.send(ActionMessage(_decideAction(event.view)));
            }
          });
          addTearDown(clientSub.cancel);

          await Future<void>.delayed(const Duration(milliseconds: 300));

          await clientSub.cancel();
          await client.close();

          final result = await startFuture.timeout(
            const Duration(seconds: 60),
            onTimeout: () => throw TimeoutException(
              'Hand did not complete after client disconnect',
            ),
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

          expect(states.last.phase, GamePhase.ended);
        },
        (error, stack) {
          // Swallow SocketException from abrupt client disconnect — the
          // HostServer's write to a closed socket emits an unhandled async
          // error outside the test's error zone. Re-throw everything else
          // (including TestFailure from expect) so assertion failures
          // propagate to the test framework.
          if (error is! SocketException) {
            throw error;
          }
        },
      );
    });
  });
}

void _autoRespond(
  HostGameController controller,
  List<GameState> states,
) {
  if (states.isEmpty) return;
  final state = states.last;
  if (state.phase != GamePhase.myTurn && state.phase != GamePhase.claimWindow) {
    return;
  }
  final view = state.pendingView;
  if (view == null) return;
  try {
    controller.submitAction(_decideAction(view));
  } on StateError {
    // Action already submitted for this view; ignore until the next state.
  }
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
