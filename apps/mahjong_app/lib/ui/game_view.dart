import 'dart:async';

import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

import 'package:mahjong_app/settings.dart';
import 'app_screen.dart';
import 'claim_popup.dart';
import 'event_log_toggle.dart';
import 'game_top_bar.dart';
import 'kong_dialog.dart';
import 'opponent_zones.dart';
import 'result_widget.dart';
import 'south_zone_widget.dart';
import 'table_river_widget.dart';

/// Main game screen — 4-zone landscape table layout per `context/view.md`.
///
/// ```
/// Top bar (compact)
/// North zone (full width)
/// West | Center | East (side columns + center)
/// South zone (full width, you)
/// Event log toggle (collapsible)
/// ```
///
/// Subscribes to [GameController.stateStream], renders [GameState], and
/// routes button taps to [GameController.submitAction].
class GameView extends StatefulWidget {
  final GameController controller;
  final Future<GameController> Function()? controllerFactory;
  final AppSettings settings;

  const GameView({
    super.key,
    required this.controller,
    this.controllerFactory,
    required this.settings,
  });

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  late GameController _controller;
  GameState? _state;
  View? _lastView;
  Seat? _mySeat;
  Seat? _currentTurn;
  Tile? _selectedTile;
  StreamSubscription<GameState>? _subscription;
  OverlayEntry? _claimOverlay;
  final LayerLink _claimLink = LayerLink();
  bool _isRestarting = false;
  bool _eventLogExpanded = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller;
    _subscription = _controller.stateStream.listen(
      _onState,
      onError: (Object e) {
        if (mounted) {
          setState(() => _state = GameState(
                pendingView: null,
                events: const [],
                phase: GamePhase.ended,
                statusMessage: 'Error: $e',
              ));
        }
      },
    );
    _start();
  }

  void _onState(GameState state) {
    if (state.pendingView != null) {
      _mySeat = state.pendingView!.seat;
      _lastView = state.pendingView;
      _currentTurn = state.pendingView!.currentTurn;
    }
    // Derive current turn from the latest GameEvents so the zones
    // highlight correctly even during the waiting phase (when the
    // client receives events but no ViewEvents).
    _currentTurn = _deriveCurrentTurn(state);
    if (state.phase != GamePhase.myTurn) {
      _selectedTile = null;
    }
    setState(() => _state = state);
    _updateClaimOverlay(state);
  }

  /// Shows the claim popup as an overlay anchored below the big discarded
  /// tile while the claim window is open; removes it as soon as the window
  /// ends. The screen stays fully interactive — no barrier, no dimming.
  void _updateClaimOverlay(GameState state) {
    if (_shouldShowClaimPopup(state) && _claimOverlay == null) {
      // Insert after this frame so the popup's LayerLink target (the big
      // tile) is already built and positioned.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _claimOverlay != null) return;
        if (!_shouldShowClaimPopup(_state)) return;
        final entry = OverlayEntry(builder: (_) => _buildClaimPopup());
        final overlay = Overlay.maybeOf(context);
        if (overlay == null) return;
        overlay.insert(entry);
        _claimOverlay = entry;
      });
    } else if (_shouldShowClaimPopup(state) && _claimOverlay != null) {
      _claimOverlay!.markNeedsBuild();
    } else if (!_shouldShowClaimPopup(state) && _claimOverlay != null) {
      _removeClaimOverlay();
    }
  }

  bool _shouldShowClaimPopup(GameState? state) {
    final view = state?.pendingView;
    return state?.phase == GamePhase.claimWindow &&
        view != null &&
        view.claims != null &&
        // A claim window with no options would render a Skip-only popup.
        view.claims!.canAny &&
        view.lastDiscard != null;
  }

  Widget _buildClaimPopup() {
    // Strictly the current state's pending view — the popup only exists
    // while the claim window is open, which always carries a pendingView;
    // no `_lastView` fallback so it can never flash stale claim options.
    final view = _state?.pendingView;
    final claims = view?.claims;
    final tile = view?.lastDiscard;
    if (claims == null || tile == null) return const SizedBox.shrink();
    final discarder = view?.discarder;
    return CompositedTransformFollower(
      link: _claimLink,
      targetAnchor: Alignment.bottomCenter,
      followerAnchor: Alignment.topCenter,
      showWhenUnlinked: false,
      offset: const Offset(0, 6),
      child: SizedBox(
        width: 240,
        child: ClaimPopup(
          claims: claims,
          tile: tile,
          discarderLabel:
              discarder == null ? '' : widget.settings.seatLabel(discarder),
          onAction: _onClaimAction,
        ),
      ),
    );
  }

  void _onClaimAction(Action action) {
    try {
      _controller.submitAction(action);
    } on StateError {
      // Action superseded — the popup stays so the user can choose again.
      // Dismissal is driven by the next state push via _updateClaimOverlay
      // when the claim window ends.
    }
  }

  void _removeClaimOverlay() {
    _claimOverlay?.remove();
    _claimOverlay = null;
  }

  Future<void> _start() async {
    try {
      await _controller.start();
    } catch (e) {
      if (mounted) {
        setState(() => _state = GameState(
              pendingView: null,
              events: _state?.events ?? [],
              phase: GamePhase.ended,
              statusMessage: 'Error: $e',
            ));
      }
    }
  }

  Future<void> _playAgain() async {
    if (_isRestarting) return;

    // Try multi-hand continuation first (LocalGameController supports it).
    // Host/Client controllers throw UnsupportedError — fall back to factory.
    try {
      _controller.continueToNextHand();
      _removeClaimOverlay();
      setState(() {
        _state = null;
        _lastView = null;
        _selectedTile = null;
      });
      return;
    } on UnsupportedError {
      // Fall through to factory-based restart below.
    }

    final factory = widget.controllerFactory;
    if (factory == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    _isRestarting = true;
    _subscription?.cancel();
    unawaited(_controller.dispose().catchError((_) {}));
    _removeClaimOverlay();
    setState(() {
      _state = null;
      _lastView = null;
      _mySeat = null;
      _currentTurn = null;
      _selectedTile = null;
    });
    try {
      _controller = await factory();
    } catch (e) {
      _isRestarting = false;
      if (mounted) {
        setState(() => _state = GameState(
              pendingView: null,
              events: const [],
              phase: GamePhase.ended,
              statusMessage: 'Error: $e',
            ));
      }
      return;
    }
    _isRestarting = false;
    if (!mounted) return;
    _subscription = _controller.stateStream.listen(
      _onState,
      onError: (Object e) {
        if (mounted) {
          setState(() => _state = GameState(
                pendingView: null,
                events: const [],
                phase: GamePhase.ended,
                statusMessage: 'Error: $e',
              ));
        }
      },
    );
    _start();
  }

  @override
  void dispose() {
    _removeClaimOverlay();
    _subscription?.cancel();
    unawaited(_controller.dispose().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return AppScreen(
      title: _phaseLabel(state?.phase),
      onBack: () => Navigator.of(context).pop(),
      body: state == null
          ? const Center(child: CircularProgressIndicator())
          : state.phase == GamePhase.ended
              ? _buildEnded(state)
              : _buildBody(state),
    );
  }

  Widget _buildBody(GameState state) {
    final view = state.pendingView ?? _lastView;
    final river = riverTilesFromEvents(state.events);
    // Hand + Hu/Kong buttons are live only on your turn — during the claim
    // window the south zone dims and the claim popup takes over (an
    // accidental discard here would silently degrade to a pass).
    final isActivePhase = state.phase == GamePhase.myTurn;
    final dealerSeat = extractDealer(state);
    return Column(
      children: [
        GameTopBar(
          state: state,
          view: view,
          river: river,
          currentTurn: _currentTurn,
          settings: widget.settings,
        ),
        if (state.statusMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(
              state.statusMessage!,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        // North zone (full width) — the seat across from the player
        if (view != null)
          NorthZoneWidget(
            view: view,
            mySeat: _mySeat,
            currentTurn: _currentTurn,
            dealerSeat: dealerSeat,
            settings: widget.settings,
          ),
        // Middle row: Left | Center (table river) | Right
        Expanded(
          flex: 38,
          child: Row(
            children: [
              if (view != null && _mySeat != null)
                Expanded(
                  flex: 18,
                  child: SideZoneWidget(
                    view: view,
                    seat: _mySeat!.next,
                    mySeat: _mySeat,
                    currentTurn: _currentTurn,
                    dealerSeat: dealerSeat,
                    settings: widget.settings,
                  ),
                )
              else
                const Expanded(flex: 18, child: SizedBox.shrink()),
              if (view != null)
                Expanded(
                  flex: 64,
                  child: TableRiverWidget(
                    river: river,
                    handNumber: state.handNumber,
                    claimLink: _claimLink,
                  ),
                )
              else
                const Expanded(
                    flex: 64, child: Center(child: Text('Waiting…'))),
              if (view != null && _mySeat != null)
                Expanded(
                  flex: 18,
                  child: SideZoneWidget(
                    view: view,
                    seat: _mySeat!.previous,
                    mySeat: _mySeat,
                    currentTurn: _currentTurn,
                    dealerSeat: dealerSeat,
                    settings: widget.settings,
                  ),
                )
              else
                const Expanded(flex: 18, child: SizedBox.shrink()),
            ],
          ),
        ),
        // South zone (you, full width)
        if (view != null)
          Expanded(
            flex: 30,
            child: SouthZoneWidget(
              view: view,
              mySeat: _mySeat,
              isActivePhase: isActivePhase,
              selectedTile: _selectedTile,
              settings: widget.settings,
              onTileTap: _onTileTap,
              onHu: _onHuPressed,
              onKong: () => _showKongDialog(view),
            ),
          )
        else
          const Expanded(flex: 30, child: SizedBox.shrink()),
        // Event log toggle
        EventLogToggle(
          expanded: _eventLogExpanded,
          onTap: () => setState(() => _eventLogExpanded = !_eventLogExpanded),
          events: state.events,
          mySeat: _mySeat,
          settings: widget.settings,
        ),
      ],
    );
  }

  void _onTileTap(Tile tile) {
    if (_selectedTile == tile) {
      _discardSelected();
    } else {
      setState(() => _selectedTile = tile);
    }
  }

  void _onHuPressed() {
    setState(() => _selectedTile = null);
    _controller.submitAction(const Hu());
  }

  void _discardSelected() {
    final tile = _selectedTile;
    if (tile == null) return;
    setState(() => _selectedTile = null);
    try {
      _controller.submitAction(Discard(tile));
    } on StateError {
      // Not our turn or action superseded; ignore.
    }
  }

  // ---- Kong dialog ----

  Future<void> _showKongDialog(View view) async {
    final action = await showKongDialog(context, view: view);
    if (mounted) {
      try {
        _controller.submitAction(action);
      } on StateError {
        // Action superseded; ignore.
      }
    }
  }

  // ---- Result ----

  Widget _buildEnded(GameState state) {
    return ResultWidget(
      result: state.result,
      statusMessage: state.statusMessage,
      handNumber: state.handNumber,
      settings: widget.settings,
      onPlayAgain: _playAgain,
      onBackToMenu: () => Navigator.of(context).pop(),
    );
  }

  // ---- Helpers ----

  Seat? _deriveCurrentTurn(GameState state) {
    if (state.phase == GamePhase.ended) return null;
    if (state.pendingView != null) return state.pendingView!.currentTurn;
    // Scan events in reverse to find the latest turn-indicating event.
    for (final event in state.events.reversed) {
      switch (event) {
        case TurnStarted(:final seat):
          return seat;
        case ClaimMade(:final seat):
          return seat;
        case HuDeclared():
          return null;
        case HandEnded():
          return null;
        default:
          break;
      }
    }
    return _currentTurn;
  }

  String _phaseLabel(GamePhase? phase) {
    final s = widget.settings;
    switch (phase) {
      case null:
        return s.startingLabel;
      case GamePhase.waiting:
        return s.waitingLabel;
      case GamePhase.myTurn:
        return s.yourTurnLabel;
      case GamePhase.claimWindow:
        return s.claimLabel;
      case GamePhase.ended:
        return s.handCompleteLabel;
    }
  }
}
