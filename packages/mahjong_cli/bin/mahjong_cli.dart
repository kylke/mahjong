import 'dart:io';

import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_cli/cli_player.dart';

/// Main entry point for the CLI.
///
/// Starts a single hand with 1 human (East) + 3 heuristic bots.
/// The human plays via stdin/stdout.
void main(List<String> args) async {
  final seed = int.tryParse(args.isNotEmpty ? args.first : '42') ?? 42;

  stdout.writeln('=== Taiwanese Mahjong CLI ===');
  stdout.writeln('You are East (莊家). Playing against 3 bots.');
  stdout.writeln('Wall seed: $seed\n');

  final players = [
    CliPlayer(Seat.east),
    HeuristicBot(Seat.south, seed: 2),
    HeuristicBot(Seat.west, seed: 3),
    HeuristicBot(Seat.north, seed: 4),
  ];

  final session = GameSession(
    players: players,
    dealerSeat: Seat.east,
    lianZhuangTai: 0,
    seed: seed,
  );

  final result = await session.runHand();

  stdout.writeln('\n=== Game Over ===');
  if (result.winner != null) {
    stdout.writeln('Winner: ${result.winner} (${result.winType.name})');
    if (result.scoreResult != null) {
      stdout.writeln('Tai: ${result.scoreResult!.totalTai} '
          '(breakdown: ${result.scoreResult!.taiBreakdown})');
      stdout.writeln('Payments:');
      for (final s in Seat.values) {
        final p = result.scoreResult!.payments[s]!;
        final sign = p >= 0 ? '+' : '';
        stdout.writeln('  ${s.name.padRight(6)} $sign$p');
      }
    }
  } else {
    stdout.writeln('Result: 流局 (draw)');
  }

  stdout.writeln('Next dealer: ${result.nextDealer}, 連莊: ${result.nextLianZhuangTai}');
}