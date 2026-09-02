import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

import 'package:mahjong_cli/cli_view.dart';
import 'package:mahjong_cli/line_reader.dart';

/// Prompts the user for an action via [reader]/[stdout].
///
/// Renders the hand and appropriate menu (discard, claim, or kong), reads
/// input, and returns the corresponding [Action]. Used by [CliPlayer]
/// (local mode), [CliClientSession] (client mode), and [CliHostSession]
/// (host mode).
Future<Action> promptAction(
  View view,
  Seat seat,
  LineReader reader,
  IOSink stdout,
) async {
  while (true) {
    stdout.writeln();
    final turnLabel = view.currentTurn == seat ? 'Your turn' : 'Waiting';
    final timeout = view.actionTimeoutSeconds;
    final timeoutLabel = timeout != null ? ' | ⏱ ${timeout}s' : '';
    stdout.writeln(
        '--- $turnLabel (wall: ${view.wallRemaining})$timeoutLabel ---');
    stdout.writeln(CliView.renderHand(
      view.concealed,
      view.melds,
      view.flowers,
      drawnTile: view.lastDrawnTile,
    ));

    if (view.isClaimWindow) {
      return _readClaimAction(view, reader, stdout);
    }

    final canHu = const HuDetector().isWinning(view.hand);
    final canKong = _hasDeclareKong(view) || _hasAddKong(view);

    stdout.write(CliView.renderDiscardMenu(view.concealed, canHu, canKong));
    final input = await reader.readLine();

    if (input == null) {
      final sorted = [...view.concealed]..sort();
      return Discard(sorted.first);
    }

    if (input == 'h' && canHu) {
      return const Hu();
    }

    if (input == 'k' && canKong) {
      return _readKongAction(view, reader, stdout);
    }

    final index = int.tryParse(input);
    if (index != null && index >= 0 && index < view.concealed.length) {
      final sorted = [...view.concealed]..sort();
      return Discard(sorted[index]);
    }

    stdout.writeln('Invalid input. Please try again.');
  }
}

Future<Action> _readClaimAction(
  View view,
  LineReader reader,
  IOSink stdout,
) async {
  final claims = view.claims;
  if (claims == null) return const Pass();

  stdout.write(CliView.renderClaimMenu(view));
  final input = await reader.readLine();

  switch (input) {
    case 'h':
      if (claims.canHu) return const Hu();
      stdout.writeln('You cannot hu right now.');
      return const Pass();
    case 'p':
      if (claims.canPung) return ClaimPung(view.lastDiscard!);
      stdout.writeln('You cannot pung right now.');
      return const Pass();
    case 'g':
      if (claims.canKong) return ClaimKong(view.lastDiscard!);
      stdout.writeln('You cannot kong right now.');
      return const Pass();
    case 's':
      return const Pass();
  }

  if (input != null && input.startsWith('c')) {
    final idx = int.tryParse(input.substring(1));
    if (idx != null && idx >= 0 && idx < claims.chowMelds.length) {
      return ClaimChow(view.lastDiscard!, claims.chowMelds[idx]);
    }
  }

  stdout.writeln('Invalid claim. Passing.');
  return const Pass();
}

Future<Action> _readKongAction(
  View view,
  LineReader reader,
  IOSink stdout,
) async {
  final hand = view.hand;
  final declareKongable = <Tile>[];
  for (final t in view.concealed) {
    if (declareKongable.contains(t)) continue;
    if (canDeclareKong(hand, t)) declareKongable.add(t);
  }

  final addKongable = <Tile>[];
  for (final t in view.concealed) {
    if (addKongable.contains(t)) continue;
    if (canAddKong(hand, t)) addKongable.add(t);
  }

  stdout.writeln('Kong options:');
  var idx = 0;
  for (final t in declareKongable) {
    stdout.writeln('  $idx) declare kong ${t.shortName} (concealed)');
    idx++;
  }
  for (final t in addKongable) {
    stdout.writeln('  $idx) add kong ${t.shortName} (to existing pung)');
    idx++;
  }
  stdout.write('> ');
  final input = await reader.readLine();
  final index = int.tryParse(input ?? '');

  if (index != null && index >= 0 && index < declareKongable.length) {
    return DeclareKong(declareKongable[index]);
  }
  final addIdx = index != null ? index - declareKongable.length : null;
  if (addIdx != null && addIdx >= 0 && addIdx < addKongable.length) {
    return AddKong(addKongable[addIdx]);
  }

  stdout.writeln('Invalid kong selection. Discarding first tile.');
  return Discard(view.concealed.first);
}

bool _hasDeclareKong(View view) {
  for (final t in view.concealed) {
    if (canDeclareKong(view.hand, t)) return true;
  }
  return false;
}

bool _hasAddKong(View view) {
  for (final t in view.concealed) {
    if (canAddKong(view.hand, t)) return true;
  }
  return false;
}
