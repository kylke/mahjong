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
}

class GameEventMessage extends ServerEvent {
  final GameEvent event;
  const GameEventMessage(this.event);

  @override
  String get type => 'event';
  @override
  Map<String, dynamic> toJson() =>
      {'type': type, 'event': _encodeGameEvent(event)};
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

// ---- Tile / Seat / Meld serialization ------------------------------------

String _encodeSeat(Seat seat) => seat.name;
Seat _decodeSeat(String name) => Seat.values.byName(name);

String _encodeTile(Tile t) => t.shortName;
Tile _decodeTile(String s) => Tile.byShortName(s);

Map<String, dynamic> _encodeMeld(Meld m) => {
      'kind': m.kind.name,
      'tiles': m.tiles.map(_encodeTile).toList(),
      'concealed': m.concealed,
    };

Meld _decodeMeld(Map<String, dynamic> json) {
  final kind = MeldKind.values.byName(json['kind'] as String);
  final tiles =
      (json['tiles'] as List).map((e) => _decodeTile(e as String)).toList();
  final concealed = json['concealed'] as bool;
  switch (kind) {
    case MeldKind.chow:
      return Meld.chow(tiles);
    case MeldKind.pung:
      return Meld.pung(tiles.first, concealed: concealed);
    case MeldKind.kong:
      // Meld stores only concealed bool, not KongVariant. An added kong
      // (加槓) and a melded kong (大明槓) both have concealed=false and
      // are indistinguishable after construction. We decode as melded
      // since the distinction doesn't affect scoring or gameplay.
      final variant = concealed ? KongVariant.concealed : KongVariant.melded;
      return Meld.kong(tiles.first, variant);
  }
}

Map<String, dynamic> _encodeClaimOptions(ClaimOptions c) => {
      'canChow': c.canChow,
      'chowMelds': c.chowMelds.map((m) => m.map(_encodeTile).toList()).toList(),
      'canPung': c.canPung,
      'canKong': c.canKong,
      'canHu': c.canHu,
    };

ClaimOptions _decodeClaimOptions(Map<String, dynamic> json) => ClaimOptions(
      canChow: json['canChow'] as bool,
      chowMelds: (json['chowMelds'] as List)
          .map((m) => (m as List).map((e) => _decodeTile(e as String)).toList())
          .toList(),
      canPung: json['canPung'] as bool,
      canKong: json['canKong'] as bool,
      canHu: json['canHu'] as bool,
    );

// ---- View serialization ---------------------------------------------------

Map<String, dynamic> _encodeView(View v) => {
      'seat': _encodeSeat(v.seat),
      'concealed': v.concealed.map(_encodeTile).toList(),
      'melds': v.melds.map(_encodeMeld).toList(),
      'flowers': v.flowers.map(_encodeTile).toList(),
      'discards': v.discards
          .map((k, l) => MapEntry(k.name, l.map(_encodeTile).toList())),
      'allMelds': v.allMelds
          .map((k, l) => MapEntry(k.name, l.map(_encodeMeld).toList())),
      'wallRemaining': v.wallRemaining,
      'currentTurn': _encodeSeat(v.currentTurn),
      'lastDiscard': v.lastDiscard != null ? _encodeTile(v.lastDiscard!) : null,
      'discarder': v.discarder != null ? _encodeSeat(v.discarder!) : null,
      'claims': v.claims != null ? _encodeClaimOptions(v.claims!) : null,
      'lastDrawnTile':
          v.lastDrawnTile != null ? _encodeTile(v.lastDrawnTile!) : null,
      'isMyTurn': v.isMyTurn,
      'isClaimWindow': v.isClaimWindow,
      if (v.actionTimeoutSeconds != null)
        'actionTimeoutSeconds': v.actionTimeoutSeconds,
    };

View _decodeView(Map<String, dynamic> j) => View(
      seat: _decodeSeat(j['seat'] as String),
      concealed: (j['concealed'] as List)
          .map((e) => _decodeTile(e as String))
          .toList(),
      melds: (j['melds'] as List)
          .map((e) => _decodeMeld(e as Map<String, dynamic>))
          .toList(),
      flowers:
          (j['flowers'] as List).map((e) => _decodeTile(e as String)).toList(),
      discards: (j['discards'] as Map<String, dynamic>).map((k, v) => MapEntry(
          _decodeSeat(k),
          (v as List).map((e) => _decodeTile(e as String)).toList())),
      allMelds: (j['allMelds'] as Map<String, dynamic>).map((k, v) => MapEntry(
          _decodeSeat(k),
          (v as List)
              .map((e) => _decodeMeld(e as Map<String, dynamic>))
              .toList())),
      wallRemaining: j['wallRemaining'] as int,
      currentTurn: _decodeSeat(j['currentTurn'] as String),
      lastDiscard: j['lastDiscard'] != null
          ? _decodeTile(j['lastDiscard'] as String)
          : null,
      discarder:
          j['discarder'] != null ? _decodeSeat(j['discarder'] as String) : null,
      claims: j['claims'] != null
          ? _decodeClaimOptions(j['claims'] as Map<String, dynamic>)
          : null,
      lastDrawnTile: j['lastDrawnTile'] != null
          ? _decodeTile(j['lastDrawnTile'] as String)
          : null,
      isMyTurn: j['isMyTurn'] as bool,
      isClaimWindow: j['isClaimWindow'] as bool,
      actionTimeoutSeconds: j['actionTimeoutSeconds'] as int?,
    );

// ---- Action serialization -------------------------------------------------

Map<String, dynamic> _encodeAction(Action a) {
  switch (a) {
    case Draw():
      return {'tag': a.tag};
    case Discard():
      return {'tag': a.tag, 'tile': _encodeTile(a.tile)};
    case ClaimChow():
      return {
        'tag': a.tag,
        'tile': _encodeTile(a.tile),
        'meld': a.meld.map(_encodeTile).toList()
      };
    case ClaimPung():
      return {'tag': a.tag, 'tile': _encodeTile(a.tile)};
    case ClaimKong():
      return {'tag': a.tag, 'tile': _encodeTile(a.tile)};
    case DeclareKong():
      return {'tag': a.tag, 'tile': _encodeTile(a.tile)};
    case AddKong():
      return {'tag': a.tag, 'tile': _encodeTile(a.tile)};
    case Hu():
      return {'tag': a.tag};
    case Pass():
      return {'tag': a.tag};
  }
}

Action _decodeAction(Map<String, dynamic> j) {
  final tag = j['tag'] as String;
  switch (tag) {
    case 'Draw':
      return const Draw();
    case 'Discard':
      return Discard(_decodeTile(j['tile'] as String));
    case 'ClaimChow':
      final tile = _decodeTile(j['tile'] as String);
      final meld =
          (j['meld'] as List).map((e) => _decodeTile(e as String)).toList();
      return ClaimChow(tile, meld);
    case 'ClaimPung':
      return ClaimPung(_decodeTile(j['tile'] as String));
    case 'ClaimKong':
      return ClaimKong(_decodeTile(j['tile'] as String));
    case 'DeclareKong':
      return DeclareKong(_decodeTile(j['tile'] as String));
    case 'AddKong':
      return AddKong(_decodeTile(j['tile'] as String));
    case 'Hu':
      return const Hu();
    case 'Pass':
      return const Pass();
    default:
      throw FormatException('Unknown Action tag: $tag');
  }
}

// ---- GameEvent serialization ----------------------------------------------

Map<String, dynamic> _encodeGameEvent(GameEvent e) {
  switch (e) {
    case HandStarted():
      return {
        'tag': 'HandStarted',
        'dealerSeat': _encodeSeat(e.dealerSeat),
        'lianZhuangTai': e.lianZhuangTai,
      };
    case TurnStarted():
      return {'tag': 'TurnStarted', 'seat': _encodeSeat(e.seat)};
    case Drawn():
      return {'tag': 'Drawn', 'seat': _encodeSeat(e.seat)};
    case Discarded():
      return {
        'tag': 'Discarded',
        'seat': _encodeSeat(e.seat),
        'tile': _encodeTile(e.tile)
      };
    case ClaimMade():
      return {
        'tag': 'ClaimMade',
        'seat': _encodeSeat(e.seat),
        'claim': _encodeAction(e.claim),
      };
    case FlowerDrawn():
      return {
        'tag': 'FlowerDrawn',
        'seat': _encodeSeat(e.seat),
        'flower': _encodeTile(e.flower),
      };
    case KongDeclared():
      return {
        'tag': 'KongDeclared',
        'seat': _encodeSeat(e.seat),
        'tile': _encodeTile(e.tile),
        'variant': e.variant.name,
      };
    case HuDeclared():
      return {
        'tag': 'HuDeclared',
        'seat': _encodeSeat(e.seat),
        'winType': e.winType.name,
        'discarder': e.discarder != null ? _encodeSeat(e.discarder!) : null,
      };
    case HandEnded():
      return {'tag': 'HandEnded', 'result': _encodeHandResult(e.result)};
  }
}

GameEvent _decodeGameEvent(Map<String, dynamic> j) {
  final tag = j['tag'] as String;
  switch (tag) {
    case 'HandStarted':
      return HandStarted(
          _decodeSeat(j['dealerSeat'] as String), j['lianZhuangTai'] as int);
    case 'TurnStarted':
      return TurnStarted(_decodeSeat(j['seat'] as String));
    case 'Drawn':
      return Drawn(_decodeSeat(j['seat'] as String));
    case 'Discarded':
      return Discarded(
          _decodeSeat(j['seat'] as String), _decodeTile(j['tile'] as String));
    case 'ClaimMade':
      return ClaimMade(_decodeSeat(j['seat'] as String),
          _decodeAction(j['claim'] as Map<String, dynamic>));
    case 'FlowerDrawn':
      return FlowerDrawn(
          _decodeSeat(j['seat'] as String), _decodeTile(j['flower'] as String));
    case 'KongDeclared':
      return KongDeclared(
          _decodeSeat(j['seat'] as String),
          _decodeTile(j['tile'] as String),
          KongVariant.values.byName(j['variant'] as String));
    case 'HuDeclared':
      return HuDeclared(
          _decodeSeat(j['seat'] as String),
          WinType.values.byName(j['winType'] as String),
          j['discarder'] != null
              ? _decodeSeat(j['discarder'] as String)
              : null);
    case 'HandEnded':
      return HandEnded(_decodeHandResult(j['result'] as Map<String, dynamic>));
    default:
      throw FormatException('Unknown GameEvent tag: $tag');
  }
}

// ---- HandResult serialization ---------------------------------------------

Map<String, dynamic> _encodeHandResult(HandResult r) => {
      'winner': r.winner != null ? _encodeSeat(r.winner!) : null,
      'winType': r.winType.name,
      'scoreResult':
          r.scoreResult != null ? _encodeScoreResult(r.scoreResult!) : null,
      'nextDealer': _encodeSeat(r.nextDealer),
      'nextLianZhuangTai': r.nextLianZhuangTai,
    };

HandResult _decodeHandResult(Map<String, dynamic> j) => HandResult(
      winner: j['winner'] != null ? _decodeSeat(j['winner'] as String) : null,
      winType: WinType.values.byName(j['winType'] as String),
      scoreResult: j['scoreResult'] != null
          ? _decodeScoreResult(j['scoreResult'] as Map<String, dynamic>)
          : null,
      nextDealer: _decodeSeat(j['nextDealer'] as String),
      nextLianZhuangTai: j['nextLianZhuangTai'] as int,
    );

Map<String, dynamic> _encodeScoreResult(ScoreResult s) => {
      'taiBreakdown': s.taiBreakdown,
      'totalTai': s.totalTai,
      'payments': s.payments.map((k, v) => MapEntry(k.name, v)),
    };

ScoreResult _decodeScoreResult(Map<String, dynamic> j) => ScoreResult(
      taiBreakdown: (j['taiBreakdown'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as num).toInt())),
      totalTai: (j['totalTai'] as num).toInt(),
      payments: (j['payments'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(_decodeSeat(k), (v as num).toInt())),
    );
