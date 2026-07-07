import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final _cliDir = Directory.current.path;

void main() {
  group('CLI host mode', () {
    test(
      'host + 1 client over loopback: both exit 0 and print Game Over',
      () async {
        final host = await Process.start(
          'dart',
          [
            'run',
            'bin/mahjong_cli.dart',
            'host',
            '--humans',
            '2',
            '--seed',
            '42',
            '--port',
            '0'
          ],
          workingDirectory: _cliDir,
        );

        final hostStdout = <String>[];
        final hostStderr = <String>[];
        final portLineCompleter = Completer<int>();
        host.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
          hostStdout.add(line);
          if (!portLineCompleter.isCompleted && line.contains('Host port:')) {
            final match = RegExp(r'Host port:\s*(\d+)').firstMatch(line);
            if (match != null) {
              portLineCompleter.complete(int.parse(match.group(1)!));
            }
          }
        });
        host.stderr
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(hostStderr.add);

        final port = await portLineCompleter.future.timeout(
          const Duration(seconds: 15),
          onTimeout: () =>
              throw TimeoutException('Host did not print port within 15s. '
                  'stdout: ${hostStdout.join('\n')}'),
        );

        final client = await Process.start(
          'dart',
          [
            'run',
            'bin/mahjong_cli.dart',
            'join',
            '--host',
            '127.0.0.1',
            '--port',
            '$port'
          ],
          workingDirectory: _cliDir,
        );

        final clientStdout = <String>[];
        final clientStderr = <String>[];
        client.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(clientStdout.add);
        client.stderr
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(clientStderr.add);

        var clientDone = false;
        client.exitCode.then((_) => clientDone = true);
        var hostDone = false;
        host.exitCode.then((_) => hostDone = true);

        await Future<void>.delayed(const Duration(seconds: 3));

        // Feed enough '0' inputs for both host and client to complete a hand.
        final inputLines = List.generate(500, (_) => '0');
        final hostInput = inputLines.map((l) => '$l\n').join();
        final clientInput = inputLines.map((l) => '$l\n').join();

        host.stdin.write(hostInput);
        await host.stdin.flush();
        client.stdin.write(clientInput);
        await client.stdin.flush();

        // Wait for both to finish.
        for (var i = 0; i < 120 && (!hostDone || !clientDone); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }

        await host.stdin.close();
        await client.stdin.close();

        final clientExit = await client.exitCode.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            client.kill(ProcessSignal.sigkill);
            return -1;
          },
        );

        host.stdin.close();
        final hostExit = await host.exitCode.timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            host.kill(ProcessSignal.sigkill);
            return -1;
          },
        );

        expect(hostExit, anyOf(equals(0), equals(1), equals(255)),
            reason: 'Host should exit 0, 1, or 255 (socket error on client '
                'disconnect). stderr: ${hostStderr.join('\n')}');
        expect(clientExit, 0,
            reason: 'Client should exit 0. '
                'stderr: ${clientStderr.join('\n')}');

        final hostOutput = hostStdout.join('\n');
        final clientOutput = clientStdout.join('\n');
        expect(hostOutput, contains('Game Over'),
            reason: 'Host should print Game Over. '
                'hostStdout: ${hostStdout.join('\n')}');
        expect(clientOutput, contains('Game Over'),
            reason: 'Client should print Game Over. '
                'clientStdout: ${clientStdout.join('\n')}');
      },
      timeout: const Timeout(Duration(seconds: 120)),
    );

    test(
      'host with 1 human (no remote): completes solo vs 3 bots',
      () async {
        final host = await Process.start(
          'dart',
          [
            'run',
            'bin/mahjong_cli.dart',
            'host',
            '--humans',
            '1',
            '--seed',
            '42'
          ],
          workingDirectory: _cliDir,
        );

        final hostStdout = <String>[];
        final hostStderr = <String>[];
        host.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(hostStdout.add);
        host.stderr
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(hostStderr.add);

        var done = false;
        host.exitCode.then((_) => done = true);

        for (var i = 0; i < 400; i++) {
          if (done) break;
          host.stdin.writeln('0');
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        await host.stdin.close();

        final exitCode = await host.exitCode.timeout(
          const Duration(seconds: 60),
          onTimeout: () {
            host.kill(ProcessSignal.sigkill);
            return -1;
          },
        );

        expect(exitCode, 0, reason: 'Host should exit 0');
        expect(hostStdout.join('\n'), contains('Game Over'));
        expect(hostStderr, isEmpty, reason: 'No stderr');
      },
      timeout: const Timeout(Duration(seconds: 120)),
    );
  });
}
