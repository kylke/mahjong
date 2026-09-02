import 'dart:async';
import 'dart:io';

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('HostServer disconnect handling', () {
    test('onDisconnect emits seat when client socket closes', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      final connection = await host.onConnection.first;
      host.assignSeat(Seat.south, connection);

      final disconnected = host.onDisconnect.first;

      await client.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final seat = await disconnected.timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw TimeoutException('onDisconnect did not fire'),
      );
      expect(seat, Seat.south);

      await host.close();
    });

    test('hasClient returns false after removeSeat', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      final connection = await host.onConnection.first;
      host.assignSeat(Seat.west, connection);

      expect(host.hasClient(Seat.west), isTrue);

      host.removeSeat(Seat.west);

      expect(host.hasClient(Seat.west), isFalse);

      await client.close();
      await host.close();
    });

    test('removeSeat cleans up socket and prevents stale onDisconnect',
        () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      final connection = await host.onConnection.first;
      host.assignSeat(Seat.north, connection);

      final disconnectSeats = <Seat>[];
      final sub = host.onDisconnect.listen(disconnectSeats.add);

      host.removeSeat(Seat.north);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(disconnectSeats, isEmpty,
          reason: 'removeSeat should not trigger onDisconnect');

      expect(host.hasClient(Seat.north), isFalse);

      await sub.cancel();
      await client.close();
      await host.close();
    });

    test('onDisconnect fires on socket close', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      final connection = await host.onConnection.first;
      host.assignSeat(Seat.south, connection);

      final disconnected = host.onDisconnect.first;

      connection.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final seat = await disconnected.timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw TimeoutException('onDisconnect did not fire'),
      );
      expect(seat, Seat.south);

      await client.close();
      await host.close();
    });

    test('onDisconnect fires only once per connection', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      final connection = await host.onConnection.first;
      host.assignSeat(Seat.south, connection);

      final disconnectSeats = <Seat>[];
      final sub = host.onDisconnect.listen(disconnectSeats.add);

      await client.close();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(disconnectSeats, [Seat.south]);

      await sub.cancel();
      await host.close();
    });
  });
}
