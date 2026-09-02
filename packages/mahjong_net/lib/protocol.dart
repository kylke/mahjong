import 'dart:convert';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';

part 'protocol_view_codec.dart';
part 'protocol_action_codec.dart';
part 'protocol_event_codec.dart';

// ---- Wire format ---------------------------------------------------------
//
// Newline-delimited JSON. Each message is one JSON object on one line.
// Messages are tagged with a "type" field:
//
// Server → Client (ServerEvent):
//   {"type":"view","view":{...}}          — full view for the client to act on
//   {"type":"event","event":{...}}        — a GameEvent broadcast
//   {"type":"result","result":{...}}      — final HandResult
//   {"type":"rejected","reason":"..."}    — illegal action rejected
//
// Client → Host (ClientAction):
//   {"type":"action","action":{...}}      — an Action from the client

// ---- ServerEvent (host → client) -----------------------------------------

sealed class ServerEvent {
  const ServerEvent();
  String get type;
  Map<String, dynamic> toJson();

  @override
  String toString() => encode(this);
}

class ViewEvent extends ServerEvent {
  final View view;
  const ViewEvent(this.view);

  @override
  String get type => 'view';
  @override
  Map<String, dynamic> toJson() => {'type': type, 'view': _encodeView(view)};

  @override
  bool operator ==(Object other) => other is ViewEvent && view == other.view;

  @override
  int get hashCode => Object.hash(type, view);
}

class GameEventMessage extends ServerEvent {
  final GameEvent event;
  const GameEventMessage(this.event);

  @override
  String get type => 'event';
  @override
  Map<String, dynamic> toJson() =>
      {'type': type, 'event': _encodeGameEvent(event)};

  @override
  bool operator ==(Object other) =>
      other is GameEventMessage && event == other.event;

  @override
  int get hashCode => Object.hash(type, event);
}

class ResultEvent extends ServerEvent {
  final HandResult result;
  const ResultEvent(this.result);

  @override
  String get type => 'result';
  @override
  Map<String, dynamic> toJson() =>
      {'type': type, 'result': _encodeHandResult(result)};

  @override
  bool operator ==(Object other) =>
      other is ResultEvent && result == other.result;
  @override
  int get hashCode => Object.hash(type, result);
}

class RejectedEvent extends ServerEvent {
  final String reason;
  const RejectedEvent(this.reason);

  @override
  String get type => 'rejected';
  @override
  Map<String, dynamic> toJson() => {'type': type, 'reason': reason};

  @override
  bool operator ==(Object other) =>
      other is RejectedEvent && reason == other.reason;
  @override
  int get hashCode => Object.hash(type, reason);
}

// ---- ClientAction (client → host) ----------------------------------------

sealed class ClientAction {
  const ClientAction();
  String get type;
  Map<String, dynamic> toJson();

  @override
  String toString() => encodeClientAction(this);
}

class ActionMessage extends ClientAction {
  final Action action;
  const ActionMessage(this.action);

  @override
  String get type => 'action';
  @override
  Map<String, dynamic> toJson() =>
      {'type': type, 'action': _encodeAction(action)};

  @override
  bool operator ==(Object other) =>
      other is ActionMessage && action == other.action;
  @override
  int get hashCode => Object.hash(type, action);
}

// ---- Encode / decode (public for testing) --------------------------------

String encode(ServerEvent event) => jsonEncode(event.toJson());
String encodeClientAction(ClientAction action) => jsonEncode(action.toJson());

ServerEvent decodeServerEvent(String line) {
  final json = jsonDecode(line) as Map<String, dynamic>;
  final type = json['type'] as String;
  switch (type) {
    case 'view':
      return ViewEvent(_decodeView(json['view'] as Map<String, dynamic>));
    case 'event':
      return GameEventMessage(
          _decodeGameEvent(json['event'] as Map<String, dynamic>));
    case 'result':
      return ResultEvent(
          _decodeHandResult(json['result'] as Map<String, dynamic>));
    case 'rejected':
      return RejectedEvent(json['reason'] as String);
    default:
      throw FormatException('Unknown ServerEvent type: $type');
  }
}

ClientAction decodeClientAction(String line) {
  final json = jsonDecode(line) as Map<String, dynamic>;
  final type = json['type'] as String;
  switch (type) {
    case 'action':
      return ActionMessage(
          _decodeAction(json['action'] as Map<String, dynamic>));
    default:
      throw FormatException('Unknown ClientAction type: $type');
  }
}
