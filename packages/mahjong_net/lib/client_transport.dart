import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mahjong_net/protocol.dart';

/// TCP client that connects to a host's [HostServer].
///
/// Sends [ClientAction]s to the host and receives [ServerEvent]s via
/// the [events] stream.
class ClientTransport {
  Socket? _socket;
  final StreamController<ServerEvent> _eventController = StreamController.broadcast();

  /// Stream of [ServerEvent]s received from the host.
  Stream<ServerEvent> get events => _eventController.stream;

  /// Whether the transport is connected.
  bool get isConnected => _socket != null;

  /// Connect to the host at [host]:[port].
  Future<void> connect(String host, int port) async {
    _socket = await Socket.connect(host, port);
    _socket!
        .cast<List<int>>()
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .listen(_onLine, onDone: _onDone, onError: _onError);
  }

  /// Send a [ClientAction] to the host.
  void send(ClientAction action) {
    _socket?.writeln(encodeClientAction(action));
  }

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    try {
      _eventController.add(decodeServerEvent(line));
    } catch (e) {
      _eventController.addError(e);
    }
  }

  void _onDone() {
    _eventController.close();
  }

  void _onError(Object e) {
    _eventController.addError(e);
  }

  /// Disconnect from the host.
  Future<void> close() async {
    await _socket?.close();
    _socket = null;
  }
}