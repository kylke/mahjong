import 'dart:io';

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';

import 'package:mahjong_cli/cli_view.dart';

/// Prints a [GameEvent] to [stdout] from the perspective of [mySeat].
void printEvent(GameEvent event, Seat mySeat, IOSink stdout) {
  switch (event) {
    case HandStarted():
      stdout.writeln('\n=== Hand started === '
          'Dealer: ${event.dealerSeat}, 連莊: ${event.lianZhuangTai}');
    case TurnStarted():
      if (event.seat != mySeat) {
        stdout.writeln('  ${event.seat}\'s turn...');
      }
    case Drawn():
      if (event.seat != mySeat) {
        stdout.writeln('  ${event.seat} drew a tile.');
      }
    case Discarded():
      if (event.seat != mySeat) {
        stdout.writeln('  ${event.seat} discarded ${event.tile.shortName}.');
      }
    case ClaimMade():
      stdout.writeln('  ${event.seat} claimed: ${event.claim}');
    case FlowerDrawn():
      if (event.seat == mySeat) {
        stdout.writeln(
            '  You drew a flower: ${event.flower.shortName} (replaced).');
      } else {
        stdout.writeln(
            '  ${event.seat} drew a flower: ${event.flower.shortName}.');
      }
    case KongDeclared():
      stdout.writeln(
          '  ${event.seat} declared kong of ${event.tile.shortName} (${event.variant.name}).');
    case HuDeclared():
      stdout.writeln('  ${event.seat} declared HU! (${event.winType.name})');
    case HandEnded():
      stdout.writeln(CliView.renderResult(event.result.toString()));
  }
}

/// Formats [result] as a single machine-readable line for test harnesses.
///
/// Emitted after the human-readable result block by all CLI modes (local,
/// client, host). Format:
///
///     RESULT winner=east winType=selfDraw tai=3 payments=east:+12,south:-4,west:-4,north:-4 nextDealer=east lianZhuang=1
///
/// For 流局 (draw): `winner=none winType=draw tai=0` with zero payments.
String formatResultMachineReadable(HandResult result) {
  final winner = result.winner?.name ?? 'none';
  final tai = result.scoreResult?.totalTai ?? 0;
  final payments =
      result.scoreResult?.payments ?? {for (final s in Seat.values) s: 0};
  final paymentsStr = Seat.values.map((s) {
    final p = payments[s] ?? 0;
    final sign = p >= 0 ? '+' : '';
    return '${s.name}:$sign$p';
  }).join(',');
  return 'RESULT winner=$winner winType=${result.winType.name} '
      'tai=$tai payments=$paymentsStr '
      'nextDealer=${result.nextDealer.name} '
      'lianZhuang=${result.nextLianZhuangTai}';
}
