import 'dart:async';
import 'dart:io' as io;

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_cli/cli_io.dart';

/// A CLI client session that connects to a remote host via [ClientTransport]
/// and plays interactively via stdin/stdout.
///
/// Listens for [ServerEvent]s from the transport, renders them to stdout,
/// and sends [ActionMessage]s back when the user picks an action.
class CliClientSession {
  final ClientTransport transport;
  final Seat seat;
  final io.Stdin stdin;
  final io.IOSink stdout;

  CliClientSession({
    required this.transport,
    required this.seat,
    io.Stdin? stdin,
    io.IOSink? stdout,
  })  : stdin = stdin ?? io.stdin,
        stdout = stdout ?? io.stdout;

  /// Run the event loop until the game ends (HandEnded event or ResultEvent)
  /// or the transport disconnects.
  Future<void> run() async {
    stdout.writeln('Connected as ${seat.name}. Waiting for game to start...');

    await for (final event in transport.events) {
      switch (event) {
        case ViewEvent(:final view):
          final action = await promptAction(view, seat, stdin, stdout);
          transport.send(ActionMessage(action));
        case GameEventMessage(:final event):
          printEvent(event, seat, stdout);
          if (event is HandEnded) {
            _printResult(event.result);
            return;
          }
        case RejectedEvent(:final reason):
          stdout.writeln('Action rejected: $reason');
        case ResultEvent(:final result):
          _printResult(result);
          return;
      }
    }

    stdout.writeln('Connection closed by host.');
  }

  void _printResult(HandResult result) {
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
}
