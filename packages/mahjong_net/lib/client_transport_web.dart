import 'dart:async';
import 'dart:js_interop';

import 'package:web/helpers.dart';

import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_net/client_transport.dart';

/// WebSocket client that connects to a host's WebSocket server.
///
/// Used in the browser. The existing wire protocol is line-delimited UTF-8
/// JSON — WebSocket messages are already framed, so each message is one
/// JSON line (no `LineSplitter` needed). Sends [ClientAction]s to the host
/// and receives [ServerEvent]s via the [events] stream.
///
/// Uses `package:web` (the Wasm-ready web interop) instead of the
/// deprecated `dart:html`.
class WebSocketClientTransport implements ClientTransport {
  WebSocket? _ws;
  StreamController<ServerEvent> _eventController =
      StreamController<ServerEvent>.broadcast();

  @override
  Stream<ServerEvent> get events => _eventController.stream;

  @override
  bool get isConnected =>
      _ws != null &&
      _ws!.readyState == WebSocket.OPEN &&
      !_eventController.isClosed;

  @override
  Future<void> connect(String host, int port) async {
    await _cleanup();
    _eventController = StreamController<ServerEvent>.broadcast();

    final completer = Completer<void>();
    final url = 'ws://$host:$port';

    try {
      final ws = WebSocket(url);
      _ws = ws;

      ws.onOpen.listen((_) {
        if (!completer.isCompleted) completer.complete();
      });

      ws.onMessage.listen((event) {
        final data = event.data;
        if (data != null) {
          if (data.typeofEquals('string')) {
            _onMessage((data as JSString).toDart);
          }
        }
      });

      ws.onClose.listen((_) {
        _onDone();
      });

      ws.onError.listen((e) {
        if (!completer.isCompleted) {
          completer.completeError(
            StateError('WebSocket connection failed to $url: $e'),
          );
        } else if (!_eventController.isClosed) {
          _eventController.addError(
            StateError('WebSocket error: $e'),
          );
        }
      });
    } catch (e) {
      _ws = null;
      _eventController.addError(e);
      rethrow;
    }

    await completer.future;
  }

  @override
  void send(ClientAction action) {
    _ws?.send(encodeClientAction(action).toJS);
  }

  void _onMessage(String message) {
    if (message.trim().isEmpty) return;
    try {
      _eventController.add(decodeServerEvent(message));
    } catch (e) {
      if (!_eventController.isClosed) _eventController.addError(e);
    }
  }

  void _onDone() {
    _ws = null;
    if (!_eventController.isClosed) _eventController.close();
  }

  Future<void> _cleanup() async {
    _ws?.close();
    _ws = null;
    if (!_eventController.isClosed) {
      await _eventController.close();
    }
  }

  @override
  Future<void> close() async {
    await _cleanup();
  }
}

/// Factory for the conditional import — returns a WebSocket transport.
ClientTransport createClientTransport() => WebSocketClientTransport();