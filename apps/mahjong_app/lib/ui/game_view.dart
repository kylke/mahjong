import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

import 'package:mahjong_app/settings.dart';
import 'action_timer_widget.dart';
import 'app_screen.dart';
import 'claim_dialog.dart';
import 'event_log_widget.dart';
import 'hand_widget.dart';
import 'kong_dialog.dart';
import 'opponent_zone_widget.dart';
import 'result_widget.dart';
import 'tile_image.dart';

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
  bool _claimDialogShown = false;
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
    if (state.phase == GamePhase.claimWindow && !_claimDialogShown) {
      _claimDialogShown = true;
      _showClaimDialog(state);
    } else if (state.phase != GamePhase.claimWindow) {
      _claimDialogShown = false;
    }
  }

  Future<void> _showClaimDialog(GameState state) async {
    final view = state.pendingView;
    if (view == null || !view.isClaimWindow) return;
    final action = await showClaimDialog(context, view: view);
    if (mounted) {
      try {
        _controller.submitAction(action);
      } on StateError {
        // Action superseded; ignore.
      }
    }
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
      setState(() {
        _state = null;
        _lastView = null;
        _selectedTile = null;
        _claimDialogShown = false;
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
    setState(() {
      _state = null;
      _lastView = null;
      _mySeat = null;
      _currentTurn = null;
      _selectedTile = null;
      _claimDialogShown = false;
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
    final river = _riverTiles(state);
    final isActivePhase =
        state.phase == GamePhase.myTurn || state.phase == GamePhase.claimWindow;
    return Column(
      children: [
        _buildTopBar(state, view, river),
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
        if (view != null) _buildNorthZone(state, view, _mySeat),
        // Middle row: Left | Center (table river) | Right
        Expanded(
          flex: 38,
          child: Row(
            children: [
              if (view != null && _mySeat != null)
                Expanded(
                    flex: 18, child: _buildSideZone(state, view, _mySeat!.next))
              else
                const Expanded(flex: 18, child: SizedBox.shrink()),
              if (view != null)
                Expanded(flex: 64, child: _buildCenter(state, river))
              else
                const Expanded(
                    flex: 64, child: Center(child: Text('Waiting…'))),
              if (view != null && _mySeat != null)
                Expanded(
                    flex: 18,
                    child: _buildSideZone(state, view, _mySeat!.previous))
              else
                const Expanded(flex: 18, child: SizedBox.shrink()),
            ],
          ),
        ),
        // South zone (you, full width)
        if (view != null)
          Expanded(flex: 30, child: _buildSouthZone(view, isActivePhase))
        else
          const Expanded(flex: 30, child: SizedBox.shrink()),
        // Event log toggle
        _buildEventLogToggle(state),
      ],
    );
  }

  // ---- Top bar ----
  Widget _buildTopBar(
      GameState state, View? view, List<({Tile tile, Seat discarder})> river) {
    final wall = view?.wallRemaining ?? 0;
    final turn = _currentTurn;
    final last = river.isEmpty ? null : river.last;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        children: [
          if (turn != null) ...[
            Text(_turnArrow(turn), style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 4),
            Text(
              '${_seatLabel(turn)} turn',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(width: 8),
          ],
          Text('Wall: $wall', style: Theme.of(context).textTheme.labelSmall),
          const Spacer(),
          if (last != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Last: ${_seatLabel(last.discarder)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(width: 4),
                  TileImage(
                    key: ValueKey('topbar-${last.tile.shortName}'),
                    tile: last.tile,
                    width: 14,
                  ),
                ],
              ),
            ),
          if (state.phase == GamePhase.myTurn ||
              state.phase == GamePhase.claimWindow)
            ActionTimerWidget(
              key: ValueKey(
                  '${state.phase}-${state.events.length}-${view?.actionTimeoutSeconds ?? 0}'),
              totalSeconds: view?.actionTimeoutSeconds,
            ),
        ],
      ),
    );
  }

  // ---- North zone (full width, horizontal layout) — seat across from player

  Widget _buildNorthZone(GameState state, View view, Seat? mySeat) {
    final acrossSeat = mySeat == null ? Seat.north : mySeat.next.next;
    final dealerSeat = _extractDealer(_state!);
    final isActive = _currentTurn == acrossSeat;
    return SizedBox(
      height: 80,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: OpponentZoneWidget(
          seat: acrossSeat,
          isDealer: dealerSeat == acrossSeat,
          isActive: isActive,
          isThinking: isActive && mySeat != acrossSeat,
          melds: view.allMelds[acrossSeat] ?? [],
          isHorizontal: true,
          settings: widget.settings,
        ),
      ),
    );
  }

  // ---- West / East side zones (vertical, compact) ----

  Widget _buildSideZone(GameState state, View view, Seat seat) {
    final dealerSeat = _extractDealer(_state!);
    final isActive = _currentTurn == seat;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: OpponentZoneWidget(
        seat: seat,
        isDealer: dealerSeat == seat,
        isActive: isActive,
        isThinking: isActive && _mySeat != seat,
        melds: view.allMelds[seat] ?? [],
        settings: widget.settings,
      ),
    );
  }

  /// Tiles currently lying on the table — the **table river** — in discard
  /// order, with the discarder of each. Replayed from broadcast events (the
  /// river is public information, so this works in every phase): claimed
  /// and deal-in-won tiles leave the river; everything else stays.
  List<({Tile tile, Seat discarder})> _riverTiles(GameState state) {
    final river = <({Tile tile, Seat discarder})>[];
    for (final e in state.events) {
      switch (e) {
        case Discarded(:final seat, :final tile):
          river.add((tile: tile, discarder: seat));
          break;
        case ClaimMade():
          // A claim picks up the discarded tile — it leaves the river.
          if (river.isNotEmpty) river.removeLast();
          break;
        case HuDeclared(:final winType):
          // Deal-in: the winner takes the winning tile into their hand (the
          // session removes it from the discarder's pile before
          // broadcasting). Self-draw has no pending discard.
          if (winType == WinType.dealIn && river.isNotEmpty) {
            river.removeLast();
          }
          break;
        default:
          break;
      }
    }
    return river;
  }

  // ---- Center: the table river (thrown discards) ----

  static const double _riverTileWidth = 26.0;
  static const double _riverTileHeight = 36.4;
  static const double _centerTileWidth = 60.0;
  static const double _centerTileHeight = 84.0;
  static const Duration _riverSettle = Duration(milliseconds: 250);

  /// Jittered river cells, cached per container size and hand. Positions
  /// are handed out by discard order, with per-cell jitter, so a claimed
  /// tile never shifts the tiles around it.
  List<Rect>? _riverCellRects;
  double? _riverCellsW;
  double? _riverCellsH;
  int? _riverCellsHand;

  List<Rect> _riverCells(double w, double h, int handNumber) {
    if (_riverCellRects != null &&
        _riverCellsW == w &&
        _riverCellsH == h &&
        _riverCellsHand == handNumber) {
      return _riverCellRects!;
    }
    final cols = math.max(2, ((w - 8) / (_riverTileWidth + 6)).floor());
    final rows = math.max(2, ((h - 8) / (_riverTileHeight + 6)).floor());
    final cellW = (w - 8) / cols;
    final cellH = (h - 8) / rows;
    final rng = math.Random(handNumber * 977 + 13);
    final cells = <Rect>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final jx = rng.nextDouble() * (cellW - _riverTileWidth);
        final jy = rng.nextDouble() * (cellH - _riverTileHeight);
        cells.add(Rect.fromLTWH(4 + c * cellW + jx, 4 + r * cellH + jy,
            _riverTileWidth, _riverTileHeight));
      }
    }
    cells.shuffle(math.Random(handNumber * 977 + 7));
    _riverCellRects = cells;
    _riverCellsW = w;
    _riverCellsH = h;
    _riverCellsHand = handNumber;
    return cells;
  }

  Widget _buildCenter(
      GameState state, List<({Tile tile, Seat discarder})> river) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final cells = _riverCells(w, h, state.handNumber);
          final children = <Widget>[];

          // Settled tiles: every discard except the latest, each in a
          // jittered cell (assigned by discard order — a claimed tile never
          // shifts the others). The latest discard sits big in the center
          // instead, and settles into its cell as soon as the next discard
          // arrives (AnimatedPositioned on the shared river key).
          for (var i = 0; i < river.length - 1; i++) {
            // Beyond the grid, tiles wrap around and share cells (rare,
            // late hand) — they never disappear.
            final rect = cells[i % cells.length];
            children.add(AnimatedPositioned(
              key: ValueKey('river-$i'),
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              duration: _riverSettle,
              curve: Curves.easeOut,
              child: FittedBox(
                fit: BoxFit.contain,
                child: TileImage(tile: river[i].tile, width: _centerTileWidth),
              ),
            ));
          }

          if (river.isNotEmpty) {
            // The latest discard: big, centered, highlighted.
            final last = river.last;
            children.add(AnimatedPositioned(
              key: ValueKey('river-${river.length - 1}'),
              left: (w - _centerTileWidth) / 2 - 5,
              top: (h - _centerTileHeight) / 2 - 5,
              width: _centerTileWidth + 10,
              height: _centerTileHeight + 10,
              duration: _riverSettle,
              curve: Curves.easeOut,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: TileImage(
                    key: ValueKey('center-${last.tile.shortName}'),
                    tile: last.tile,
                    width: _centerTileWidth,
                  ),
                ),
              ),
            ));
            children.add(Positioned(
              key: const ValueKey('river-label'),
              left: math.max(0, (w - 200) / 2),
              top: math.min(
                math.max(4, (h - _centerTileHeight) / 2 + _centerTileHeight),
                h - 18,
              ),
              width: 200,
              child: Text(
                'discarded by ${_seatLabel(last.discarder)}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ));
          }
          return Stack(children: children);
        },
      ),
    );
  }

  // ---- South zone (your hand, full width) ----

  Widget _buildSouthZone(View view, bool isActivePhase) {
    final canHu = const HuDetector().isWinning(view.hand);
    final canKong = _hasKong(view);
    final isActive = isActivePhase;

    return AnimatedOpacity(
      opacity: isActive ? 1.0 : 0.6,
      duration: const Duration(milliseconds: 200),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: isActive
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor.withValues(alpha: 0.3),
            width: isActive ? 2 : 1,
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(6),
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSouthHeader(view, isActivePhase),
                  const SizedBox(height: 4),
                  Expanded(
                    child: HandWidget(
                      concealed: view.concealed,
                      melds: view.melds,
                      flowers: view.flowers,
                      drawnTile: view.lastDrawnTile,
                      enabled: isActivePhase,
                      selectedTile: _selectedTile,
                      onTileTap: _onTileTap,
                    ),
                  ),
                ],
              ),
            ),
            if (isActivePhase) ...[
              const SizedBox(width: 8),
              _buildActions(view, canHu, canKong),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSouthHeader(View view, bool isActivePhase) {
    final theme = Theme.of(context);
    final mySeat = _mySeat ?? view.seat;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_seatLabel(mySeat)} — ${widget.settings.youLabel}',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: isActivePhase ? FontWeight.bold : FontWeight.normal,
            color: isActivePhase ? theme.colorScheme.primary : null,
          ),
        ),
      ],
    );
  }

  Widget _buildActions(View view, bool canHu, bool canKong) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_selectedTile != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              widget.settings.isChinese
                  ? '再點 ${_selectedTile!.shortName} 一次以棄牌'
                  : 'Tap ${_selectedTile!.shortName} again to discard',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.secondary,
                  ),
            ),
          ),
        if (canHu) ...[
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: () {
              setState(() => _selectedTile = null);
              _controller.submitAction(const Hu());
            },
            icon: const Icon(Icons.emoji_events, size: 18),
            label: const Text('Hu'),
          ),
        ],
        if (canKong) ...[
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: () => _showKongDialog(view),
            icon: const Text('K'),
            label: const Text('Kong'),
          ),
        ],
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

  // ---- Event log toggle ----

  Widget _buildEventLogToggle(GameState state) {
    return GestureDetector(
      onTap: () => setState(() => _eventLogExpanded = !_eventLogExpanded),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  _eventLogExpanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  _eventLogExpanded
                      ? widget.settings.tapToCollapse
                      : widget.settings.tapToExpand,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            if (_eventLogExpanded)
              SizedBox(
                height: 100,
                child: EventLogWidget(
                  events: state.events,
                  mySeat: _mySeat,
                  settings: widget.settings,
                ),
              ),
          ],
        ),
      ),
    );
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

  bool _hasKong(View view) {
    for (final t in view.concealed) {
      if (canDeclareKong(view.hand, t) || canAddKong(view.hand, t)) return true;
    }
    return false;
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

  Seat _extractDealer(GameState state) {
    for (final event in state.events.reversed) {
      if (event is HandStarted) return event.dealerSeat;
    }
    return Seat.east;
  }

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

  String _turnArrow(Seat currentTurn) {
    switch (currentTurn) {
      case Seat.east:
        return '▶';
      case Seat.south:
        return '▼';
      case Seat.west:
        return '◀';
      case Seat.north:
        return '▲';
    }
  }

  String _seatLabel(Seat seat) {
    final s = widget.settings;
    if (s.isChinese) {
      return switch (seat) {
        Seat.east => '東',
        Seat.south => '南',
        Seat.west => '西',
        Seat.north => '北',
      };
    }
    return switch (seat) {
      Seat.east => 'East',
      Seat.south => 'South',
      Seat.west => 'West',
      Seat.north => 'North',
    };
  }
}
