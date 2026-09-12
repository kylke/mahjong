# Architecture

## Layered view

```
┌──────────────────────────────────────────────────────────┐
│  Flutter UI (mahjong_app)                                │
│   ├─ Widgets render GameState, capture Action taps        │
│   ├─ LocalGameController   (in-process: vs bots)          │
│   ├─ HostGameController    (hosts: local human + remote)  │
│   └─ ClientGameController  (connects to a LAN host)       │
├──────────────────────────────────────────────────────────┤
│  Block 9: CLI Host Mode (mahjong_cli + mahjong_host)     │
│   hosts networked games: local human + remote + bots     │
├──────────────────────────────────────────────────────────┤
│  Block 8: CLI Client Mode (mahjong_cli + mahjong_net)    │
│   connects to a LAN host, plays interactively via stdin  │
├──────────────────────────────────────────────────────────┤
│  Block 5: HostedGame assembly                            │
│   mixes bots + local human + net humans into one session │
├──────────────────────────────────────────────────────────┤
│  Block 4+7: Networking Transport (mahjong_net)           │
│   ├─ HostServer   (TCP + WebSocket dual-listen, 0.0.0.0)  │
│   └─ ClientTransport (TCP on io / WebSocket on web)       │
├──────────────────────────────────────────────────────────┤
│  Block 3: Bot Players (mahjong_bots)                     │
│   implements Player interface; heuristic AI              │
├──────────────────────────────────────────────────────────┤
│  Block 2: Game Session (mahjong_session)                 │
│   turn loop · dealer · 連莊 bookkeeping · draw flow      │
├──────────────────────────────────────────────────────────┤
│  Block 1: Rules Engine (mahjong_engine)                  │
│   tiles · wall · hand · claims · hu · scoring (台)        │
└──────────────────────────────────────────────────────────┘
```

The engine (Block 1) is **pure Dart** with zero IO/Flutter/network deps. Everything above consumes it. This purity is what makes every block independently e2e-testable.

## Repository layout

A Flutter workspace with multiple Dart packages. Each package is independently testable and has its own `pubspec.yaml`.

```
mahjong/
  context/                            ← these docs
    README.md
    mahjong_rules.md
    architecture.md
    blocks.md
    testing.md
    conventions.md
    decisions.md
    review_not_applied.md
  packages/
    mahjong_engine/                   Block 1
      lib/
        tiles.dart
        seat.dart
        action.dart
        wall.dart
        hand.dart
        claims.dart
        hu.dart
        scoring.dart
        rules_engine.dart             barrel export
      test/
        unit/...
        e2e/golden_replay_test.dart
        e2e/golden/*.json
      pubspec.yaml
    mahjong_session/                  Block 2
      lib/
        player.dart                   abstract Player interface
        game_session.dart             GameSession class — turn loop + shared helpers (six part files below, same library)
        game_session_deal.dart        part file — dealing & drawing
        game_session_actions.dart     part file — action application (discard/kong/chow/pung/kong claims)
        game_session_claims.dart      part file — claim resolution & priority
        game_session_scoring.dart     part file — 流局/胡 finish + 連莊 bookkeeping
        game_session_views.dart       part file — view construction
        game_session_players.dart     part file — action requests, validation, player replacement
        events.dart                   GameEvent sealed hierarchy
        view.dart                     per-seat visible state
        hand_result.dart              HandResult
        session.dart                  barrel export (re-exports engine types)
      test/
        e2e/scripted_hand_test.dart
        e2e/replace_player_test.dart   Disconnect handling — replacePlayer + onPlayerError
        unit/value_equality_test.dart   Value equality (GameEvent ×9, View deep, ClaimOptions)
        helpers/scripted_player.dart
      pubspec.yaml
    mahjong_bots/                     Block 3
      lib/
        heuristic_bot.dart
        bots.dart                     barrel export
      test/
        e2e/four_bots_test.dart
        unit/bot_delay_test.dart      think-delay pacing (own Random, not the game Rng)
        unit/bot_chow_test.dart       chow threshold gate (loose-tile contributors)
        fuzz/fuzz_legal_moves_test.dart   tile conservation + determinism invariants
      pubspec.yaml
    mahjong_net/                      Block 4 + Block 7
      lib/
        protocol.dart                 ServerEvent/ClientAction message classes + encode/decode entry points (three part files below, same library)
        protocol_view_codec.dart      part file — seat/tile/meld/claim-options + View encode/decode
        protocol_action_codec.dart    part file — action encode/decode
        protocol_event_codec.dart     part file — game event + hand result + score result encode/decode
        host_connection.dart          abstract HostConnection (TCP Socket + WebSocket abstraction)
        host_server.dart              dual-listen TCP + WebSocket server with per-seat connections
        client_transport.dart         abstract ClientTransport + conditional import dispatch
        client_transport_io.dart      TcpClientTransport (dart:io Socket) — selected on io platforms
        client_transport_web.dart     WebSocketClientTransport (package:web WebSocket) — selected on web
        client_transport_stub.dart    throws UnsupportedError (fallback when neither io nor html)
        mahjong_net.dart              barrel export
      test/
        e2e/loopback_game_test.dart
        e2e/disconnect_test.dart      Disconnect handling — onDisconnect + removeSeat
        unit/protocol_round_trip_test.dart   Protocol round-trips (actions/events/melds/views/envelopes)
      pubspec.yaml
    mahjong_host/                     Block 5
      lib/
        seat_config.dart              SeatConfig/BotSeat/LocalHumanSeat/RemoteHumanSeat (pure types, no dart:io)
        host_player_builder.dart       buildLocalPlayer(Seat, SeatConfig) — shared by LocalGame + HostedGame
        local_game.dart               LocalGame — local-only (BotSeat + LocalHumanSeat), no mahjong_net
        hosted_game.dart              HostedGame — remote seats + disconnect→bot substitution wiring
        net_client_player.dart        adapts HostServer → Player
        local_human_player.dart       adapts callbacks → Player
        mahjong_host.dart              barrel export
      test/e2e/...
      pubspec.yaml
    mahjong_cli/                      Block 6 (done) + Block 8 (done) + Block 9 (done)
      bin/
        mahjong_cli.dart              main entry: [seed] (done), join (done), host (done)
      lib/
        cli_player.dart               stdin/stdout Player implementation (local mode)
        cli_view.dart                 hand rendering + menu formatting
        cli_io.dart                   facade re-exporting the 3 files below (Block 8, done)
        cli_prompt.dart               promptAction + claim/kong input readers
        cli_print.dart                printEvent + formatResultMachineReadable
        line_reader.dart              LineReader + stdin/buffered/stream impls
        cli_client_session.dart       CLI client over ClientTransport (Block 8, done)
        cli_host_session.dart         CLI host via HostedGame + HostServer (Block 9, done)
        mahjong_cli.dart              barrel export
      test/
        e2e/cli_piped_test.dart
        e2e/cli_io_test.dart          Block 8 (done)
        e2e/cli_client_test.dart      Block 8 (done)
        e2e/cli_host_test.dart        Block 9 (done)
      pubspec.yaml
  apps/
    mahjong_app/                      Flutter app (skeleton — see blocks.md spec)
      lib/
        main.dart                     App entry, mode selection
        game_controller.dart          Abstract GameController + GameState (pure Dart)
        local_game_controller.dart    LocalGameController (1 human + 3 bots)
        host_game_controller.dart     HostGameController (host networked game)
        client_game_controller.dart   ClientGameController (join remote game)
        ui/
          app_screen.dart             Top-level scaffold
          mode_selection_view.dart    Play vs Bots / Host / Join menu — composes the mode cards (state + start handlers stay here)
          mode_section_card.dart      SectionCard/SeedField — shared mode-card scaffold + seed input
          local_mode_card.dart        LocalModeCard — Play vs Bots card (seed + start button)
          host_mode_card.dart         HostModeCard — Host card (seed + human count + host button; kIsWeb disabled message)
          join_mode_card.dart         JoinModeCard — Join card (host IP + port + join button)
          settings_view.dart          Settings screen (language/theme/bots/timeout)
          game_view.dart              Main game screen — composes the sub-widgets (interaction state + controller lifecycle stay here)
          display_view.dart           deriveDisplayView — applies broadcast GameEvents to the cached View during the waiting phase (hand/melds/wall stay current)
          game_top_bar.dart           GameTopBar — top bar: turn indicator, wall count, last discard, action timer
          table_river_widget.dart     TableRiverWidget — center table river (scatter cells + settle motion) + riverTilesFromEvents replay
          south_zone_widget.dart      SouthZoneWidget — south zone: header, hand line, Hu/Kong buttons (callbacks from game_view)
          opponent_zones.dart         NorthZoneWidget/SideZoneWidget wrappers around OpponentZoneWidget + extractDealer
          event_log_toggle.dart       EventLogToggle — collapsible event-log bar (expanded/onTap from game_view)
          river_layout.dart           RiverLayout/RiverCell — table-river cells (position + random tilt, every grid cell of the section used — no exclusion zones)
          hand_widget.dart            Own hand line + melds/flowers (tiles + actions live in game_view)
          tile_image.dart             TileImage/HandTile + tile→asset mapping
          opponent_zone_widget.dart   Opponent seat zones (label + melds; discards live on the table river in game_view)
          action_timer_widget.dart    Countdown timer for networked turns
          event_log_widget.dart       Scrollable event log
          result_widget.dart          Game over screen
          kong_dialog.dart            Kong selection dialog
          claim_popup.dart            ClaimPopup + buildClaimPopupRoute — transparent-barrier dialog route anchored below the newest discard
      web/                               Flutter web platform (index.html, manifest.json)
      test/
        smoke_test.dart                  package harness sanity check
        local_game_controller_test.dart
        host_game_controller_test.dart
        client_game_controller_test.dart
        settings_test.dart               BotSpeed delay ranges + localized subtitle (flutter test)
        tile_image_test.dart             TileImage mapping/keys/semantics (flutter test)
        river_layout_test.dart           RiverLayout full-grid tiling / tilt bounds / determinism (flutter test)
        event_derivation_test.dart       riverTilesFromEvents replay + extractDealer + deriveDisplayView unit tests (flutter test)
        widget/hand_widget_test.dart      HandWidget + GameView tap-to-discard (flutter test)
        widget/claim_popup_test.dart      ClaimPopup rows/actions + GameView show/submit (flutter test)
        widget/game_view_display_test.dart  GameView waiting-phase hand freshness — deriveDisplayView wiring (flutter test)
      pubspec.yaml
  tool/
    check.sh                          runs dart analyze + dart test (6 packages) then app analyze + test (flutter_tools.snapshot directly, or flutter if installed; read-only-SDK resilient — see testing.md § "CI command")
    make_tile_assets.sh               regenerates the app tile assets: 42 SVGs from samoheen/mahjong-tiles → 1x/2.0x/3.0x PNGs in apps/mahjong_app/assets/tiles/ (see blocks.md § "Tile graphics")
```

## Dependency graph

```
mahjong_engine        ← no deps
mahjong_session       ← mahjong_engine
mahjong_bots          ← mahjong_session
mahjong_net           ← mahjong_engine + mahjong_session (uses Action/Event/View types)
mahjong_host          ← mahjong_engine + mahjong_session + mahjong_bots + mahjong_net
mahjong_cli           ← mahjong_engine + mahjong_session + mahjong_bots (local mode)
                       + mahjong_net (Block 8: client mode)
                       + mahjong_host (Block 9: host mode)
mahjong_app           ← mahjong_engine + mahjong_session (test imports)
                      + mahjong_host (LocalGameController + HostGameController)
                      + mahjong_net (ClientGameController + HostServer)
                      + Flutter SDK
```

No package depends on Flutter except `mahjong_app`. `mahjong_cli` is a pure Dart console app so it can run on the desktop for development/sanity checks and LAN multiplayer.

## The Player interface (the seam)

Every seat in a `GameSession` is filled by something implementing:

```dart
abstract class Player {
  Seat get seat;
  Future<Action> requestAction(View view);   // only async hop in the system
  void notify(GameEvent event);              // one-way broadcast
}
```

Implementations:
- `HeuristicBot` — pure, async-completes immediately (Block 3).
- `ScriptedPlayer` — replays a golden action list (used in tests).
- `CliPlayer` — reads actions from stdin, renders to stdout (Block 6). Delegates to shared `promptAction`/`printEvent` functions (Block 8).
- `LocalHumanPlayer` — bridges to a local UI controller via callbacks (Block 5 / app). CLI host mode uses this with `promptAction`/`printEvent` callbacks (Block 9).
- `NetClientPlayer` — host-side adapter wrapping `HostServer` + `Seat`; sends views and awaits actions over TCP (Block 5).

This seam is why the session can be tested with 4 scripted players, then 4 bots, then a mix — all without changing session code. It also enables mid-hand bot substitution: `GameSession.replacePlayer(Seat, Player)` swaps a player at runtime, and `onPlayerError` catches `requestAction` throws to trigger the swap.

## Authority model (LAN)

- The **host** device runs the `GameSession` and owns all rules authority.
- Bots always run on the host (never on clients).
- Clients send `ClientAction` messages; the host validates them against the engine and either applies them or rejects.
- Clients receive `ServerEvent` stream (public state + their private view).
- A client never decides legality; it only proposes actions.

## What's explicitly out of scope in v1

- Full round / 四圈 — only single hand. (`LocalGameController` now chains
  hands via `continueToNextHand` so Local mode continues to the next hand
  on "Play Again"; full round and networked-mode chaining remain deferred.)
- Special hands beyond standard 5-melds+pair (slots reserved in `HuDetector` and `Scorer`).
- Internet play, accounts, persistence, ranking.
- Late-join / reconnection (all seats present before hand starts).
- Graphics, animations, tile assets — tile images shipped 2026-08-27 (see `blocks.md` § "Tile graphics"); animations remain out of scope.
- A dedicated LAN server process (host is always one of the phones).

## Build environment notes

- **Android SDK**: not required for `flutter analyze` or controller `dart test`. Only needed for actual APK builds (a later milestone). `flutter doctor` shows ✗ for Android toolchain on this machine.

- **Web**: web platform scaffolded (`web/` dir generated by `flutter create --platforms web`). Local mode (Play vs Bots) compiles and works — `LocalGameController` has no `dart:io` in its import graph. Join mode works on web — `ClientTransport()` returns a `WebSocketClientTransport` (using `package:web` via `package:web/web.dart`; migrated from the deprecated `dart:html` 2026-07-26 — see [`decisions.md`](./decisions.md) § "Web browser support build history") and `HostServer.start` dual-listens on TCP (`ServerSocket`) + WebSocket (`HttpServer` + `WebSocketTransformer` via the `wsPort` parameter), so a browser client can join a desktop/mobile host. Host mode is still disabled on web via the `kIsWeb` guard (Host Game shows a "use the mobile or desktop app" message) since browsers can't listen for inbound TCP/WS. See [`decisions.md`](./decisions.md) § "Web browser support build history" for the full step-by-step history.
- **Network**: pub.dev + github.com must be reachable for `flutter pub get`.