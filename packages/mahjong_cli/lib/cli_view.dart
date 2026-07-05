import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

/// Renders game state as text for the CLI.
class CliView {
  /// Render a player's concealed hand grouped by suit then honors.
  /// If [drawnTile] is set, it's marked with `*` to indicate the newly drawn tile.
  static String renderHand(
      List<Tile> concealed, List<Meld> melds, List<Tile> flowers,
      {Tile? drawnTile}) {
    final buf = StringBuffer();

    // Group concealed tiles by category.
    final manzu = concealed
        .where((t) => t.isSuit && t.suit == Suit.manzu)
        .toList()
      ..sort();
    final pinzu = concealed
        .where((t) => t.isSuit && t.suit == Suit.pinzu)
        .toList()
      ..sort();
    final souzu = concealed
        .where((t) => t.isSuit && t.suit == Suit.souzu)
        .toList()
      ..sort();
    final honors = concealed.where((t) => t.isHonor).toList()..sort();

    if (manzu.isNotEmpty) {
      buf.writeln(
          '  萬: ${manzu.map((t) => _tileLabelWithMarker(t, drawnTile)).join(' ')}');
    }
    if (pinzu.isNotEmpty) {
      buf.writeln(
          '  筒: ${pinzu.map((t) => _tileLabelWithMarker(t, drawnTile)).join(' ')}');
    }
    if (souzu.isNotEmpty) {
      buf.writeln(
          '  條: ${souzu.map((t) => _tileLabelWithMarker(t, drawnTile)).join(' ')}');
    }
    if (honors.isNotEmpty) {
      buf.writeln(
          '  字: ${honors.map((t) => _tileLabelWithMarker(t, drawnTile)).join(' ')}');
    }

    if (melds.isNotEmpty) {
      buf.writeln(
          '  Melds: ${melds.map((m) => '(${m.tiles.map(_tileLabel).join(' ')})').join(' ')}');
    }

    if (flowers.isNotEmpty) {
      buf.writeln('  花: ${flowers.map(_tileLabel).join(' ')}');
    }

    if (drawnTile != null) {
      buf.writeln('  (* = tile you just drew)');
    }

    return buf.toString().trimRight();
  }

  /// Render the discard menu for the player's own turn.
  static String renderDiscardMenu(
      List<Tile> concealed, bool canHu, bool canKong) {
    final buf = StringBuffer();
    buf.writeln('Your turn. Choose an action:');

    // Number each concealed tile for discard.
    final sorted = [...concealed]..sort();
    for (var i = 0; i < sorted.length; i++) {
      buf.writeln('  $i) discard ${_tileLabel(sorted[i])}');
    }

    if (canHu) {
      buf.writeln('  h) hu');
    }
    if (canKong) {
      buf.writeln('  k) kong');
    }

    buf.write('> ');
    return buf.toString();
  }

  /// Render the claim menu when an opponent discards a claimable tile.
  static String renderClaimMenu(View view) {
    final claims = view.claims;
    final tile = view.lastDiscard;
    final discarder = view.discarder;
    final buf = StringBuffer();

    if (tile == null) {
      return 'No discard to claim.\n  s) skip\n> ';
    }

    buf.writeln('$discarder discarded ${_tileLabel(tile)}. You can:');

    final hasClaims = claims != null &&
        (claims.canHu || claims.canPung || claims.canKong || claims.canChow);
    if (!hasClaims) {
      buf.writeln('  s) skip (no claims available)');
    } else {
      if (claims.canHu) {
        buf.writeln('  h) hu');
      }
      if (claims.canPung) {
        buf.writeln('  p) pung');
      }
      if (claims.canKong) {
        buf.writeln('  g) kong');
      }
      if (claims.canChow) {
        for (var i = 0; i < claims.chowMelds.length; i++) {
          final meld = claims.chowMelds[i];
          buf.writeln('  c$i) chow (${meld.map(_tileLabel).join(' ')})');
        }
      }
      buf.writeln('  s) skip');
    }
    buf.write('> ');
    return buf.toString();
  }

  /// Render the kong tile selection menu.
  static String renderKongMenu(List<Tile> concealed) {
    final buf = StringBuffer();
    buf.writeln('Select tile to kong:');
    final counts = <Tile, int>{};
    for (final t in concealed) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    final kongable =
        counts.entries.where((e) => e.value == 4).map((e) => e.key).toList();
    for (var i = 0; i < kongable.length; i++) {
      buf.writeln('  $i) kong ${_tileLabel(kongable[i])}');
    }
    buf.write('> ');
    return buf.toString();
  }

  /// Render the hand result summary.
  static String renderResult(String result) {
    return '\n=== Hand Result ===\n$result\n';
  }

  /// Short label for a tile: number for suit tiles, short name for honors.
  static String _tileLabel(Tile t) => t.shortName;

  /// Label with `*` marker if this tile is the newly drawn tile.
  static String _tileLabelWithMarker(Tile t, Tile? drawnTile) {
    if (drawnTile != null && t == drawnTile) {
      return '${t.shortName}*';
    }
    return t.shortName;
  }
}
