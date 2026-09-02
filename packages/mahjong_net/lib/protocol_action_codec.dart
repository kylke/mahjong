part of 'protocol.dart';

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
