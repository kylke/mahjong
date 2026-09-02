part of 'protocol.dart';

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
