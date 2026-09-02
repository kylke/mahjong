import 'dart:async';

import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_net/client_transport_stub.dart'
    if (dart.library.io) 'package:mahjong_net/client_transport_io.dart'
    if (dart.library.html) 'package:mahjong_net/client_transport_web.dart';

/// Client transport that connects to a host and exchanges [ServerEvent] /
/// [ClientAction] messages.
///
/// Two implementations are selected via conditional imports:
/// - **io** (`dart:io`): TCP `Socket` — used on mobile, desktop, CLI.
/// - **web** (`package:web`): `WebSocket` — used in the browser.
///
/// The factory [ClientTransport] constructor dispatches to the correct
/// implementation at compile time.
abstract class ClientTransport {
  /// Stream of [ServerEvent]s received from the host.
  Stream<ServerEvent> get events;

  /// Whether the transport is connected.
  bool get isConnected;

  /// Connect to the host at [host]:[port].
  Future<void> connect(String host, int port);

  /// Send a [ClientAction] to the host.
  void send(ClientAction action);

  /// Disconnect from the host.
  Future<void> close();

  /// Factory constructor — returns the platform-appropriate implementation.
  factory ClientTransport() => createClientTransport();
}
