part of 'game_session.dart';

extension _SessionPlayers on GameSession {
  // ---- Player interaction ------------------------------------------------

  Future<Action> _requestAction(Seat seat) async {
    final view = _buildView(seat, isClaimWindow: false);
    try {
      final action = await _players[seat]!.requestAction(view);
      _validateAction(seat, action);
      return action;
    } catch (e) {
      final replacement = await _tryReplacePlayer(seat, e);
      if (replacement == null) rethrow;
      final action = await replacement.requestAction(view);
      _validateAction(seat, action);
      return action;
    }
  }

  Future<Action> _requestClaimAction(Seat seat, View view) async {
    try {
      return await _players[seat]!.requestAction(view);
    } catch (e) {
      final replacement = await _tryReplacePlayer(seat, e);
      if (replacement == null) rethrow;
      return await replacement.requestAction(view);
    }
  }

  Future<Player?> _tryReplacePlayer(Seat seat, Object error) async {
    final callback = onPlayerError;
    if (callback == null) return null;
    try {
      final replacement = callback(seat, error);
      if (replacement == null) return null;
      replacePlayer(seat, replacement);
      return replacement;
    } catch (_) {
      return null;
    }
  }

  void _validateAction(Seat seat, Action action) {
    final hand = _hands[seat]!;

    if (action is Discard) {
      if (!hand.hasConcealed(action.tile)) {
        throw StateError('$seat cannot discard ${action.tile}: not in hand');
      }
      return;
    }

    if (action is DeclareKong) {
      if (!canDeclareKong(hand, action.tile)) {
        throw StateError('$seat cannot declare kong of ${action.tile}');
      }
      return;
    }

    if (action is AddKong) {
      if (!canAddKong(hand, action.tile)) {
        throw StateError('$seat cannot add kong of ${action.tile}');
      }
      return;
    }

    if (action is Hu) {
      if (!const HuDetector().isWinning(hand)) {
        throw StateError('$seat cannot hu: not a winning hand');
      }
      return;
    }

    if (action is Draw || action is Pass) return;

    throw StateError('Unexpected action from $seat: $action');
  }
}
