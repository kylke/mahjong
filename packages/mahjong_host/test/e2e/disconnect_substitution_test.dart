import 'dart:async';
import 'dart:io';

import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('HostedGame — disconnect substitution', () {
    test('client disconnect mid-hand → bot takes over, hand completes',
        () async {
      await runZonedGuarded(
        () async {
          final host = HostServer();
          await host.start(port: 0, address: InternetAddress.loopbackIPv4);

          final sockets = <HostConnection>[];
          final connSub = host.onConnection.listen(
            sockets.add,
            onError: (_) {},
          );

          final client = ClientTransport();
          await client.connect('127.0.0.1', host.port);

          while (sockets.isEmpty) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          host.assignSeat(Seat.south, sockets.first);

          final receivedEvents = <ServerEvent>[];
          final clientSub = client.events.listen((event) {
            receivedEvents.add(event);
            if (event is ViewEvent) {
              client.send(ActionMessage(_decideAction(event.view)));
            }
          });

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

          await Future<void>.delayed(const Duration(milliseconds: 200));

          await clientSub.cancel();
          await client.close();

          final result = await resultFuture.timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw TimeoutException(
                'Hand did not complete after client disconnect'),
          );

          expect(
            result.winType,
            anyOf(
              equals(WinType.selfDraw),
              equals(WinType.dealIn),
              equals(WinType.draw),
            ),
          );

          await connSub.cancel();
          await host.close();
        },
        (error, stack) {
          // Swallow socket errors from abrupt disconnect.
        },
      );
    });

    test('hostServer.onDisconnect fires and hasClient becomes false', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final sockets = <HostConnection>[];
      final connSub = host.onConnection.listen(
        sockets.add,
        onError: (_) {},
      );

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      while (sockets.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      host.assignSeat(Seat.south, sockets.first);

      expect(host.hasClient(Seat.south), isTrue);

      final disconnectSeat = host.onDisconnect.first;

      await client.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final seat = await disconnectSeat.timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw TimeoutException('onDisconnect did not fire'),
      );
      expect(seat, Seat.south);

      await connSub.cancel();
      await host.close();
    });

    test('two remote clients, one disconnects, other still finishes', () async {
      await runZonedGuarded(
        () async {
          final host = HostServer();
          await host.start(port: 0, address: InternetAddress.loopbackIPv4);

          final sockets = <HostConnection>[];
          final connSub = host.onConnection.listen(
            sockets.add,
            onError: (_) {},
          );

          final southClient = ClientTransport();
          await southClient.connect('127.0.0.1', host.port);
          while (sockets.length < 1) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          host.assignSeat(Seat.south, sockets[0]);

          final westClient = ClientTransport();
          await westClient.connect('127.0.0.1', host.port);
          while (sockets.length < 2) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          host.assignSeat(Seat.west, sockets[1]);

          final southSub = southClient.events.listen((event) {
            if (event is ViewEvent) {
              southClient.send(ActionMessage(_decideAction(event.view)));
            }
          });
          final westSub = westClient.events.listen((event) {
            if (event is ViewEvent) {
              westClient.send(ActionMessage(_decideAction(event.view)));
            }
          });

          final game = HostedGame(
            seats: {
              Seat.east: BotSeat(1),
              Seat.south: const RemoteHumanSeat(),
              Seat.west: const RemoteHumanSeat(),
              Seat.north: BotSeat(4),
            },
            hostServer: host,
          );

          final resultFuture = game.runHand(
            dealerSeat: Seat.east,
            lianZhuangTai: 0,
            seed: 42,
          );

          await Future<void>.delayed(const Duration(milliseconds: 200));

          await southSub.cancel();
          await southClient.close();

          final result = await resultFuture.timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw TimeoutException(
                'Hand did not complete after one client disconnect'),
          );

          expect(
            result.winType,
            anyOf(
              equals(WinType.selfDraw),
              equals(WinType.dealIn),
              equals(WinType.draw),
            ),
          );

          await westSub.cancel();
          await westClient.close();
          await connSub.cancel();
          await host.close();
        },
        (error, stack) {
          // Swallow socket errors from abrupt disconnect.
        },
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
