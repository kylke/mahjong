import 'dart:async';
import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('HostedGame — loopback (1 remote human + 3 bots)', () {
    test('hand terminates with valid result', () async {
      final harness = await _LoopbackHarness.create();
      addTearDown(harness.dispose);

      final game = HostedGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: const RemoteHumanSeat(),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      }, hostServer: harness.host);

      final result = await game
          .runHand(
            dealerSeat: Seat.east,
            lianZhuangTai: 0,
            seed: 42,
          )
          .timeout(const Duration(seconds: 30));

      expect(
          result.winType,
          anyOf(
            equals(WinType.selfDraw),
            equals(WinType.dealIn),
            equals(WinType.draw),
          ));
    });

    test('payments sum to zero and tai ≤ 10 when someone wins', () async {
      for (final seed in [42, 100, 999]) {
        final harness = await _LoopbackHarness.create();

        final game = HostedGame(seats: {
          Seat.east: BotSeat(seed + 1),
          Seat.south: const RemoteHumanSeat(),
          Seat.west: BotSeat(seed + 3),
          Seat.north: BotSeat(seed + 4),
        }, hostServer: harness.host);

        final result = await game
            .runHand(
              dealerSeat: Seat.east,
              lianZhuangTai: 0,
              seed: seed,
            )
            .timeout(const Duration(seconds: 30));

        if (result.winner != null && result.scoreResult != null) {
          final sum =
              result.scoreResult!.payments.values.fold(0, (s, v) => s + v);
          expect(sum, 0, reason: 'Payments must sum to zero (seed $seed)');
          expect(result.scoreResult!.totalTai, lessThanOrEqualTo(10),
              reason: 'Tai must be capped at 10 (seed $seed)');
        }

        await harness.dispose();
      }
    });

    test('client receives ViewEvents and GameEventMessages', () async {
      final harness = await _LoopbackHarness.create();
      addTearDown(harness.dispose);

      final game = HostedGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: const RemoteHumanSeat(),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      }, hostServer: harness.host);

      await game
          .runHand(
            dealerSeat: Seat.east,
            lianZhuangTai: 0,
            seed: 42,
          )
          .timeout(const Duration(seconds: 30));

      expect(harness.receivedEvents.whereType<ViewEvent>(), isNotEmpty,
          reason: 'Client should receive at least one ViewEvent');
      expect(harness.receivedEvents.whereType<GameEventMessage>(), isNotEmpty,
          reason: 'Client should receive GameEvent messages');
    });

    test('throws if RemoteHumanSeat has no HostServer', () async {
      final game = HostedGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: const RemoteHumanSeat(),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      });

      expect(
        () => game.runHand(dealerSeat: Seat.east, lianZhuangTai: 0, seed: 42),
        throwsStateError,
      );
    });

    test('throws if RemoteHumanSeat has no connected client', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);
      addTearDown(host.close);

      final game = HostedGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: const RemoteHumanSeat(),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      }, hostServer: host);

      expect(
        () => game.runHand(dealerSeat: Seat.east, lianZhuangTai: 0, seed: 42),
        throwsStateError,
      );
    });
  });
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

class _LoopbackHarness {
  final HostServer host;
  final ClientTransport client;
  final List<ServerEvent> receivedEvents = [];
  late final StreamSubscription<ServerEvent> subscription;
  late final StreamSubscription<HostConnection> _connSub;

  _LoopbackHarness._(this.host, this.client);

  static Future<_LoopbackHarness> create() async {
    final host = HostServer();
    await host.start(port: 0, address: InternetAddress.loopbackIPv4);

    final sockets = <HostConnection>[];
    final connSub = host.onConnection.listen(sockets.add);
    final client = ClientTransport();
    await client.connect('127.0.0.1', host.port);
    var waitAttempts = 0;
    while (sockets.isEmpty) {
      if (waitAttempts++ > 500) {
        throw TimeoutException('Connection was not accepted within 5s');
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    host.assignSeat(Seat.south, sockets.first);

    final harness = _LoopbackHarness._(host, client);
    harness._connSub = connSub;
    harness.subscription = client.events.listen((event) {
      harness.receivedEvents.add(event);
      if (event is ViewEvent) {
        client.send(ActionMessage(_decideAction(event.view)));
      }
    });
    return harness;
  }

  Future<void> dispose() async {
    await subscription.cancel();
    await _connSub.cancel();
    await client.close();
    try {
      await host.close();
    } catch (_) {
      // Socket reset during teardown is expected.
    }
  }
}
