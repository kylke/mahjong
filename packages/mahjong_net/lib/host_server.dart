import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/protocol.dart';

/// TCP server that manages connections to 1–3 remote clients.
///
/// Each client is assigned a [Seat]. The host sends [ServerEvent]s to
/// clients and receives [ClientAction]s back.
class HostServer {
  ServerSocket? _serverSocket;
  final Map<Seat, _ClientConnection> _connections = {};
  final StreamController<Seat> _disconnectController =
      StreamController<Seat>.broadcast();
  int _port = 0;

  int get port => _port;
  bool get isRunning => _serverSocket != null;

  /// Stream of incoming socket connections.
  Stream<Socket> get onConnection => _serverSocket ?? const Stream.empty();

  /// Stream of seats whose client has disconnected.
  Stream<Seat> get onDisconnect => _disconnectController.stream;

  /// Start listening for TCP connections on [port]. Use 0 for an ephemeral port.
  ///
  /// [address] defaults to [InternetAddress.anyIPv4] (`0.0.0.0`) so the host
  /// accepts connections from other machines on the LAN. Pass
  /// [InternetAddress.loopbackIPv4] for loopback-only tests.
  Future<void> start({required int port, InternetAddress? address}) async {
    _serverSocket = await ServerSocket.bind(
      address ?? InternetAddress.anyIPv4,
      port,
    );
    _port = _serverSocket!.port;
  }

  /// Register a connected socket to a seat. Call after the client connects.
  void assignSeat(Seat seat, Socket socket) {
    _connections[seat]?.close();
    _connections[seat] = _ClientConnection(seat, socket, _disconnectController);
  }

  /// Remove a seat's connection and clean up the socket.
  /// Call after a client has been substituted (e.g. by a bot).
  void removeSeat(Seat seat) {
    final conn = _connections.remove(seat);
    conn?.markRemoved();
    conn?.close();
  }

  /// Send a [ServerEvent] to one specific seat's client.
  void sendTo(Seat seat, ServerEvent event) {
    final conn = _connections[seat];
    if (conn != null) {
      conn.send(event);
    }
  }

  /// Broadcast a [ServerEvent] to all connected clients.
  void broadcast(ServerEvent event) {
    for (final conn in _connections.values) {
      conn.send(event);
    }
  }

  /// Await the next [ClientAction] from [seat]'s client.
  Future<ClientAction> actionFor(Seat seat) {
    final conn = _connections[seat];
    if (conn == null) {
      throw StateError('No client connected for seat $seat');
    }
    return conn.nextAction();
  }

  /// Whether a client is connected for [seat].
  bool hasClient(Seat seat) => _connections.containsKey(seat);

  /// Close all connections and stop listening.
  Future<void> close() async {
    final conns = _connections.values.toList();
    _connections.clear();
    for (final conn in conns) {
      conn.markRemoved();
      conn.close();
    }
    await _serverSocket?.close();
    _serverSocket = null;
    await _disconnectController.close();
  }
}

/// Manages a single client's TCP connection.
class _ClientConnection {
  final Seat seat;
  final Socket _socket;
  final StreamController<Seat> _disconnectController;
  final List<ClientAction> _pendingActions = [];
  Completer<ClientAction>? _completer;
  bool _disconnected = false;
  bool _removeNotified = false;
  bool _explicitlyRemoved = false;

  _ClientConnection(this.seat, this._socket, this._disconnectController) {
    _socket
        .cast<List<int>>()
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .listen(_onLine, onDone: _onDone, onError: _onError);
  }

  void send(ServerEvent event) {
    if (_disconnected) return;
    try {
      _socket.writeln(encode(event));
    } catch (_) {
      _onDisconnectDetected();
    }
  }

  Future<ClientAction> nextAction() {
    if (_disconnected) {
      return Future.error(StateError('Client $seat is disconnected'));
    }
    if (_pendingActions.isNotEmpty) {
      return Future.value(_pendingActions.removeAt(0));
    }
    if (_completer != null && !_completer!.isCompleted) {
      return Future.error(
          StateError('A nextAction call is already pending for seat $seat'));
    }
    _completer = Completer<ClientAction>();
    return _completer!.future;
  }

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    try {
      final action = decodeClientAction(line);
      if (_completer != null && !_completer!.isCompleted) {
        _completer!.complete(action);
        _completer = null;
      } else {
        _pendingActions.add(action);
      }
    } catch (e) {
      stderr.writeln('Malformed message from seat $seat: $e -> $line');
    }
  }

  void _onDone() {
    _onDisconnectDetected();
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.completeError(StateError('Client $seat disconnected'));
      _completer = null;
    }
  }

  void _onError(Object e) {
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.completeError(e);
      _completer = null;
    }
    _onDisconnectDetected();
  }

  void _onDisconnectDetected() {
    _disconnected = true;
    if (!_removeNotified && !_explicitlyRemoved) {
      _removeNotified = true;
      _disconnectController.add(seat);
    }
  }

  void markRemoved() {
    _explicitlyRemoved = true;
    _disconnected = true;
  }

  void close() {
    _socket.destroy();
  }
}
