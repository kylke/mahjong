import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_net/client_transport.dart';

/// TCP client that connects to a host's [HostServer] via `dart:io` `Socket`.
///
/// Used on mobile, desktop, and CLI. Sends [ClientAction]s to the host and
/// receives [ServerEvent]s via the [events] stream.
class TcpClientTransport implements ClientTransport {
  Socket? _socket;
  StreamSubscription<String>? _subscription;
  StreamController<ServerEvent> _eventController = StreamController.broadcast();

  @override
  Stream<ServerEvent> get events => _eventController.stream;

  @override
  bool get isConnected => _socket != null && !_eventController.isClosed;

  @override
  Future<void> connect(String host, int port) async {
    await _cleanup();
    _eventController = StreamController.broadcast();
    try {
      final socket = await Socket.connect(host, port);
      _socket = socket;
      _subscription = socket
          .cast<List<int>>()
          .transform(const Utf8Decoder())
          .transform(const LineSplitter())
          .listen(_onLine, onDone: _onDone, onError: _onError);
    } catch (e) {
      _socket = null;
      _eventController.addError(e);
      rethrow;
    }
  }

  @override
  void send(ClientAction action) {
    _socket?.writeln(encodeClientAction(action));
  }

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    try {
      _eventController.add(decodeServerEvent(line));
    } catch (e) {
      if (!_eventController.isClosed) _eventController.addError(e);
    }
  }

  void _onDone() {
    _socket = null;
    if (!_eventController.isClosed) _eventController.close();
  }

  void _onError(Object e) {
    if (!_eventController.isClosed) _eventController.addError(e);
  }

  Future<void> _cleanup() async {
    await _subscription?.cancel();
    _subscription = null;
    await _socket?.close();
    _socket = null;
    if (!_eventController.isClosed) {
      await _eventController.close();
    }
  }

  @override
  Future<void> close() async {
    await _cleanup();
  }
}

/// Factory for the conditional import — returns a TCP transport.
ClientTransport createClientTransport() => TcpClientTransport();
