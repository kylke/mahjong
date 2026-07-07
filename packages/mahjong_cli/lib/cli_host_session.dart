import 'dart:async';
import 'dart:io' as io;

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/mdns.dart';
import 'package:mahjong_net/network_util.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_cli/cli_io.dart';

/// Hosts a networked mahjong game from the CLI.
///
/// Starts a [HostServer] on `0.0.0.0`, advertises it via mDNS, waits for
/// remote clients to connect, then assembles a [HostedGame] with a mix of
/// local human (the host, always East), remote humans, and bots.
class CliHostSession {
  final int humanCount;
  final int seed;
  final int? port;
  final LineReader stdin;
  final io.IOSink stdout;

  CliHostSession({
    required this.humanCount,
    required this.seed,
    this.port,
    LineReader? stdin,
    io.IOSink? stdout,
  })  : stdin = stdin ?? LineReader.fromStdin(io.stdin),
        stdout = stdout ?? io.stdout;

  /// Run a single hand with the configured seats.
  ///
  /// Returns the [HandResult] after the hand completes.
  Future<HandResult> run() async {
    if (humanCount < 1 || humanCount > 4) {
      throw ArgumentError('humanCount must be 1-4, got $humanCount');
    }

    final remoteCount = humanCount - 1;
    final botCount = 4 - humanCount;

    final host = HostServer();
    await host.start(port: port ?? 0, address: io.InternetAddress.anyIPv4);

    stdout.writeln('=== Taiwanese Mahjong CLI — Host Mode ===');
    stdout.writeln('You are East (莊家).');
    stdout.writeln('Humans: $humanCount (1 host + $remoteCount remote), '
        'Bots: $botCount');
    stdout.writeln('Host port: ${host.port}');

    MdnsAdvertiser? advertiser;
    try {
      if (remoteCount > 0) {
        final lanIp = await getLocalLanIp();
        if (lanIp != null) {
          advertiser = MdnsAdvertiser();
          await advertiser.advertise('_mahjong._tcp', host.port, hostIp: lanIp);
          stdout.writeln('Advertising on LAN at $lanIp:${host.port}');
        } else {
          stdout.writeln('Warning: no LAN IP found, not advertising via mDNS. '
              'Clients must connect manually via --host <IP> '
              '--port ${host.port}');
        }
      }

      final remoteSeats = <Seat, io.Socket>{};
      if (remoteCount > 0) {
        stdout.writeln('Waiting for $remoteCount remote player(s) to '
            'connect...');
        final seats = [Seat.south, Seat.west, Seat.north].take(remoteCount);
        final completer = Completer<void>();
        var connected = 0;

        late StreamSubscription<io.Socket> sub;
        sub = host.onConnection.listen((socket) {
          if (connected >= remoteCount) {
            socket.destroy();
            return;
          }
          final seat = seats.elementAt(connected);
          host.assignSeat(seat, socket);
          remoteSeats[seat] = socket;
          final remoteAddr = socket.remoteAddress;
          stdout.writeln('  ${seat.name} connected from '
              '${remoteAddr.address}:${socket.remotePort}');
          connected++;
          if (connected >= remoteCount && !completer.isCompleted) {
            completer.complete();
          }
        });

        try {
          await completer.future.timeout(
            const Duration(minutes: 5),
            onTimeout: () => throw TimeoutException(
                'Only $connected of $remoteCount remote players connected'),
          );
        } finally {
          await sub.cancel();
        }
      }

      stdout.writeln('\nStarting hand (seed: $seed)...');

      final seats = <Seat, SeatConfig>{
        Seat.east: LocalHumanSeat(
          (view) => promptAction(view, Seat.east, stdin, stdout),
          (event) => printEvent(event, Seat.east, stdout),
        ),
      };

      final botSeats = [Seat.south, Seat.west, Seat.north];
      for (var i = 1; i < 4; i++) {
        final seat = botSeats[i - 1];
        if (remoteSeats.containsKey(seat)) {
          seats[seat] = const RemoteHumanSeat();
        } else {
          seats[seat] = BotSeat(seed + i + 1);
        }
      }

      final game = HostedGame(seats: seats, hostServer: host);
      final result = await game.runHand(
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: seed,
      );

      stdout.writeln('\n=== Game Over ===');
      if (result.winner != null) {
        stdout.writeln('Winner: ${result.winner!.name} '
            '(${result.winType.name})');
        if (result.scoreResult != null) {
          stdout.writeln('Tai: ${result.scoreResult!.totalTai} '
              '(breakdown: ${result.scoreResult!.taiBreakdown})');
          stdout.writeln('Payments:');
          for (final s in Seat.values) {
            final p = result.scoreResult!.payments[s] ?? 0;
            final sign = p >= 0 ? '+' : '';
            stdout.writeln('  ${s.name.padRight(6)} $sign$p');
          }
        }
      } else {
        stdout.writeln('Result: 流局 (draw)');
      }
      stdout.writeln('Next dealer: ${result.nextDealer}, '
          '連莊: ${result.nextLianZhuangTai}');

      return result;
    } finally {
      advertiser?.stop();
      await host.close();
    }
  }
}
