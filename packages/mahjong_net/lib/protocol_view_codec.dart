part of 'protocol.dart';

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
