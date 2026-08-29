import 'dart:async';
import 'dart:io';

import 'package:mahjong_app/client_game_controller.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('ClientGameController', () {
    test('loopback: connected controller plays a full hand to ended', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);
      addTearDown(host.close);

      final clientTransport = ClientTransport();
      await clientTransport.connect('127.0.0.1', host.port);
      addTearDown(clientTransport.close);

      final connection =
          await host.onConnection.first.timeout(const Duration(seconds: 5));
      host.assignSeat(Seat.south, connection);

      final game = HostedGame(
        seats: {
          Seat.east: BotSeat(1),
          Seat.south: const RemoteHumanSeat(),
          Seat.west: BotSeat(3),
          Seat.north: BotSeat(4),
        },
        hostServer: host,
      );

      final resultFuture = game.runHand(
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      final controller = ClientGameController(transport: clientTransport);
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
            const Duration(seconds: 60),
            onTimeout: () => throw TimeoutException('Game did not complete'),
          );

      final hostResult = await resultFuture.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException('Host did not finish'),
      );

      expect(
        result.winType,
        anyOf(
          equals(WinType.selfDraw),
          equals(WinType.dealIn),
          equals(WinType.draw),
        ),
      );
      expect(result.winType, hostResult.winType);

      expect(states, isNotEmpty);
      expect(states.last.phase, GamePhase.ended);
      expect(states.last.result, isNotNull);
      expect(states.last.result!.winType, result.winType);

      expect(controller.mySeat, Seat.south);
    });

    test('own discard event arrives before the next request state',
        timeout: const Timeout(Duration(seconds: 60)), () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);
      addTearDown(host.close);

      final clientTransport = ClientTransport();
      await clientTransport.connect('127.0.0.1', host.port);
      addTearDown(clientTransport.close);

      final connection =
          await host.onConnection.first.timeout(const Duration(seconds: 5));
      host.assignSeat(Seat.south, connection);

      final game = HostedGame(
        seats: {
          Seat.east: BotSeat(1),
          Seat.south: const RemoteHumanSeat(),
          Seat.west: BotSeat(3),
          Seat.north: BotSeat(4),
        },
        hostServer: host,
      );
      unawaited(game
          .runHand(
            dealerSeat: Seat.east,
            lianZhuangTai: 0,
            seed: 42,
          )
          .then((_) {})
          .catchError((Object e) {}, test: (Object e) => e is StateError));

      final controller = ClientGameController(transport: clientTransport);
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      unawaited(controller
          .start()
          .then((_) {})
          .catchError((Object e) {}, test: (Object e) => e is StateError));

      // Wait for the client's first turn (no auto-responder — we submit
      // exactly one discard ourselves).
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (!states.any((s) => s.phase == GamePhase.myTurn) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final myTurnIdx = states.indexWhere((s) => s.phase == GamePhase.myTurn);
      if (myTurnIdx == -1) {
        fail('client never reached myTurn within 10s; '
            'states received: ${states.length}');
      }
      final tile = states[myTurnIdx].pendingView!.concealed.first;

      controller.submitAction(Discard(tile));

      // Network round-trip + host-side bot turns may take a moment; the
      // Discarded(seat: ours) GameEventMessage must surface in a pushed
      // state before the host asks us to act again.
      final deadline2 = DateTime.now().add(const Duration(seconds: 5));
      var discardIdx = -1;
      while (DateTime.now().isBefore(deadline2)) {
        discardIdx = states.indexWhere(
          (s) => s.events.any((e) =>
              e is Discarded && e.seat == controller.mySeat && e.tile == tile),
          myTurnIdx + 1,
        );
        if (discardIdx != -1) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(discardIdx, greaterThan(myTurnIdx),
          reason: 'own discard must be broadcast back to us immediately, '
              'not held until the next pending view');

      final discardState = states[discardIdx];
      expect(discardState.phase, GamePhase.waiting);
      expect(discardState.pendingView, isNull);

      // No new request state between the discard and its broadcast.
      final inBetween = states.sublist(myTurnIdx + 1, discardIdx);
      expect(
        inBetween.any((s) =>
            s.phase == GamePhase.myTurn || s.phase == GamePhase.claimWindow),
        isFalse,
      );

      await controller.dispose();
    });

    test('host disconnect mid-game -> friendly ended state, no throw',
        () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);
      // No addTearDown(host.close) — the test body closes it explicitly.

      final clientTransport = ClientTransport();
      await clientTransport.connect('127.0.0.1', host.port);
      addTearDown(clientTransport.close);

      final connection =
          await host.onConnection.first.timeout(const Duration(seconds: 5));
      host.assignSeat(Seat.south, connection);

      final controller = ClientGameController(transport: clientTransport);
      addTearDown(controller.dispose);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);
      addTearDown(sub.cancel);

      final startFuture = controller.start();

      // Close the host — this will cause the client's transport stream to
      // close, which triggers _onDisconnect in the controller. Use
      // unawaited + catchError to avoid the error from the closing
      // connection being reported as unhandled before expectLater runs.
      unawaited(host.close().catchError((_) {}));

      await expectLater(
        startFuture,
        throwsA(isA<StateError>()),
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException('start() did not terminate'),
      );

      expect(states, isNotEmpty);
      expect(states.last.phase, GamePhase.ended);
      expect(
        states.last.statusMessage,
        anyOf(
          contains('Connection closed'),
          contains('Connection to host lost'),
        ),
      );
    });

    test('dispose mid-hand does not leak an unhandled exception',
        timeout: const Timeout(Duration(seconds: 60)), () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);
      addTearDown(host.close);

      final clientTransport = ClientTransport();
      await clientTransport.connect('127.0.0.1', host.port);

      final connection =
          await host.onConnection.first.timeout(const Duration(seconds: 5));
      host.assignSeat(Seat.south, connection);

      final game = HostedGame(
        seats: {
          Seat.east: BotSeat(1),
          Seat.south: const RemoteHumanSeat(),
          Seat.west: BotSeat(3),
          Seat.north: BotSeat(4),
        },
        hostServer: host,
      );

      final resultFuture = game.runHand(
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      final controller = ClientGameController(transport: clientTransport);

      final states = <GameState>[];
      final sub = controller.stateStream.listen(states.add);

      controller.start();

      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(states, isNotEmpty);

      await controller.dispose();
      await sub.cancel();

      // Give the host time to detect the connection close and substitute a bot.
      await Future<void>.delayed(const Duration(milliseconds: 500));

      // The host should complete via bot substitution.
      final result = await resultFuture.timeout(
        const Duration(seconds: 30),
        onTimeout: () =>
            throw TimeoutException('Host did not finish after client dispose'),
      );
      expect(
        result.winType,
        anyOf(
          equals(WinType.selfDraw),
          equals(WinType.dealIn),
          equals(WinType.draw),
        ),
      );
    });
  });
}

void _autoRespond(
  ClientGameController controller,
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
