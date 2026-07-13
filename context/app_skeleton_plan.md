# Flutter App Skeleton — Execution Plan

> Companion to the spec in [`blocks.md`](./blocks.md) § "Flutter app skeleton". This
> document breaks the spec into concrete ordered steps with per-step commit messages,
> tests, and verification commands. The spec is the source of truth for *what* to
> build; this plan is the source of truth for *how* to build it incrementally.

## Goal

Create `apps/mahjong_app/` — a Flutter app (Android + iOS) that provides a visual UI
for all three game modes (local vs bots, host, join). The app is a **thin shell**:
all game logic, networking, and session orchestration live in the existing pure Dart
packages. The app only renders `GameState` snapshots from a stream and calls
`submitAction` on button taps.

## Architecture recap

```
┌─────────────────────────────────────────────────────────┐
│  Flutter Widgets (mahjong_app/ui)                        │
│   Widgets render GameState, capture Action taps          │
├─────────────────────────────────────────────────────────┤
│  GameController (pure Dart, no Flutter import)           │
│   Abstract seam: Stream<GameState> + submitAction        │
│   3 implementations:                                     │
│    ├─ LocalGameController   (1 human + 3 bots, in-proc)  │
│    ├─ HostGameController    (host: local human + remote) │
│    └─ ClientGameController  (join: connect to host)      │
├─────────────────────────────────────────────────────────┤
│  Existing pure Dart packages (unchanged)                 │
│   mahjong_host / mahjong_net / mahjong_session / ...     │
└─────────────────────────────────────────────────────────┘
```

The `GameController` layer is **pure Dart** (no Flutter import). This is what makes
steps 1–5 runnable with `dart test` and integrated into `./tool/check.sh` without a
Flutter SDK installed. Widgets (steps 6–9) are the only code that imports Flutter.

## CLI as template

The CLI sessions are near-exact mirrors of what the controllers must do, minus the
stdin/stdout I/O (replaced by a `Stream<GameState>` + `submitAction`):

| Controller              | CLI mirror                    | Key file                                    |
|---|---|---|
| `LocalGameController`   | local mode (`dart run ... [seed]`) | `mahjong_cli/bin/mahjong_cli.dart` (local branch) |
| `ClientGameController`  | `CliClientSession`            | `mahjong_cli/lib/cli_client_session.dart`   |
| `HostGameController`    | `CliHostSession`              | `mahjong_cli/lib/cli_host_session.dart`     |

The `requestAction` callback in each controller stores a `Completer<Action>` and
pushes a `GameState(myTurn or claimWindow)` to the stream; `submitAction` completes
that completer. The `onEvent` callback appends to the events list and pushes a
`GameState(waiting)`.

## Phases

| Phase | Steps | Tooling | Flutter SDK needed? |
|---|---|---|---|
| **A** — Pure Dart controller layer | 1–5 | `dart` / `dart test` | No |
| **B** — Flutter scaffolding + UI | 6–9 | `flutter` / `flutter test` | Yes |

Phase A is unblocked by the missing Android SDK and works without Flutter installed.
Phase B requires `flutter create` + `flutter pub get` (network access to pub.dev).
Actual APK builds (later milestone) additionally require the Android SDK; iOS builds
require a macOS host with Xcode (not buildable from this Linux machine — expected).

## Steps

### Step 1 — Scaffold `apps/mahjong_app/` as a plain Dart package ✓ done

**Commit:** `app-skeleton: scaffold apps/mahjong_app package` (`1c76446`)

**What:**
- Create `apps/mahjong_app/` directory.
- `pubspec.yaml` — plain Dart package (no Flutter SDK constraint yet):
  - `name: mahjong_app`, `description: Flutter app for Taiwanese Mahjong.`, `publish: none`
  - `environment.sdk: ^3.4.0` (matches sibling packages)
  - `dependencies:` path deps to `mahjong_host` and `mahjong_net` (per dependency graph in `architecture.md:166-168`)
  - `dev_dependencies:` `test: ^1.25.0`, `lints: ^5.0.0` (matches `mahjong_cli/pubspec.yaml`)
- `lib/mahjong_app.dart` — barrel export (empty for now, populated as controllers are added).
- `.gitignore` already covers `.dart_tool/`, `build/`, Flutter platform artifacts (see root `.gitignore`).

**Why plain Dart first:** lets steps 2–5 run with `dart test` and lets
`./tool/check.sh` (which already handles `apps/*` per `tool/check.sh:26-34`) verify
the controller layer before any Flutter scaffolding exists. Step 6 converts the
pubspec to a Flutter package.

**Verify:**
```bash
cd apps/mahjong_app && dart pub get && dart analyze --fatal-warnings
```
No tests yet — the package has no code. `dart analyze` must pass cleanly.

---

### Step 2 — `GameController` seam + `GameState` + `GamePhase` ✓ done

**Commit:** `app-skeleton: add GameController seam + GameState` (`51489b2`)

**What:**
- `lib/game_controller.dart`:
  - `abstract class GameController` per `blocks.md:436-453`:
    - `Seat get mySeat`
    - `Stream<GameState> get stateStream`
    - `void submitAction(Action action)`
    - `Future<HandResult> start()`
    - `Future<void> dispose()`
  - `class GameState` per `blocks.md:458-464` — immutable snapshot:
    - `final View? pendingView` (null when not our turn / waiting)
    - `final List<GameEvent> events` (accumulated log)
    - `final HandResult? result` (non-null when hand ended)
    - `final GamePhase phase`
    - `final String? statusMessage` ("Connecting..." / "Waiting for players..." etc.)
  - `enum GamePhase { waiting, myTurn, claimWindow, ended }`
- Add `export 'game_controller.dart';` to `lib/mahjong_app.dart` barrel.

**Notes:**
- `GameState` should be immutable (all `final` fields). The `events` list is
  accumulated inside the controller; each `GameState` push carries a new snapshot.
- No `setState` in this layer — that's the widget's job. The controller uses a
  `StreamController<GameState>.broadcast()` (per `setState` safety note in
  `blocks.md:534-555`).
- No Flutter import. This file must be testable with `dart test`.

**Verify:**
```bash
cd apps/mahjong_app && dart analyze --fatal-warnings
```
No test yet — the abstract class + data class are verified by the controller tests
in steps 3–5.

---

### Step 3 — `LocalGameController` + test ✓ done

**Commit:** `app-skeleton: add LocalGameController + test` (`80a5b51`)

**What:**
- `lib/local_game_controller.dart`:
  - `class LocalGameController extends GameController` per `blocks.md:472-478`:
    - Constructor: `LocalGameController({required int seed, Seat mySeat = Seat.east})`
    - Builds `HostedGame` with `LocalHumanSeat` (East) + 3 `BotSeat(seed+1, seed+2, seed+3)`
    - No `HostServer`, no networking (mirrors CLI local mode)
    - `requestAction` callback → stores `Completer<Action>`, pushes
      `GameState(myTurn or claimWindow)` to stream
    - `onEvent` callback → appends to events list, pushes `GameState(waiting)` to
      stream; on `HandEnded` pushes `GameState(ended)` with `result`
    - `submitAction(action)` → completes the pending completer (throws
      `StateError` if no pending action)
    - `start()` → calls `HostedGame.runHand(dealerSeat: Seat.east, lianZhuangTai: 0, seed: seed)`
    - `dispose()` → cancels subscriptions, closes stream controller
- `test/local_game_controller_test.dart` (`dart test`):
  - **Test 1 — hand completes:** create controller, call `start()` in background,
    listen to `stateStream`, auto-respond to each `myTurn`/`claimWindow` state by
    calling `submitAction` with a legal action (discard first concealed tile, or
    `Hu` when `pendingView` is winning, or `Pass` in claim window — mirrors
    `cli_client_test.dart`'s `_decideAction` helper). Assert: `HandEnded` emitted,
    `result.winType` is valid, stream reaches `GamePhase.ended`.
  - **Test 2 — events flow:** assert `stateStream` emits at least one state per
    phase transition (waiting → myTurn → waiting → ... → ended).
  - Pattern: the auto-responder loop drives the controller the same way
    `cli_client_test.dart:124-126` drives the CLI with `_autoDiscardReader`.
- Add `export 'local_game_controller.dart';` to barrel.

**Verify:**
```bash
cd apps/mahjong_app && dart test test/local_game_controller_test.dart
cd apps/mahjong_app && dart analyze --fatal-warnings
```

---

### Step 4 — `ClientGameController` + test ✓ done

**Commit:** `app-skeleton: add ClientGameController + test` (`18202ac`)

**What:**
- `lib/client_game_controller.dart`:
  - `class ClientGameController extends GameController` per `blocks.md:490-498`:
    - Constructor: `ClientGameController({required ClientTransport transport, Seat? seat})`
    - `seat` optional — auto-detected from first `ViewEvent` (mirrors
      `cli_client_session.dart:45-48`)
    - Event loop over `transport.events` (mirrors `cli_client_session.dart:42-65`):
      - `ViewEvent` → detect seat if unknown, store `Completer<Action>`, push
        `GameState(myTurn or claimWindow)` with `pendingView = view`
      - `GameEventMessage` → append `event` to events, push `GameState(waiting)`;
        if `event is HandEnded`, push `GameState(ended)` with `result`
      - `RejectedEvent` → push `GameState(waiting)` with `statusMessage` = reason
        (next `ViewEvent` re-prompt, same as CLI)
      - `ResultEvent` → push `GameState(ended)` with `result`
    - `submitAction(action)` → `transport.send(ActionMessage(action))` (completes
      the pending completer so the event loop can continue)
    - Host disconnect (stream closes / errors) → push
      `GameState(ended, statusMessage: "Host disconnected")` (mirrors
      `cli_client_session.dart:67-70`)
    - `start()` → kick off the event loop, return a `Future<HandResult>` that
      completes when the hand ends
    - `dispose()` → `transport.close()`, cancel subscriptions, close stream
- `test/client_game_controller_test.dart` (`dart test`):
  - **Test 1 — loopback full hand:** start a `HostServer` (loopback), connect a
    `ClientTransport`, assign seat South, build a `HostedGame` with 1
    `RemoteHumanSeat` (South) + 3 `BotSeat`s. Run `HostedGame.runHand` in
    background. Create `ClientGameController`, listen to `stateStream`, auto-respond
    to `myTurn`/`claimWindow` states via `submitAction` (same `_decideAction`
    helper as step 3). Assert: stream reaches `ended`, `result.winType` valid.
    Pattern mirrors `cli_client_test.dart:15-75`.
  - **Test 2 — host disconnect → friendly state:** start host + client transport,
    immediately `host.close()`. Assert: `stateStream` emits a `GameState` with
    `phase == ended` and `statusMessage` containing "Host disconnected". Mirrors
    `cli_client_test.dart:77-119`.
- Add `export 'client_game_controller.dart';` to barrel.

**Verify:**
```bash
cd apps/mahjong_app && dart test test/client_game_controller_test.dart
cd apps/mahjong_app && dart analyze --fatal-warnings
```

---

### Step 5 — `HostGameController` + test ✓ done

**Commit:** `app-skeleton: add HostGameController + test` (`d16b5e2`)

**What:**
- `lib/host_game_controller.dart`:
  - `class HostGameController extends GameController` per `blocks.md:480-487`:
    - Constructor: `HostGameController({required int seed, required int humanCount, int? port})`
    - `humanCount` 1–4 (validates, throws `ArgumentError` otherwise — mirrors
      `cli_host_session.dart:37-39`)
    - `mySeat` is always `Seat.east` (host is always dealer)
    - `start()`:
      1. Start `HostServer` on `0.0.0.0:port` (ephemeral if null/0) — mirrors
         `cli_host_session.dart:45`
      2. If `humanCount > 1`, advertise via `MdnsAdvertiser` with `getLocalLanIp()`
         (mirrors `cli_host_session.dart:54-66`). Push `GameState(waiting,
         statusMessage: "Host IP: x.x.x.x:port")` so the UI can display it.
      3. Wait for `humanCount - 1` remote connections via `HostServer.onConnection`,
         assign seats South → West → North in order (mirrors
         `cli_host_session.dart:68-103`). Push "X connected" status to stream on
         each connection.
      4. Build `SeatConfig` map: East = `LocalHumanSeat` (callbacks → stream +
         completer), South/West/North = `RemoteHumanSeat` (if connected) or
         `BotSeat(seed+i+1)` (mirrors `cli_host_session.dart:107-122`)
      5. Call `HostedGame.runHand(dealerSeat: Seat.east, lianZhuangTai: 0, seed: seed)`
    - `requestAction`/`onEvent`/`submitAction` pattern same as
      `LocalGameController` (step 3)
    - Disconnect → bot substitution inherited from `HostedGame` (no extra wiring)
    - `dispose()` → `advertiser?.stop()`, `host.close()`, cancel subscriptions,
      close stream
- `test/host_game_controller_test.dart` (`dart test`):
  - **Test 1 — loopback host + client:** start `HostGameController(humanCount: 2,
    seed: 42, port: 0)`. In parallel, connect a `ClientTransport` to the host's
    advertised port (read from `stateStream` status message or from `HostServer`
    directly via a test seam). Auto-respond on both host (via `submitAction`) and
    client (via `transport.send`). Assert: stream reaches `ended`, `result.winType`
    valid. Pattern mirrors `cli_host_test.dart` 2-human case.
  - **Test 2 — disconnect → bot substitution:** start host with `humanCount: 2`,
    connect a client, then `client.close()` mid-hand. Assert: hand still completes
    (stream reaches `ended`), no throw. Mirrors
    `disconnect_substitution_test.dart:18-90`.
- Add `export 'host_game_controller.dart';` to barrel.

**Verify:**
```bash
cd apps/mahjong_app && dart test test/host_game_controller_test.dart
cd apps/mahjong_app && dart analyze --fatal-warnings
```

---

### Checkpoint — Phase A complete

Run the full CI gate:

```bash
./tool/check.sh
```

All 185 tests (177 in the 6 engine/session/bots/cli/net/host packages + 8
in `mahjong_app`: smoke + 3 LocalGameController + 2 ClientGameController + 2
HostGameController tests) pass with zero `dart analyze` warnings. This is
the integration gate for the pure-Dart controller layer. **Phase A is
complete** — the app package has no Flutter code yet, but the full
`GameController` seam (Local/Client/Host) is tested with `dart test`.

---

### Step 6 — Flutter scaffolding + platform permissions ✓ done

**Commit:** `app-skeleton: flutter create scaffolding + platform perms` (`0632437`)

**What:**
- Run `flutter create --org com.mahjong --platforms=android,ios apps/mahjong_app`
  to generate `android/`, `ios/`, `test/widget_test.dart`, and a default
  `lib/main.dart` + `pubspec.yaml`.
- **Reconcile generated files with Phase A:**
  - `pubspec.yaml`: merge — keep path deps from step 1, add Flutter SDK constraint
    (`flutter:` under `environment`), `uses-material-design: true`, `flutter:` dev
    dependency. Drop generated demo deps if any.
  - `lib/main.dart`: overwrite the generated demo with a placeholder that we'll
    fill in step 7 (or leave minimal for now — just `runApp` with a placeholder
    `Scaffold`).
  - `test/widget_test.dart`: delete the generated demo test (it references the
    demo `main.dart`).
  - Keep all Phase A `lib/*.dart` files (controllers) and `test/*_test.dart` files
    (controller tests) — `flutter create` does not overwrite existing lib/test
    files except `lib/main.dart` and `test/widget_test.dart`.
- **Platform permissions** (per `blocks.md:562-564`):
  - Android `android/app/src/main/AndroidManifest.xml`: add
    `<uses-permission android:name="android.permission.INTERNET"/>`,
    `<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>`,
    `<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>`
  - iOS `ios/Runner/Info.plist`: add Bonjour service
    (`_mahjong._tcp` under `NSBonjourServices`) + local network usage description
    (`NSLocalNetworkUsageDescription` string)
- Run `flutter pub get`.

**Why `flutter create` in place (not in /tmp + merge):** chosen in plan mode. The
generated `pubspec.yaml`/`main.dart`/`widget_test.dart` conflicts are few and
reconciled manually; everything else (`android/`, `ios/`, platform config) is
additive.

**Verify:**
```bash
cd apps/mahjong_app && flutter pub get && flutter analyze
cd apps/mahjong_app && dart test  # controller tests still pass with dart test
```
`flutter analyze` must pass. The controller tests (steps 3–5) must still pass —
they're pure Dart and run with `dart test` even inside a Flutter package.

---

### Step 7 — `main.dart` + mode selection screen ✓ done

**Commit:** `app-skeleton: add main.dart + mode selection screen` (`fd86b09`)

**What:**
- `lib/main.dart`:
  - `runApp(const MahjongApp())` with a `MaterialApp` root
  - `MahjongApp` widget → shows `ModeSelectionView` as the home screen
- `lib/ui/mode_selection_view.dart` (per `blocks.md:503-507`):
  - 3 buttons: "Play vs Bots" / "Host Game" / "Join Game"
  - Seed input field (for local/host) — numeric `TextField`
  - Host: human count input (1–4) — numeric `TextField` or dropdown
  - Join: IP + port text fields
  - On "Start": instantiate the chosen `GameController` (Local/Host/Client) and
    navigate to `GameView(controller: controller)`
- State subscription pattern per `blocks.md:546-552`:
  ```dart
  _subscription = widget.controller.stateStream.listen((state) {
    setState(() => _state = state);
  });
  ```

**Verify:**
```bash
cd apps/mahjong_app && flutter analyze
```
No widget test yet (deferred per `blocks.md:577`). The mode-selection logic is
trivial; controller tests (steps 3–5) cover the behavior.

---

### Step 8 — Game screen widgets ✓ done

**Commit:** `app-skeleton: add game screen widgets` (`aac60a8`)

**What:** Per `blocks.md:509-528`. Single-screen vertical layout:
```
┌────────────────────────────┐
│  Status bar (turn, wall)   │
├────────────────────────────┤
│  Opponent melds (top)      │
├────────────────────────────┤
│  Discard piles (4 columns) │
├────────────────────────────┤
│  Event log (scrollable)    │
├────────────────────────────┤
│  Your hand (tiles)         │
│  Action buttons            │
└────────────────────────────┘
```
- `lib/ui/app_screen.dart` — top-level `Scaffold` + navigation shell
- `lib/ui/game_view.dart` — main game screen; subscribes to
  `controller.stateStream`, renders `GameState`, routes button taps to
  `controller.submitAction`
- `lib/ui/hand_widget.dart` — horizontal row of tile labels (text,
  `Tile.shortName`), drawn tile highlighted with `*` (mirrors
  `cli_view.dart:9-60` rendering). Tap a tile to discard.
- `lib/ui/discard_piles_widget.dart` — 4 columns of tile labels, one per seat
  (from `GameState.pendingView.discards`)
- `lib/ui/event_log_widget.dart` — scrollable text list (same info as
  `cli_io.dart:103-138` `printEvent` — turn starts, discards, claims, flowers,
  kongs, hu, hand ended)
- `lib/ui/claim_dialog.dart` — Hu/Pung/Kong/Chow(indexed)/Skip buttons (mirrors
  `cli_view.dart:86-122` claim menu). Chow options indexed `c0`, `c1`, etc.
- `lib/ui/kong_dialog.dart` — kong tile selection (mirrors
  `cli_io.dart:181-223` `_readKongAction`): list declare-kong tiles + add-kong
  tiles, numbered.
- **Action buttons contextual:** "Hu" / "Kong" on own turn (`GamePhase.myTurn`);
  claim dialog during `GamePhase.claimWindow`; disabled during `waiting`.

**No tile images, no animations** — text labels only, matching CLI information
density (`blocks.md:530`). Visual polish is a later milestone.

**Verify:**
```bash
cd apps/mahjong_app && flutter analyze
cd apps/mahjong_app && dart test  # controller tests still green
```

---

### Step 9 — Result screen ✓ done

**Commit:** `app-skeleton: add result screen` (`ab83f27`)

**What:** Per `blocks.md:528`.
- `lib/ui/result_widget.dart`:
  - Winner, tai breakdown, payments table (mirrors
    `cli_client_session.dart:76-95` `_printResult`)
  - Payments shown per seat with `+`/`-` signs, like the CLI
  - "Play Again" button → dispose current controller, navigate back to
    `ModeSelectionView` (or re-instantiate same mode with same seed — single hand,
    "Play Again" restarts per `blocks.md:595`)
- Shown as an overlay / replacement screen when `GameState.phase == ended`.

**Verify:**
```bash
cd apps/mahjong_app && flutter analyze
cd apps/mahjong_app && dart test
```

---

### Pre-commit (per `AGENTS.md`)

1. Run `ocr review --audience agent` on the workspace diff. Fix findings that make
   sense. Document findings deliberately not fixed in
   [`context/review_not_applied.md`](./review_not_applied.md) with a dated section
   per review run (see the file's header for the format).
2. Run `./tool/check.sh` — must pass with zero warnings.
3. Update [`context/decisions.md`](./decisions.md) change log (add a dated row for
   the app skeleton completion).
4. Update [`context/testing.md`](./testing.md) test inventory (add the 3 controller
   test files + test counts).
5. Commit message style: `app-skeleton: description` (one commit per step, as
   chosen in plan mode).
6. Never commit secrets, credentials, or `.env` files.
7. `pubspec.lock` files are checked in — don't delete or regenerate them.

## Scope boundaries (from `blocks.md:590-600`)

Out of scope for the skeleton — deferred to later milestones:

- Tile image assets (text labels only)
- Animations / transitions
- Full 4-seat table layout (vertical list layout instead)
- Multi-hand chaining (single hand; "Play Again" restarts)
- mDNS browsing for join mode (direct IP+port only; mDNS browse deferred to polish)
- Landscape optimization
- Theme / dark mode
- Settings screen
- Widget tests (deferred — controller tests cover the logic)

## Environment notes

- **Android SDK missing** (`flutter doctor` ✗): blocks actual APK builds. Steps
  1–9 (scaffold + `flutter analyze` + `flutter test` + controller logic) do not
  need the Android SDK. APK builds are a later milestone.
- **iOS builds require macOS + Xcode**: not buildable from this Linux machine —
  expected. The `ios/` folder is generated by `flutter create` for completeness;
  builds happen on a Mac.
- **Chrome missing**: irrelevant (not targeting web).
- **Network**: pub.dev + github.com reachable as of 2026-07-09. `flutter pub get`
  works.