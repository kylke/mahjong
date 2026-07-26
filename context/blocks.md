# Building Blocks

Each block is a self-contained package with its **own end-to-end test** that exercises the block's public surface without mocks of its internals. Blocks compose upward; no block depends on a later one.

Build order is **1 → 2 → 3 → 6 (early) → 4 → 5 → 7 → 8 → 9 → app skeleton**. Rationale: 6 is small and gives a playable sanity check before networking complexity. Blocks 7–9 extend the CLI for LAN multiplayer.

---

## Block 1 — Rules Engine (`mahjong_engine`)  [done]

### Responsibility
Pure data + pure functions. No async, no IO, no Flutter. The foundation everything else stands on.

### Public surface
- `Tile` — value object; 34 unique suit/honor types + 8 flower types. Value-equality, hashable, sortable. Accessed via static constants (`Tile.man1`..`Tile.man9`, `Tile.pin1`..`Tile.pin9`, `Tile.sou1`..`Tile.sou9`, `Tile.east`..`Tile.north`, `Tile.zhong`/`Tile.fa`/`Tile.bai`, `Tile.spring`..`Tile.chrysanthemum`).
- `Suit` / `Honor` enums for classification.
- `Seat` — enum `{east, south, west, north}` with `next` / `previous` (counter-clockwise).
- `Rng` — seedable RNG wrapping `dart:math.Random(seed)`.
- `Wall` — seeded shuffler. Constructor takes an `Rng`. Methods: `draw()`, `drawDead()`, `get remaining`, `get deadRemaining`, `get isExhausted`. 128 live + 16 dead tiles.
- `Hand` — a player's 16-tile hand + melded/exposed sets + collected flowers. Methods: `add(tile)`, `remove(tile)`, `addFlower(tile)`, `addMeld(meld)`, `removePung(tile)`, `copy()`, `countConcealed(tile)`, `hasConcealed(tile)`, `get effectiveSize`, `get kongCount`, `get isConcealed`, `get triplets`, `get kongs`.
- `Meld` — a chow/pung/kong (factory constructors `Meld.chow`, `Meld.pung`, `Meld.kong`).
- `Pair` — two identical tiles (the 將眼).
- `claimsFor(hand, tile, discarderSeat)` → `ClaimOptions` — checks chow (previous seat only) / pung / kong legality on a discard. `canDeclareKong(hand, tile)` and `canAddKong(hand, tile)` for self-drawn kong moves.
- `HuDetector` — given a 17-tile hand, returns `HandDecomposition` list (5 melds + 1 pair) if valid, else empty. v1: only standard 5-melds + 1-pair. Structured so special patterns plug in via a `HandPattern` list (each pattern: `name`, `applies(decomposition) → bool`, `tai`).
- `Scorer` — given winning hand + `WinContext` (self-draw / deal-in, dealer seat, winner seat, flowers matched, 連莊台), returns `ScoreResult { taiBreakdown: Map<String,int>, totalTai: int (capped 10), payments: Map<Seat,int> }`.
- `Action` — the union type: `Draw`, `Discard(tile)`, `ClaimChow(tile, meld)`, `ClaimPung(tile)`, `ClaimKong(tile)`, `DeclareKong(tile)`, `AddKong(tile)`, `Hu`, `Pass`. Defined here so all upper layers share one vocabulary.

### E2E test
`test/e2e/golden_replay_test.dart` + `test/e2e/golden/*.json`:
- Each golden JSON file describes a hand scenario: pre-win hand (concealed + melds + flowers), the winning tile, win type, dealer seat, 連莊台, and the expected result (isWinning, pair, meld count, tai breakdown, total tai, per-seat payments).
- The test loads each golden file, constructs the `Hand` from the spec, adds the winning tile, runs `HuDetector.decompositions()` + `Scorer.score()`, and asserts the result matches the golden expectation.
- Conservation check: payments must sum to zero.
- To add a new scenario: write a new `hand_*.json` file; the test auto-discovers all `.json` in the golden directory.

### Why this is a real e2e test
It exercises tiles → hand construction → claims → hu detection → scoring → payment calculation in one pass with no mocks. Adding a scoring rule = add a golden file + adjust the scorer; the e2e proves the chain still works.

### Out of scope for v1
- Special-hand patterns (對對胡, 七對, 清一色, etc.). The `HuDetector` and `Scorer` reserve slots; each becomes a later commit with its own golden file.
- Flower scoring beyond seat-matched +1 台 (already in rules; small enough to keep).

---

## Block 2 — Game Session (`mahjong_session`)  [done]

### Responsibility
Drive a full single hand (一局): turn order, draw/discard/claim loop, flower replacement, dead-wall draw/流局, dealer & 連莊 bookkeeping. Emits `GameEvent`s for observers.

### Public surface
- `abstract class Player { Seat get seat; Future<Action> requestAction(View view); void notify(GameEvent event); }` — the only async seam.
- `class GameSession` — constructed with 4 `Player`s, `dealerSeat`, `lianZhuangTai`, and `seed` (for deterministic wall shuffle). Method `Future<HandResult> runHand()` runs to completion.
- `View` — per-seat info delivered to a `Player`: own hand, own melds, own flowers, public discards of all seats, melds of all seats, remaining wall count, whose turn, last discard + who discarded, which claims are currently available to this seat (via `ClaimOptions?`), `lastDrawnTile` (the tile this seat just drew, for UI highlighting), `isMyTurn` / `isClaimWindow` flags, `actionTimeoutSeconds` (seconds before the host times out this player's action; null for local/bot players). **Never** includes other seats' private hands.
- `GameEvent` types: `HandStarted`, `TurnStarted(seat)`, `Drawn(seat)`, `Discarded(seat, tile)`, `ClaimMade(seat, action)`, `FlowerDrawn(seat, tile)`, `KongDeclared(seat, tile, variant)`, `HuDeclared(seat, winType, discarder?)`, `HandEnded(HandResult)`.
- `HandResult { winner: Seat?, winType: WinType (selfDraw | dealIn | draw), scoreResult: ScoreResult?, nextDealer: Seat, nextLianZhuangTai: int }`.
- Barrel: `session.dart` re-exports all session types + key engine types (`Action`, `Tile`, `Seat`, `HuDetector`, `Scorer`, etc.).

### E2E test
`test/e2e/scripted_hand_test.dart`:
- Uses `_FirstTileDiscarder` bots (discard first tile, pass on claims) and `_WinSeeker` bots (call Hu when possible, otherwise discard). `ScriptedPlayer` helper exists in `test/helpers/` for future scripted-replay tests.
- Tests run `GameSession.runHand()` and assert:
  - Turn order strictly 東→南→西→北 counter-clockwise (via `TurnStarted` events).
  - All players receive `HandStarted` + `HandEnded` events.
  - 連莊 bookkeeping: 流局 → `nextDealer == dealer`, `nextLianZhuangTai == lianZhuangTai + 1`.
  - Session runs to completion without errors (win or draw).
  - Winner's tai ≤ 10 and payments sum to zero (when a win occurs).
- **Not yet covered** (future tests): claim priority (胡>槓>碰>吃), deal-in win scoring, kong replacement flow. These will be added as scripted golden scenarios.

### Why this is a real e2e test
The session coordinates 4 players + engine + events; scripting all four exercises the entire turn loop, claim arbitration, and result bookkeeping without a single mock of internal code.

---

## Block 3 — Bot Players (`mahjong_bots`)  [done]

### Responsibility
Provide a `Player` implementation that picks actions via simple heuristics. Deterministic given a seed (so tests are reproducible).

### Heuristic order (evaluate top-down, take first applicable)
1. If `view.claims?.canHu` or self-draw hu → `Hu`.
2. If can `AddKong` on a tile already melded as pung → `AddKong`.
3. If can `DeclareKong` (held 4 of a kind) and the tile is a dragon or own seat wind → `DeclareKong`.
4. If can `ClaimKong` from discard and tile is dragon or own seat wind → `ClaimKong`.
5. If can `ClaimPung` and tile is dragon, own seat wind, or completes a triplet of a tile already held twice → `ClaimPung`.
6. If can `ClaimChow` from previous player and it extends/reduces isolation → `ClaimChow`.
7. Otherwise: discard the most "isolated" tile.
   - Isolation score: count of tiles within ±2 of same suit (neighbors). Lower = more isolated.
   - Honors: treat as isolated unless own wind or dragon (those are keepers).
   - Tie-break: seeded RNG.
8. On forced draw with no discard choice: discard the most isolated tile.

### Public surface
- `class HeuristicBot implements Player` — constructor `HeuristicBot(Seat seat, {required int seed})`.

### E2E test
`test/e2e/four_bots_test.dart`:
- Four `HeuristicBot`s with fixed seeds (e.g. `seed: 1, 2, 3, 4`).
- Run one full hand through `GameSession`.
- Assert:
  - Hand terminates with a valid outcome (win or draw) — the session's `_validateAction` throws on any illegal action, so successful completion implies all bot actions were legal.
  - Determinism: same seeds → identical `HandResult` (via `==` comparison).
  - Payments sum to zero across the four seats (when someone wins).
  - Winner's tai ≤ 10.
- Additional stress test: 5 games with different seeds, no crashes.

### Why this is a real e2e test
Four real bots playing a real session through the real engine. No mocks. Catches bot-logic regressions, engine integration issues, and determinism breaks.

---

## Block 6 — CLI / Text UI (`mahjong_cli`)  [done]

### Responsibility
A `dart run` console app so a human can play one hand against 3 bots before any Flutter UI exists. Sanity-check the rules and feel.

### Behaviour
- Prints the player's hand as text, grouped by suit then honors, using `Tile.shortName` labels:
  ```
  萬: m1 m2 m3 m5 m5
  筒: p5 p5 p5
  條: s7 s8 s9
  字: 中 中 中 發 W W N
  花: f春
  ```
- The tile just drawn is marked with `*`, e.g. `s8*`; a legend `(* = tile you just drew)` is printed below the hand.
- On own turn: show numbered discard menu + special actions (`k) kong`, `h) hu`).
- When an opponent's discard is claimable: prompt `h) hu  p) pung  g) kong  c0) chow  c1) chow  ...  s) skip` (chow options indexed by available meld).
- Bot turns print a one-line log: `南 bot: discarded p3`.
- On hand end: print `Game Over` summary (winner, tai breakdown, payments).

### E2E test
`test/e2e/cli_piped_test.dart` (2 tests):
- Pipe a scripted stdin stream through the CLI (using `dart:io`'s `Process.start` with `stdin.writeln`).
- Assert: process exits 0, stdout contains `Game Over`, no "illegal action" errors.
- Second test runs with a different seed to verify the CLI handles varied hand scenarios.

### Why this is a real e2e test
Spawns the real binary, drives it through real stdin/stdout, and verifies clean completion. Guards the I/O glue without re-testing engine logic (already covered by Blocks 1–3).

### Implementation notes
- CLI depends on `mahjong_engine` + `mahjong_session` + `mahjong_bots` (local mode), `mahjong_net` (Block 8: client mode), and `mahjong_host` (Block 9: host mode). The local-only mode (`dart run bin/mahjong_cli.dart [seed]`) composes `GameSession` directly with 1 `CliPlayer` (East) + 3 `HeuristicBot`s.
- `CliPlayer` implements the `Player` seam directly; Blocks 8-9 extracted shared IO into `cli_io.dart` and added client/host modes.
- `View.lastDrawnTile` is used to mark the drawn tile; the marker also works on the dealer's first turn (the 17th tile from dealing).
- **Known limitation resolved**: `readLineSync` (used in `cli_io.dart`) previously blocked the event loop, preventing host mode from processing remote client actions. Replaced with async `LineReader` abstraction (`_StdinLineReader` wraps `stdin.transform().listen()`). All modes now work — local, client, and host with remote clients.

---

## Block 4 — Networking Transport (`mahjong_net`)  [done]

### Responsibility
Move `Action` / `View` / `GameEvent` messages between a host and 1–3 LAN clients. TCP on LAN.

> **mDNS removed (2026-07-23):** the original spec included mDNS
> (`_mahjong._tcp`) advertising for LAN game discovery. mDNS was removed
> to prepare for future web browser support (UDP multicast is impossible
> in browsers). Players now connect via manual IP+port entry. The mDNS
> spec sections below are kept as historical records but are no longer
> implemented.

### Design decisions (resolved)
- **mDNS**: hand-rolled raw `dart:io` UDP multicast to `224.0.0.251:5353` (Q9 resolved). No third-party dependency. Platform-specific multicast permissions handled in the app layer, not here. (Removed 2026-07-23 — see note above.)
- **Wire format**: newline-delimited JSON. Each message is a JSON object on one line, terminated by `\n`. Simple to debug, no binary framing needed. Types are tagged with a `type` field.
- **Block 4 boundary**: Block 4 provides transport + protocol only. `NetClientPlayer` (adapting HostServer → `Player`) is Block 5. The Block 4 e2e test uses `RemotePlayer` — a test-only host-side adapter that sends views via `HostServer.sendTo` and awaits actions via `HostServer.actionFor`.
- **HostServer async bridge**: `HostServer` sends events directly via `sendTo(seat, event)` / `broadcast(event)`. It receives client actions via `Future<ClientAction> actionFor(Seat seat)` — a buffered completer that queues responses arriving before the await is called.

### Public surface
- `protocol.dart` — JSON serialization for all wire types:
  - `ServerEvent` (host → client): sealed class with variants:
    - `ViewEvent(View)` — serialized `View` (sent when the host needs the client to act)
    - `GameEventMessage(GameEvent)` — a `GameEvent` broadcast
    - `ResultEvent(HandResult)` — final `HandResult`
    - `RejectedEvent(String reason)` — illegal action rejected
  - `ClientAction` (client → host): sealed class with variants:
    - `ActionMessage(Action)` — an `Action` from the client
  - `String encode(ServerEvent)` / `String encodeClientAction(ClientAction)` — JSON encode
  - `ServerEvent decodeServerEvent(String)` / `ClientAction decodeClientAction(String)` — JSON decode
  - Tile serialization: by `Tile.shortName` (string). Melds by their tiles + kind + concealed flag. Seats by name string. `ClaimOptions` by its boolean flags + chow melds.
- `class HostServer` — TCP server accepting up to 3 client connections:
  - `start({required int port, InternetAddress? address})` — binds to `address:port` (default `InternetAddress.anyIPv4` for LAN; pass `InternetAddress.loopbackIPv4` for tests; use port `0` for ephemeral)
  - `Stream<Socket> onConnection` — stream of incoming TCP socket connections
  - `void sendTo(Seat seat, ServerEvent event)` — send to one client
  - `void broadcast(ServerEvent event)` — send to all connected clients
  - `Future<ClientAction> actionFor(Seat seat)` — await a client's next action (buffered: responses arriving before the await are queued)
  - `void assignSeat(Seat seat, Socket socket)` — register a client connection with a seat
  - `void close()` — shut down all connections
- `class ClientTransport` — TCP client connecting to a host:
  - `connect(String host, int port)` — establishes connection
  - `void send(ClientAction action)` — send an action to the host
  - `Stream<ServerEvent> events` — stream of events received from the host
  - `void close()` — disconnect
- `mdns.dart` — mDNS advertise + browse using raw `dart:io` UDP (deleted 2026-07-23, see note above):
  - `class MdnsAdvertiser` — `Future<void> advertise(String serviceName, int port, {String? hostIp})` (Block 7 added `hostIp`); `stop()`
  - `class MdnsBrowser` — `Stream<MdnsService> get services`; `Future<void> browse(String serviceName)`; `stop()`
  - `MdnsService { String name, String host, int port }`
  - Service type: `_mahjong._tcp`

### E2E test
`test/e2e/loopback_game_test.dart` (5 tests):
- Protocol round-trip: encode/decode a `View` with all fields, assert equality.
- Protocol round-trip: encode/decode all 9 `Action` types, assert equality.
- Protocol round-trip: encode/decode 6 `Meld` types (chow, concealed pung, exposed pung, concealed kong, melded kong, added kong) via View serialization.
- Loopback TCP: `HostServer` + `ClientTransport` send/receive `RejectedEvent`.
- Full hand over loopback: 1 local bot (`_FirstTileDiscarderBot` for east) + 3 remote `RemotePlayer` adapters (south/west/north). `RemotePlayer` sends `ViewEvent` to the client via `HostServer.sendTo`, awaits the client's action via `HostServer.actionFor`. The client side (in `ClientTransport`'s event listener) decides an action and sends it back. Assert:
  - All clients received `GameEventMessage`s for every `GameEvent`.
  - Each client received at least one `ViewEvent` when it was their turn.
  - The hand terminates with a valid outcome (win or draw).
  - No real network needed (loopback only).

### Why this is a real e2e test
Real `HostServer` + real `ClientTransport` over real loopback TCP, real JSON serialization round-trips. Proves the protocol and transport compose end-to-end.

---

## Block 5 — Host Assembly (`mahjong_host`)  [done]

### Responsibility
Glue layer. A host device fills 4 seats with a mix of: local bots (`HeuristicBot`), a local human (`LocalHumanPlayer`), and remote humans (`NetClientPlayer` over `HostServer`). Run a full hand.

### Public surface
- `class HostedGame` — constructor takes a `Map<Seat, SeatConfig>` where `SeatConfig` is a sealed class with variants: `BotSeat(int seed)`, `LocalHumanSeat(Future<Action> Function(View) requestAction, void Function(GameEvent) onEvent)`, `RemoteHumanSeat()`. Method `Future<HandResult> runHand()`. Internally builds the `GameSession` with the right `Player` impls, starts `HostServer` if any remote seat, and returns the result.
- `class NetClientPlayer implements Player` — host-side adapter that wraps a `HostServer` + `Seat`. `requestAction(view)` sends a `ViewEvent` to the remote client via `HostServer.sendTo` and awaits the client's `Action` via `HostServer.actionFor`. `notify(event)` sends a `GameEventMessage` via `HostServer.sendTo`.
- `class LocalHumanPlayer implements Player` — adapts a local UI controller to `Player`. Constructor takes `Future<Action> Function(View)` (the UI's action callback) and `void Function(GameEvent)` (the event notification callback). `requestAction` delegates to the action callback; `notify` delegates to the event callback. Used by the CLI and, later, the Flutter app.

### E2E test #1: 1 human (scripted) + 3 bots, in-process
`test/e2e/human_plus_bots_test.dart`:
- One `ScriptedPlayer` (standing in for a human), three `HeuristicBot`s, all in-process via `HostedGame` with `localHuman` seat.
- Run a full hand.
- Assert: bots never illegal, hand terminates, payments sum to zero, winner's tai ≤ 10.

### E2E test #2: 1 human over loopback network + 3 bots
`test/e2e/loopback_human_plus_bots_test.dart`:
- One `ScriptedPlayer` wrapped in a `FakeClient` + `ClientTransport` (loopback), three `HeuristicBot`s on the host.
- Run a full hand.
- Assert: same as #1, plus the client's received `ServerEvent` stream matches a golden snapshot.

### Why these are real e2e tests
Test #1 proves blocks 1+2+3 compose. Test #2 proves 1+2+3+4+5 compose over a real (loopback) network path. Together they're the integration gate for the whole v1.

---

## Block 7 — LAN Transport Fixes (`mahjong_net`)  [done]

### Responsibility
Make the networking layer work on a real LAN instead of loopback only. This is a small, focused block that unblocks Blocks 8 and 9.

> **mDNS + `network_util.dart` removed (2026-07-23):** the original
> Block 7 delivered `0.0.0.0` binding **plus** mDNS advertising of the
> host's LAN IP (`getLocalLanIp`). The mDNS + LAN-IP-discovery parts were
> removed to prepare for future web browser support (UDP multicast is
> impossible in browsers). Only the `0.0.0.0` bind remains. The spec
> sections below describe the original deliverable and are kept as
> historical records; they are no longer implemented.

### Changes (current)
- `HostServer.start({required int port, InternetAddress? address})` — default `InternetAddress.anyIPv4` (`0.0.0.0`) so the host accepts connections from other machines on the LAN. Existing loopback tests pass `InternetAddress.loopbackIPv4` explicitly.

### Changes (removed 2026-07-23)
- ~~`lib/network_util.dart` — `Future<String?> getLocalLanIp()`~~ (deleted)
- ~~`MdnsAdvertiser.advertise(... {String? hostIp})`~~ (deleted with `mdns.dart`)

### E2E test
- `test/e2e/lan_transport_test.dart` was deleted (4 tests removed). The `0.0.0.0` bind is covered implicitly by the loopback tests in `loopback_game_test.dart`.

---

## Block 8 — CLI Client Mode (`mahjong_cli` + `mahjong_net`)  [done]

### Responsibility
A CLI player that connects to a remote host via `ClientTransport` and plays interactively. Also extracts shared IO logic from `CliPlayer` so it can be reused by both local and client modes.

### Changes
- Add `mahjong_net` dependency to `mahjong_cli/pubspec.yaml`.
- Extract `CliPlayer`'s rendering/prompting logic into `lib/cli_io.dart`:
  - `Future<Action> promptAction(View view, Seat seat, LineReader reader, IOSink stdout)` — renders hand + menu via `CliView`, reads stdin via the async `LineReader`, returns `Action`. This is the existing `requestAction` logic, lifted out of the `Player` interface so it can be called from any context. The `seat` parameter is used for turn labels ("Your turn" vs "Waiting") and event filtering. The `LineReader` abstraction (replacing the old `readLineSync`) wraps stdin in an async stream that does not block the event loop.
  - `void printEvent(GameEvent event, Seat mySeat, IOSink stdout)` — the existing `notify` logic, lifted out.
- `CliPlayer.requestAction` delegates to `promptAction`; `CliPlayer.notify` delegates to `printEvent` (backward compat — existing tests pass unchanged).
- New `lib/cli_client_session.dart`:
  - `CliClientSession({required ClientTransport transport, Seat? seat, LineReader? stdin, IOSink? stdout})` — `seat` is optional; if null, it's auto-detected from the first `ViewEvent`.
  - `Future<void> run()` — event loop over `transport.events`:
    - `ViewEvent` → `promptAction(view, seat, stdin, stdout)` → `transport.send(ActionMessage(action))`
    - `GameEventMessage` → `printEvent(event, seat, stdout)`; if the event is `HandEnded`, also prints the result summary and returns (ends session)
    - `RejectedEvent` → print rejection message; the next `ViewEvent` from the host will re-prompt
    - `ResultEvent` → print result summary, return (ends session)
  - Handles both own-turn (discard/kong/hu) and claim-window scenarios via `promptAction`.
- New `join` subcommand in `bin/mahjong_cli.dart`:
  - `dart run bin/mahjong_cli.dart join --host <IP> --port <P>` (both flags required)
  - After connecting, wait for the first `ViewEvent` to learn the assigned seat, then start `CliClientSession.run()`.
  - (mDNS browse removed 2026-07-23 — direct IP+port only.)

### Public surface additions
- `cli_io.dart` — `promptAction`, `printEvent` (shared IO functions)
- `cli_client_session.dart` — `CliClientSession`

### E2E tests
`test/e2e/cli_io_test.dart` (9 unit tests, no subprocess):
- `promptAction` with piped stdin returns the correct `Action` for: discard (number input), claim window (pass/pung/chow), hu on winning hand.
- `printEvent` produces expected output for: `HandStarted` header, `Discarded` by opponent, `Discarded` by self (suppressed), `HandEnded` result.

`test/e2e/cli_client_test.dart` (1 loopback integration test):
- Start a `HostedGame` with 1 `RemoteHumanSeat` + 3 `BotSeat` over loopback TCP.
- Connect a `CliClientSession` with auto-discard stdin (`'0'` on every prompt).
- Assert: game completes, stdout contains `Game Over`, `result.winType` is valid.

### Why these are real e2e tests
The unit test verifies the extracted IO functions in isolation with piped streams. The loopback test connects a real `CliClientSession` to a real `HostedGame` over real TCP — no mocks of the transport or session.

---

## Block 9 — CLI Host Mode (`mahjong_cli` + `mahjong_host`)  [done]

### Responsibility
Host a networked game from the CLI with a flexible mix of local human + remote humans + bots (1–4 humans, rest bots). This is the final block that makes the CLI playable over LAN between multiple machines.

### Changes
- Add `mahjong_host` dependency to `mahjong_cli/pubspec.yaml`.
- New `lib/cli_host_session.dart`:
  - `CliHostSession({required int humanCount, required int seed, int? port, LineReader? stdin, IOSink? stdout})`
  - `humanCount` (1–4): total number of human players including the host. Remaining seats are `BotSeat`.
  - Starts `HostServer` on `0.0.0.0:port` (ephemeral if `port` is null or 0).
  - Prints the host IP + port + expected number of remote clients for the operator to share manually.
  - Waits for `humanCount - 1` remote connections via `HostServer.onConnection`, assigns seats South → West → North in connection order.
  - Host is always East (dealer/莊家).
  - Builds `SeatConfig` map:
    - East = `LocalHumanSeat` (callbacks delegate to `promptAction` / `printEvent` from Block 8)
    - South / West / North = `RemoteHumanSeat` (for remote humans) or `BotSeat(seed + N)` (for bots)
  - Calls `HostedGame.runHand(dealerSeat: Seat.east, lianZhuangTai: 0, seed: seed)`.
  - Prints result summary, closes server.
- Rewrite `bin/mahjong_cli.dart` with subcommands:
  - `dart run bin/mahjong_cli.dart [seed]` — local-only mode (backward compat: 1 human + 3 bots, composes `GameSession` directly as today)
  - `dart run bin/mahjong_cli.dart host --humans <N> [--seed <S>] [--port <P>]` — host mode via `CliHostSession`
  - `dart run bin/mahjong_cli.dart join --host <IP> --port <P>` — client mode via `CliClientSession` (from Block 8)
- Argument parsing: manual (no args library — keep deps minimal, match current style).

### Public surface additions
- `cli_host_session.dart` — `CliHostSession`

### E2E tests
`test/e2e/cli_host_test.dart` (2 tests):
- **1-human host**: spawns host CLI (`host --humans 1 --seed 42`), feeds discard commands, asserts exit 0 and `Game Over` in stdout.
- **2-human loopback**: spawns host + client CLI subprocesses over loopback TCP. Both are fed `'0'` inputs. Asserts both exit 0 and both stdout contains `Game Over`. Tests the full networked pipeline: host with 1 local + 1 remote human + 2 bots.
- Existing `cli_piped_test.dart` still passes (local-only mode unchanged).

### Why this is a real e2e test
Spawns real CLI subprocesses for both host and client, connects them over real loopback TCP, drives both via real stdin/stdout. The 2-human test verifies the full networked pipeline (HostServer + HostedGame + LocalHumanSeat + RemoteHumanSeat + BotSeat + async LineReader).

---

## Disconnect Handling (post-Block 9)  [done]

### Problem
A client disconnecting mid-hand made `NetClientPlayer.requestAction` throw (`StateError` or `TimeoutException`), which propagated uncaught through `GameSession` → `HostedGame` → `CliHostSession`, crashing the host. Other connected clients were left hanging. The host disconnecting made clients see a raw socket error.

### Solution
**Client disconnect → bot substitution:**
- `HostServer` gained `onDisconnect` (broadcast `Stream<Seat>`) and `removeSeat(Seat)` — clean removal without triggering stale disconnect events (`markRemoved` flag).
- `GameSession` gained `replacePlayer(Seat, Player)` + `onPlayerError` callback — the two `requestAction` call sites (own turn + claim window) wrap in try/catch, call `onPlayerError`, swap in the replacement, and retry.
- `HostedGame.runHand` wires it: listens to `onDisconnect` for immediate swap, sets `onPlayerError` for reactive swap (on `requestAction` throw). Guards against double-swap via `substitutedSeats` set. Substitutes `HeuristicBot(seat, seed: handSeed + seatIndex + 1)` deterministically.
- The `onPlayerError` callback is wrapped in try-catch in the session — if the callback itself throws, the original error is rethrown (no masking).

**Host disconnect → friendly message:**
- `CliClientSession.run()` wraps the `await for` loop in `on Object catch (e)`. On clean stream close: prints "Connection closed by host. The game cannot continue." On stream error: logs error details to stderr, prints "Connection to host lost. The game cannot continue." to stdout. Returns normally (exit 0) in both cases.

### New APIs
- `HostServer.onDisconnect` → `Stream<Seat>` (broadcast, fires on socket done/error/write failure)
- `HostServer.removeSeat(Seat)` → destroys socket, removes from `_connections`, suppresses `onDisconnect`
- `GameSession.replacePlayer(Seat, Player)` → validates seat match, swaps `_players[seat]`
- `GameSession.onPlayerError` → `Player? Function(Seat, Object)?` (set by host layer)

### Tests (14 new)
- `mahjong_net/test/e2e/disconnect_test.dart` (5): `onDisconnect` on socket close, `hasClient` false after `removeSeat`, `removeSeat` suppresses `onDisconnect`, `onDisconnect` on socket error, `onDisconnect` fires once
- `mahjong_session/test/e2e/replace_player_test.dart` (5): swap on throw, seat mismatch throws, null callback rethrows, replacement receives subsequent events, claim window error triggers replacement
- `mahjong_host/test/e2e/disconnect_substitution_test.dart` (3): client disconnect → bot takes over + hand completes, `onDisconnect` fires + `hasClient` false, two clients one disconnects other finishes
- `mahjong_cli/test/e2e/cli_client_test.dart` (1 new): host disconnect → friendly message, no throw

---

## Flutter app skeleton (`apps/mahjong_app/`)  [done]

### Responsibility

A Flutter app for Android + iOS that provides a visual UI for all three game modes (local vs bots, host, join). The app is a **thin shell** — all game logic, networking, and session orchestration live in the existing pure Dart packages. The app only provides visual rendering of game state and action input via button taps.

The UI is fully abstracted from the engine via a `GameController` seam (pure Dart, no Flutter import). This means:
- CLI host/client and UI host/client share the same underlying packages (`mahjong_host`, `mahjong_net`, etc.)
- Controllers are testable with `dart test` (no Flutter SDK needed)
- Future UIs (web, desktop) can reuse the same controllers
- Swapping local → host → client mode is a one-line change in the widget tree

### Architecture

```
┌─────────────────────────────────────────────────────────┐
│  Flutter Widgets (mahjong_app)                           │
│   Widgets render GameState, capture Action taps          │
├─────────────────────────────────────────────────────────┤
│  GameController (pure Dart, no Flutter import)           │
│   Abstract seam between UI and game engine               │
│   Exposes: Stream<GameState> + submitAction(Action)      │
│   3 implementations:                                     │
│    ├─ LocalGameController   (1 human + 3 bots, in-proc)  │
│    ├─ HostGameController    (host: local human + remote) │
│    └─ ClientGameController  (join: connect to host)      │
├─────────────────────────────────────────────────────────┤
│  Existing pure Dart packages (unchanged)                 │
│   mahjong_host / mahjong_net / mahjong_session / ...     │
└─────────────────────────────────────────────────────────┘
```

### Package structure

```
apps/mahjong_app/
  pubspec.yaml                    Flutter SDK + path deps to mahjong_host, mahjong_net
  lib/
    main.dart                     App entry, mode selection screen
    game_controller.dart          Abstract GameController + GameState + GamePhase
    local_game_controller.dart    LocalGameController (1 human + 3 bots)
    host_game_controller.dart     HostGameController (host networked game)
    client_game_controller.dart   ClientGameController (join remote game)
    ui/
      app_screen.dart             Top-level scaffold + navigation
      mode_selection_view.dart    "Play vs Bots" / "Host" / "Join" menu
      game_view.dart              Main game screen (hand, discards, actions)
      hand_widget.dart            Own hand tiles + action buttons
      discard_piles_widget.dart   All 4 discard piles
      event_log_widget.dart       Scrollable event log
      result_widget.dart          Game over screen (winner, tai, payments)
      kong_dialog.dart            Kong selection dialog
      claim_dialog.dart           Claim window (hu/pung/kong/chow/skip)
  test/
    local_game_controller_test.dart    dart test — scripted actions, hand completes
    host_game_controller_test.dart     dart test — loopback, bot substitution
    client_game_controller_test.dart   dart test — loopback connect + play
```

### Public surface

#### `GameController` (abstract, pure Dart)

```dart
abstract class GameController {
  /// The seat this controller plays as.
  Seat get mySeat;

  /// Stream of game state snapshots for the UI to render.
  Stream<GameState> get stateStream;

  /// Called by the UI when the user picks an action.
  /// Completes the pending requestAction future.
  void submitAction(Action action);

  /// Start the game. Returns the HandResult when the hand ends.
  Future<HandResult> start();

  /// Cancel/abort the game (user navigates away).
  Future<void> dispose();
}
```

#### `GameState` (immutable snapshot for the UI)

```dart
class GameState {
  final View? pendingView;       // null when not our turn / waiting
  final List<GameEvent> events;  // accumulated log
  final HandResult? result;      // non-null when hand ended
  final GamePhase phase;         // waiting / myTurn / claimWindow / ended
  final String? statusMessage;   // "Connecting..." / "Waiting for players..." etc.
}

enum GamePhase { waiting, myTurn, claimWindow, ended }
```

The UI listens to `stateStream` and calls `build` on each emit. `submitAction` is the button-tap handler — it completes the `Completer<Action>` that the controller holds.

#### `LocalGameController`

- Builds `HostedGame` with `LocalHumanSeat` (East) + 3 `BotSeat`s
- `requestAction` callback → stores `Completer<Action>`, pushes `GameState(myTurn)` to stream
- `onEvent` callback → appends to events list, pushes `GameState(waiting)` to stream
- `submitAction` → completes the pending completer
- No `HostServer`, no networking
- Mirrors CLI local mode (`dart run bin/mahjong_cli.dart [seed]`)

#### `HostGameController`

- Starts `HostServer` on `0.0.0.0`
- Waits for remote clients (exposes "X connected" status via stream)
- Builds `HostedGame` with `LocalHumanSeat` (East) + `RemoteHumanSeat`/`BotSeat` mix
- Same `requestAction`/`onEvent` pattern as local
- Disconnect handling inherited from `HostedGame` (bot substitution)
- Mirrors CLI host mode (`dart run bin/mahjong_cli.dart host`)

#### `ClientGameController`

- Connects via `ClientTransport` to a host (direct IP+port)
- Event loop over `transport.events`:
  - `ViewEvent` → push `GameState(myTurn or claimWindow)` to stream, store completer
  - `GameEventMessage` → append to events, push `GameState(waiting)` to stream
  - `HandEnded` → push `GameState(ended)` to stream
- `submitAction` → `transport.send(ActionMessage(action))`
- Host disconnect → push `GameState(ended, statusMessage: "Host disconnected")` to stream
- Mirrors CLI client mode (`dart run bin/mahjong_cli.dart join`)

### UI widgets — minimal first pass

> The current skeleton uses a simple vertical layout (below). The next UI
> iteration uses a 4-quadrant landscape table layout — see
> [`context/view.md`](./view.md) for the full visual spec.

**Mode selection screen:**
- 3 buttons: "Play vs Bots" / "Host Game" / "Join Game"
- Seed input field (for local/host)
- Host: human count input (1-4)
- Join: IP + port text fields

**Game screen (single screen, vertical layout):**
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

- **Your hand**: horizontal row of tile labels (text, no image assets). Tap a tile to discard. Drawn tile highlighted with `*` marker.
- **Action buttons**: contextual — "Hu" / "Kong" on own turn; "Hu" / "Pung" / "Kong" / "Chow" / "Skip" during claim window. Chow options indexed (`c0`, `c1`, etc.) matching CLI behavior.
- **Discard piles**: 4 columns of tile labels, one per seat
- **Event log**: scrollable text list (same information as CLI `printEvent`)
- **Result overlay**: winner, tai breakdown, payments table, "Play Again" button

**No tile images, no animations, no table layout** — all text-based rendering. This matches the CLI's information density. Visual polish is a later milestone.

### `setState` safety

`_broadcast` in `GameSession` calls `Player.notify` synchronously during the turn loop. The Flutter `onEvent` callback must NOT call `setState` directly (Flutter will throw "setState was called during build"). Solution:

```dart
// In the controller (pure Dart):
final _stateController = StreamController<GameState>.broadcast();

void _onEvent(GameEvent event) {
  _events.add(event);
  _stateController.add(_buildState());  // async-safe, no setState
}

// In the widget:
@override
void initState() {
  super.initState();
  _subscription = widget.controller.stateStream.listen((state) {
    setState(() => _state = state);  // safe: in stream listener, not during build
  });
}
```

The `StreamController` decouples the synchronous `notify` from the async Flutter rebuild cycle.

### Multi-platform (Android + iOS)

- Flutter SDK handles platform abstraction
- `dart:io` sockets work on both Android and iOS (TCP)
- Android: `INTERNET` permission in `AndroidManifest.xml`
- iOS: no special permissions needed (mDNS/Bonjour permissions removed)
- These are configured in `apps/mahjong_app/android/` and `apps/mahjong_app/ios/` (generated by `flutter create`)
- No platform-specific Dart code needed — `dart:io` is cross-platform

### Tests

| Test | Tool | What it verifies |
|---|---|---|
| `local_game_controller_test.dart` | `dart test` | Scripted actions complete a hand, events flow through stream, `HandEnded` emitted |
| `host_game_controller_test.dart` | `dart test` | Loopback host + client, hand completes, disconnect → bot substitution |
| `client_game_controller_test.dart` | `dart test` | Loopback connect, receive views, submit actions, hand completes, host disconnect → friendly message |

All three tests run with `dart test` (no Flutter SDK needed) because the controllers are pure Dart. This keeps `./tool/check.sh` working in environments without Flutter installed.

Widget tests (pump game screen, assert tile labels render, button taps produce actions) are optional and deferred — they require `flutter test` infrastructure.

### Implementation order

The build was split into two phases:

| Phase | Steps | Tooling | Flutter SDK needed? |
|---|---|---|---|
| **A** — Pure Dart controller layer | 1–5 | `dart` / `dart test` | No |
| **B** — Flutter scaffolding + UI | 6–9 | `flutter` / `flutter test` | Yes |

Phase A was done first so the controller layer could be tested with `dart test`
and integrated into `./tool/check.sh` without a Flutter SDK. Phase B added
`flutter create` scaffolding + UI widgets.

**CLI as template:** each controller mirrors a CLI session, replacing
stdin/stdout I/O with `Stream<GameState>` + `submitAction`:

| Controller | CLI mirror | Key file |
|---|---|---|
| `LocalGameController` | local mode (`dart run ... [seed]`) | `mahjong_cli/bin/mahjong_cli.dart` (local branch) |
| `ClientGameController` | `CliClientSession` | `mahjong_cli/lib/cli_client_session.dart` |
| `HostGameController` | `CliHostSession` | `mahjong_cli/lib/cli_host_session.dart` |

1. `game_controller.dart` — abstract class + `GameState` + `GamePhase`
2. `local_game_controller.dart` + test — simplest, no networking
3. `client_game_controller.dart` + test — mirrors `CliClientSession`
4. `host_game_controller.dart` + test — mirrors `CliHostSession`
5. Flutter scaffolding (`flutter create`, pubspec, permissions)
6. `main.dart` + mode selection screen
7. Game screen widgets (hand, discards, event log, action buttons)
8. Result screen

### Out of scope for the skeleton

- Tile image assets (text labels only)
- Animations / transitions
- Full 4-seat table layout (vertical list layout)
- Multi-hand chaining (single hand, "Play Again" restarts)
- Game discovery (direct IP+port only; automatic discovery removed with mDNS)
- Landscape optimization
- Theme / dark mode
- Settings screen
- Widget tests (deferred — controller tests cover the logic)

---

## Cross-block dependencies (recap)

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

## Build order

1. Block 1 + its golden e2e.
2. Block 2 + scripted-4-player e2e.
3. Block 3 + 4-bots e2e.
4. **Block 6** (CLI) — small, high-value: you can now actually play vs bots.
5. Block 4 + loopback e2e.
6. Block 5 + both e2e tests.
7. Block 7 + LAN transport fixes e2e.
8. Block 8 + CLI client mode e2e.
9. Block 9 + CLI host mode e2e.
10. Disconnect handling — client→bot substitution (`HostServer.onDisconnect` + `GameSession.replacePlayer`/`onPlayerError`), host→friendly message (`CliClientSession` try/catch). 14 new tests.
11. Flutter app skeleton (`apps/mahjong_app/`) — see "Flutter app skeleton" spec below.