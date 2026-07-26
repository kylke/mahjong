import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// The CLI package directory (where bin/mahjong_cli.dart lives).
final cliDir = Directory.current.path;

/// A handle to a spawned CLI process with buffered stdout/stderr.
class CliProcess {
  final Process process;
  final List<String> stdoutLines = [];
  final List<String> stderrLines = [];
  final _StdoutReader _reader;

  CliProcess._(this.process, this._reader) {
    _reader.onLine = (line) {
      stdoutLines.add(line);
    };
  }

  void writeLine(String line) {
    process.stdin.writeln(line);
  }

  Future<int> exitCode() => process.exitCode;

  void kill() => process.kill(ProcessSignal.sigkill);

  String get stdoutText => stdoutLines.join('\n');

  String get stderrText => stderrLines.join('\n');

  /// Waits until the reader's raw buffer ends with [marker] (e.g. `> `),
  /// then returns all complete lines accumulated so far. The marker itself
  /// is consumed from the buffer. Returns null if stdout closes before
  /// the marker appears.
  Future<List<String>?> waitForMarker(String marker,
      {Duration timeout = const Duration(seconds: 30)}) {
    return _reader.waitForMarker(marker, timeout: timeout);
  }

  /// Waits until a complete stdout line matches [pattern], then returns all
  /// complete lines accumulated so far. Returns null if stdout closes
  /// before a matching line appears.
  Future<List<String>?> waitForLine(RegExp pattern,
      {Duration timeout = const Duration(seconds: 30)}) {
    return _reader.waitForLine(pattern, timeout: timeout);
  }

  /// The raw accumulated buffer (incomplete text not yet split into lines).
  String get rawBuffer => _reader.bufferString;
}

/// Reads process stdout as a raw byte stream, accumulating text and splitting
/// into complete lines. Detects prompt markers (e.g. `> `) that are written
/// without a trailing newline by checking the buffer tail on every byte chunk.
class _StdoutReader {
  final StringBuffer _buffer = StringBuffer();
  final List<String> _completeLines = [];
  bool _done = false;
  void Function(String line)? onLine;
  final _Utf8ChunkDecoder _decoder = _Utf8ChunkDecoder();

  _StdoutReader(Stream<List<int>> stdout) {
    stdout.listen(
      (bytes) {
        _buffer.write(_decoder.decode(bytes));
        _drainCompleteLines();
      },
      onDone: () {
        _drainCompleteLines();
        if (_buffer.isNotEmpty) {
          final last = _buffer.toString();
          _buffer.clear();
          if (onLine != null) onLine!(last);
        }
        _done = true;
      },
    );
  }

  String get bufferString => _buffer.toString();

  void _drainCompleteLines() {
    while (true) {
      final text = _buffer.toString();
      final idx = text.indexOf('\n');
      if (idx < 0) break;
      final line = text.substring(0, idx);
      // Keep only the remainder after the first newline, avoiding O(n²)
      // clear+rewrite of the whole buffer on every line.
      _buffer.clear();
      _buffer.write(text.substring(idx + 1));
      _completeLines.add(line);
      if (onLine != null) onLine!(line);
    }
  }

  Future<List<String>?> waitForMarker(String marker,
      {Duration timeout = const Duration(seconds: 30)}) async {
    // Check if marker is already present.
    if (_buffer.toString().endsWith(marker)) {
      _consumeMarker(marker);
      return List.of(_completeLines);
    }

    final completer = Completer<List<String>?>();

    // Poll the buffer until the marker appears or stdout closes.
    late StreamSubscription<void> sub;
    final pollStream = Stream<void>.periodic(const Duration(milliseconds: 20));
    sub = pollStream.listen((_) {
      if (_buffer.toString().endsWith(marker)) {
        sub.cancel();
        _consumeMarker(marker);
        if (!completer.isCompleted) completer.complete(List.of(_completeLines));
      } else if (_done) {
        sub.cancel();
        if (!completer.isCompleted) completer.complete(null);
      }
    });

    return completer.future.timeout(timeout, onTimeout: () {
      sub.cancel();
      return null;
    });
  }

  void _consumeMarker(String marker) {
    final text = _buffer.toString();
    if (text.endsWith(marker)) {
      final before = text.substring(0, text.length - marker.length);
      _buffer.clear();
      _buffer.write(before);
    }
  }

  void consumeMarker(String marker) => _consumeMarker(marker);

  Future<List<String>?> waitForLine(RegExp pattern,
      {Duration timeout = const Duration(seconds: 30)}) async {
    // Check existing complete lines first.
    if (_completeLines.any(pattern.hasMatch)) {
      return List.of(_completeLines);
    }

    final completer = Completer<List<String>?>();

    late StreamSubscription<void> sub;
    final poll = Stream<void>.periodic(const Duration(milliseconds: 20));
    sub = poll.listen((_) {
      if (_completeLines.any(pattern.hasMatch)) {
        sub.cancel();
        if (!completer.isCompleted) completer.complete(List.of(_completeLines));
      } else if (_done) {
        sub.cancel();
        if (!completer.isCompleted) completer.complete(null);
      }
    });

    return completer.future.timeout(timeout, onTimeout: () {
      sub.cancel();
      return null;
    });
  }
}

/// Spawns the CLI with [args] and returns a [CliProcess].
Future<CliProcess> spawnCli(List<String> args) async {
  final proc = await Process.start(
    'dart',
    ['run', 'bin/mahjong_cli.dart', ...args],
    workingDirectory: cliDir,
  );
  final reader = _StdoutReader(proc.stdout);
  final cli = CliProcess._(proc, reader);
  proc.stderr
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(cli.stderrLines.add);
  return cli;
}

/// The kind of prompt the CLI is currently showing.
enum PromptKind { discardMenu, claimMenu, kongMenu, none }

/// Detects what kind of prompt is represented by the accumulated stdout
/// lines.
PromptKind detectPrompt(List<String> lines) {
  for (var i = lines.length - 1; i >= 0; i--) {
    final line = lines[i];
    if (line.contains('Your turn. Choose an action:')) {
      return PromptKind.discardMenu;
    }
    if (line.contains('Select tile to kong:') ||
        line.contains('Kong options:')) {
      return PromptKind.kongMenu;
    }
    if (line.contains('You can:') || line.contains('No discard to claim.')) {
      return PromptKind.claimMenu;
    }
  }
  return PromptKind.none;
}

/// Picks a deterministic input for the current prompt, favoring actions that
/// exercise vocabulary coverage.
///
/// Priority:
/// - Own turn (discard menu): `h` (hu) > `k` (kong, once per hand) > `0` (discard).
/// - Claim window: `h` > `p` > `g` > `c0` > `s` (skip).
/// - Kong menu: `0` (first kong option).
String pickInput(
  List<String> lines,
  PromptKind kind,
  Set<String> vocabSeen,
  bool kongUsed,
) {
  final text = lines.join('\n');
  switch (kind) {
    case PromptKind.discardMenu:
      if (text.contains('h) hu')) {
        vocabSeen.add('h');
        return 'h';
      }
      if (text.contains('k) kong') && !kongUsed) {
        vocabSeen.add('k');
        return 'k';
      }
      vocabSeen.add('0');
      return '0';
    case PromptKind.claimMenu:
      if (text.contains('h) hu')) {
        vocabSeen.add('h');
        return 'h';
      }
      if (text.contains('p) pung')) {
        vocabSeen.add('p');
        return 'p';
      }
      if (text.contains('g) kong')) {
        vocabSeen.add('g');
        return 'g';
      }
      if (text.contains('c0) chow')) {
        vocabSeen.add('c0');
        return 'c0';
      }
      vocabSeen.add('s');
      return 's';
    case PromptKind.kongMenu:
      vocabSeen.add('k');
      return '0';
    case PromptKind.none:
      throw StateError('pickInput called with PromptKind.none');
  }
}

/// Parsed RESULT line from CLI stdout.
class CliResult {
  final String winner;
  final String winType;
  final int tai;
  final Map<String, int> payments;
  final String nextDealer;
  final int lianZhuang;

  CliResult({
    required this.winner,
    required this.winType,
    required this.tai,
    required this.payments,
    required this.nextDealer,
    required this.lianZhuang,
  });

  @override
  String toString() =>
      'CliResult(winner=$winner, winType=$winType, tai=$tai, '
      'payments=$payments, nextDealer=$nextDealer, lianZhuang=$lianZhuang)';
}

/// Parses a `RESULT ...` machine-readable line.
CliResult? parseResultLine(String line) {
  if (!line.startsWith('RESULT ')) return null;
  final parts = line.substring('RESULT '.length).split(' ');
  String? winner, winType, nextDealer;
  int tai = 0, lianZhuang = 0;
  final payments = <String, int>{};
  for (final part in parts) {
    final eq = part.indexOf('=');
    if (eq < 0) continue;
    final key = part.substring(0, eq);
    final value = part.substring(eq + 1);
    switch (key) {
      case 'winner':
        winner = value;
      case 'winType':
        winType = value;
      case 'tai':
        tai = int.tryParse(value) ?? 0;
      case 'payments':
        for (final p in value.split(',')) {
          final colon = p.indexOf(':');
          if (colon < 0) continue;
          final seatName = p.substring(0, colon);
          final amount = int.tryParse(p.substring(colon + 1)) ?? 0;
          payments[seatName] = amount;
        }
      case 'nextDealer':
        nextDealer = value;
      case 'lianZhuang':
        lianZhuang = int.tryParse(value) ?? 0;
    }
  }
  if (winner == null || winType == null || nextDealer == null) return null;
  return CliResult(
    winner: winner,
    winType: winType,
    tai: tai,
    payments: payments,
    nextDealer: nextDealer,
    lianZhuang: lianZhuang,
  );
}

/// Asserts the standard invariants on a [CliResult]:
/// - valid winType (selfDraw, dealIn, or draw)
/// - tai <= 10
/// - payments sum to 0
void assertResultInvariants(CliResult result, {String? context}) {
  final validWinTypes = {'selfDraw', 'dealIn', 'draw'};
  expect(
    validWinTypes.contains(result.winType),
    isTrue,
    reason: 'winType must be valid. $context',
  );
  expect(result.tai, lessThanOrEqualTo(10),
      reason: 'tai must be <= 10. $context');
  final sum = result.payments.values.fold(0, (a, b) => a + b);
  expect(sum, 0, reason: 'payments must sum to 0. $context');
}

/// Drives a [CliProcess] to completion by reading stdout, detecting prompts,
/// picking deterministic inputs, and feeding them on stdin.
///
/// Returns the parsed [CliResult] from the RESULT line.
/// Throws [TimeoutException] if the process doesn't finish within [timeout].
Future<CliResult> driveCliToCompletion(
  CliProcess cli, {
  Duration timeout = const Duration(seconds: 60),
  Set<String>? vocabSeen,
  bool kongUsed = false,
}) async {
  final vocab = vocabSeen ?? <String>{};
  var kongUsedLocal = kongUsed;
  CliResult? result;

  final timer = Stopwatch()..start();

  while (result == null) {
    if (timer.elapsed > timeout) {
      cli.kill();
      throw TimeoutException('CLI did not finish within $timeout. '
          'stdout: ${cli.stdoutText}');
    }

    final remaining = timeout - timer.elapsed;
    // Wait for either a prompt ("> ") or the RESULT line.
    final outcome = await _waitForPromptOrResult(cli, remaining);
    if (outcome == null) break; // stdout closed

    for (final line in outcome.lines) {
      final parsed = parseResultLine(line);
      if (parsed != null) result = parsed;
    }

    if (result != null) break;

    final kind = detectPrompt(outcome.lines);
    if (kind == PromptKind.none) continue;

    final input = pickInput(outcome.lines, kind, vocab, kongUsedLocal);
    if (input == 'k') kongUsedLocal = true;
    cli.writeLine(input);
  }

  await cli.process.stdin.close();

  final exit = await cli.process.exitCode.timeout(
    const Duration(seconds: 10),
    onTimeout: () {
      cli.kill();
      return -1;
    },
  );

  expect(exit, 0, reason: 'CLI should exit 0. stderr: ${cli.stderrText}');
  expect(cli.stderrLines, isEmpty,
      reason: 'stderr should be empty. ${cli.stderrText}');

  for (final line in cli.stdoutLines) {
    final parsed = parseResultLine(line);
    if (parsed != null) result = parsed;
  }

  expect(result, isNotNull,
      reason: 'RESULT line not found in stdout. stdout: ${cli.stdoutText}');
  return result!;
}

class _Outcome {
  final List<String> lines;
  _Outcome(this.lines);
}

/// Waits for either the prompt marker (`> `) or a `RESULT` line to appear in
/// the raw stdout buffer. Returns the accumulated complete lines, or null if
/// stdout closes.
Future<_Outcome?> _waitForPromptOrResult(
  CliProcess cli,
  Duration timeout,
) async {
  final reader = cli._reader;
  final completer = Completer<_Outcome?>();

  bool check() {
    final buf = reader.bufferString;
    if (buf.endsWith('> ')) {
      reader.consumeMarker('> ');
      return true;
    }
    // RESULT lines are written with a newline, so they appear as a complete
    // line in stdoutLines. Check the last emitted line.
    final lines = cli.stdoutLines;
    if (lines.isNotEmpty && lines.last.startsWith('RESULT ')) {
      return true;
    }
    return false;
  }

  if (check()) {
    return _Outcome(List.of(cli.stdoutLines));
  }

  late StreamSubscription<void> sub;
  final poll = Stream<void>.periodic(const Duration(milliseconds: 20));
  sub = poll.listen((_) {
    if (check()) {
      sub.cancel();
      if (!completer.isCompleted) completer.complete(_Outcome(List.of(cli.stdoutLines)));
    }
  });

  return completer.future.timeout(timeout, onTimeout: () {
    sub.cancel();
    return null;
  });
}

/// Decodes UTF-8 byte chunks that may split multi-byte characters across
/// chunk boundaries. Buffers incomplete trailing bytes until the next chunk
/// arrives.
class _Utf8ChunkDecoder {
  final List<int> _pending = [];

  String decode(List<int> bytes) {
    final combined = [..._pending, ...bytes];
    _pending.clear();
    try {
      return utf8.decode(combined);
    } on FormatException {
      // Trailing bytes may be an incomplete multi-byte sequence. Decode all
      // but the last 3 bytes (max UTF-8 sequence length), buffer the rest.
      final safeLen = combined.length > 3 ? combined.length - 3 : 0;
      var cut = safeLen;
      while (cut < combined.length) {
        try {
          final decoded = utf8.decode(combined.sublist(0, cut + 1));
          _pending.addAll(combined.sublist(cut + 1));
          return decoded;
        } on FormatException {
          cut++;
        }
      }
      // Fallback: decode everything with allowMalformed.
      return utf8.decode(combined, allowMalformed: true);
    }
  }
}