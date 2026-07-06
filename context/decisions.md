# Decisions Log

## Current status (2026-07-05)

**Done:** Blocks 1, 2, 3, 4, 5, 6, 7, 8, 9 — rules engine, game session, heuristic bots, CLI, networking transport, host assembly, LAN transport fixes, CLI client mode, CLI host mode. 160 tests passing across 6 packages (1 skipped). `dart analyze` clean. Git repo on `main`.

**Next:** Flutter app skeleton — `apps/mahjong_app/`. The directory does not exist yet.

**Open questions needing answers before Block 4/5:** Q5 (robbing kong scope — default: added kong only), Q8 (no late-join in v1 — confirmed), Q9 (mDNS package choice — resolved: hand-roll).

**Known limitations (from code reviews):**
- Sequential claim asking (not simultaneous) — known, documented in `_resolveClaims` comment
- `HeuristicBot.receivedEvents` grows unbounded — fine for single-hand, clear when Block 5 reuses bots
- `HeuristicBot.receivedEvents` is a public mutable list — minor encapsulation gap, deferred to avoid test churn
- `CliPlayer` uses `readLineSync` (blocking) — acceptable for v1 CLI local mode and client mode. In host mode with remote clients, `readLineSync` blocks the event loop, preventing the host from processing remote client actions simultaneously. The 2-human loopback test is skipped for this reason; the 2-human case is tested via `cli_client_test.dart` instead. Will be fixed when host mode uses async stdin reading.
- No fuzz tests yet (described in `testing.md` but not implemented)
- No unit tests for bot internal heuristic logic (e2e only)
- ~~`HostServer.start` binds to `127.0.0.1` (loopback only)~~ — **Fixed in Block 7**: now defaults to `InternetAddress.anyIPv4` (`0.0.0.0`) with optional `address` parameter
- ~~mDNS advertiser uses `127.0.0.1` in A records~~ — **Fixed in Block 7**: `MdnsAdvertiser.advertise` accepts `hostIp` param, uses `getLocalLanIp()` if not provided
- `_decodeMeld` can't distinguish added kong (加槓) from melded kong (大明槓) — `Meld` stores only `concealed` bool, not `KongVariant`. Doesn't affect scoring or gameplay.
- `ViewEvent`/`GameEventMessage` have no `==` — `View` and `GameEvent` lack value equality. Tests use field-by-field comparison.
- `View` fields are mutable lists/maps — nothing mutates them post-construction, but not defensively wrapped. Design improvement, not a bug.
- `View.allMelds` includes other seats' concealed kongs with full tile data — multiplayer information-leakage concern for Block 5 (per-seat view redaction).
- `session.dart` re-exports `wall.dart` (`Wall`/`Rng`) — API surface wider than needed, deferred.
- `Player.requestAction` has no timeout parameter — the `Player` interface itself has no timeout, but `NetClientPlayer` (Block 5) wraps `actionFor` with a 30s timeout for remote clients. A non-responsive local player still hangs the session. Deferred to when the Flutter app needs it.
- `_broadcast` calls `Player.notify` synchronously while session state may be partially mutated — all current implementations only record events, none re-enter the session. Documented as a contract requirement.
- `ScoreResult` maps (`taiBreakdown`, `payments`) are mutable — never mutated in practice, but shared by reference in `HandEnded` events. Low priority.
- Bot chow claiming has no threshold — always takes any available chow without comparing against a Pass baseline. Strategy quality issue, not a bug. Deferred to bot-tuning pass.
- Wire protocol uses direct casts (`as String`, `as int`) without full validation — adequate for v1 localhost; full validation is a Block 5 concern for untrusted remote input.
- Runtime invariant assertions in `GameSession` (`_assertEffectiveSize`) catch tile-count bugs automatically during every test

Locked decisions are settled. Open questions need an answer before the relevant block ships. Deferred items are intentionally out of v1.

## Locked decisions

| # | Area | Decision | Rationale |
|---|---|---|---|
| L1 | Platform | Flutter (Dart) for Android + iOS | Single codebase; good for turn-based games; easy LAN sockets |
| L2 | Core engine | Pure shared Dart library, no IO/Flutter/network deps | Testability + reuse (could later run on a server too) |
| L3 | LAN model | Host-authoritative: one device hosts rules + bots, others are thin clients | Simplest correctness; matches the "blocks" goal |
| L4 | Bots (v1) | Simple heuristic bots, deterministic with seed | Exercises the engine; upgrade AI later without touching engine |
| L5 | Testing | Golden / recorded games as primary e2e; fuzz as secondary | Deterministic, debuggable, acts as a contract |
| L6 | v1 scope | Single hand (一局) only | Smallest complete loop; chain hands in a later milestone |
| L7 | Tai cap | 10 台 (per `mahjong_rules.md`) | User-confirmed house rule |
| L8 | 連莊 | Engine + session support the bookkeeping now; multi-hand chaining is a later milestone | Lets the next milestone just chain hands without rewriting session |
| L9 | Special hands | v1: only standard 5-melds + 1-pair wins; `HuDetector` and `Scorer` reserve slots for patterns | User chose "standard wins first"; patterns added incrementally each with own golden |
| L10 | Flowers | Implement draw-and-replace + seat-matched +1 台 in v1 | Small, already in rules; keeps the engine realistic |
| L11 | Rules doc language | Bilingual EN + 繁中 | User-confirmed |
| L12 | Workspace | Multi-package Dart workspace (`packages/*` + `apps/mahjong_app`) | Each block independently testable; clean deps |
| L13 | Build order | 1 → 2 → 3 → 6 (CLI) → 4 → 5 → app skeleton | CLI early gives a playable sanity check before net complexity |
| L14 | RNG | Single seedable `Rng` abstraction wrapping `dart:math.Random(seed)` | Determinism for tests and replays |
| L15 | No mocks of internals | Use `ScriptedPlayer` / `FakeClient` with real behavior | Tests fail on real regressions, not mock expectations |

## Open questions (answer before the relevant block)

| # | Question | Blocks affected | Status |
|---|---|---|---|
| Q1 | Should `Rng` wrap `dart:math.Random` or use a stronger deterministic generator (e.g. for future server-side replay integrity)? | 1, 3 | **Resolved** (L14): wrap `Random` for v1; abstract so we can swap later |
| Q2 | On 流局 (draw), does 連莊台 increase by 1 (common house rule) or just continue without increment? | 2 | **Resolved**: increase by 1 (matches `mahjong_rules.md` §9) |
| Q3 | When the dealer deals in (放槍), does the dealer pay double **and** the 連莊台 apply against them, or only the double? | 2, 5 | **Resolved**: both apply (per rules §9.2) |
| Q4 | Are chows allowed from the previous player only, or also when the previous player is the dealer across the wrap (東 ← 北)? | 1, 2 | **Resolved**: yes — seat-wise previous (北 is previous to 東), regardless of dealer |
| Q5 | Robbing-the-kong (搶槓胡): can a player rob a **concealed** kong (暗槓) or only an **added** kong (加槓)? | 1 | Default: only added kong (加槓) in v1; robbing concealed kong is a rare variant |
| Q6 | Is there a "no win on your own discard this cycle" (一發 / 振聽-style) restriction? | 1, 2 | **Resolved**: no — Taiwanese doesn't use riichi-style furiten; skip for v1 |
| Q7 | Do flowers count toward the 10-台 cap (i.e. is the cap applied after summing everything including flowers + 連莊台)? | 1 | **Resolved**: yes — cap applies to the final sum (flowers + 連莊台 + hand tai) |
| Q8 | Late-join / reconnection: confirm v1 requires all seats present before the hand starts? | 5 | Default: yes — no late-join in v1 |
| Q9 | mDNS: use a published package (`bonsoir` / `nsd` / `multicast_dns`) or hand-roll? | 4 | **Resolved**: hand-roll raw `dart:io` UDP multicast to `224.0.0.251:5353`. Zero dependencies, full control, works on all platforms. ~100 lines in `mdns.dart`. Platform-specific socket config (Android/iOS multicast permissions) handled in the app layer. |

## Deferred (intentionally out of v1)

| # | Item | Revisit when |
|---|---|---|
| D1 | Full round / 連莊 rotation across multiple hands | After v1 single-hand ships |
| D2 | Full match (東南西北四圈) | After round-level works |
| D3 | Special-hand patterns: 對對胡, 七對, 平胡, 清一色, 混一色, 字一色, 三暗刻, 四暗刻, 三同刻, 三步高, 一色三同順, 三色三同順, 五門齊, 全求人, 半求人 | Each added as its own commit with its own golden file |
| D4 | Limit hands: 大三元, 大四喜, 小四喜, 十三么, 九蓮寶燈, 天胡, 地胡, 人胡, 八仙過海, 七星不靠 | After the standard special hands above |
| D5 | Internet play / accounts / persistence | Much later |
| D6 | Graphics, animations, tile assets | After core mechanics + net are solid |
| D7 | Late-join / reconnection | After LAN host is stable |
| D8 | Stronger bot AI (MCTS / learning) | After heuristic bots prove the loop |
| D9 | Dedicated LAN server process (not a phone) | If host-on-phone proves awkward |
| D10 | Friendly retry on illegal client action (v1 just rejects + disconnects) | After protocol stabilizes |
| D11 | Extend `WinContext` with fields for 槓上開花, 搶槓胡, 海底撈月, 單聽 scoring (e.g. `wasKongReplacement`, `wasLastDraw`, `waitType`) | When adding §8.2 situational tai patterns |

## Change log

| Date | Change |
|---|---|
| 2026-06-28 | Initial plan locked from Q&A: Flutter, pure engine, host-authoritative LAN, heuristic bots, golden tests, single-hand v1, 10-台 cap, 連莊 bookkeeping. |
| 2026-06-30 | Block 1 (Rules Engine) implemented: 93 tests passing, `dart analyze` clean. Fixed rules doc (4→5 melds for 17-tile hands). Doc review: aligned `conventions.md` / `blocks.md` / `testing.md` with actual implementation (tile short names, Action signatures, Hand API, golden schema, Flower enum removed). |
| 2026-06-30 | Block 1 static code review: fixed scorer doc comment, removed dead code (suitGap, fromWindTileShortName), fixed triplet double-counting (Set→List), added draw early-return in scorer, wrapped ClaimChow.meld in unmodifiable, added 7 new tests (canKong claim, 2-kong hu, effectiveSize invariant, 10-tai boundary, draw golden). 100 tests passing. |
| 2026-06-30 | Block 2 (Game Session) implemented: `claimsFor` extended with optional `HuDetector` for canHu. Session package with `Player`, `View`, `GameEvent`, `HandResult`, `GameSession` (turn loop, dealing, flower/kong replacement, claim resolution with priority 胡>槓>碰>吃, 連莊 bookkeeping, 流局). 7 e2e tests passing (turn order, dealing, events, 連莊, draw events, win-seeker). Q2-Q4 defaults confirmed. |
| 2026-06-30 | Doc review after Block 2: fixed architecture session layout (no `action.dart`, added `view.dart`/`hand_result.dart`/`session.dart`), aligned Block 2 public surface (added `seed` param, `ClaimOptions` in View), updated e2e test description to match actual tests, fixed Block 3 heuristic (`view.claims?.canHu`), updated session export list, fixed error handling (session throws, not catches), marked Q2-Q4/Q6-Q7 as resolved in decisions log. |
| 2026-06-30 | Block 2 static code review: fixed 5 bugs (B1 wall exhaustion before draw, B2 discard pile verification, B3 claim action validation, B4 flower replacement recursion, B5 _finishWin guard), 3 design issues (D1 unused constants, D9 KongDeclared in claim kong, M2 unused import), added ==/hashCode to HandResult. 4 new tests (pung claim, invalid claim throws, flower replacement, wall exhaustion). 111 tests passing. |
| 2026-06-30 | Block 3 (Bot Players) implemented: `HeuristicBot` with full heuristic order (hu → addkong → declarekong → claimkong → claimpung → claimchow → discard by isolation). Isolation scoring with ±2 neighbor count, keepers for dragons/own-wind, seeded RNG tie-break. 6 e2e tests (terminates, deterministic, payments sum to 0, tai ≤ 10, different seeds, stress 5 games). 117 tests total passing. |
| 2026-06-30 | Doc review after Block 3: fixed architecture bots layout (added `bots.dart` barrel, specific test file), updated conventions bots barrel name, aligned Block 3 e2e test description with actual tests (no explicit legality wrapper — session validates; no move cap — wall exhausts naturally), updated testing checklist for Block 3. |
| 2026-06-30 | Fixed Block 3 code review B1: inverted chow selection logic in `HeuristicBot` (was picking worst chow, now picks best). |
| 2026-06-30 | Block 6 (CLI) implemented: `CliPlayer` (stdin/stdout Player impl), `CliView` (hand rendering + menus), `bin/mahjong_cli.dart` (1 human + 3 bots). 2 e2e tests (piped stdin exits 0, prints Game Over). 119 tests total passing. |
| 2026-06-30 | Doc review after Block 6: fixed architecture CLI layout (added `cli_player.dart`, `mahjong_cli.dart` barrel, test dir), fixed dependency graph (CLI depends on engine+session+bots, not host), rewrote Flutter/IO boundary (per-package rules instead of "below host"), updated CLI package boundary in conventions, aligned Block 6 spec with actual behaviour (`Tile.shortName` labels, `*` drawn-tile marker, "Game Over" not "HandResult", 2 tests), added `lastDrawnTile` to Block 2 View description, added CLI section to test inventory, fixed test count 117→119. |
| 2026-07-01 | Static code review (Blocks 1-6): fixed B1 `flowerMatchesSeat` ignored season tiles (梅蘭竹菊) — added plum/orchid/bamboo/chrysanthemum seat matching, fixed B2/B3/B4 `_lastDrawnTile` not updated after kong replacement or cleared after flower replacement of drawn tile, fixed M2 CliPlayer duplicated engine logic (now uses `canDeclareKong`/`canAddKong`), fixed M4 test names. Added 5 tests (3 flower-matching, 2 season scoring). 124 tests total passing. |
| 2026-07-01 | Fixed `_lastDrawnTile` after flower replacement: `_replaceFlowers` now returns the last replacement tile drawn; all call sites update `_lastDrawnTile` to the replacement instead of clearing to null. |
| 2026-07-01 | Fixed claimant drawing extra tile after pung/chow claim: added `_skipDraw` flag so the turn loop skips the draw phase after a pung/chow claim (claimant already has 17 effective tiles). Added test verifying no Drawn event follows a pung claim. 125 tests total passing. |
| 2026-07-01 | Doc audit for AI onboarding: created `AGENTS.md` (AI entry point), created root `README.md`, fixed stale conventions (git initialized, branch/commit guidance, regen_goldens status), added current-status section to decisions.md, cleaned up TODO file, added setup instructions (`dart pub get`) to docs. |
| 2026-07-02 | Block 4 (Networking Transport) implemented: `mahjong_net` package with `protocol.dart` (newline-delimited JSON for ServerEvent/ClientAction), `host_server.dart` (TCP server with per-seat connection management + buffered action completer), `client_transport.dart` (TCP client), `mdns.dart` (hand-rolled UDP mDNS advertiser/browser, zero deps). Q9 resolved: hand-roll mDNS. 4 e2e tests (protocol round-trip, loopback TCP, full hand over loopback). 132 tests total passing. |
| 2026-07-02 | Doc review after Block 4: fixed 11 discrepancies — protocol API (two encode functions not one generic), HostServer (onConnection stream not ServerEvent stream, no events getter), bind address (127.0.0.1 not [::]), e2e test description (RemotePlayer/_FirstTileDiscarderBot not FakeClient/HeuristicBot), tile serialization (shortName only not id), architecture net layout (added barrel), conventions net boundary (added barrel + deps), Block 5 NetClientPlayer (wraps HostServer not ClientTransport), Block 5 LocalHumanPlayer (specify callback signatures), decisions known limitations (added HostServer bind + mDNS A record + invariant assertions). |
| 2026-07-02 | Block 4 static code review: B1 _decodeMeld can't distinguish added vs melded kong (Meld stores only concealed bool — documented, doesn't affect scoring), B2 ViewEvent/GameEventMessage == broken (View/GameEvent lack value equality — removed ==, tests use field comparison), B3 MdnsAdvertiser sent two concatenated DNS packets (merged into single message with ANCOUNT=2). Added meld round-trip test (6 meld types). 133 tests total passing. |
| 2026-07-03 | Comprehensive static code review (all packages): fixed critical bugs — ClaimKong missing `_skipDraw=true` (double-draw), bot infinity contamination in chow selection (`_isolationSum` returned infinity for any hand with a pair, making all chow comparisons meaningless — replaced with `_chowScore`), client_transport socket leak on reconnect + isConnected stale + close() didn't cancel subscription, host_server concurrent nextAction stranded completer + no disconnected flag + assignSeat leaked old socket, mDNS missing PTR record + no SO_REUSEADDR + no cycle guard in _readName + no bounds checks, protocol `.cast<String,int>()` crashed on JSON doubles, scoring null decomposition + null discarder silently produced wrong results. Engine: defensive copies in ClaimChow + Hand constructor, Draw/Hu/Pass ==/hashCode, removePung concealed guard, hu.dart chow suit boundary check, wall tile count assertion, tiles.dart Season/Flower comment fix. CLI: try/catch, payments safe, bot seeds from main seed, seed validation, claim menu null guard, kong O(n), invalid input re-prompt, unavailable claim messages. Tests: golden sort/exists, action equality/toString for all types, seat previous complete, tiles byShortName seasons + byId range + hashCode consistency + suit boundaries, wall full 128-draw determinism + tile kind guards, four_bots multi-seed invariants, hu_test comment cleanup, scoring_test title fix + stale comment fix, cli_piped break on exit + stdin close + stderr capture. Tooling: check.sh nullglob + apps dart test, .gitignore Flutter/secrets, scripted_player defensive copy, HandResult assertions, HuDeclared assertion, scratch.dart guard. 136 tests total passing. |
| 2026-07-03 | Block 5 (Host Assembly) implemented: `mahjong_host` package with `HostedGame` (assembles GameSession from per-seat SeatConfig — BotSeat/LocalHumanSeat/RemoteHumanSeat), `NetClientPlayer` (host-side Player adapter wrapping HostServer+Seat, sends ViewEvent + awaits ActionMessage with timeout), `LocalHumanPlayer` (callback-based Player adapter for local UI). 9 e2e tests (4 in-process: terminates, payments/tai across 3 seeds, events, determinism; 5 loopback: terminates, payments/tai across 3 seeds, client receives events, throws if no HostServer, throws if no connected client). 145 tests total passing across 6 packages. |
| 2026-07-03 | Adopted `ocr` (OpenCodeReview CLI) as the canonical pre-commit code review tool. Command: `ocr review --audience agent` (summary-only, built-in rules). Findings fixed in code; findings deliberately not fixed documented in `review_not_applied.md` with dated sections per review run. Updated `AGENTS.md` and `README.md` with the workflow. |
| 2026-07-03 | Planned Blocks 7–9 (networked CLI): Block 7 (LAN transport fixes — HostServer binds 0.0.0.0, mDNS advertises real LAN IP, getLocalLanIp utility), Block 8 (CLI client mode — CliClientSession over ClientTransport, interactive mDNS browse, shared cli_io.dart extracted from CliPlayer), Block 9 (CLI host mode — CliHostSession via HostedGame + HostServer, flexible 1–4 humans + bots, subcommands host/join/[seed]). Documented in blocks.md, architecture.md, conventions.md, testing.md, decisions.md, AGENTS.md, README.md. Host is always East (dealer). Seats assigned South→West→North in connection order. Local-only mode backward-compatible. |
| 2026-07-03 | Block 7 (LAN Transport Fixes) implemented: `HostServer.start` now accepts optional `address` param (defaults `anyIPv4`/`0.0.0.0`). New `network_util.dart` with `getLocalLanIp()` (filters loopback + link-local). `MdnsAdvertiser.advertise` accepts `hostIp` param (uses `getLocalLanIp()` if not provided, stops hardcoding `127.0.0.1`). Fixed mDNS header bug (QDCOUNT/ANCOUNT were swapped). Improved mDNS parser: two-pass (collect A records, then resolve SRV targets to IPs). 4 new tests (anyIPv4 bind, A record contains hostIp, invalid hostIp rejected, getLocalLanIp). `ocr review` findings fixed: link-local filtering, A record bounds check, `late final`→`late`, test timeouts. 149 tests total passing across 6 packages. |
| 2026-07-05 | Block 8 (CLI Client Mode) implemented: extracted `cli_io.dart` (`promptAction` + `printEvent`) from `CliPlayer` (refactored to delegate, backward compat). New `cli_client_session.dart` — `CliClientSession` event loop over `ClientTransport.events` (ViewEvent→prompt, GameEventMessage→print+HandEnded ends, RejectedEvent→print, ResultEvent→print+ends). Added `join` subcommand to `bin/mahjong_cli.dart` (mDNS browse or `--host`/`--port` direct connect). Added `mahjong_net` dep + `mahjong_host` dev dep (for tests). 10 new tests (9 unit `cli_io_test.dart` + 1 loopback `cli_client_test.dart`). `ocr review` findings fixed: dead Completer removed, transport cleanup in finally, recursion→while loop, addTearDown for test cleanup. 3 findings deferred (kong fallback discard, RejectedEvent re-prompt, await-for error handling). 159 tests total passing across 6 packages. |
| 2026-07-05 | Block 9 (CLI Host Mode) implemented: new `cli_host_session.dart` — `CliHostSession` starts `HostServer` on `0.0.0.0`, advertises via mDNS with `getLocalLanIp()`, waits for remote connections (South→West→North in order), builds `SeatConfig` map with `LocalHumanSeat` (host=East) + `RemoteHumanSeat`/`BotSeat`, runs `HostedGame.runHand`. Added `host` subcommand to `bin/mahjong_cli.dart` (`--humans N --seed S --port P`). Moved `mahjong_host` from dev to regular dep. Fixed `NetClientPlayer.notify` to catch socket write errors. Fixed `_waitForSeatAssignment` to skip `GameEventMessage`s until first `ViewEvent`. Added null-input (EOF) handling in `promptAction`. 2 new tests (`cli_host_test.dart`: 1-human host passes, 2-human loopback skipped — `readLineSync` blocks event loop). `ocr review` findings fixed: extra-connection guard, `sub.cancel()` in finally, `containsKey` for seat assignment, `\\n`→`\n` in test reasons. 5 findings deferred. Known limitation: `readLineSync` blocks event loop in host mode with remote clients; 2-human case tested via `cli_client_test.dart`. 160 tests total (1 skipped) passing across 6 packages. |