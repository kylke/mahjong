import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';
import 'package:mahjong_cli/cli_view.dart';

/// A [Player] implementation that interacts via stdin/stdout.
///
/// The human player's seat is shown their hand and asked to choose actions
/// by typing into the console. Bot actions and events from other seats are
/// printed as one-line log entries.
class CliPlayer implements Player {
  @override
  final Seat seat;

  final Stdin _stdin;
  final IOSink _stdout;

  CliPlayer(this.seat, {Stdin? stdin, IOSink? stdout})
      : _stdin = stdin ?? stdinFallback,
        _stdout = stdout ?? stdoutFallback;

  static Stdin get stdinFallback => stdin;
  static IOSink get stdoutFallback => stdout;

  @override
  Future<Action> requestAction(View view) async {
    // Print current game state.
    _stdout.writeln();
    _stdout.writeln('--- ${view.currentTurn == seat ? "Your turn" : "Waiting"} '
        '(wall: ${view.wallRemaining}) ---');
    _stdout.writeln(CliView.renderHand(view.concealed, view.melds, view.flowers,
        drawnTile: view.lastDrawnTile));

    if (view.isClaimWindow) {
      return _readClaimAction(view);
    }

    // Own turn: check for hu / kong / discard.
    final canHu = const HuDetector().isWinning(view.hand);
    final canKong = _hasDeclareKong(view) || _hasAddKong(view);

    _stdout.write(CliView.renderDiscardMenu(view.concealed, canHu, canKong));
    final input = _readLine();

    if (input == 'h' && canHu) {
      return const Hu();
    }

    if (input == 'k' && canKong) {
      return _readKongAction(view);
    }

    // Try to parse as a number (discard index).
    final index = int.tryParse(input ?? '');
    if (index != null && index >= 0 && index < view.concealed.length) {
      final sorted = [...view.concealed]..sort();
      return Discard(sorted[index]);
    }

    // Invalid input: re-prompt instead of discarding a random tile.
    _stdout.writeln('Invalid input. Please try again.');
    return requestAction(view);
  }

  @override
  void notify(GameEvent event) {
    switch (event) {
      case HandStarted():
        _stdout.writeln('\n=== Hand started === '
            'Dealer: ${event.dealerSeat}, 連莊: ${event.lianZhuangTai}');
      case TurnStarted():
        if (event.seat != seat) {
          _stdout.writeln('  ${event.seat}\'s turn...');
        }
      case Drawn():
        if (event.seat != seat) {
          _stdout.writeln('  ${event.seat} drew a tile.');
        }
      case Discarded():
        if (event.seat != seat) {
          _stdout.writeln('  ${event.seat} discarded ${event.tile.shortName}.');
        }
      case ClaimMade():
        _stdout.writeln('  ${event.seat} claimed: ${event.claim}');
      case FlowerDrawn():
        if (event.seat == seat) {
          _stdout.writeln('  You drew a flower: ${event.flower.shortName} (replaced).');
        } else {
          _stdout.writeln('  ${event.seat} drew a flower: ${event.flower.shortName}.');
        }
      case KongDeclared():
        _stdout.writeln('  ${event.seat} declared kong of ${event.tile.shortName} (${event.variant.name}).');
      case HuDeclared():
        _stdout.writeln('  ${event.seat} declared HU! (${event.winType.name})');
      case HandEnded():
        _stdout.writeln(CliView.renderResult(event.result.toString()));
    }
  }

  // ---- Private helpers ---------------------------------------------------

  Future<Action> _readClaimAction(View view) async {
    final claims = view.claims;
    if (claims == null) return const Pass();

    _stdout.write(CliView.renderClaimMenu(view));
    final input = _readLine();

    switch (input) {
      case 'h':
        if (claims.canHu) return const Hu();
        _stdout.writeln('You cannot hu right now.');
        return const Pass();
      case 'p':
        if (claims.canPung) return ClaimPung(view.lastDiscard!);
        _stdout.writeln('You cannot pung right now.');
        return const Pass();
      case 'g':
        if (claims.canKong) return ClaimKong(view.lastDiscard!);
        _stdout.writeln('You cannot kong right now.');
        return const Pass();
      case 's':
        return const Pass();
    }

    // Chow options: c0, c1, etc.
    if (input != null && input.startsWith('c')) {
      final idx = int.tryParse(input.substring(1));
      if (idx != null && idx >= 0 && idx < claims.chowMelds.length) {
        return ClaimChow(view.lastDiscard!, claims.chowMelds[idx]);
      }
    }

    _stdout.writeln('Invalid claim. Passing.');
    return const Pass();
  }

  Future<Action> _readKongAction(View view) async {
    final hand = view.hand;
    // Check for declare kong (4 of a kind in concealed).
    final declareKongable = <Tile>[];
    for (final t in view.concealed) {
      if (declareKongable.contains(t)) continue;
      if (canDeclareKong(hand, t)) declareKongable.add(t);
    }

    // Check for add kong (melded pung + held tile).
    final addKongable = <Tile>[];
    for (final t in view.concealed) {
      if (addKongable.contains(t)) continue;
      if (canAddKong(hand, t)) addKongable.add(t);
    }

    _stdout.writeln('Kong options:');
    var idx = 0;
    for (final t in declareKongable) {
      _stdout.writeln('  $idx) declare kong ${t.shortName} (concealed)');
      idx++;
    }
    for (final t in addKongable) {
      _stdout.writeln('  $idx) add kong ${t.shortName} (to existing pung)');
      idx++;
    }
    _stdout.write('> ');
    final input = _readLine();
    final index = int.tryParse(input ?? '');

    if (index != null && index >= 0 && index < declareKongable.length) {
      return DeclareKong(declareKongable[index]);
    }
    final addIdx = index != null ? index - declareKongable.length : null;
    if (addIdx != null && addIdx >= 0 && addIdx < addKongable.length) {
      return AddKong(addKongable[addIdx]);
    }

    _stdout.writeln('Invalid kong selection. Discarding first tile.');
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

  String? _readLine() {
    final line = _stdin.readLineSync();
    return line?.trim();
  }
}