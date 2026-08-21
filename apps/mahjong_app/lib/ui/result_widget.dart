import 'package:flutter/material.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/hand_result.dart';

/// Game-over screen shown when [GameState.phase] is [GamePhase.ended].
///
/// Mirrors the CLI's `_printResult` in `mahjong_cli/lib/cli_client_session.dart`:
/// winner (or 流局 draw), tai total + breakdown, per-seat payments table with
/// `+`/`-` signs, next dealer + 連莊, and two buttons — "Play Again" (restarts
/// the same mode with the same seed per `blocks.md:595`) and "Back to Menu".
///
/// If [HandResult] is null (e.g. host disconnect), shows the [statusMessage]
/// instead.
class ResultWidget extends StatelessWidget {
  final HandResult? result;
  final String? statusMessage;
  final int handNumber;
  final AppSettings settings;
  final VoidCallback onPlayAgain;
  final VoidCallback onBackToMenu;

  const ResultWidget({
    super.key,
    required this.result,
    this.statusMessage,
    this.handNumber = 1,
    required this.settings,
    required this.onPlayAgain,
    required this.onBackToMenu,
  });

  @override
  Widget build(BuildContext context) {
    final result = this.result;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              result?.winner != null ? Icons.emoji_events : Icons.handshake,
              size: 48,
              color: result?.winner != null
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            const SizedBox(height: 16),
            if (handNumber > 0)
              Text(
                'Hand $handNumber',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
              ),
            if (result?.winner != null)
              Text(
                'Winner: ${_seatLabel(result!.winner!, settings)} (${_winTypeLabel(result.winType)})',
                style: Theme.of(context).textTheme.headlineSmall,
              )
            else if (statusMessage != null)
              Text(
                statusMessage!,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              )
            else if (result != null)
              Text('流局 (Draw)',
                  style: Theme.of(context).textTheme.headlineSmall)
            else
              Text('Game ended',
                  style: Theme.of(context).textTheme.headlineSmall),
            if (result != null) ...[
              const SizedBox(height: 8),
              Text('Next dealer: ${_seatLabel(result.nextDealer, settings)}, '
                  '連莊: ${result.nextLianZhuangTai}'),
            ],
            if (result?.scoreResult != null) ...[
              const SizedBox(height: 16),
              _TaiCard(result: result!.scoreResult!),
              const SizedBox(height: 12),
              _PaymentsTable(result: result.scoreResult!, settings: settings),
            ],
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onPlayAgain,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(settings.continueLabel),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: onBackToMenu,
                  child: Text(settings.backToMenuLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TaiCard extends StatelessWidget {
  final ScoreResult result;

  const _TaiCard({required this.result});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(
              'Tai: ${result.totalTai}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: result.taiBreakdown.entries.map((e) {
                return Chip(
                  label: Text('${e.key}: ${e.value}'),
                  padding: EdgeInsets.zero,
                  labelStyle: Theme.of(context).textTheme.labelSmall,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentsTable extends StatelessWidget {
  final ScoreResult result;
  final AppSettings settings;

  const _PaymentsTable({required this.result, required this.settings});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Text('Payments', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            ...Seat.values.map((seat) {
              final payment = result.payments[seat] ?? 0;
              final sign = payment >= 0 ? '+' : '';
              final color = payment > 0
                  ? Colors.green
                  : payment < 0
                      ? Colors.red
                      : null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_seatLabel(seat, settings),
                        style: Theme.of(context).textTheme.bodySmall),
                    Text(
                      '$sign$payment',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: color,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

String _winTypeLabel(WinType type) {
  switch (type) {
    case WinType.selfDraw:
      return '自摸';
    case WinType.dealIn:
      return '榮和';
    case WinType.draw:
      return '流局';
  }
}

String _seatLabel(Seat seat, AppSettings settings) {
  return settings.seatLabel(seat);
}
