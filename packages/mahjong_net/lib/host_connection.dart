import 'dart:async';

import 'package:mahjong_net/protocol.dart';

/// A connection to a remote client, abstracted over TCP (`Socket`) and
/// WebSocket (`WebSocket`).
///
/// Used by [HostServer] to manage client connections regardless of the
/// underlying transport. The host sends [ServerEvent]s via [send] and
/// receives [ClientAction]s via [actions].
abstract class HostConnection {
  /// Stream of [ClientAction]s received from the remote client.
  Stream<ClientAction> get actions;

  /// Stream that fires when the connection is closed (cleanly or with error).
  Stream<void> get onDone;

  /// Send a [ServerEvent] to the remote client.
  void send(ServerEvent event);

  /// Close the connection.
  void close();
}
