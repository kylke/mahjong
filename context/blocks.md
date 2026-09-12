# Building Blocks

Each block is a self-contained package with its own end-to-end test. Blocks
compose upward; no block depends on a later one. All blocks are **done**.

> **Where to find things now:**
> - Package layout + file listing → [`architecture.md`](./architecture.md) § "Repository layout"
> - Dependency graph → [`architecture.md`](./architecture.md) § "Dependency graph"
> - `Player` interface + implementations → [`architecture.md`](./architecture.md) § "The Player interface"
> - Test inventory (files, counts, what they cover) → [`testing.md`](./testing.md)
> - Flutter app widget specs → [`view.md`](./view.md)
> - App skeleton build history → [`decisions.md`](./decisions.md) § "Flutter app skeleton build history"
> - Web support history → [`decisions.md`](./decisions.md) § "Web browser support build history"

Build order: **1 → 2 → 3 → 6 (early) → 4 → 5 → 7 → 8 → 9 → app skeleton**.
Rationale: 6 is small and gives a playable sanity check before networking
complexity. Blocks 7–9 extend the CLI for LAN multiplayer.

---

## Block 1 — Rules Engine (`mahjong_engine`)  [done]

Pure data + pure functions. No async, no IO, no Flutter. The foundation
everything else stands on.

### Key design decisions
- `Action` is a sealed union (`Draw`, `Discard`, `ClaimChow`, `ClaimPung`,
  `ClaimKong`, `DeclareKong`, `AddKong`, `Hu`, `Pass`) defined here so all
  upper layers share one vocabulary.
- `HuDetector` is structured for special-pattern plugins via a
  `HandPattern` list (`name`, `applies(decomposition) → bool`, `tai`). v1
  implements only standard 5-melds + 1-pair.
- `Scorer` applies a 10-台 cap to `totalTai` (post-flower, post-連莊).
  `taiBreakdown` reports raw (pre-cap) values.
- Tile serialization is by `Tile.shortName` (string), used by the wire
  protocol and CLI rendering.

### Out of scope for v1
- ~~Most special-hand patterns~~ — **All 15 patterns implemented** (D3 complete,
  verified 2026-08-27): 對對胡, 七對, 平胡, 清一色, 混一色, 字一色, 三暗刻,
  四暗刻, 三同刻, 三步高, 一色三同順, 三色三同順, 五門齊, 全求人, 半求人 —
  all in `hand_patterns.dart` with 14 golden fixtures (see `testing.md`).
  Only limit hands (大三元, 大四喜, 十三么, 九蓮寶燈, etc. — deferred D4) remain out of scope.

---

## Block 2 — Game Session (`mahjong_session`)  [done]

Drives a full single hand (一局): turn order, draw/discard/claim loop,
flower replacement, dead-wall draw/流局, dealer & 連莊 bookkeeping. Emits
`GameEvent`s for observers.

### Key design decisions
- `Player` is the only async seam: `requestAction(View) → Future<Action>`
  + `notify(GameEvent)`. All upper layers (bots, CLI, UI, net) implement
  this interface.
- `View` is per-seat — **never** includes other seats' concealed tiles.
  Carries `lastDrawnTile` (for UI highlighting), `isMyTurn`/`isClaimWindow`
  flags, `actionTimeoutSeconds` (set by `NetClientPlayer` for remote
  clients; null for local/bot).
- `GameEvent` is a sealed hierarchy: `HandStarted`, `TurnStarted`, `Drawn`,
  `Discarded`, `ClaimMade`, `FlowerDrawn`, `KongDeclared`, `HuDeclared`,
  `HandEnded`.
- Barrel: `session.dart` re-exports all session types + key engine types.
- `replacePlayer(Seat, Player)` + `onPlayerError` callback enable mid-hand
  bot substitution (see "Disconnect Handling" below).

---

## Block 3 — Bot Players (`mahjong_bots`)  [done]

Provides a `Player` implementation that picks actions via simple
heuristics. Deterministic given a seed.

### Heuristic order (evaluate top-down, take first applicable)
1. If `view.claims?.canHu` or self-draw hu → `Hu`.
2. If can `AddKong` on a tile already melded as pung → `AddKong`.
3. If can `DeclareKong` (held 4 of a kind) and the tile is a dragon or own
   seat wind → `DeclareKong`.
4. If can `ClaimKong` from discard and tile is dragon or own seat wind →
   `ClaimKong`.
5. If can `ClaimPung` and tile is dragon, own seat wind, or completes a
   triplet of a tile already held twice → `ClaimPung`.
6. If can `ClaimChow` from previous player → claim only when both hand tiles
   the meld consumes are loose — isolation score ≤ 1 scored against the
   post-claim hand (at most one same-suit neighbor each, never keepers or
   pairs); among qualifying melds take the least isolating, otherwise pass
   (added 2026-08-27, was: claim any chow).
7. Otherwise: discard the most "isolated" tile.
   - Isolation score: count of tiles within ±2 of same suit (neighbors).
     Lower = more isolated.
   - Honors: treat as isolated unless own wind or dragon (keepers).
   - Tie-break: seeded RNG.
8. On forced draw with no discard choice: discard the most isolated tile.

---

## Block 6 — CLI / Text UI (`mahjong_cli`)  [done]

A `dart run` console app so a human can play one hand against 3 bots
before any Flutter UI exists. Sanity-check the rules and feel.

### Behaviour
- Prints the player's hand as text, grouped by suit then honors, using
  `Tile.shortName` labels. Drawn tile marked with `*`.
- Own turn: numbered discard menu + `k) kong` + `h) hu`.
- Claim window: `h) hu  p) pung  g) kong  c0) chow  c1) chow  ...  s) skip`.
- Bot turns print a one-line log: `南 bot: discarded p3`.
- Hand end: `Game Over` summary + machine-readable `RESULT` line (see
  `cli_smoke_test.dart` / `helpers/cli_driver.dart`).

### Implementation notes
- `LineReader` abstraction wraps stdin in an async stream (non-blocking).
  Replaced the old `readLineSync` which blocked the event loop and
  prevented host mode from processing remote client actions.
- Blocks 8–9 extracted shared IO into `cli_io.dart` (`promptAction` +
  `printEvent`) and added client/host modes.

---

## Block 4 — Networking Transport (`mahjong_net`)  [done]

Moves `Action` / `View` / `GameEvent` messages between a host and 1–3 LAN
clients. TCP on LAN.

> **mDNS removed (2026-07-23):** the original spec included mDNS
> (`_mahjong._tcp`) advertising for LAN game discovery. mDNS was removed
> to prepare for future web browser support (UDP multicast is impossible
> in browsers). Players now connect via manual IP+port entry.

### Key design decisions
- **Wire format**: newline-delimited JSON. Each message is a JSON object
  on one line, terminated by `\n`. Types tagged with a `type` field.
- **`ServerEvent`** (host → client): sealed class — `ViewEvent(View)`,
  `GameEventMessage(GameEvent)`, `ResultEvent(HandResult)`,
  `RejectedEvent(String)`.
- **`ClientAction`** (client → host): sealed class — `ActionMessage(Action)`.
- **`HostServer`**: dual-listen TCP + WebSocket server with per-seat
  connection management. `start({required int port, int? wsPort,
  InternetAddress? address})` opens a `ServerSocket` on `port` (TCP, for
  CLI/mobile clients) and an `HttpServer` + `WebSocketTransformer` on
  `wsPort` (WebSocket, for browser clients) — both behind a common
  `HostConnection` abstraction (see below). `sendTo(seat, event)` /
  `broadcast(event)` for outbound; `actionFor(seat) → Future<ClientAction>`
  (buffered completer) for inbound. `onConnection` stream emits
  `HostConnection` (not `Socket`) for accepting new clients — works for
  both TCP and WebSocket connections. `onDisconnect` stream +
  `removeSeat(seat)` for disconnect handling.
- **`HostConnection`**: abstract interface (`actions` stream, `onDone`
  stream, `send(ServerEvent)`, `close()`) abstracting over TCP `Socket`
  and `WebSocket`. Two internal impls: `_TcpHostConnection` (wraps
  `Socket`, `Utf8Decoder`+`LineSplitter`) and `_WsHostConnection` (wraps
  `WebSocket`, messages already framed). Step 4 of the web plan (done
  2026-07-26) — enables browser Join mode.
- **`ClientTransport`**: abstract class with a factory constructor that
  dispatches via conditional imports — `TcpClientTransport` (TCP `Socket`,
  `dart:io`) on mobile/desktop/CLI, `WebSocketClientTransport`
  (`package:web` WebSocket, migrated from `dart:html` 2026-07-26) on web.
  Interface: `connect(host, port)`, `send(action)`, `events` stream,
  `isConnected`, `close()`. A `client_transport_stub.dart` fallback throws
  `UnsupportedError` when neither `dart:io` nor `package:web` is available.
  The line-delimited JSON protocol maps directly to WebSocket text messages
  on web (no `LineSplitter`).
- **Block 4 boundary**: transport + protocol only. `NetClientPlayer`
  (adapting `HostServer` → `Player`) is Block 5.

### Web support
`dart:io` `Socket`/`ServerSocket` block web compilation. `ClientTransport`
now uses conditional imports (step 3 of the web plan done, 2026-07-26):
TCP on io, WebSocket on web. The web client (`client_transport_web.dart`)
was migrated from the deprecated `dart:html` to `package:web`
(`package:web/web.dart` — JS interop extension types; 2026-07-26; switched
from `web/helpers.dart` to `web/web.dart` in the cleanup pass — `web.dart`
re-exports the same helpers and is NOT deprecated, so `dart analyze` is
now fully clean with 0 infos). `HostServer` now dual-listens on TCP +
WebSocket (step 4 done, 2026-07-26) via the `HostConnection` abstraction —
browser clients can join desktop/mobile hosts. Join mode is now
**enabled in the UI on web** (the `kIsWeb` guard on the Join card was
removed); Host mode remains disabled on web.

---

## Block 5 — Host Assembly (`mahjong_host`)  [done]

Glue layer. A host device fills 4 seats with a mix of: local bots
(`HeuristicBot`), a local human (`LocalHumanPlayer`), and remote humans
(`NetClientPlayer` over `HostServer`). Run a full hand.

### Key classes
- **`SeatConfig`** (in `seat_config.dart`) — sealed hierarchy:
  `BotSeat(seed)`, `LocalHumanSeat(requestAction, onEvent)`,
  `RemoteHumanSeat()`. Pure types — no `dart:io`, no `mahjong_net` import.
  Shared by `LocalGame` and `HostedGame`.
- **`buildLocalPlayer`** (in `host_player_builder.dart`) — shared helper
  that constructs a `Player` from a `BotSeat` or `LocalHumanSeat`
  (returns `null` for `RemoteHumanSeat`, which the caller must handle via
  `NetClientPlayer`). Used by both `LocalGame._buildPlayers` and
  `HostedGame._buildPlayers` to avoid duplicating the switch-case logic.
- **`LocalGame`** (in `local_game.dart`) — local-only assembly: accepts
  `BotSeat` + `LocalHumanSeat` only (throws on `RemoteHumanSeat`). No
  `HostServer`/`NetClientPlayer`/`mahjong_net` dependency, so no transitive
  `dart:io` import. Used by `LocalGameController` (Flutter app) so Local
  mode can compile for web. `runHand()` builds the `GameSession` and
  returns the result.
- **`HostedGame`** (in `hosted_game.dart`) — full assembly: takes
  `Map<Seat, SeatConfig>` (all three seat kinds), builds the `GameSession`
  with the right `Player` impls, wires disconnect→bot substitution (see
  below). Imports `mahjong_net` for `HostServer`/`NetClientPlayer` — used
  by `HostGameController` and CLI host mode. Still imports `HeuristicBot`
  directly for `substituteBot` (disconnect-specific logic, not shared via
  `buildLocalPlayer`).
- **`NetClientPlayer`** — host-side adapter wrapping `HostServer` + `Seat`.
  `requestAction(view)` sends `ViewEvent` and awaits the client's `Action`
  via `actionFor(seat)`. `notify(event)` sends `GameEventMessage`.
- **`LocalHumanPlayer`** — adapts a local UI controller to `Player` via
  callbacks. Used by CLI host mode and the Flutter app.

---

## Block 7 — LAN Transport Fixes (`mahjong_net`)  [done]

Makes the networking layer work on a real LAN instead of loopback only.

> **mDNS + `network_util.dart` removed (2026-07-23):** the original Block 7
> delivered `0.0.0.0` binding **plus** mDNS advertising of the host's LAN
> IP (`getLocalLanIp`). The mDNS + LAN-IP-discovery parts were removed for
> future web browser support. Only the `0.0.0.0` bind remains.

### Current change
- `HostServer.start({required int port, InternetAddress? address})` —
  default `InternetAddress.anyIPv4` (`0.0.0.0`). Loopback tests pass
  `InternetAddress.loopbackIPv4` explicitly.

### Removed (2026-07-23)
- ~~`lib/network_util.dart` — `getLocalLanIp()`~~
- ~~`MdnsAdvertiser.advertise(... {String? hostIp})`~~
- ~~`test/e2e/lan_transport_test.dart` (4 tests)~~

---

## Block 8 — CLI Client Mode (`mahjong_cli` + `mahjong_net`)  [done]

A CLI player that connects to a remote host via `ClientTransport` and
plays interactively. Extracts shared IO logic from `CliPlayer`.

### Key additions
- **`cli_io.dart`** — `promptAction(view, seat, reader, stdout)` +
  `printEvent(event, mySeat, stdout)` extracted from `CliPlayer`.
  `LineReader` abstraction (async, non-blocking).
- **`cli_client_session.dart`** — `CliClientSession`: event loop over
  `transport.events` (`ViewEvent`→prompt, `GameEventMessage`→print,
  `RejectedEvent`→print, `ResultEvent`→print+end).
- **`join` subcommand** — `dart run bin/mahjong_cli.dart join --host <IP>
  --port <P>` (both flags required; mDNS browse removed 2026-07-23).

---

## Block 9 — CLI Host Mode (`mahjong_cli` + `mahjong_host`)  [done]

Hosts a networked game from the CLI with a flexible mix of local human +
remote humans + bots (1–4 humans, rest bots).

### Key additions
- **`cli_host_session.dart`** — `CliHostSession`: starts `HostServer` on
  `0.0.0.0`, prints host IP + port for manual sharing, waits for
  `humanCount - 1` connections (South → West → North), builds
  `SeatConfig` map, runs `HostedGame.runHand`.
- **Subcommands** in `bin/mahjong_cli.dart`:
  - `[seed]` — local-only mode (1 human + 3 bots, backward compat)
  - `host --humans <N> [--seed <S>] [--port <P>]` — host mode
  - `join --host <IP> --port <P>` — client mode (from Block 8)
- Host is always East (dealer/莊家). Seats assigned South → West → North
  in connection order.

---

## Disconnect Handling (post-Block 9)  [done]

### Problem
A client disconnecting mid-hand made `NetClientPlayer.requestAction`
throw (`StateError` or `TimeoutException`), which propagated uncaught
through `GameSession` → `HostedGame` → `CliHostSession`, crashing the
host. Other connected clients were left hanging. The host disconnecting
made clients see a raw socket error.

### Solution
**Client disconnect → bot substitution:**
- `HostServer` gained `onDisconnect` (broadcast `Stream<Seat>`) and
  `removeSeat(Seat)` — clean removal without triggering stale disconnect
  events (`markRemoved` flag).
- `GameSession` gained `replacePlayer(Seat, Player)` + `onPlayerError`
  callback — the two `requestAction` call sites (own turn + claim window)
  wrap in try/catch, call `onPlayerError`, swap in the replacement, and
  retry.
- `HostedGame.runHand` wires it: listens to `onDisconnect` for immediate
  swap, sets `onPlayerError` for reactive swap (on `requestAction` throw).
  Guards against double-swap via `substitutedSeats` set. Substitutes
  `HeuristicBot(seat, seed: handSeed + seatIndex + 1)` deterministically.
- The `onPlayerError` callback is wrapped in try-catch in the session —
  if the callback itself throws, the original error is rethrown.

**Host disconnect → friendly message:**
- `CliClientSession.run()` wraps the `await for` loop in `on Object
  catch (e)`. On clean stream close: prints "Connection closed by host.
  The game cannot continue." On stream error: logs error details to
  stderr, prints "Connection to host lost. The game cannot continue." to
  stdout. Returns normally (exit 0) in both cases.

### New APIs
- `HostServer.onDisconnect` → `Stream<Seat>` (broadcast)
- `HostServer.removeSeat(Seat)` → destroys socket, suppresses `onDisconnect`
- `GameSession.replacePlayer(Seat, Player)` → validates seat match, swaps
- `GameSession.onPlayerError` → `Player? Function(Seat, Object)?`

---

## Flutter app skeleton (`apps/mahjong_app/`)  [done]

A Flutter app for Android + web that provides a visual UI for all three
game modes (local vs bots, host, join). The app is a **thin shell** — all
game logic, networking, and session orchestration live in the existing
pure Dart packages.

### GameController seam

The UI is fully abstracted from the engine via a `GameController` seam
(pure Dart, no Flutter import):
- `Stream<GameState>` — the UI listens and rebuilds on each snapshot
- `submitAction(Action)` — the UI calls this on button taps
- 3 implementations: `LocalGameController`, `HostGameController`,
  `ClientGameController`

This means:
- Controllers are testable with `dart test` (no Flutter SDK needed)
- Future UIs (web, desktop) can reuse the same controllers
- Swapping local → host → client mode is a one-line change in the widget
  tree

### `setState` safety

`_broadcast` in `GameSession` calls `Player.notify` synchronously during
the turn loop. The Flutter `onEvent` callback must NOT call `setState`
directly. The controller uses a `StreamController<GameState>.broadcast()`
which decouples the synchronous `notify` from the async Flutter rebuild
cycle. The widget calls `setState` in the stream listener (safe — not
during build).

### CLI as template

Each controller mirrors a CLI session, replacing stdin/stdout I/O with
`Stream<GameState>` + `submitAction`:

| Controller | CLI mirror | Key file |
|---|---|---|
| `LocalGameController` | local mode | `mahjong_cli/bin/mahjong_cli.dart` (uses `LocalGame`, not `HostedGame`) |
| `ClientGameController` | `CliClientSession` | `mahjong_cli/lib/cli_client_session.dart` |
| `HostGameController` | `CliHostSession` | `mahjong_cli/lib/cli_host_session.dart` |

### Multi-platform (Android + web)
- Android: `INTERNET` permission in `AndroidManifest.xml`
- No platform-specific Dart code — `dart:io` is cross-platform
- Web: platform scaffolded (`web/` dir via `flutter create --platforms web`);
  Local mode (Play vs Bots) works in a browser (`LocalGameController` has no
  `dart:io` import). Join mode now works on web — `ClientTransport` uses
  conditional imports (step 3 done) for the client side (web impl migrated
  from `dart:html` to `package:web` 2026-07-26; now imports
  `package:web/web.dart` rather than the deprecated `web/helpers.dart`), and
  `HostServer` dual-listens on TCP + WebSocket (step 4 done, 2026-07-26) so a
  browser client can join a desktop/mobile host. The `kIsWeb` guard on the
  Join card was removed. Host Game shows a "use the mobile or desktop app"
  message on web (browsers can't listen for inbound TCP/WS — Host mode
  disabled via `kIsWeb` guard). See
  [`decisions.md`](./decisions.md) § "Web browser support build history"
  for details. (step 6: minor cleanups).

### Settings + localization (added 2026-08-22)
- `AppSettings extends ChangeNotifier` (`lib/settings.dart`) holds 4 settings:
  `AppLanguage` (en/zh), `ThemeMode` (light/dark/system), `BotSpeed`
  (instant/fast/medium/slow), and `actionTimeoutSeconds` (30/60/90/0=∞).
- `lib/ui/settings_view.dart` — settings screen (language/theme/bot-speed
  `SegmentedButton`s + action-timeout dropdown); opened via an AppBar icon in
  `mode_selection_view.dart`.
- `main.dart` takes `AppSettings`, uses `ListenableBuilder` to react to
  theme/language changes (passes `ThemeMode` to `MaterialApp`).
- **All UI labels are localized** via `AppSettings` string getters (seat
  labels, phase labels, action hints, event-log toggle, result-screen
  buttons, settings screen). `game_view.dart`, `result_widget.dart`,
  `event_log_widget.dart`, `opponent_zone_widget.dart`, and
  `mode_selection_view.dart` all accept `AppSettings`.
- Bot-speed delay is wired through `BotSeat(delay:, maxDelay:)` →
  `HeuristicBot(delay:, maxDelay:)` → `LocalGameController` passes
  `settings.botSpeed.delay` + `.maxDelay`.
  `host_player_builder.dart`'s `buildLocalPlayer` forwards both from
  `BotSeat` to `HeuristicBot`. Per action the bot waits a **uniform random
  duration in `[delay, maxDelay]`** — instant: always `0`; fast: `0.1–1s`;
  medium: `1–3s`; slow: `3–5s`. The jitter draws from a dedicated
  `Random` (NOT the seeded game `Rng`) so pacing never perturbs decisions
  or replays. The settings tile shows the selected range via
  `botSpeedSubtitle`.
- `actionTimeoutSeconds` is stored but **not yet wired** into `NetClientPlayer`
  (deferred — `NetClientPlayer` still uses its fixed 60s timeout).

### Tile graphics (added 2026-08-27)

Tiles render as images, not text labels:
- Assets: `apps/mahjong_app/assets/tiles/` — face artwork from the
  [samoheen/mahjong-tiles](https://github.com/samoheen/mahjong-tiles) Hong
  Kong set (public domain CC0, chosen over the FluffyStuff riichi set because
  it matches the Taiwanese tile aesthetic and includes all 8 flower/season
  tiles), rasterized to 1x/2.0x/3.0x PNGs (60×84 base, 5:7 ratio) by
  `tool/make_tile_assets.sh` (reproducible: download → rsvg-convert →
  ImageMagick PNG8). Attribution in `assets/tiles/CREDITS.md`.
- `lib/ui/tile_image.dart`: `TileImage` (draws the ivory tile body + layers
  the face artwork; const-constructible; **no default key** — duplicate tile
  kinds repeat as siblings, so callers pass context-unique keys and tests
  find tiles by widget predicate; semantics label = `Tile.displayName`) +
  `HandTile` (tap-to-select / drawn-tile states) +
  `tileAssetName`/`tileAssetPath` (mapping indexed by `Tile.id`).
- Rewired widgets: `hand_widget.dart` (single-line sorted hand, drawn tile
  detached at the right end, no suit labels; melds + flowers as single lines
  above; each line centered when it fits, horizontal scroll when it
  overflows), `opponent_zone_widget.dart` (image
  melds — the discard rows were removed 2026-08-27, discards live on the
  table river per `view.md` §6), `game_view.dart` (center last-discard image
  — now the table river: every discard lands directly on its jittered
  scatter cell with a random tilt; the newest renders big (60×84) on its own
  cell and shrinks back onto it when the next discard arrives — no center
  section, no exclusion zones; cells from `lib/ui/river_layout.dart` —
  top-bar mini tile, south header no longer
  duplicates meld/flower text),
  `claim_popup.dart` (every option row shows its tile combination — the
  transparent-barrier `DialogRoute` claim panel anchored below the newest
  discard; replaced `claim_dialog.dart` 2026-09-02),
  `kong_dialog.dart`
  (leading tile images). Sizes per `view.md` §11.
- Tests: `hand_widget_test.dart` locates tiles by widget predicate (not
  text/keys) + a duplicate-kind collision test;
  `test/tile_image_test.dart` covers the 42-tile mapping + key semantics.
- Face-down tiles are not needed (opponent concealed hands are never shown).

### Waiting-phase view freshness (added 2026-09-08)

The session builds a `View` only when it asks a seat to act
(`requestAction`); between action requests the controllers broadcast
event-only `GameState.waiting` snapshots. `game_view.dart` used to render
`state.pendingView ?? _lastView` during that stretch — a stale cached view in
which a just-discarded tile stayed in the displayed hand until the next draw
(while already on the event-derived river).

- New `lib/ui/display_view.dart`: `deriveDisplayView(view, events,
  {mySeat, afterKong})` — a pure function applying broadcast `GameEvent`s to
  the cached `View`. Own discards leave the hand and clear the drawn-tile
  marker (mirrors session `_doDiscard`); claims/kongs move tiles into melds
  (own seat) or update `allMelds` (opponents; a melded kong arrives as a
  ClaimMade+KongDeclared pair — only ClaimMade adds the meld, an added kong
  promotes the pung); flower replacements move flowers; `TurnStarted`
  updates `currentTurn`; the live wall decrements once per normal draw —
  replacement (dead-wall) draws are recognized by their `Drawn` event
  immediately following a `KongDeclared` (`afterKong` threaded across
  incremental calls, because controllers push one event per snapshot).
- `game_view.dart` `_onState`: on waiting snapshots it applies the new
  events since the captured view (`_lastViewEventCount`/`_lastAfterKong`
  bookkeeping; reset on new view capture and on play-again restarts).

### Out of scope for the skeleton
- ~~Tile image assets (text labels only — see `TODO.md` D6)~~ — **Done**
  2026-08-27 (see "Tile graphics" above); `TODO.md` D6 closed.
- Animations / transitions (one exception added 2026-08-27: the
  Flutter-native table-river settle motion — see `view.md` §6)
- Full 4-seat table layout (vertical list layout; 4-quadrant landscape
  layout added later — see [`view.md`](./view.md))
- Multi-hand chaining for networked modes (Host/Client controllers still
  single-hand; `LocalGameController` now chains hands — "Play Again"
  continues to the next hand instead of restarting, see
  `decisions.md` 2026-07-26)
- Game discovery (direct IP+port only; automatic discovery removed with
  mDNS)
- ~~Theme / dark mode~~ — **Done** 2026-08-22: `AppSettings` (`lib/settings.dart`)
  holds `ThemeMode` (light/dark/system); `main.dart` passes it to `MaterialApp`
  via `ListenableBuilder`.
- ~~Settings screen~~ — **Done** 2026-08-22: `lib/ui/settings_view.dart` with
  language (EN/繁中) + theme + bot-speed SegmentedButtons + action-timeout
  dropdown. `AppSettings extends ChangeNotifier`; all UI labels localized via
  `AppSettings` string getters. Bot-speed delay wired through `BotSeat` →
  `HeuristicBot.delay`. Action-timeout is stored but not yet wired into
  `NetClientPlayer` (deferred).
- ~~Widget tests (deferred — controller tests cover the logic)~~ — **Added**
  2026-07-26: `apps/mahjong_app/test/widget/hand_widget_test.dart` (5 tests)
  covering `HandWidget` tap-to-select/tap-to-discard + `GameView`
  tap→`submitAction`. Run with `flutter test` (the `tool/check.sh` now uses
  `flutter analyze` + `flutter test` for the app package).

---

## Cross-block dependencies

```
Block 1  →  none
Block 2  →  Block 1
Block 3  →  Block 2
Block 6  →  Blocks 1, 2, 3 (and a local human adapter)
Block 4  →  Block 2 (uses Action/Event types)
Block 5  →  Blocks 2, 3, 4
Block 7  →  Block 4 (extends HostServer for LAN: 0.0.0.0 bind; mDNS removed)
Block 8  →  Blocks 4, 5 (CLI client via ClientTransport + HostedGame for tests)
Block 9  →  Blocks 5, 7, 8 (CLI host via HostedGame + HostServer + shared IO from Block 8)
App      →  Block 5 (HostedGame + LocalHumanPlayer) + Block 4 (ClientTransport for join mode)
```