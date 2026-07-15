import 'dart:async';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';

/// Host-side [Player] adapter that bridges a remote client over [HostServer].
///
/// `requestAction(view)` sends a [ViewEvent] to the remote client via
/// [HostServer.sendTo] and awaits the client's [Action] via
/// [HostServer.actionFor]. `notify(event)` sends a [GameEventMessage] via
/// [HostServer.sendTo].
///
/// The remote client must be connected and assigned to [seat] on the
/// [HostServer] before this adapter is used.
class NetClientPlayer implements Player {
  @override
  final Seat seat;
  final HostServer _host;
  final Duration _timeout;

  NetClientPlayer(this.seat, this._host, {Duration? timeout})
      : _timeout = timeout ?? const Duration(seconds: 60);

  @override
  Future<Action> requestAction(View view) async {
    final viewWithTimeout = view.actionTimeoutSeconds == null
        ? view.withTimeoutSeconds(_timeout.inSeconds)
        : view;
    try {
      _host.sendTo(seat, ViewEvent(viewWithTimeout));
    } catch (_) {
      throw StateError('Client $seat disconnected');
    }
    final clientAction = await _host.actionFor(seat).timeout(
          _timeout,
          onTimeout: () => throw TimeoutException(
              'Client $seat did not respond to requestAction within $_timeout'),
        );
    if (clientAction is ActionMessage) {
      return clientAction.action;
    }
    throw StateError('Client $seat sent unexpected message: $clientAction');
  }

  @override
  void notify(GameEvent event) {
    try {
      _host.sendTo(seat, GameEventMessage(event));
    } catch (_) {
      // Client may have disconnected; ignore write errors on notify.
    }
  }
}
