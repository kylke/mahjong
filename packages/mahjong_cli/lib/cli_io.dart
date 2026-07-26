import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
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
    final timeout = view.actionTimeoutSeconds;
    final timeoutLabel = timeout != null ? ' | ⏱ ${timeout}s' : '';
    stdout.writeln(
        '--- $turnLabel (wall: ${view.wallRemaining})$timeoutLabel ---');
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

    stdout.write(CliView.renderDiscardMenu(view.concealed, canHu, canKong));
    final input = await reader.readLine();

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
  final payments = result.scoreResult?.payments ??
      {for (final s in Seat.values) s: 0};
  final paymentsStr = Seat.values
      .map((s) {
        final p = payments[s] ?? 0;
        final sign = p >= 0 ? '+' : '';
        return '${s.name}:$sign$p';
      })
      .join(',');
  return 'RESULT winner=$winner winType=${result.winType.name} '
      'tai=$tai payments=$paymentsStr '
      'nextDealer=${result.nextDealer.name} '
      'lianZhuang=${result.nextLianZhuangTai}';
}

Future<Action> _readClaimAction(
  View view,
  LineReader reader,
  IOSink stdout,
) async {
  final claims = view.claims;
  if (claims == null) return const Pass();

  stdout.write(CliView.renderClaimMenu(view));
  final input = await reader.readLine();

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
