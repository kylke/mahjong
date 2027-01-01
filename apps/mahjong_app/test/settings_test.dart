import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand_patterns.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

void main() {
  group('BotSpeed delay ranges', () {
    test('delay/maxDelay match the configured ranges', () {
      expect(BotSpeed.instant.delay, Duration.zero);
      expect(BotSpeed.instant.maxDelay, isNull);
      expect(BotSpeed.fast.delay, const Duration(milliseconds: 100));
      expect(BotSpeed.fast.maxDelay, const Duration(seconds: 1));
      expect(BotSpeed.medium.delay, const Duration(seconds: 1));
      expect(BotSpeed.medium.maxDelay, const Duration(seconds: 3));
      expect(BotSpeed.slow.delay, const Duration(seconds: 3));
      expect(BotSpeed.slow.maxDelay, const Duration(seconds: 5));
    });

    test('rangeLabel and subtitle describe the selection', () {
      final s = AppSettings();
      expect(s.botSpeed, BotSpeed.instant);
      expect(s.botSpeedSubtitle, 'No delay');
      expect(BotSpeed.fast.rangeLabel, '0.1–1s');
      s.setBotSpeed(BotSpeed.medium);
      expect(s.botSpeedSubtitle, 'Random 1–3s per action');
      s.setLanguage(AppLanguage.zh);
      expect(s.botSpeedSubtitle, '每次行動隨機延遲 1–3s');
    });
  });

  group('localization', () {
    final cjk = RegExp(r'[\u4e00-\u9fff]');
    final latinWord = RegExp(r'[A-Za-z]{2,}');

    List<String> sharedLabels(AppSettings s) => [
          s.appTitle,
          s.thinkingLabel,
          s.meldsLabel,
          s.flowersLabel,
          s.timeUpLabel,
          s.turnLabel(Seat.east),
          s.wallLabel(3),
          s.lastDiscardLabel(Seat.north),
          s.selectKongLabel,
          s.concealedKongLabel,
          s.addedKongLabel,
          s.cancelLabel,
          s.handLabel(1),
          for (final t in WinType.values) ...[
            s.winnerLabel(Seat.east, t),
            s.huDeclaredLabel(Seat.east, t),
          ],
          s.drawLabel,
          s.gameEndedLabel,
          s.nextDealerLabel(Seat.south, 1),
          s.totalTaiLabel(4),
          s.paymentsLabel,
          s.handStartedLabel(Seat.east, 0),
          s.handEndedLabel,
          s.drewLabel(Seat.west),
          for (var id = 0; id < 42; id++) ...[
            s.discardedLabel(Seat.west, Tile.byId(id)),
            s.flowerDrawnLabel(Seat.west, Tile.byId(id)),
          ],
          s.claimedLabel(Seat.west, const ClaimPung(Tile.zhong)),
          s.claimedLabel(Seat.west, const ClaimKong(Tile.pin1)),
          s.claimedLabel(
            Seat.west,
            ClaimChow(Tile.man1, const [Tile.man1, Tile.man2, Tile.man3]),
          ),
          s.claimedLabel(Seat.west, const Hu()),
          for (final v in KongVariant.values)
            s.kongDeclaredLabel(Seat.west, Tile.fa, v),
          for (final p in handPatterns) s.taiLabel(p.name),
          for (final n in [
            '自摸',
            '門清',
            '花牌',
            '連莊',
            const SevenPairsPattern().name,
            '風牌刻子(E)',
            '三元牌刻子(中)',
          ])
            s.taiLabel(n),
        ];

    test('English labels contain no Chinese', () {
      for (final label in sharedLabels(AppSettings())) {
        expect(label, isNot(matches(cjk)));
      }
    });

    test('Chinese labels contain no English words', () {
      final s = AppSettings()..setLanguage(AppLanguage.zh);
      for (final label in sharedLabels(s)) {
        expect(label, isNot(matches(latinWord)));
      }
    });

    test('tai labels localize the pung tile', () {
      final s = AppSettings();
      expect(s.taiLabel('三元牌刻子(中)'), 'Dragon pung (Red)');
      s.setLanguage(AppLanguage.zh);
      expect(s.taiLabel('風牌刻子(E)'), '風牌刻子 (東)');
    });
  });
}
