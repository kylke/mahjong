import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/protocol.dart';

/// Server that manages connections to 1–3 remote clients over TCP and/or
/// WebSocket.
///
/// Each client is assigned a [Seat]. The host sends [ServerEvent]s to
/// clients and receives [ClientAction]s back.
///
/// On io platforms (mobile, desktop, CLI), the server listens for both:
/// - **TCP** connections on [port] (raw `Socket`, for CLI/mobile clients)
/// - **WebSocket** connections on [wsPort] (for browser clients)
///
/// If [wsPort] is null, no WebSocket listener is started (CLI host mode
/// defaults to TCP-only). If [wsPort] is 0, an ephemeral port is used.
class HostServer {
  ServerSocket? _serverSocket;
  HttpServer? _httpServer;
  final Map<Seat, _ClientConnection> _connections = {};
  final List<HostConnection> _unassigned = [];
  final StreamController<Seat> _disconnectController =
      StreamController<Seat>.broadcast();
  final StreamController<HostConnection> _connectionController =
      StreamController<HostConnection>();
  StreamSubscription<Socket>? _tcpSub;
  StreamSubscription<HttpRequest>? _httpSub;
  int _port = 0;
  int _wsPort = 0;

  int get port => _port;
  int get wsPort => _wsPort;
  bool get isRunning => _serverSocket != null || _httpServer != null;

  /// Stream of incoming client connections (TCP or WebSocket).
  Stream<HostConnection> get onConnection => _connectionController.stream;

  /// Stream of seats whose client has disconnected.
  Stream<Seat> get onDisconnect => _disconnectController.stream;

  /// Start listening for connections.
  ///
  /// [port] — TCP port (0 for ephemeral). Always starts a TCP listener.
  /// [wsPort] — WebSocket port (0 for ephemeral, null to skip WS).
  /// [address] defaults to [InternetAddress.anyIPv4] (`0.0.0.0`).
  Future<void> start({
    required int port,
    int? wsPort,
    InternetAddress? address,
  }) async {
    final bindAddress = address ?? InternetAddress.anyIPv4;

    _serverSocket = await ServerSocket.bind(bindAddress, port);
    _port = _serverSocket!.port;
    _tcpSub = _serverSocket!.listen(_onTcpConnection);

    if (wsPort != null) {
      _httpServer = await HttpServer.bind(bindAddress, wsPort);
      _wsPort = _httpServer!.port;
      _httpSub = _httpServer!.listen(_onHttpRequest);
    }
  }

  void _onTcpConnection(Socket socket) {
    if (_connectionController.isClosed) {
      socket.destroy();
      return;
    }
    final conn = _TcpHostConnection(socket);
    _unassigned.add(conn);
    _connectionController.add(conn);
  }

  void _onHttpRequest(HttpRequest request) {
    if (_connectionController.isClosed) {
      request.response.close();
      return;
    }
    WebSocketTransformer.upgrade(request).then((ws) {
      final conn = _WsHostConnection(ws);
      _unassigned.add(conn);
      _connectionController.add(conn);
    }).catchError((_) {
      request.response.statusCode = HttpStatus.badRequest;
      request.response.close();
    });
  }

  /// Register a connected client to a seat. Call after the client connects.
  void assignSeat(Seat seat, HostConnection connection) {
    _unassigned.remove(connection);
    _connections[seat]?.close();
    _connections[seat] = _ClientConnection(seat, connection, _disconnectController);
  }

  /// Remove a seat's connection and clean up.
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
    final unassigned = _unassigned.toList();
    _unassigned.clear();
    for (final conn in unassigned) {
      conn.close();
    }
    await _tcpSub?.cancel();
    _tcpSub = null;
    await _httpSub?.cancel();
    _httpSub = null;
    await _serverSocket?.close();
    _serverSocket = null;
    await _httpServer?.close();
    _httpServer = null;
    unawaited(_connectionController.close());
    unawaited(_disconnectController.close());
  }
}

/// Manages a single client's connection (TCP or WebSocket).
class _ClientConnection {
  final Seat seat;
  final HostConnection _connection;
  final StreamController<Seat> _disconnectController;
  final List<ClientAction> _pendingActions = [];
  Completer<ClientAction>? _completer;
  bool _disconnected = false;
  bool _removeNotified = false;
  bool _explicitlyRemoved = false;
  StreamSubscription<ClientAction>? _actionSub;
  StreamSubscription<void>? _doneSub;

  _ClientConnection(this.seat, this._connection, this._disconnectController) {
    _actionSub = _connection.actions.listen(
      _onAction,
      onError: _onError,
      onDone: _onDone,
    );
    _doneSub = _connection.onDone.listen((_) => _onDone());
  }

  void send(ServerEvent event) {
    if (_disconnected) return;
    try {
      _connection.send(event);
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

  void _onAction(ClientAction action) {
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.complete(action);
      _completer = null;
    } else {
      _pendingActions.add(action);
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
    _actionSub?.cancel();
    _doneSub?.cancel();
    _connection.close();
  }
}

/// TCP-based [HostConnection] wrapping a `dart:io` `Socket`.
class _TcpHostConnection implements HostConnection {
  final Socket _socket;
  final StreamController<ClientAction> _actionController =
      StreamController<ClientAction>();
  late final StreamSubscription<String> _sub;

  _TcpHostConnection(this._socket) {
    _sub = _socket
        .cast<List<int>>()
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (line.trim().isEmpty) return;
            try {
              _actionController.add(decodeClientAction(line));
            } catch (e) {
              stderr.writeln('Malformed message: $e -> $line');
            }
          },
          onDone: () {
            if (!_actionController.isClosed) _actionController.close();
          },
          onError: (Object e) {
            if (!_actionController.isClosed) _actionController.addError(e);
          },
        );
  }

  @override
  Stream<ClientAction> get actions => _actionController.stream;

  @override
  Stream<void> get onDone =>
      _actionController.done.then((_) {}).asStream();

  @override
  void send(ServerEvent event) {
    _socket.writeln(encode(event));
  }

  @override
  void close() {
    _sub.cancel();
    _socket.destroy();
    if (!_actionController.isClosed) _actionController.close();
  }
}

/// WebSocket-based [HostConnection] wrapping a `dart:io` `WebSocket`.
class _WsHostConnection implements HostConnection {
  final WebSocket _ws;
  final StreamController<ClientAction> _actionController =
      StreamController<ClientAction>();
  late final StreamSubscription<dynamic> _sub;

  _WsHostConnection(this._ws) {
    _sub = _ws.listen(
      (data) {
        if (data is String) {
          if (data.trim().isEmpty) return;
          try {
            _actionController.add(decodeClientAction(data));
          } catch (e) {
            stderr.writeln('Malformed WS message: $e -> $data');
          }
        }
      },
      onDone: () {
        if (!_actionController.isClosed) _actionController.close();
      },
      onError: (Object e) {
        if (!_actionController.isClosed) _actionController.addError(e);
      },
    );
  }

  @override
  Stream<ClientAction> get actions => _actionController.stream;

  @override
  Stream<void> get onDone =>
      _actionController.done.then((_) {}).asStream();

  @override
  void send(ServerEvent event) {
    _ws.add(encode(event));
  }

  @override
  void close() {
    _sub.cancel();
    _ws.close();
    if (!_actionController.isClosed) _actionController.close();
  }
}