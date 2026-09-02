import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
