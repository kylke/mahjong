import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_app/settings.dart';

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
}
