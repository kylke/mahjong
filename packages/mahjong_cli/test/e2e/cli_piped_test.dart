import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// The CLI package directory (where bin/mahjong_cli.dart lives).
final _cliDir = Directory.current.path;

void main() {
  group('CLI e2e', () {
    test('piped stdin: process exits 0 and prints Game Over', () async {
      // Start the CLI process.
      final proc = await Process.start(
        'dart',
        ['run', 'bin/mahjong_cli.dart', '42'],
        workingDirectory: _cliDir,
      );

      // Collect stdout.
      final stdoutBuf = <String>[];
      final stderrBuf = <String>[];
      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stdoutBuf.add);
      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stderrBuf.add);

      var done = false;
      proc.exitCode.then((_) => done = true);

      // Feed scripted input: always discard tile 0.
      // The session will eventually end in a win or draw.
      // We feed inputs with small delays to let the process process each turn.
      for (var i = 0; i < 200; i++) {
        if (done) break;
        proc.stdin.writeln('0');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await proc.stdin.close();

      // Wait for the process to exit.
      final exitCode = await proc.exitCode.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          proc.kill(ProcessSignal.sigkill);
          return -1;
        },
      );

      // Should exit cleanly.
      expect(exitCode, 0, reason: 'CLI should exit 0');

      // Should have printed a HandResult or Game Over.
      final output = stdoutBuf.join('\n');
      expect(output, contains('Game Over'),
          reason: 'CLI should print game over summary');
      expect(stderrBuf, isEmpty,
          reason: 'CLI should not write to stderr');
    });

    test('piped stdin: always discard tile 0, process completes', () async {
      // Feed '0' for discards. Invalid input during claim windows → Pass.
      final proc = await Process.start(
        'dart',
        ['run', 'bin/mahjong_cli.dart', '100'],
        workingDirectory: _cliDir,
      );

      final stdoutBuf = <String>[];
      final stderrBuf = <String>[];
      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stdoutBuf.add);
      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stderrBuf.add);

      // Feed a mix of discard (0) and skip (s) inputs.
      var done = false;
      proc.exitCode.then((_) => done = true);
      for (var i = 0; i < 300; i++) {
        if (done) break;
        proc.stdin.writeln('0');
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      await proc.stdin.close();

      final exitCode = await proc.exitCode.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          proc.kill(ProcessSignal.sigkill);
          return -1;
        },
      );

      expect(exitCode, 0, reason: 'CLI should exit 0');
      final output = stdoutBuf.join('\n');
      expect(output, contains('Game Over'));
      expect(stderrBuf, isEmpty, reason: 'CLI should not write to stderr');
    });
  });
}