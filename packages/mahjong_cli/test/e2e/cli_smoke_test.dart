import 'dart:async';

import 'package:test/test.dart';

import '../helpers/cli_driver.dart';

/// Seeds to exercise across local-mode smoke tests.
const _seeds = [42, 100, 999, 7, 13];

/// Shared vocabulary set across all seed runs. Populated by [driveCliToCompletion]
/// as inputs are sent. Asserted in the final vocabulary-coverage test.
final _vocabSeen = <String>{};

void main() {
  group('CLI smoke (local mode)', () {
    for (final seed in _seeds) {
      test('seed $seed: completes with valid result', () async {
        final cli = await spawnCli(['$seed']);
        final result = await driveCliToCompletion(
          cli,
          vocabSeen: _vocabSeen,
          timeout: const Duration(seconds: 60),
        );
        assertResultInvariants(result, context: 'seed $seed');
      }, timeout: const Timeout(Duration(seconds: 90)));

      test('seed $seed: deterministic across runs', () async {
        final cli1 = await spawnCli(['$seed']);
        final result1 = await driveCliToCompletion(
          cli1,
          timeout: const Duration(seconds: 60),
        );
        final cli2 = await spawnCli(['$seed']);
        final result2 = await driveCliToCompletion(
          cli2,
          timeout: const Duration(seconds: 60),
        );
        expect(result2.winner, result1.winner,
            reason: 'seed $seed: winner differs across runs');
        expect(result2.winType, result1.winType,
            reason: 'seed $seed: winType differs across runs');
        expect(result2.tai, result1.tai,
            reason: 'seed $seed: tai differs across runs');
        expect(result2.payments, result1.payments,
            reason: 'seed $seed: payments differ across runs');
      }, timeout: const Timeout(Duration(seconds: 90)));
    }

    test('vocabulary coverage: core action types exercised across seeds', () {
      // Assert discard is exercised (the baseline action).
      // Claim tokens (h, k, p, g, c0, s) depend on game state — `h` (hu)
      // and `k` (kong) require rare states (winning hand / 4-of-a-kind) and
      // may not appear in every seed set; they're covered by the
      // engine/session fuzz tests. Here we assert the discard path plus at
      // least one claim path was exercised through the real CLI binary.
      expect(_vocabSeen, contains('0'),
          reason: 'discard (0) must be exercised. '
              'Seen: ${_vocabSeen.toList()..sort()}.');
      final claimTokens = {'h', 'k', 'p', 'g', 'c0', 's'};
      final seenClaims = claimTokens.intersection(_vocabSeen);
      expect(seenClaims, isNotEmpty,
          reason: 'Expected at least 1 claim token '
              '({h,k,p,g,c0,s}) to appear. Seen: ${_vocabSeen.toList()..sort()}.');
    });
  });
}