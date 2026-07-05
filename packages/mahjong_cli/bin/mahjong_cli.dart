import 'dart:async';
import 'dart:io';

import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/mdns.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_cli/cli_client_session.dart';
import 'package:mahjong_cli/cli_player.dart';

void main(List<String> args) async {
  if (args.isNotEmpty && args.first == 'join') {
    await _runClient(args.sublist(1));
    return;
  }

  await _runLocal(args);
}

Future<void> _runLocal(List<String> args) async {
  var seed = int.tryParse(args.isNotEmpty ? args.first : '42') ?? 42;
  if (seed < 0) {
    stderr.writeln('Seed must be non-negative, got $seed. Using 42.');
    seed = 42;
  }

  stdout.writeln('=== Taiwanese Mahjong CLI ===');
  stdout.writeln('You are East (莊家). Playing against 3 bots.');
  stdout.writeln('Wall seed: $seed\n');

  final players = [
    CliPlayer(Seat.east),
    HeuristicBot(Seat.south, seed: seed + 2),
    HeuristicBot(Seat.west, seed: seed + 3),
    HeuristicBot(Seat.north, seed: seed + 4),
  ];

  final session = GameSession(
    players: players,
    dealerSeat: Seat.east,
    lianZhuangTai: 0,
    seed: seed,
  );

  late final HandResult result;
  try {
    result = await session.runHand();
  } catch (e) {
    stderr.writeln('Error running hand: $e');
    exit(1);
  }

  stdout.writeln('\n=== Game Over ===');
  if (result.winner != null) {
    stdout.writeln('Winner: ${result.winner} (${result.winType.name})');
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

  stdout.writeln(
      'Next dealer: ${result.nextDealer}, 連莊: ${result.nextLianZhuangTai}');
}

Future<void> _runClient(List<String> args) async {
  String? host;
  int? port;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--host' && i + 1 < args.length) {
      host = args[++i];
    } else if (args[i] == '--port' && i + 1 < args.length) {
      port = int.tryParse(args[++i]);
    }
  }

  stdout.writeln('=== Taiwanese Mahjong CLI — Client Mode ===');

  if (host == null) {
    stdout.writeln('Browsing for games on your LAN...');
    final services = await _browseMdns();
    if (services.isEmpty) {
      stderr.writeln('No games found. Use --host <IP> --port <P> to connect '
          'directly.');
      exit(1);
    }
    stdout.writeln('Found games:');
    for (var i = 0; i < services.length; i++) {
      stdout.writeln('  $i) ${services[i].name} @ ${services[i].host}:'
          '${services[i].port}');
    }
    stdout.write('Pick a game (0-${services.length - 1}): > ');
    final input = stdin.readLineSync()?.trim();
    final idx = int.tryParse(input ?? '');
    if (idx == null || idx < 0 || idx >= services.length) {
      stderr.writeln('Invalid selection.');
      exit(1);
    }
    host = services[idx].host;
    port = services[idx].port;
  }

  if (port == null) {
    stderr.writeln('No port specified. Use --port <P> or browse via mDNS.');
    exit(1);
  }

  stdout.writeln('Connecting to $host:$port...');

  final transport = ClientTransport();
  try {
    await transport.connect(host, port);
  } catch (e) {
    stderr.writeln('Failed to connect: $e');
    exit(1);
  }

  final seat = await _waitForSeatAssignment(transport);
  stdout.writeln('Assigned seat: ${seat.name}');

  final session = CliClientSession(
    transport: transport,
    seat: seat,
    stdin: stdin,
    stdout: stdout,
  );

  try {
    await session.run();
  } catch (e) {
    stderr.writeln('Error during game: $e');
    await transport.close();
    exit(1);
  }

  await transport.close();
  exit(0);
}

Future<List<MdnsService>> _browseMdns() async {
  final browser = MdnsBrowser();
  await browser.browse('_mahjong._tcp');

  final services = <MdnsService>[];
  final sub = browser.services.listen(
    services.add,
    onError: (Object e) {
      stderr.writeln('mDNS browse error: $e');
    },
  );

  await Future<void>.delayed(const Duration(seconds: 5));
  await sub.cancel();
  browser.stop();
  return services;
}

Future<Seat> _waitForSeatAssignment(ClientTransport transport) async {
  final firstEvent =
      await transport.events.first.timeout(const Duration(seconds: 10));
  if (firstEvent is ViewEvent) {
    return firstEvent.view.seat;
  }
  throw StateError('Expected ViewEvent as first message, got $firstEvent');
}
