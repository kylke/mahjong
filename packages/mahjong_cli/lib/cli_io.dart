import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';
import 'package:mahjong_cli/cli_view.dart';

/// Reads lines of text from an input source.
///
/// The default implementation wraps [Stdin] in an async line stream so that
/// awaiting a line does not block the Dart event loop. This is essential for
/// host mode where the event loop must remain free to process TCP messages
/// from remote clients while waiting for the local player's input.
///
/// For testing, [LineReader.fromLines] provides a pre-seeded queue of input
/// lines, and [LineReader.fromStream] wraps any stream.
abstract class LineReader {
  /// Reads the next line, or `null` if the stream is done.
  Future<String?> readLine();

  /// Closes the reader.
  void close();

  /// Creates a [LineReader] from a [Stdin].
  ///
  /// Wraps stdin in an async line stream that does not block the event loop.
  /// This is essential for host mode where the event loop must remain free to
  /// process TCP messages from remote clients while waiting for local input.
  factory LineReader.fromStdin(Stdin stdin) => _StdinLineReader(stdin);

  /// Creates a [LineReader] from a fixed list of input lines (for testing).
  factory LineReader.fromLines(List<String> lines) =>
      _BufferedLineReader(lines);

  /// Creates a [LineReader] from an arbitrary line stream (for testing).
  factory LineReader.fromStream(Stream<String> stream) =>
      _StreamLineReader(stream);
}

/// Prompts the user for an action via [reader]/[stdout].
///
/// Renders the hand and appropriate menu (discard, claim, or kong), reads
/// input, and returns the corresponding [Action]. Used by [CliPlayer]
/// (local mode), [CliClientSession] (client mode), and [CliHostSession]
/// (host mode).
Future<Action> promptAction(
  View view,
  Seat seat,
  LineReader reader,
  IOSink stdout,
) async {
  while (true) {
    stdout.writeln();
    final turnLabel = view.currentTurn == seat ? 'Your turn' : 'Waiting';
    stdout.writeln('--- $turnLabel (wall: ${view.wallRemaining}) ---');
    stdout.writeln(CliView.renderHand(
      view.concealed,
      view.melds,
      view.flowers,
      drawnTile: view.lastDrawnTile,
    ));

    if (view.isClaimWindow) {
      return _readClaimAction(view, reader, stdout);
    }

    final canHu = const HuDetector().isWinning(view.hand);
    final canKong = _hasDeclareKong(view) || _hasAddKong(view);

    final input = await _promptWithCountdown(
      view,
      reader,
      stdout,
      CliView.renderDiscardMenu(view.concealed, canHu, canKong),
    );

    if (input == null) {
      final sorted = [...view.concealed]..sort();
      return Discard(sorted.first);
    }

    if (input == 'h' && canHu) {
      return const Hu();
    }

    if (input == 'k' && canKong) {
      return _readKongAction(view, reader, stdout);
    }

    final index = int.tryParse(input);
    if (index != null && index >= 0 && index < view.concealed.length) {
      final sorted = [...view.concealed]..sort();
      return Discard(sorted[index]);
    }

    stdout.writeln('Invalid input. Please try again.');
  }
}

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

// ---- Private helpers -------------------------------------------------------

/// Prints [prompt] and reads a line from [reader], showing a live countdown
/// timer above the prompt when [view.actionTimeoutSeconds] is set.
///
/// Layout (countdown on top, prompt + input at the bottom):
/// ```
/// ⏱ 28s remaining
/// Your turn. Choose an action:
///   0) discard m1
///   ...
/// > _
/// ```
///
/// The countdown line is overwritten each second using ANSI cursor
/// movement. When input arrives, the countdown line is cleared. If no
/// timeout is set, prints the prompt directly with no countdown.
Future<String?> _promptWithCountdown(
  View view,
  LineReader reader,
  IOSink stdout,
  String prompt,
) async {
  final totalSeconds = view.actionTimeoutSeconds;
  if (totalSeconds == null || totalSeconds <= 0) {
    stdout.write(prompt);
    return reader.readLine();
  }

  var remaining = totalSeconds;

  // Print countdown line first, then the prompt below it.
  stdout.writeln('⏱ ${remaining}s remaining');
  stdout.write(prompt);

  final inputCompleter = Completer<String?>();
  unawaited(reader.readLine().then((line) {
    if (!inputCompleter.isCompleted) inputCompleter.complete(line);
  }));

  // Number of lines the prompt occupies (for cursor movement).
  final promptLines = '\n'.allMatches(prompt).length;

  final timer = Timer.periodic(const Duration(seconds: 1), (_) {
    remaining--;
    // Move up past the prompt lines + 1 (to the countdown line),
    // overwrite it, then move back down.
    final up = promptLines + 1;
    if (remaining > 0) {
      stdout
          .write('\u001B[${up}A\r⏱ ${remaining}s remaining    \u001B[${up}B\r');
    } else {
      stdout.write("\u001B[${up}A\r⏱ Time's up!           \u001B[${up}B\r");
    }
  });

  try {
    final input = await inputCompleter.future;
    // Clear the countdown line.
    stdout.write(
        '\u001B[${promptLines + 1}A\r\u001B[K\u001B[${promptLines + 1}B\r');
    return input;
  } finally {
    timer.cancel();
  }
}

Future<Action> _readClaimAction(
  View view,
  LineReader reader,
  IOSink stdout,
) async {
  final claims = view.claims;
  if (claims == null) return const Pass();

  final input = await _promptWithCountdown(
    view,
    reader,
    stdout,
    CliView.renderClaimMenu(view),
  );

  switch (input) {
    case 'h':
      if (claims.canHu) return const Hu();
      stdout.writeln('You cannot hu right now.');
      return const Pass();
    case 'p':
      if (claims.canPung) return ClaimPung(view.lastDiscard!);
      stdout.writeln('You cannot pung right now.');
      return const Pass();
    case 'g':
      if (claims.canKong) return ClaimKong(view.lastDiscard!);
      stdout.writeln('You cannot kong right now.');
      return const Pass();
    case 's':
      return const Pass();
  }

  if (input != null && input.startsWith('c')) {
    final idx = int.tryParse(input.substring(1));
    if (idx != null && idx >= 0 && idx < claims.chowMelds.length) {
      return ClaimChow(view.lastDiscard!, claims.chowMelds[idx]);
    }
  }

  stdout.writeln('Invalid claim. Passing.');
  return const Pass();
}

Future<Action> _readKongAction(
  View view,
  LineReader reader,
  IOSink stdout,
) async {
  final hand = view.hand;
  final declareKongable = <Tile>[];
  for (final t in view.concealed) {
    if (declareKongable.contains(t)) continue;
    if (canDeclareKong(hand, t)) declareKongable.add(t);
  }

  final addKongable = <Tile>[];
  for (final t in view.concealed) {
    if (addKongable.contains(t)) continue;
    if (canAddKong(hand, t)) addKongable.add(t);
  }

  stdout.writeln('Kong options:');
  var idx = 0;
  for (final t in declareKongable) {
    stdout.writeln('  $idx) declare kong ${t.shortName} (concealed)');
    idx++;
  }
  for (final t in addKongable) {
    stdout.writeln('  $idx) add kong ${t.shortName} (to existing pung)');
    idx++;
  }
  stdout.write('> ');
  final input = await reader.readLine();
  final index = int.tryParse(input ?? '');

  if (index != null && index >= 0 && index < declareKongable.length) {
    return DeclareKong(declareKongable[index]);
  }
  final addIdx = index != null ? index - declareKongable.length : null;
  if (addIdx != null && addIdx >= 0 && addIdx < addKongable.length) {
    return AddKong(addKongable[addIdx]);
  }

  stdout.writeln('Invalid kong selection. Discarding first tile.');
  return Discard(view.concealed.first);
}

bool _hasDeclareKong(View view) {
  for (final t in view.concealed) {
    if (canDeclareKong(view.hand, t)) return true;
  }
  return false;
}

bool _hasAddKong(View view) {
  for (final t in view.concealed) {
    if (canAddKong(view.hand, t)) return true;
  }
  return false;
}

/// A [LineReader] that wraps [Stdin] in an async line stream.
class _StdinLineReader implements LineReader {
  final List<Completer<String?>> _pending = [];
  final List<String> _buffer = [];
  bool _done = false;
  late final StreamSubscription<String> _subscription;

  _StdinLineReader(Stdin stdin) {
    _subscription = stdin
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .listen(
          _onLine,
          onDone: _onDone,
          onError: _onError,
        );
  }

  void _onLine(String line) {
    if (_pending.isNotEmpty) {
      _pending.removeAt(0).complete(line);
    } else {
      _buffer.add(line.trim());
    }
  }

  void _onDone() {
    _done = true;
    for (final c in _pending) {
      c.complete(null);
    }
    _pending.clear();
  }

  void _onError(Object e) {
    if (_pending.isNotEmpty) {
      _pending.removeAt(0).completeError(e);
    }
  }

  @override
  Future<String?> readLine() {
    if (_buffer.isNotEmpty) {
      return Future.value(_buffer.removeAt(0));
    }
    if (_done) {
      return Future.value(null);
    }
    final completer = Completer<String?>();
    _pending.add(completer);
    return completer.future;
  }

  @override
  void close() {
    _subscription.cancel();
    _done = true;
    for (final c in _pending) {
      c.complete(null);
    }
    _pending.clear();
  }
}

/// A [LineReader] backed by a fixed list of input lines (for testing).
class _BufferedLineReader implements LineReader {
  final List<String> _lines;
  int _index = 0;

  _BufferedLineReader(List<String> lines) : _lines = List.of(lines);

  @override
  Future<String?> readLine() async {
    if (_index < _lines.length) {
      return _lines[_index++];
    }
    return null;
  }

  @override
  void close() {}
}

/// A [LineReader] backed by a stream (for testing).
class _StreamLineReader implements LineReader {
  final List<Completer<String?>> _pending = [];
  final List<String> _buffer = [];
  bool _done = false;
  late final StreamSubscription<String> _subscription;

  _StreamLineReader(Stream<String> stream) {
    _subscription = stream.listen(
      _onLine,
      onDone: _onDone,
      onError: _onError,
    );
  }

  void _onLine(String line) {
    if (_pending.isNotEmpty) {
      _pending.removeAt(0).complete(line.trim());
    } else {
      _buffer.add(line.trim());
    }
  }

  void _onDone() {
    _done = true;
    while (_pending.isNotEmpty) {
      _pending.removeAt(0).complete(null);
    }
  }

  void _onError(Object e) {
    if (_pending.isNotEmpty) {
      _pending.removeAt(0).completeError(e);
    }
  }

  @override
  Future<String?> readLine() {
    if (_buffer.isNotEmpty) {
      return Future.value(_buffer.removeAt(0));
    }
    if (_done) {
      return Future.value(null);
    }
    final completer = Completer<String?>();
    _pending.add(completer);
    return completer.future;
  }

  @override
  void close() {
    _subscription.cancel();
    _done = true;
    for (final c in _pending) {
      c.complete(null);
    }
    _pending.clear();
  }
}
