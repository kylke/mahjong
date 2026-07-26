# Flutter App Skeleton — Execution Plan (completed)

> All 9 steps are **done**. This file is a historical record of the
> step-by-step execution. The spec (architecture, public surface, widgets,
> tests, out-of-scope) lives in [`blocks.md`](./blocks.md) § "Flutter app
> skeleton". Test inventory lives in [`testing.md`](./testing.md). The
> change log lives in [`decisions.md`](./decisions.md).
>
> For the plan to add **web browser support**, see
> [`web_support_plan.md`](./web_support_plan.md).

## Goal

Create `apps/mahjong_app/` — a Flutter app (Android + iOS) that provides a
visual UI for all three game modes (local vs bots, host, join). The app is a
**thin shell**: all game logic, networking, and session orchestration live in
the existing pure Dart packages. The app only renders `GameState` snapshots
from a stream and calls `submitAction` on button taps.

## Architecture

See [`blocks.md`](./blocks.md) § "Flutter app skeleton" → "Architecture" and
"Package structure" for the authoritative diagram and file listing. The
`apps/mahjong_app/` layout is also shown in [`architecture.md`](./architecture.md)
→ "Repository layout" (the `apps/` subtree).

## Steps

### Phase A — Pure Dart controller layer (no Flutter SDK needed)

| Step | Commit | What was built |
|---|---|---|
| 1 — Scaffold `apps/mahjong_app/` | `1c76446` | Plain Dart package, path deps to `mahjong_host` + `mahjong_net`, empty barrel export |
| 2 — `GameController` seam | `51489b2` | `abstract class GameController`, `GameState`, `enum GamePhase` in `lib/game_controller.dart` |
| 3 — `LocalGameController` | `80a5b51` | `LocalGameController` + 2 tests (hand completes, events flow). Builds `HostedGame` with `LocalHumanSeat` + 3 `BotSeat`s, no networking |
| 4 — `ClientGameController` | `18202ac` | `ClientGameController` + 2 tests (loopback full hand, host disconnect). Event loop over `ClientTransport.events`, mirrors `CliClientSession` |
| 5 — `HostGameController` | `d16b5e2` | `HostGameController` + 2 tests (loopback host+client, disconnect→bot substitution). Starts `HostServer`, waits for connections, mirrors `CliHostSession` |

**Phase A checkpoint:** 185 tests (177 in 6 existing packages + 8 in
`mahjong_app`). `./tool/check.sh` green. Full `GameController` seam tested
with `dart test` — no Flutter SDK needed.

### Phase B — Flutter scaffolding + UI (Flutter SDK needed)

| Step | Commit | What was built |
|---|---|---|
| 6 — Flutter scaffolding | `0632437` | `flutter create --platforms=android,ios`, pubspec merged to Flutter package, `INTERNET` permission in AndroidManifest, controller tests still pass with `dart test` |
| 7 — Mode selection screen | `fd86b09` | `lib/main.dart` (`MaterialApp` + `MahjongApp`), `lib/ui/mode_selection_view.dart` (3 cards: Play vs Bots / Host / Join with seed, human count, IP+port inputs) |
| 8 — Game screen widgets | `aac60a8` | `game_view.dart` + sub-widgets: `hand_widget`, `discard_piles_widget`, `event_log_widget`, `claim_dialog`, `kong_dialog`, `app_screen`. Vertical layout (text labels only, no tile images); 4-quadrant landscape layout deferred to `view.md` |
| 9 — Result screen | `ab83f27` | `result_widget.dart` (winner/winType/tai/payments table + Play Again + Back to Menu). `game_view.dart` updated with `controllerFactory` + `_playAgain` restart logic. **All 9 steps complete.** |

**Phase B checkpoint:** `flutter analyze` clean, `dart test` green (8
controller tests), `./tool/check.sh` green across all 7 packages.

## Subsequent changes (post-skeleton)

| Date | Commit | Change |
|---|---|---|
| 2026-07-14 | (various) | Action timeout countdown (`ActionTimerWidget`, `actionTimeoutSeconds` in `View`). Host crash on client disconnect fix. `ClientGameController.mySeat` crash fix. `Bad state: disposed` fix. |
| 2026-07-23 | `330a40a` | 4-zone landscape table layout per `view.md` (replaced vertical list) |
| 2026-07-23 | `6d23469` | `view.md` visual spec written |
| 2026-07-23 | `ecdf58e` | mDNS removed (Android/iOS permissions cleaned up) |
| 2026-07-24 | `470f479` | Center tile stale-discard fix (`_deriveLastDiscard` from events) |

## Test inventory

See [`testing.md`](./testing.md) → "`mahjong_app`" section for the current
test files and counts. The controller tests (Local/Client/Host) run with
`dart test` (no Flutter SDK); widget tests are deferred.