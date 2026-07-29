import 'dart:async';
import 'dart:io';

import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_cli/cli_client_session.dart';
import 'package:mahjong_cli/cli_io.dart';
import 'package:test/test.dart';

void main() {
  group('CliClientSession', () {
    test(
      'loopback: connected client plays a full hand and prints Game Over',
      () async {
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

        final stdoutBuf = StringBuffer();
        final stdoutSink = _StringBufferSink(stdoutBuf);

        final session = CliClientSession(
          transport: clientTransport,
          stdin: _autoDiscardReader(),
          stdout: stdoutSink,
        );

        await session.run().timeout(
              const Duration(seconds: 60),
              onTimeout: () => throw TimeoutException('Game did not complete'),
            );

        final result = await resultFuture.timeout(
          const Duration(seconds: 10),
          onTimeout: () => throw TimeoutException('Host did not finish'),
        );

        expect(
            result.winType,
            anyOf(
              equals(WinType.selfDraw),
              equals(WinType.dealIn),
              equals(WinType.draw),
            ));
        expect(stdoutBuf.toString(), contains('Game Over'));
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );

    test(
      'host disconnect mid-game → friendly message, no throw',
      () async {
        final host = HostServer();
        await host.start(port: 0, address: InternetAddress.loopbackIPv4);
        addTearDown(host.close);

        final clientTransport = ClientTransport();
        await clientTransport.connect('127.0.0.1', host.port);
        addTearDown(clientTransport.close);

        final connection =
            await host.onConnection.first.timeout(const Duration(seconds: 5));
        host.assignSeat(Seat.south, connection);

        final stdoutBuf = StringBuffer();
        final stdoutSink = _StringBufferSink(stdoutBuf);

        final session = CliClientSession(
          transport: clientTransport,
          stdin: _autoDiscardReader(),
          stdout: stdoutSink,
        );

        await host.close();

        await session.run().timeout(
              const Duration(seconds: 5),
              onTimeout: () =>
                  throw TimeoutException('Session did not terminate'),
            );

        final output = stdoutBuf.toString();
        expect(
          output,
          anyOf(
            contains('Connection closed by host'),
            contains('Connection to host lost'),
          ),
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );
  });
}

/// A [LineReader] that always returns `'0'` (auto-discard first tile).
LineReader _autoDiscardReader() {
  return LineReader.fromLines(List.filled(500, '0'));
}

class _StringBufferSink implements IOSink {
  final StringBuffer _buf;

  _StringBufferSink(this._buf);

  @override
  void write(Object? obj) => _buf.write(obj);

  @override
  void writeln([Object? obj = '']) => _buf.writeln(obj);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
