# Testing Strategy

## Philosophy

Every block has an **end-to-end test** that exercises its public surface with **real collaborators and no mocks of internal code**. We prefer `ScriptedPlayer`, `FakeClient`, and loopback TCP over mocks. A block's e2e test must fail if the block's real behavior breaks, not if a mock's expectation breaks.

## Test pyramid

```
        ┌──────────────┐
        │  manual CLI  │   Block 6 — human-in-loop sanity (not CI)
        ├──────────────┤
        │  e2e per block│   golden replays, 4-bot hands, loopback net
        ├──────────────┤
        │  unit tests   │   per-module pure functions (tiles, scorer, ...)
        └──────────────┘
```

- **Unit tests** cover pure functions: tile equality, wall shuffle determinism, hu decomposition, scorer arithmetic, bot heuristic ordering (with stubbed views).
- **E2E tests** cover block composition: golden replay, scripted 4-player session, 4-bot session, loopback transport, host assembly.
- **Manual CLI** is for feeling the rules; not in CI.

## Golden / recorded games (primary e2e approach)

A **golden game** is a deterministic recording of a hand scenario:

```json
{
  "name": "hand_basic_selfdraw",
  "description": "East self-draws a winning tile. Concealed 5-meld + pair hand with a 中 pung.",
  "seed": 12345,
  "dealerSeat": "east",
  "winnerSeat": "east",
  "winType": "selfDraw",
  "lianZhuangTai": 0,
  "hand": {
    "concealed": ["m1","m2","m3","m4","m5","m6","p1","p2","p3","s1","s2","s3","中","中","中","發"],
    "melds": [],
    "flowers": []
  },
  "winningTile": "發",
  "expected": {
    "isWinning": true,
    "pair": "發",
    "meldCount": 5,
    "taiBreakdown": {"自摸": 1, "門清": 1, "三元牌刻子(中)": 1},
    "totalTai": 3,
    "payments": {"east": 48, "south": -16, "west": -16, "north": -16}
  }
}
```

Tile names use the short form (`m1`, `p5`, `s9`, `E`, `中`, `f春`, etc.) matching `Tile.shortName`.

### How golden tests work
1. Test auto-discovers all `.json` files in `test/e2e/golden/`.
2. Each file is parsed into a `GoldenFixture` (hand spec + winning tile + expected result).
3. The test constructs a `Hand` from the spec, adds the winning tile, and runs `HuDetector` + `Scorer`.
4. Asserts: `isWinning`, pair tile, meld count, tai breakdown, total tai (after cap), per-seat payments, and payment conservation (sum = 0).
5. **Any mismatch fails the test with a diff**, not a silent regression.

### Recording new golden games
- A `tool/regen_goldens.dart` script plays a scripted (or bot-driven) game with a fixed seed and writes the golden file.
- Workflow when adding a rule/pattern:
  1. Write the engine change.
  2. Generate a new golden file that exercises the new behavior.
  3. Commit engine + golden together.
  4. Future runs replay the golden and guard against regressions.

### Golden file location
```
packages/mahjong_engine/test/e2e/golden/
  hand_basic_selfdraw.json           (✅ exists)
  hand_dealin_dragon_pung.json       (✅ exists)
  hand_concealed_kong_selfdraw.json  (✅ exists)
  hand_draw_liuju.json               (✅ exists — 流局 scenario)
  hand_allpungs_duiduihu.json        (✅ exists — 對對胡 + stacking: 三暗刻/四暗刻/五門齊)
  hand_allchows_pinghu.json          (✅ exists — 平胡)
  hand_fullflush_qingyise.json       (✅ exists — 清一色)
  hand_halfflush_hunyise.json        (✅ exists — 混一色)
  hand_allhonors_ziyise.json         (✅ exists — 字一色 + stacking)
  ...
```

Each golden is a **named scenario** (not random fuzz) so failures are debuggable.

## Property-based / fuzz tests (secondary)

In addition to goldens, a fuzz harness catches edge cases that named scenarios miss.

- `test/fuzz/fuzz_legal_moves_test.dart`: 4 heuristic bots with varied seeds play 100 hands. Dealer seat rotates (all 4) and 連莊台 varies (0, 1, 2) across runs. An `InstrumentedBot` decorator reconstructs full game state from per-seat `View`s + the broadcast `GameEvent` stream and asserts invariants after every action:
  - No tile ever exists in two places (wall + hands + melds + discards + flowers = 144).
  - Per-tile-identity non-duplication in observable state (≤ 4 copies of each play tile, ≤ 1 of each flower).
  - Wall accounting: live and dead wall counts match event-derived expectations.
  - Per-seat concealed count (derived from event sequence) ≥ 0 for all seats.
  - Every action was legal per the engine (session throws on illegal action).
  - Payments sum to zero.
  - Winner's tai ≤ 10.
  - Hand terminates within a move cap (< 500 events).
- A second test verifies determinism: 20 seeds run twice, asserting identical `HandResult`.

Fuzz tests complement goldens — they catch what goldens miss. They run with every `dart test` invocation (no tag filtering needed; 100 hands complete in seconds).

## Per-block e2e checklist

| Block | E2E test | What it proves |
|---|---|---|
| 1 Engine | golden replay | tiles→wall→claims→hu→scoring chain works |
| 2 Session | discarder bots + win-seeker bots | turn loop, dealing, events, 連莊 bookkeeping, run-to-completion |
| 3 Bots | 4 bots, fixed seed | deterministic, game terminates, session validates legality, payments sum to 0, tai ≤ 10 |
| 6 CLI | piped stdin | binary runs end-to-end, prints "Game Over" |
| 4 Net | loopback host + 3 fake clients | protocol + transport compose |
| 5 Host | 1 scripted human + 3 bots (in-process) | blocks 1+2+3 compose |
| 5 Host | 1 scripted human over loopback + 3 bots | blocks 1+2+3+4+5 compose over real TCP |
| 7 Net | (mDNS tests removed — see decisions.md 2026-07-23) | — |
| 8 CLI | promptAction unit + loopback CliClientSession | client mode IO + real TCP connection to HostedGame |
| 9 CLI | 1-human host subprocess + 2-human host+client loopback | full networked CLI: host + client subprocesses over TCP |
| — CLI | subprocess smoke (local + host/client) | deeper CLI subprocess coverage: full input vocabulary (discard + claim window), result-line invariants (winType/tai/payments), determinism across re-runs, host/client result agreement |
| Fuzz | 100 hands, varied seeds/dealer/連莊 | tile conservation, non-duplication, wall accounting, determinism across edge cases goldens miss |

## Test inventory

Current test files and what they cover (247 tests across the 6 `packages/` + 72 in `apps/mahjong_app` = **319 total**; verified 2027-01-01; the previous "215 across 7 packages" figure double-counted app tests, corrected against actual runner output):

### `mahjong_engine` (122 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/unit/tiles_test.dart` | unit | 19 | Tile equality, hashCode consistency, classification, suit/number (all suit tiles + boundaries), seat matching, flower matching (spring/summer/autumn/winter + plum/orchid/bamboo/chrysanthemum), byId round-trip + out-of-range, byShortName round-trip (incl. seasons) + unknown name |
| `test/unit/seat_test.dart` | unit | 3 | Seat.next, Seat.previous (all 4 seats), counter-clockwise order |
| `test/unit/wall_test.dart` | unit | 10 | Wall construction, seeded shuffle (full 128-draw determinism), different seeds diverge, draw/drawDead, exhaustion, tile counts (with tile kind length guards), Rng determinism |
| `test/unit/action_test.dart` | unit | 6 | Action tags (explicit values), tile-based action equality (ClaimPung/ClaimKong/DeclareKong/AddKong + cross-type), ClaimChow equality (positive + negative + length-mismatch), tagless action equality (Draw/Hu/Pass + cross-type), toString for all 9 action types |
| `test/unit/hand_test.dart` | unit | 15 | Meld construction (chow/pung/kong), Pair, Hand add/remove/effectiveSize/isConcealed/copy/removePung |
| `test/unit/claims_test.dart` | unit | 19 | claimsFor pung/kong/chow/boundary, canHu with HuDetector, canDeclareKong, canAddKong |
| `test/unit/hu_test.dart` | unit | 13 | Winning hand detection, melded+pung, too many melds, all-pungs, multi-decomp, 2-kong hands, effectiveSize invariants (after-draw + winning) |
| `test/unit/scoring_test.dart` | unit | 22 | Self-draw/deal-in tai, flowers (matching/non-matching/season), seat-wind pung, dragon pung, 連莊, 10-tai cap (over + exact boundary — updated 2026-07-30 for pattern stacking on all-pungs hand), payments (all dealer combos), conservation, ScoreResult equality, 三色三同順 |
| `test/e2e/golden_replay_test.dart` | e2e | 15 | Auto-discovers golden JSON files (sorted, dir-exists guard, empty guard), constructs hands, runs hu+scoring, asserts breakdown/payments/conservation. Covers 14 golden fixtures (4 original + 10 special-hand-pattern goldens; latest D3 batch 2026-07-30) |

Golden fixtures (14 files in `test/e2e/golden/`):
- `hand_basic_selfdraw.json` — concealed self-draw win with 中 pung
- `hand_dealin_dragon_pung.json` — deal-in win with melded 中 pung
- `hand_concealed_kong_selfdraw.json` — self-draw with concealed kong + flowers + 連莊
- `hand_draw_liuju.json` — 流局 (draw) scenario, zero payments
- `hand_allpungs_duiduihu.json` — 對對胡 (all pungs, 4台) + stacking (三暗刻, 四暗刻, 五門齊)
- `hand_allchows_pinghu.json` — 平胡 (all chows + suit pair, 2台)
- `hand_fullflush_qingyise.json` — 清一色 (full flush, 5台)
- `hand_halfflush_hunyise.json` — 混一色 (half flush, 3台)
- `hand_allhonors_ziyise.json` — 字一色 (all honors, 7台) + stacking patterns
- `hand_seven_pairs_qidui.json` — 七對 (seven pairs, 5台; dual-decomposition with standard win)
- `hand_samenumber_triplepungs_santongke.json` — 三同刻 (three identical triplets)
- `hand_consecutive_pungs_sanbugao.json` — 三步高 (three step pungs)
- `hand_onesuit_three_identical_chows_yisestongsun.json` — 一色三同順 (same-suit three identical chows)
- `hand_threesuits_same_chow_sansesantongsun.json` — 三色三同順 (three-suits same chow sequence)

### `mahjong_session` (29 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/e2e/scripted_hand_test.dart` | e2e | 12 | Dealing + turn order (E→S→W→N), HandStarted/HandEnded events, 連莊 bookkeeping (流局→+1), Drawn/Discarded events, win-seeker run-to-completion, pung claim, claimant doesn't draw after pung, invalid claim throws, flower replacement, wall exhaustion |
| `test/e2e/replace_player_test.dart` | e2e | 5 | Disconnect handling — `replacePlayer` swaps player on throw, seat mismatch throws, null callback rethrows, replacement receives subsequent notify events, claim window error triggers replacement |
| `test/unit/value_equality_test.dart` | unit | 12 | Value equality — `==`/`hashCode` for all 9 `GameEvent` types (positive + negative + hashCode assertions), `View` deep equality with per-field mutation coverage (test-local `copyWith` extension; `ClaimOptions` equality exercised via `View.claims`) |
| `test/helpers/scripted_player.dart` | helper | — | `ScriptedPlayer` test double (defensively copies script list; current tests define `_FirstTileDiscarder`/`_WinSeeker`/`_PungSeeker`/`_BadClaimer` inline in the test file) |

### `mahjong_bots` (13 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/e2e/four_bots_test.dart` | e2e | 5 | 4-bot hand terminates, determinism (same seeds → identical result), payments sum to 0 + tai ≤ 10 across 5 seeds, different seeds complete without error, stress (5 games) |
| `test/unit/bot_delay_test.dart` | unit | 3 | Think-delay randomness — `randomBetween` draws within `[min, max]` (1000 seeded draws, many distinct values); fixed minimum when `max <= min`; random pacing never perturbs the chosen action (same seed + same view → identical `Action` with and without `maxDelay`; delay `Random` is separate from the seeded game `Rng`) |
| `test/unit/bot_chow_test.dart` | unit | 3 | Chow threshold — claims a chow whose two hand tiles are loose (≤1 same-suit neighbor each) on a junk hand; passes when the claim would fragment connected runs; deterministic per view (no seed dependence in the claim decision) |
| `test/fuzz/fuzz_legal_moves_test.dart` | fuzz | 2 | 100 hands with varied seeds/dealer/連莊: tile conservation (144), per-tile non-duplication, wall accounting, concealed-count ≥ 0, payments sum to 0, tai ≤ 10, move cap; plus 20-seed determinism check. Uses `InstrumentedBot` + `EventLog` (in `test/helpers/instrumented_bot.dart`) to reconstruct full state from Views + broadcast events |

### `mahjong_cli` (27 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/e2e/cli_piped_test.dart` | e2e | 2 | Spawns the CLI binary, pipes scripted stdin (seed 42 + 99), asserts process exits 0 and stdout contains "Game Over" |
| `test/e2e/cli_io_test.dart` | unit | 9 | Block 8 — promptAction with piped stdin (discard, pass, pung, chow, hu), printEvent output for HandStarted/Discarded/Discarded-suppressed/HandEnded |
| `test/e2e/cli_client_test.dart` | e2e | 2 | Block 8 — loopback CliClientSession connected to HostedGame with 1 remote + 3 bots, auto-discard stdin, game completes with "Game Over"; disconnect handling — host disconnect → friendly message, no throw |
| `test/e2e/cli_host_test.dart` | e2e | 2 | Block 9 — 1-human host subprocess (passes); 2-human host+client loopback subprocess (passes) |
| `test/e2e/cli_smoke_test.dart` | e2e | 11 | Deterministic CLI subprocess smoke (local mode): 5 seeds (42, 100, 999, 7, 13) × {completes with valid result, deterministic across runs} + 1 vocabulary-coverage. Spawns the real binary via `helpers/cli_driver.dart`, drives it through the full input vocabulary (discard + claim window: hu/pung/kong/chow/skip — `h`/`k` not guaranteed as they need rare states; covered by engine/session fuzz), asserts exit 0, empty stderr, valid winType, tai ≤ 10, payments sum to 0, identical results across re-runs |
| `test/e2e/cli_host_smoke_test.dart` | e2e | 1 | Networked CLI subprocess smoke: spawns host (`host --humans 2 --seed 42 --port 0`) + 1 client (`join --host 127.0.0.1 --port <parsed>`) over loopback, drives both in parallel, asserts both pass standard invariants AND host/client results match (host authoritative) |
| `test/helpers/cli_driver.dart` | helper | — | Subprocess driver: `spawnCli`/`driveCliToCompletion`/`pickInput`/`parseResultLine`/`assertResultInvariants`/`CliProcess`/`CliResult`/`PromptKind`. Spawns real binary, detects prompts via `> ` marker (no trailing newline), picks deterministic legal inputs (hu > kong > discard on own turn; hu > pung > kong > chow > skip on claim), parses machine-readable RESULT line. Uses a custom UTF-8 chunk decoder for multi-byte chars split across stream chunks |

### `mahjong_net` (40 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/e2e/loopback_game_test.dart` | e2e | 5 | Protocol round-trip (View encode/decode, all 9 Action types, 6 Meld types via View), loopback TCP send/receive, full hand over loopback (1 local bot + 3 remote scripted clients) |
| `test/e2e/disconnect_test.dart` | e2e | 5 | Disconnect handling — `onDisconnect` emits seat when client socket closes, `hasClient` false after `removeSeat`, `removeSeat` suppresses `onDisconnect`, `onDisconnect` fires on socket close (renamed from "socket error" in step 4 — `destroy()` is no longer available on `HostConnection`, `close()` is the equivalent), `onDisconnect` fires only once per connection |
| `test/unit/protocol_round_trip_test.dart` | unit | 30 | Protocol round-trips — `decode(encode(x)) == x` field-by-field for every `Action` subclass (9), every `GameEvent` type (11, incl. `ClaimMade` with `ClaimPung` + `ClaimChow` and `HuDeclared` deal-in + self-draw), all Meld variants via a View round-trip (an added kong decodes lossily as a melded kong — the known `_decodeMeld` limitation, asserted explicitly), full + minimal `View`s, all `ServerEvent`/`ClientAction` envelope types, and net message value equality (`ViewEvent`/`GameEventMessage` `==`/`hashCode`) |

### `mahjong_host` (16 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/e2e/human_plus_bots_test.dart` | e2e | 4 | In-process 1 scripted human (LocalHumanPlayer) + 3 bots — terminates, payments sum to 0 + tai ≤ 10 across 3 seeds, human receives HandStarted/HandEnded events, determinism |
| `test/e2e/loopback_human_plus_bots_test.dart` | e2e | 5 | 1 remote human over TCP (NetClientPlayer) + 3 bots — terminates, payments/tai across 3 seeds, client receives ViewEvents + GameEventMessages, throws if RemoteHumanSeat has no HostServer, throws if no connected client |
| `test/e2e/disconnect_substitution_test.dart` | e2e | 3 | Disconnect handling — client disconnect mid-hand → bot takes over + hand completes, `onDisconnect` fires + `hasClient` false, two clients one disconnects other finishes |
| `test/e2e/local_game_test.dart` | e2e | 4 | `LocalGame` (web-compat split) — 4-bot hand completes with valid result, missing seat throws, `RemoteHumanSeat` throws (local-only guard), determinism across re-runs |

### `mahjong_app` (72 tests)
| File | Type | Tests | What it covers |
|---|---|---|---|
| `test/smoke_test.dart` | unit | 1 | Package harness sanity check (placeholder) |
| `test/local_game_controller_test.dart` | e2e | 6 | LocalGameController — hand completes with valid winType + stream reaches `ended` + `HandEnded` emitted exactly once; `submitAction` throws when no action pending; `myTurn`/`claimWindow` states carry the pending view with `isMyTurn`/`isClaimWindow` flags; dispose mid-hand does not leak unhandled exception; **multi-hand chaining** — `continueToNextHand()` starts hand 2 with a different seed, `handNumber` increments, results differ; **own discard broadcast immediately** — after `submitAction(Discard)`, a `waiting` state carrying the player's own `Discarded` event arrives before any new request state (regression for the center/river discard-visibility lag) |
| `test/client_game_controller_test.dart` | e2e | 4 | ClientGameController — loopback full hand completes with valid winType + `mySeat` auto-detected as south; host disconnect mid-game → `start()` throws `StateError` + `stateStream` emits ended state with disconnect message; dispose mid-hand does not leak unhandled exception + host completes via bot substitution; **own discard ordering** — the client's own `Discarded` GameEventMessage surfaces in a pushed state before the next request state |
| `test/host_game_controller_test.dart` | e2e | 2 | HostGameController — loopback host + 1 remote client full hand completes with valid winType + `mySeat`=East; client disconnect mid-hand → bot substitution + hand completes |
| `test/widget/hand_widget_test.dart` | widget | 13 | HandWidget + GameView tap-to-discard — tap selects tile, tap again calls `onTileTap`; tapping a different tile switches selection; **duplicate tile kinds do not collide** (two `m1` copies in one hand); **single-line hand** — no suit labels, sorted order, drawn tile detached last; disabled widget does not respond to taps; drawn tile is highlighted + separated (`tile-drawn-<name>` key); **line centering** — hand/melds/flowers lines center when narrower than the viewport (equal left/right gaps in a 400px box) and scroll instead (overflow starts at the left edge, drag-scrolls) when wider; **waiting-phase river visibility** — a fresh discard appears on the river during the waiting phase, derived from events not a stale view (renders twice: the big newest river tile + the top-bar mirror; no player-section piles since the 2026-08-27 table-river model); a claimed-away tile leaves the river **and** the top-bar entirely (`river-0` key gone) and shows only as the claimant's exposed pung meld — 3 copies (updated 2026-09-08: the tile no longer vanishes entirely); river positions stable as the pile grows; `GameView` tap→discard via `submitAction` (uses the shared `FakeGameController` from `widget/fake_game_controller.dart` with a no-op `continueToNextHand`; **selection never shifts the hand** — the first `HandTile`'s top-left offset is identical before/after selection, the tap-to-discard hint lives in the south header outside the hand's width). Tiles are located by the shared `tileImage` finder (`widget/test_finders.dart`) on `TileImage.tile` (no default keys — same kind may repeat as siblings). Run with `flutter test` (widget tests need the Flutter SDK) |
| `test/settings_test.dart` | unit | 5 | `BotSpeed` delay ranges — instant `0`/null max, fast `0.1–1s`, medium `1–3s`, slow `3–5s`; `rangeLabel` + localized `botSpeedSubtitle` follow the selection. Localization — English labels contain no Chinese, Chinese labels contain no English words (covers every `handPatterns` name). Run with `flutter test` |
| `test/widget/claim_popup_test.dart` | widget | 8 | ClaimPopup — renders option rows with single-language labels via `AppSettings` (English names in English mode, characters only in Chinese mode: 胡碰槓吃過) with no letter prefixes (no P/K/C0/C1) and no discarder caption; Hu row appears when `canHu`; tapping rows reports ClaimPung/ClaimChow/ClaimKong/Pass; GameView claim window shows the transparent-barrier dialog-route popup below the newest discard and submits the chosen action (the popup closes with the choice); superseded submit (`StateError`) closes the popup without recording and the popup re-opens on the next claim-window push; **geometry regression** — the popup is a compact 240px card centered below the big tile (top = tile bottom + 6, center-x aligned) at a 1600×800 viewport, guarding against the overlay full-screen-stretch bug; popup disappears when the claim window ends (route removed). Run with `flutter test` |
| `test/tile_image_test.dart` | unit + widget | 7 | `tileAssetName`/`tileAssetPath` — unique non-empty ASCII asset name for all 42 `Tile.allKinds`, spot-checks (m1/E/zhong/flowers), path format; `TileImage` renders artwork + semantics label, accepts an explicit context-unique key (and has **no default key**); `HandTile` drawn marker key + selected-tile secondary border (asserted on `foregroundDecoration` — the border paints on top, selection changes no layout). Run with `flutter test` |
| `test/river_layout_test.dart` | unit | 3 | `RiverLayout` river cells — every grid cell of the center section is handed out (no exclusion zones) with in-bounds rects across sizes/hands; tilts stay within ±45°; layout is deterministic within a hand and differs across hands. Pure layout math (`RiverLayout.compute`), no widgets. Run with `flutter test` |
| `test/event_derivation_test.dart` | unit | 21 | Pure event-derivation helpers extracted from `game_view.dart` — `riverTilesFromEvents` replay: empty events → empty river, discards add tiles in order with their discarder, a claim picks the discarded tile off the river, deal-in hu removes the winning tile (self-draw hu does not); `extractDealer`: dealer seat from the latest HandStarted event, east default when none exists. **`deriveDisplayView` (15 tests, added 2026-09-08)** — own discard of the drawn tile removes it from the hand; own discard clears the drawn-tile marker and fills the river pile; a normal draw decrements the wall; an exhausted-wall draw does not go negative; a kong replacement draw (KongDeclared → Drawn) does not decrement the wall; flower replacement moves the flower to the flowers row; opponent discards accumulate in their river pile; own pung/chow/kong claims move the tiles (realistic copy counts) into the melds row with the paired KongDeclared a no-op; opponent claims update `allMelds` without touching the hand; an added kong promotes the pung (own + opponent) and its replacement is a dead-wall draw; an own concealed kong moves all four copies; events delivered one push at a time (controllers push one event per snapshot) keep the kong pairing via `afterKong`. Run with `flutter test` |
| `test/widget/game_view_display_test.dart` | widget | 2 | GameView waiting-phase hand freshness (2026-09-08) — a discarded tile leaves the hand during the waiting stretch (the derived display view, not the stale cached one; the tile shows only in the claimant's pung meld and the wall count ticks); the hand stays current after discarding a non-drawn tile (the previously drawn tile rejoins the sorted line with the drawn marker cleared — the session consumes the marker on any own discard; the wall ticks). Run with `flutter test` |
| `test/widget/fake_game_controller.dart` | helper | — | Shared scriptable `FakeGameController` for widget tests — pushes hand-built `GameState` snapshots, records submitted actions, optional `throwOnSubmit` (superseded action). Extracted from `claim_popup_test.dart`; also used by `hand_widget_test.dart` and `game_view_display_test.dart` |
| `test/widget/test_finders.dart` | helper | — | Shared `tileImage(Tile)` finder (widget predicate on `TileImage.tile`, robust against repeated tile kinds). Used by claim_popup/hand_widget/game_view_display tests |

## CI command

`tool/check.sh` at repo root runs `dart analyze --fatal-warnings` + `dart test` across the 6 `packages/`, then static analysis + tests for `apps/mahjong_app/` (the app package needs the Flutter SDK for widget tests). The app loop is guarded by `command -v flutter` — if Flutter isn't installed, it prints "flutter not found; skipping app checks" instead of failing.

On a **read-only Flutter SDK** (or read-only `$HOME`), the script switches to a resilient path automatically: it prefers the dart-sdk binary bundled in the Flutter SDK over the `bin/dart` wrapper (which fails writing the engine stamp), exports `FLUTTER_ALREADY_LOCKED=true` (skips the flutter_tools cache lockfile), redirects `HOME`/`TMPDIR` to a self-cleaning scratch dir pinning `PUB_CACHE` to the real pub cache, prepends the real dart-sdk `bin` to `PATH` (CLI subprocess e2e tests spawn `dart` from `PATH`), and invokes `flutter_tools.snapshot` directly for app analyze/test with `--no-version-check` (Flutter's periodic version check writes `flutter_version_check.stamp` into the SDK — fatal on a read-only install). On standard installs it degrades to plain `dart`/`flutter` behavior (see `TODO.md` "Priority 5"):

```bash
./tool/check.sh          # full check (all 6 packages + the app)
```

### Running tests during development

Run a single package's tests when working on that package:

```bash
cd packages/mahjong_engine && dart test          # all engine tests
cd packages/mahjong_engine && dart test test/unit/    # unit tests only (fast)
cd packages/mahjong_engine && dart test test/e2e/     # e2e golden tests only
cd packages/mahjong_session && dart test          # all session tests
cd packages/mahjong_bots && dart test             # all bot tests
cd packages/mahjong_cli && dart test
cd packages/mahjong_net && dart test
cd packages/mahjong_host && dart test
cd apps/mahjong_app && flutter test              # app tests (controller + widget)
```

Run a single named test:

```bash
dart test --name "golden: hand_basic_selfdraw"
```

### Test impact map

If you change a package, run tests for it **and all packages that depend on it**:

| Changed package | Run tests in |
|---|---|
| `mahjong_engine` | `mahjong_engine`, `mahjong_session`, `mahjong_bots`, `mahjong_cli`, `mahjong_net`, `mahjong_host` |
| `mahjong_session` | `mahjong_session`, `mahjong_bots`, `mahjong_cli`, `mahjong_net`, `mahjong_host` |
| `mahjong_bots` | `mahjong_bots`, `mahjong_cli`, `mahjong_host` |
| `mahjong_cli` | `mahjong_cli` |
| `mahjong_net` | `mahjong_net`, `mahjong_host`, `mahjong_cli`, `mahjong_app` |
| `mahjong_host` | `mahjong_host`, `mahjong_cli`, `mahjong_app` |

This mirrors the dependency graph in `architecture.md` — test downstream consumers when an upstream package changes.

### Test tags (future)

No test tags are currently applied. When the test suite grows, consider tagging tests:
- `@Tags(['unit'])` — fast, pure-function tests
- `@Tags(['golden'])` — golden replay tests
- `@Tags(['e2e'])` — full-session/network e2e tests
- `@Tags(['fuzz'])` — property-based fuzz tests

Then filter with `dart test --tags golden` or `dart test --exclude-tags fuzz`.

## Test data hygiene

- Golden files are **checked in** (not generated in CI). They're the contract.
- Seeds in golden files are **fixed integers**, never time-based.
- Bot seeds in e2e tests are **fixed integers** (`1, 2, 3, 4`).
- No test may depend on `DateTime.now()` or wall-clock. The RNG is the only source of entropy and it's seeded.

## What we don't mock

- The engine. Ever. Tests call the real engine.
- The `GameSession`. Tests use the real session with real `Player` impls.
- The TCP transport (in Block 4 e2e). We use real loopback sockets, not a `MockSocket`.

## What we do fake

- `ScriptedPlayer` — a real `Player` impl that returns canned actions from a list. This is a **test double with real behavior**, not a mock with expectations.
- `FakeClient` (Block 4) — a real `ClientTransport` connected over loopback, driven by a script. Again, real behavior, no mocking framework.

## Frameworks

- `package:test` (Dart SDK) for unit + e2e. No `mockito` unless a third-party boundary genuinely requires it — and even then, prefer wrapping that boundary in our own thin interface and faking that interface.
- `package:json_annotation` + `package:json_serializable` or hand-rolled JSON for golden files. Hand-rolled is fine for v1; keep golden schema minimal.