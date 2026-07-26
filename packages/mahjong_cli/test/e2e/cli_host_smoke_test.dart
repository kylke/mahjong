import 'dart:async';

import 'package:test/test.dart';

import '../helpers/cli_driver.dart';

void main() {
  group('CLI host smoke (networked)', () {
    test(
      'host + 1 client over loopback: both complete with matching results',
      () async {
        // Start the host with ephemeral port.
        final host = await spawnCli([
          'host', '--humans', '2', '--seed', '42', '--port', '0',
        ]);

        // Wait for the "Host port: <N>" line.
        final portLines = await host
            .waitForLine(RegExp(r'Host port:\s*\d+'))
            .timeout(const Duration(seconds: 15),
                onTimeout: () =>
                    throw TimeoutException('Host did not print port. '
                        'stdout: ${host.stdoutText}'));
        expect(portLines, isNotNull,
            reason: 'Host should print its port. stdout: ${host.stdoutText}');

        final portMatch =
            RegExp(r'Host port:\s*(\d+)').firstMatch(portLines!.join('\n'));
        expect(portMatch, isNotNull,
            reason: 'Host port line should contain a port number. '
                'Got: ${portLines.join('\n')}');
        final port = int.parse(portMatch!.group(1)!);

        // Start the client, connecting to the host's port.
        final client = await spawnCli([
          'join', '--host', '127.0.0.1', '--port', '$port',
        ]);

        // Drive both processes in parallel. Each gets its own vocab set.
        final hostVocab = <String>{};
        final clientVocab = <String>{};

        final hostFuture = driveCliToCompletion(
          host,
          vocabSeen: hostVocab,
          timeout: const Duration(seconds: 90),
        );
        final clientFuture = driveCliToCompletion(
          client,
          vocabSeen: clientVocab,
          timeout: const Duration(seconds: 90),
        );

        final results = await Future.wait([hostFuture, clientFuture]);
        final hostResult = results[0];
        final clientResult = results[1];

        // Both should pass the standard invariants.
        assertResultInvariants(hostResult, context: 'host');
        assertResultInvariants(clientResult, context: 'client');

        // Host and client should report the same authoritative result
        // (the host owns the session).
        expect(clientResult.winner, hostResult.winner,
            reason: 'Winner should match between host and client.');
        expect(clientResult.winType, hostResult.winType,
            reason: 'winType should match between host and client.');
        expect(clientResult.tai, hostResult.tai,
            reason: 'tai should match between host and client.');
        expect(clientResult.payments, hostResult.payments,
            reason: 'payments should match between host and client.');
      },
      timeout: const Timeout(Duration(seconds: 180)),
    );
  });
}