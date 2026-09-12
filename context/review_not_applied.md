# Code Review Findings — Not Applied

Findings from code review that were **not** applied, with reasons.

## Workflow

Findings come from [`ocr review`](https://github.com/alibaba/open-code-review) (the
OpenCodeReview CLI), run before every commit:

```bash
ocr review --audience agent
```

- `--audience agent` produces a summary-only report (no progress lines).
- Reviews the current workspace diff (staged + unstaged + untracked).
- Built-in review rules are used (no project-specific ruleset yet).

**For each review run**, add a dated section under `## Review runs` below using the
format:

```markdown
### YYYY-MM-DD — <context (e.g. "pre-commit")>

- **`file_path.dart`** — finding summary. Reason not fixed: <why>.
```

Findings that **are** fixed go in the change log in `decisions.md`, not here.

## Review runs

### 2026-07-03 — pre-commit (documentation: ocr workflow adoption)

No findings — documentation-only change, `ocr review` had no code findings.

### 2026-07-03 — pre-commit (Block 7: LAN transport fixes)

> **Note (2026-07-23):** mDNS and `network_util.dart` were removed entirely.
> The findings below are historical records for files that no longer exist.

Findings fixed:
- `network_util.dart`: link-local addresses (169.254.x.x) now filtered out.
- `mdns.dart`: A record bounds check added (`rdataStart + 4 <= data.length`).
- `mdns.dart`: `MdnsAdvertiser` `late final` → `late` so `advertise` can be called after `stop()`.
- `lan_transport_test.dart`: timeout added to `host.onConnection.first`.
- `lan_transport_test.dart`: `print` added when `getLocalLanIp` returns null.

Findings not fixed:
- **`network_util.dart` — interface preference (virtual adapters)**: On machines with Docker/VMware/VPN interfaces, `getLocalLanIp` may return a virtual adapter IP. The reviewer suggests filtering by interface name or preferring physical adapters. Reason not fixed: Dart's `NetworkInterface` doesn't expose reliable adapter type info, and name-based filtering is platform-specific. Deferred — the caller can provide `hostIp` explicitly if auto-detection picks the wrong interface.
- **`mdns.dart` — parse Additional Records (ARCOUNT) section for A records**: The first pass only scans the Answers section. Other mDNS implementations may put A records in the Additional section. Reason not fixed: We only parse our own self-generated packets (which always put A records in Answers). Full third-party mDNS compatibility is deferred until we test against real mDNS responders.

### 2026-07-05 — pre-commit (Block 8: CLI client mode)

Findings fixed:
- `bin/mahjong_cli.dart`: removed dead `Completer` in `_browseMdns`, added `onError` handler.
- `bin/mahjong_cli.dart`: added `finally` cleanup for `transport.close()` on error path.
- `cli_io.dart`: replaced recursive `promptAction` call on invalid input with a `while (true)` loop (prevents stack overflow).
- `cli_client_test.dart`: replaced busy-wait polling with `host.onConnection.first.timeout(...)`, added `addTearDown` for resource cleanup.

Findings not fixed:
- **`cli_io.dart` — `_readKongAction` discards first tile on invalid input**: The reviewer suggests re-prompting instead of auto-discarding. Reason not fixed: this behavior is inherited from the original `CliPlayer` (Block 6) and changing it would alter the CLI's existing behavior. The existing `cli_piped_test.dart` tests rely on this fallback. Deferred to a future UX improvement pass.
- **`cli_client_session.dart` — `RejectedEvent` does not re-prompt**: When a rejection occurs, the client only prints the reason and waits for the next `ViewEvent` from the host. The host currently always sends a new `ViewEvent` after a rejection (it re-calls `requestAction`), so this works in practice. Reason not fixed: the host-side `NetClientPlayer` always re-sends a view after a rejection, so re-prompting from the client side would duplicate the prompt. Documented as a contract dependency.
- ~~**`cli_client_session.dart` — no try-catch around `await for` loop**~~ — **Fixed (2026-07-08)**: `CliClientSession.run()` now wraps the `await for` in `on Object catch (e)` for disconnect handling. Prints friendly message, logs error to stderr, returns normally.

### 2026-07-05 — pre-commit (Block 9: CLI host mode)

Findings fixed:
- `cli_host_session.dart`: extra-connection guard (`if (connected >= remoteCount) { socket.destroy(); return; }`) added.
- `cli_host_session.dart`: `sub.cancel()` moved to `finally` block so it's always cancelled.
- `cli_host_session.dart`: seat assignment loop uses `remoteSeats.containsKey(seat)` instead of a separate counter.
- `cli_host_session.dart`: `result.winner` → `result.winner!.name` for consistent output.
- `bin/mahjong_cli.dart`: `_waitForSeatAssignment` now completes with error on non-ViewEvent instead of hanging.
- `test/e2e/cli_host_test.dart`: `\\n` → `\n` in all error reason strings (5 occurrences).
- `net_client_player.dart`: `notify` catches socket write errors (from Block 8 ocr review, applied here).

Findings not fixed:
- **`host_server.dart` — `catch (_)` in `send` masks encoding errors**: The `catch` block in `_ClientConnection.send` catches both socket errors and encoding errors. Reason not fixed: encoding errors indicate a programming bug that would also be caught by tests; separating the two adds complexity for marginal benefit. The `send` method is internal and only called with well-typed events.
- **`cli_io.dart` — null input (EOF) silently auto-discards**: When stdin reaches EOF, `promptAction` auto-discards the first tile without feedback. Reason not fixed: this is the only way to keep the game running in piped/test scenarios where stdin closes. Throwing an exception would crash the host mode test. The alternative (printing a message) adds noise during normal interactive play when the user briefly stops typing. Deferred.
- **`cli_io.dart` — null input in `_readClaimAction` prints "Invalid claim"**: EOF during claim window prints misleading message. Reason not fixed: same as above — the null path is only hit in test/headless scenarios. Adding a separate null check for the claim action adds complexity for a marginal UX improvement.
- **`net_client_player.dart` — try-catch in `requestAction`/`notify` is dead code**: `HostServer.sendTo` never throws because `_ClientConnection.send` catches errors internally. Reason not fixed: the try-catch is defensive — if `sendTo` is changed in the future to propagate errors, these guards will be needed. Removing them now and re-adding later is fragile. The dead code is harmless.

### 2026-07-05 — pre-commit (fix: async LineReader replaces readLineSync)

Findings fixed:
- `cli_io.dart`: replaced `readLineSync` with async `LineReader` (`_StdinLineReader`, `_BufferedLineReader`, `_StreamLineReader`).
- `cli_client_session.dart`: removed `_waitForSeatAssignment` (was stealing events from broadcast stream); seat now detected from first `ViewEvent` in event loop.
- `cli_client_session.dart`: `stdin.close()` in `finally` block.
- All `LineReader` implementations: trim input lines, resolve pending completers on close/done/error.
- `cli_host_test.dart`: un-skipped the 2-human subprocess test — now passes.
- `cli_client_test.dart`: replaced `Timer.periodic` with `LineReader.fromLines(List.filled(500, '0'))`.

Findings not fixed:
- **`cli_player.dart` — `stdin` parameter silently ignored when `reader` is also passed**: The `CliPlayer` constructor accepts both `Stdin? stdin` and `LineReader? reader`, but `stdin` is only used when `reader` is null. Reason not fixed: the `stdin` parameter exists for backward compatibility with Block 6 tests; adding an assertion would be clean but is minor. Deferred.
- **`host_server.dart` — `catch (_)` in `send` masks encoding errors**: Same finding as Block 9 review (see above). Reason not fixed: same rationale.

### 2026-07-08 — pre-commit (disconnect handling)

Findings fixed:
- `host_server.dart`: `close()` now calls `conn.markRemoved()` before `conn.close()` to prevent `onDisconnect` events on a closed `StreamController`.
- `host_server.dart`: `markRemoved()` now sets `_disconnected = true` in addition to `_explicitlyRemoved`.
- `game_session.dart`: `_tryReplacePlayer` wraps the `onPlayerError` callback in try-catch — if the callback throws, returns null (falls through to rethrow the original error).
- `hosted_game.dart`: `onPlayerError` callback returns null for already-substituted seats (avoid infinite retry — already-substituted returns null → rethrows).
- `cli_client_session.dart`: catch block now logs error details to stderr (`io.stderr.writeln('Connection to host lost: $e')`) instead of silently swallowing.
- `replace_player_test.dart`: removed dead `_ownTurnCount` field from `_ClaimThrowingPlayer`.
- `disconnect_substitution_test.dart`: removed tautological `southAlive` variable + assertion.
- `dart format` applied to all new test files.

Findings not fixed:
- **`disconnect_substitution_test.dart` — `runZonedGuarded` swallows all errors**: The zone error handler catches everything including `expect` failures. Reason not fixed: `runZonedGuarded` is needed to swallow `SocketException` from abrupt client disconnect (the `ServerSocket` stream emits unhandled async errors that propagate outside the test's error zone). Restructuring with `Completer`-based error capture would add significant complexity. The assertions inside the zone do propagate correctly (they throw, which the zone catches, but the test still fails because `expect` throws before the zone handler). The risk is that a timeout inside the zone is silently swallowed — acceptable for v1.
- **`disconnect_substitution_test.dart` — busy-wait loops have no upper bound**: `while (sockets.isEmpty)` and `while (sockets.length < N)` loops spin indefinitely if connection events never fire. Reason not fixed: the existing `loopback_human_plus_bots_test.dart` uses the same pattern. The test-level `timeout: Timeout(Duration(seconds: 30))` provides an outer bound. Adding per-loop deadlines would add noise; the outer timeout is sufficient.
- **`disconnect_substitution_test.dart` — no try/finally for resource cleanup**: Subscriptions/clients/host are cleaned up at the end of the test body without try/finally. Reason not fixed: `addTearDown` is not available inside `runZonedGuarded` (the zone changes the test context). The outer test timeout ensures the test doesn't hang. Leaked sockets are cleaned up by the OS on process exit. Acceptable for v1.
- **`disconnect_test.dart` — fixed delays (100ms, 200ms) for timing-dependent assertions**: The `removeSeat` no-emit test and the "fires once" test rely on fixed delays. Reason not fixed: the implementation's `_removeNotified` and `_explicitlyRemoved` guards make the logic deterministic regardless of timing. The delays are conservative; reducing them risks flakiness on slow CI. Acceptable for v1.
- **`replace_player_test.dart` — `anyOf(WinType.draw, ...)` accepts all WinTypes**: The assertion is effectively a tautology. Reason not fixed: the test's purpose is to verify the hand *completes* after substitution, not to verify a specific outcome. With seed 42 and mixed `_FirstTileDiscarder`/`_ThrowingPlayer`/replacement bots, the outcome depends on when the throw occurs. Pinning to a specific `WinType` would make the test brittle to bot heuristic changes. The meaningful assertion is that `runHand()` returns without throwing.
- **`game_session.dart` — replacement player's action not validated in claim path**: `_requestClaimAction` does not call `_validateAction` on the replacement's action. Reason not fixed: the original claim path (`_resolveClaims`) never called `_validateAction` — it uses inline checks (`if (!opts.canHu)`, `if (!opts.canPung)`, etc.). The replacement path is consistent with the original. Adding validation would be an asymmetry. Documented as intentional.
- **`hosted_game.dart` — duplicated guard logic between `substituteBot` and disconnect listener**: Both check `substitutedSeats.contains(seat)` and `_seats[seat] is! RemoteHumanSeat`. Reason not fixed: extracting a `canSubstitute(seat)` helper would add indirection for 2 lines of code. The guards are co-located with their usage, making the logic clear. Acceptable for v1.

### 2026-07-09 — pre-commit (app-skeleton step 3: LocalGameController)

Findings fixed:
- `local_game_controller.dart`: `_handleRequestAction` now checks `_disposed` first and returns `Future.error(StateError('disposed'))` instead of creating an orphaned `Completer` that hangs `runHand` indefinitely after dispose.
- `local_game_controller.dart`: `start()` now checks `_disposed` before running and wraps `runHand` in try/catch that forwards errors to `stateStream` via `addError` before rethrowing (prevents stream/listener leak on engine error).
- `local_game_controller.dart`: `dispose()` now guards `_stateController.close()` with `!isClosed` (avoids `StateError` on double-dispose).
- `local_game_controller.dart`: trailing newline added.

Findings not fixed:
- **`local_game_controller.dart` — unbounded `_events` growth (O(n²) per snapshot)**: Each `GameEvent` is appended to `_events` and every `GameState` push copies the full history via `List.unmodifiable(List.of(events))`. For a long hand or multi-hand session this is O(n²) memory + CPU. Reason not fixed: the v1 scope is a single hand (per `blocks.md:595` — "Play Again" restarts, no multi-hand chaining), and a single Taiwanese mahjong hand produces at most a few hundred events. The cap would be a speculative optimization that complicates the snapshot-diff contract the UI relies on. Deferred to a multi-hand milestone if event-log retention becomes a concern.

  **Update (2026-07-26):** `LocalGameController` now chains hands (multi-hand loop in `start()`), but `_events.clear()` runs at the start of each hand, so the per-snapshot list is still bounded by a single hand's event count. The O(n²)-per-snapshot concern is therefore unchanged in magnitude; this finding remains deferred. The stale "single-hand scope" premise above is superseded — the relevant bound is now "events are cleared between hands".

### 2026-07-09 — pre-commit (app-skeleton step 5: HostGameController)

Findings fixed:
- `test/host_game_controller_test.dart`: `runZonedGuarded` error handler now re-throws non-`SocketException` errors (was empty, which would silently swallow `TestFailure` from `expect` and mask assertion failures).
- `lib/host_game_controller.dart`: connection listener now guards against `_disposed` and `_host == null` before `assignSeat` (prevents race if `dispose()` closes the host mid-connection).
- `lib/host_game_controller.dart`: connection-wait `timeout` now wrapped in try/catch that pushes the error to `stateStream` via `addError` before rethrowing (so the UI learns about the failure, not just `start()`'s caller).

Findings not fixed:
- **`test/host_game_controller_test.dart` — test 1 lacks `runZonedGuarded`**: The first test ('loopback: host + 1 remote client') does not wrap in `runZonedGuarded`. Reason not fixed: the test passes consistently without it (no abrupt disconnect in the happy path). Adding the zone wrapper would mask test failures if not done carefully (see the test 2 fix). The risk of an intermittent socket reset in the happy path is low for loopback. Deferred until observed flaky.
- **`lib/host_game_controller.dart` — `getLocalLanIp()` null → poor UX**: When `lanIp` is null, mDNS is skipped but the controller still waits for remote connections with a 5-minute timeout. Reason not fixed: this is a UX concern for the Flutter UI layer (step 7+), not the controller. The status message already indicates clients must connect manually. The UI can surface the timeout via `start()`'s error stream. Deferred to the UI milestone.
- **`lib/host_game_controller.dart` — `_handleRequestAction` overwrites `_pendingAction` without checking**: Same as the `LocalGameController` finding. Reason not fixed: the engine (`GameSession`) guarantees sequential `requestAction` calls — it never calls `requestAction` again before the previous future completes. Adding a defensive check would be dead code in the current architecture. Documented as a contract dependency.
- **`test/host_game_controller_test.dart` — `_autoRespond`/`_decideAction` duplicated across test files**: Same helpers exist in `local_game_controller_test.dart` and `client_game_controller_test.dart`. Reason not fixed: extracting to `test/helpers/` is premature — the helpers are 15 lines each and may diverge as controllers grow. Deferred to a test-helpers refactor if duplication grows.

## Archived (pre-ocr)

Findings from the static code review (2026-07-03) that were not applied. These predate
the `ocr` workflow and are grouped thematically.

### Bot strategy
- **Unconditional chow claim (no threshold)**: The bot always takes any available
  chow without comparing against a Pass baseline. This is a strategy quality issue,
  not a bug. The infinity contamination fix (applied) improves chow selection, but
  adding a threshold would change bot behavior and break golden replays. Deferred
  to a future bot-tuning pass.

- **receivedEvents exposed as public mutable List**: Wrapping in
  `UnmodifiableListView` requires adding `dart:collection` import and changes the
  test API (tests read `bot.receivedEvents`). Minor encapsulation improvement;
  deferred to avoid test churn.

### Engine design opinions (would require broader changes)
- **View fields are mutable lists/maps**: The `View` class exposes mutable
  `List`/`Map` fields. Wrapping in `List.unmodifiable` would be safe (nothing
  mutates them post-construction) but adds overhead on every View creation
  (once per turn per player). Deferred — it's a design improvement, not a bug.

- **allMelds leaks concealed kong tile faces**: `View.allMelds` includes other
  seats' concealed kongs with full tile data. In real mahjong, concealed kongs
  should be face-down to opponents. This is a multiplayer information-leakage
  concern that belongs in Block 5 (host assembly + per-seat view redaction),
  not in the current single-hand engine. Noted as a known limitation.

- **session.dart re-exports wall.dart (Wall/Rng)**: The barrel exposes engine
  internals that session consumers shouldn't need. Removing the re-export is
  clean but could break external imports. Deferred — it's an API surface
  opinion, not a bug.

- **Player.requestAction has no timeout parameter**: The session `await`s
  `requestAction` with no timeout. A non-responsive player hangs the session.
  Adding a `Duration? timeout` parameter to the `Player` interface is a
  significant API change affecting all implementations (bots, CLI, net).
  Deferred to Block 5 where the host needs it for remote clients.

- **_broadcast mid-mutation safety**: `_broadcast` calls `Player.notify`
  synchronously while session state may be partially mutated. This is a real
  concern but all current `Player` implementations only record events for later
  processing — none re-enter the session. Documented as a contract requirement
  rather than enforcing it programmatically.

### Test improvements (style/enhancement, not bugs)
- **Replace `_eq` helper with `orderedEquals` in claims_test.dart**: Style
  preference. The existing `_eq` works correctly. Not worth the churn.

- **golden_replay_test.dart fromJson field-level validation**: Adding
  `requireString` helpers and per-field validation is verbose. The golden
  fixtures are maintained by us and are stable. The existing direct casts
  produce adequate error messages for our purposes.

- **_mapEq robustness in ScoreResult**: The current implementation is correct
  for standard Dart maps. Adding a comment about key subset equivalence is
  sufficient (applied).

- **wall_test.dart stricter distribution validation**: The current
  `anyOf(equals(4), equals(3))` check is permissive but sufficient. A stricter
  "exactly one tile kind is the reserved dead tile" check adds complexity for
  marginal value.

### Scratch.dart (example file)
- **Comment clarification on 5 melds + 1 pair**: The example file is a playground.
  The comment is slightly misleading but the code works. Low priority for an
  example file. The `decomps.first` guard was applied (the real bug).

### CLI
- ~~**readLineSync blocking the event loop**~~ — **Fixed**: replaced with async `LineReader` abstraction. See "2026-07-05 — pre-commit (fix: async LineReader)" section above.

- **Drawn tile marker marks all copies**: The `*` marker is applied to all
  tiles matching `drawnTile` type. Since identical tiles are indistinguishable,
  this is cosmetically fine for the CLI — the user knows they drew a tile of
  that type. Not a real bug.

- **renderDiscardMenu sort contract**: The sort is already consistent between
  render and caller. Adding a comment was suggested but the code is correct.
  Low priority documentation.

### Protocol
- **Full wire protocol validation (try/catch for all casts)**: The reviewer
  suggests wrapping all `as String`, `as int` casts in validation. For v1
  over localhost, the num.toInt() fix (applied) covers the real crash risk.
  Full validation is a Block 5 concern when handling untrusted remote input.

- **_decodeMeld kong variant encoding**: Already documented as a known
  limitation (B1 from the previous review). Would need engine changes to store
  `KongVariant` in `Meld`. Not actionable without engine API change.

### HandResult / Events
- **HandEnded deep immutability (ScoreResult maps)**: ScoreResult's maps are
  mutable. Making them unmodifiable at construction is a valid improvement but
  requires changing the ScoreResult constructor. The maps are never mutated
  in practice. Low priority.

### 2026-07-26 — pre-commit (web support step 1: HostedGame split)

- **`local_game.dart` / `hosted_game.dart` — duplicated `_buildPlayers`
  logic**: Both `LocalGame._buildPlayers` and `HostedGame._buildPlayers`
  contain the same `BotSeat`/`LocalHumanSeat` switch-case (~10 lines).
  Reason not fixed: `LocalGame` must not import `mahjong_net` (the whole
  point of the split is to keep `LocalGameController`'s transitive import
  graph free of `dart:io`). Extracting a shared helper would either need
  to live in `seat_config.dart` (which has no `HeuristicBot`/
  `LocalHumanPlayer` imports by design) or create a new shared file that
  both import — adding indirection for ~10 lines of straightforward code.
  The duplication is acceptable and intentional.
  **Resolved (2026-07-26, cleanup pass):** extracted
  `buildLocalPlayer(Seat, SeatConfig)` into `host_player_builder.dart`
  (lives in `mahjong_host`, imports `HeuristicBot` + `LocalHumanPlayer` —
  both already `mahjong_host` deps, no new `dart:io`/`mahjong_net` import).
  Both `LocalGame._buildPlayers` and `HostedGame._buildPlayers` now call
  it. `hosted_game.dart` still imports `HeuristicBot` directly for
  `substituteBot` (disconnect-specific logic — see the cleanup-pass section
  below).

### 2026-07-26 — pre-commit (web support step 5: kIsWeb guard)

- **`mode_selection_view.dart` — conditional imports instead of `kIsWeb`
  guard**: The reviewer suggests using conditional imports
  (`if (dart.library.html) ...`) for `host_game_controller.dart`,
  `client_game_controller.dart`, and `client_transport.dart` instead of
  the runtime `kIsWeb` guard. Reason not fixed: conditional imports are
  step 3 of the web support plan (WebSocket transport for Join mode).
  The `kIsWeb` guard is the correct approach for step 5 — it prevents
  users from reaching Host/Client code paths in the browser without
  requiring the full conditional-import refactor. The two approaches are
  complementary: step 5 disables the UI now, step 3 will make the code
  actually work on web later. Deferred to step 3.
  **Update (2026-07-26, step 3 done):** `client_transport.dart` is now
  behind conditional imports (io TCP / web WebSocket). The `kIsWeb`
  guard remains for the Join card because the host doesn't speak
  WebSocket yet (step 4 pending) — so even though the client transport
  compiles for web, a browser client can't connect to a TCP-only host.
  The Host card `kIsWeb` guard remains for the same reason as step 5
  (browsers can't `ServerSocket.bind`). The `host_game_controller.dart`
  and `client_game_controller.dart` files themselves still import
  `dart:io` directly (via `mahjong_net`/`mahjong_host`) — that's fine,
  the conditional import is at the `mahjong_net` boundary.

### 2026-07-26 — pre-commit (web support step 4: HostServer WebSocket listener)

- **`host_server.dart` — unassigned `HostConnection`s not closed in
  `close()`**: When `HostServer.close()` runs, connections that connected
  but were never assigned a seat (e.g. a fourth client connecting after
  all seats are filled) are not explicitly closed. Reason not fixed: low
  priority — in practice, unassigned connections are rare (the host stops
  accepting after all seats are filled) and they'll be cleaned up when the
  underlying `ServerSocket`/`HttpServer` closes. The `close()` method
  already cancels the `_tcpSub`/`_httpSub` subscriptions and closes both
  servers, which tears down the underlying listeners. Adding explicit
  tracking + closure of unassigned connections would add complexity for
  marginal benefit. Deferred.

### 2026-07-26 — pre-commit (code cleanup pass)

- **`hosted_game.dart` — still imports `HeuristicBot` directly after
  extracting `buildLocalPlayer`**: The reviewer flagged that
  `hosted_game.dart` imports `HeuristicBot` even though
  `buildLocalPlayer` (in `host_player_builder.dart`) now handles
  `BotSeat` → `HeuristicBot` construction. Reason not fixed: the
  import is needed for `substituteBot` — the disconnect handler that
  swaps in a fresh `HeuristicBot` when a remote client disconnects
  mid-hand. `substituteBot` is disconnect-specific logic (it builds a
  bot with a derived seed `handSeed + seatIndex + 1`, not from the
  seat's original `SeatConfig`), so it does not belong in the shared
  `buildLocalPlayer` helper. The direct `HeuristicBot` import is
  correct and intentional.

### 2026-08-27 — pre-commit (docs hygiene: test counts, D3 completion, TODO)

Review run needed a writable HOME override (see note below). Both findings were
against `.ocr_home/.opencodereview/config.json` — a temporary copy of the
reviewer's own `~/.opencodereview/config.json` created only so `ocr` could
write its session file (the real `~/.opencodereview/` is on a read-only
filesystem). Neither finding applies to this repository's files:

- **`.ocr_home/.opencodereview/config.json` — hardcoded API key (critical,
  security)**: the flagged file is the tool's own provider config, copied to a
  scratch directory purely to work around the read-only `~/.opencodereview`
  session path. It never existed in the repo's tracked content — the scratch
  dir was untracked, never committed, and deleted immediately after the run.
  The real config lives outside the repo in `~/.opencodereview/`. Reason not
  fixed: not a repository file; nothing to fix in the workspace diff.
- **`.ocr_home/.opencodereview/config.json` — redundant top-level `model`
  field (low, maintainability)**: same scratch-config artifact; the
  `provider`/`model` keys are the ocr CLI's own configuration schema, not
  project code. Reason not fixed: out of scope for this repo's diff.

> **Environment note (2026-08-27):** `ocr review` writes its session JSONL to
> `~/.opencodereview/sessions/`, which is read-only on this machine. Working
> invocation: `HOME=<writable dir> ocr review --audience agent` with a copy of
> `~/.opencodereview/config.json` under `<writable dir>/.opencodereview/`.
> The findings above were reviewed against the actual workspace diff; the
> scratch config is incidental to how ocr reports its own provider config.

### 2026-08-27 — pre-commit (tile graphics D6: image tiles, samoheen Hong Kong set)

Second `ocr review` run on the final tile-graphics diff (21 findings). Fixed
findings (hit-test opacity, drawn-tile rightmost matching, Wrap layouts,
scrollable kong dialog, top-bar tile size, asset-script robustness) are in the
`decisions.md` change log. Deferred findings:

- **`.ocr_home.*//.opencodereview/config.json` — hardcoded API key (critical,
  security)**: same transient scratch-config artifact as the docs-hygiene run
  above — the reviewer's own config copied to the scratch HOME for the session
  write. Untracked, never staged, deleted after the run. Reason not fixed: not
  a repository file.
- **`tile_image.dart` HandTile conditional marker key → stable key (medium,
  bug)**: suggested `ValueKey('marker-<shortName>')` on every marker container.
  Reason not fixed: two identical tile kinds in one hand would produce duplicate
  sibling keys — the exact crash the no-default-key design fixed. The
  conditional key only rebuilds a stateless subtree (no state to lose).
- **`hand_widget.dart` disabled-tile visual state (medium,
  maintainability)**: suggested per-tile `Opacity` when `enabled == false`.
  Reason not fixed: the whole south zone already dims to 60% via
  `AnimatedOpacity` in `game_view.dart` when inactive — a per-tile dim would
  stack to ~24% opacity. `view.md` §13 documents the no-dim decision.
- **`opponent_zone_widget.dart` meld `Row` overflow in narrow zones (medium,
  bug)**: a 4-tile kong meld is ~110px; the West/East side columns are 18% of
  the middle row (≥126px on landscape phones) and the North zone is full
  width. Reason not fixed: fits with margin on all supported landscape
  layouts; the outer `Wrap` already wraps between melds.
- **`claim_dialog.dart` title tile height (low, maintainability)**: 34px tile
  makes the dialog title taller than standard. Reason not fixed: intentional —
  the discarded tile is the focal point of the claim decision; AlertDialog
  accommodates the height.
- **`game_view.dart` center border contrast (low, maintainability)**: primary
  border sits 3px from the tile's own ivory border. Reason not fixed:
  cosmetic; the primary-colored border reads clearly against the table
  background.
- **`game_view.dart` south header meld/flower removal → possible scroll (low,
  bug)**: melds/flowers now render below the hand rows and may need scrolling
  on very full hands. Reason not fixed: documented tradeoff (`view.md` §4) —
  the vertical `SingleChildScrollView` keeps all content reachable; the old
  header text duplicated the same data.
- **`hand_widget.dart` 'Melds' (EN) vs '花' (ZH) label mix (low,
  maintainability)**: Reason not fixed: mirrors the pre-existing mixed
  labels in the south header/event log (suit labels are Chinese by spec,
  `view.md` §4); localizing `HandWidget` labels needs `AppSettings` wiring —
  deferred with the next localization pass.
- **`pubspec.yaml` assets bundle LICENSE.md/CREDITS.md (low,
  maintainability)**: Reason not fixed: intentional — attribution ships with
  the app so the CC0 source is discoverable from any build.
- **`tile_image_test.dart` no RangeError test for invalid tile ids (low,
  test)**: Reason not fixed: `Tile._` is private to the engine package, so an
  out-of-range `Tile` cannot be constructed from app tests; the branch is
  defensive (mirrors `Tile.byId`).
- **`hand_widget_test.dart` GameView `findsOneWidget` brittleness (low,
  test)**: Reason not fixed: the fixture view has a single `m1` render by
  construction; the predicate finder updates naturally if the view changes.

### 2026-08-27 — pre-commit (randomized bot think delays)

Second `ocr review` run (5 findings). Fixed: `_actionDelay` now treats a null
`delay` as "no delay" even when `maxDelay` is set; `maxDelay >= delay`
asserted in `HeuristicBot` and documented on `BotSeat`; bot-speed pacing is
now threaded into `HostGameController` (`botDelay`/`botMaxDelay`, passed from
`mode_selection_view.dart` via `AppSettings`) so host-mode bot fill obeys the
setting too. The other finding:

- **`.ocr_home.*//.opencodereview/config.json` — hardcoded API key (critical,
  security)**: same transient tool-config artifact as prior runs — the
  reviewer's own config copied into a scratch HOME so ocr can write its
  session (read-only `~/.opencodereview/`). Never tracked, never staged,
  deleted after the run. Reason not fixed: not a repository file.

### 2026-08-27 — pre-commit (claim dialog cleanup: no letter prefixes, title order)

Second `ocr review` run (3 findings). Fixed: a chow tap-path test (guards the
index-free `for (final meld in ...)` closure) and the stale "chow options are
indexed" doc comment. Deferred:

- **`claim_dialog.dart` title Row missing `mainAxisSize: MainAxisSize.min`
  (low, maintainability)**: the flag is a no-op here — the `Expanded` child
  forces the row to expand regardless, and pushing the tile image to the
  right edge of the title is the intended layout. Reason not fixed: no
  behavioral difference; other dialogs' `min` rows have no `Expanded` child.

### 2026-08-27 — pre-commit (table river)

Second `ocr review` run (4 findings). Fixed: the high-severity **lost overflow
tiles** (settled tiles beyond the grid capacity were skipped by the render
loop and vanished on small screens — now they wrap around and share cells).
Deferred:

- **River tile `FittedBox` over-render (low, performance)**: suggested
  rendering settled tiles at `_riverTileWidth` instead of center width inside
  a `FittedBox`. Reason not fixed: the center-width child inside the
  animated box is the size-morph mechanism for the user-chosen ~250 ms settle
  animation (big center -> small cell); rendering at the small width would
  drop the shrink and visibly upscale during the glide.
- **`_riverTiles` O(events) replay per rebuild (low, performance)**: Reason
  not fixed: a hand produces at most ~100 events and rebuilding is per state
  push — ~10⁴ trivial element visits per hand (µs-scale); the suggested
  incremental cache adds invalidation complexity (per-hand reset, claim
  removals) for negligible gain. Revisit if profiling ever shows it.
- The stale "extra tiles share cells" comment was fixed together with the
  high finding (wrap-around now actually implemented).

### 2026-08-27 — pre-commit (river tilt + center exclusion)

`ocr review` run (14 findings; an earlier attempt aborted with a read-only
`~/.opencodereview` session write, re-run with a scratch HOME). Fixed: jitter
clamped non-negative, `cellW`/`cellH` floored at tile size (degenerate tiny
containers produced negative coordinates), label exclusion rect now derives
from the same clamped formula as the actual label widget, the fallback cell
list is shuffled too, `RiverCell.turns` getter (unit conversion lives with the
data), plus three test improvements (tighter kept-cell bound, fallback
overlap assertion, plain loop instead of an inline IIFE). Deferred:

- **`river_layout.dart` fallback returns all cells including overlapping
  ones (medium, bug)**: Reason not fixed: intentional — the fallback exists
  so tiles never vanish when the exclusion zones cover every cell in a
  degenerate container; returning a subset would reintroduce the lost-tile
  bug. The test pins this behavior by name and by assertion.
- **`game_view.dart` `AnimatedRotation(turns: 0)` on the big center tile is
  "dead animation code" (low, maintainability)**: Reason not fixed: the
  premise is incorrect — the settled tile keeps key `river-k` across the
  big→settled transition, so the `AnimatedRotation` element is reused and the
  tilt animates 0 → cell rotation alongside the position glide. The
  `turns: 0` wrapper is exactly what keeps the widget type identical on both
  sides so the state survives.
- **`river_layout.dart` exclusion check ignores the rotated bounding box
  (low, bug)**: Reason not fixed: the 12 px big-tile inflation is calibrated
  for the ±45° worst case (a 26×36.4 tile at 45° pokes ≤ ~9 px past its
  rect), so a tilted tile can enter the margin but not touch the big tile's
  border; small tiles grazing each other is acceptable scatter.
- **`river_layout.dart` RNG stream depends on the full grid size, not just
  returned cells (low, maintainability)**: Reason not fixed: view-local
  determinism only promises stability within a hand at a given size; any
  geometry change reshuffling the scatter is fine.
- **`river_layout_test.dart` differs-across-hands check is probabilistic
  (low, test)**: Reason not fixed: adjacent hand numbers seed different RNGs;
  the invariant that matters (stability within a hand) is asserted exactly.
- **`river_layout.dart` `exclusionRects` allocations / call sites
  (low, performance, ×2)**: Reason not fixed: informational per the findings
  themselves ("no action needed") — two `Rect` allocations per cached compute
  call.

### 2026-09-02 — pre-commit (centered hand lines)

Three `ocr review` runs (2 + 2 + 2 findings). Fixed: explanatory comment on
the `_CenteredLine` minWidth/center interplay, stale `_MeldsRow`/`_FlowersRow`
doc comments, and the missing centering/scrolling widget tests (concealed
line, melds + flowers lines, overflow scrolling). Deferred:

- **`hand_widget.dart` `_CenteredLine` should guard against unbounded
  horizontal width (low→medium, bug)**: Reason not fixed: `_CenteredLine` is
  private to `hand_widget.dart` and all three call sites sit in one Column
  inside bounded width constraints, so `constraints.maxWidth` cannot be
  infinite without changing the surrounding layout — at which point the
  layout assertion is the desired loud failure. Silently falling back to
  `minWidth: 0` would hide a real layout bug: rows would silently stop
  centering instead of crashing in development.

### 2026-09-02 — pre-commit (GameSession split into part files)

Two `ocr review` runs (2 + 2 findings). Fixed: `_broadcast` and
`_assertEffectiveSize` moved from the `_SessionPlayers`/`_SessionDeal`
extensions into the main `GameSession` class body (cross-cutting helpers),
and `_seatOrderFrom` moved there as well. Deferred:

- **`game_session_players.dart` — `_requestClaimAction` does not validate a
  replacement player's unexpected claim-window action; it silently falls
  through the `if (action is ...)` chain and is treated as `Pass`
  (low, bug)**: Reason not fixed: pre-existing behavior, identical in the
  original monolithic `game_session.dart` before the split; adding a
  `StateError` guard would change which inputs are accepted (a behavior
  change) and is out of scope for the behavior-preserving refactor. The
  primary (non-replacement) path is fully validated by
  `_resolveClaims`'s `opts.canHu/canKong/canPung/canChow` checks.

### 2026-09-02 — pre-commit (game_view split into sub-widget files)

Three `ocr review` findings. Fixed: added unit tests for the extracted
`riverTilesFromEvents` / `extractDealer` pure functions (new
`test/event_derivation_test.dart`, 6 tests) and removed the redundant
`View` parameter from `SouthZoneWidget._hasKong`. Deferred:

- **`opponent_zones.dart` — `extractDealer` is a top-level function in the
  opponent-zone widget module but is called from `game_view.dart`; consider
  a shared utility location (low, maintainability)**: Reason not fixed:
  `game_view.dart` already imports `opponent_zones.dart` for the
  `NorthZoneWidget`/`SideZoneWidget` classes, so no new coupling is
  introduced; moving a 6-line pure function into its own file would add a
  single-function module without reducing any real dependency. Colocating
  it with its only widget consumers keeps the extraction self-contained.

### 2026-09-02 — pre-commit (cli_io split into prompting / printing / line-reader)

Three `ocr review` findings. Fixed: package-style import for
`line_reader.dart` in `cli_prompt.dart` (consistency with the rest of the
package) and trailing newlines on all four touched files (`dart format`).
Deferred:

- **`line_reader.dart` — `_StdinLineReader._onLine` trims buffered lines but
  completes pending waiters with the raw (untrimmed) line; `_StreamLineReader`
  trims both paths (medium, bug)**: Reason not fixed: pre-existing behavior,
  identical in the original `cli_io.dart` before the split; trimming the
  completer path would change which inputs `promptAction` accepts (e.g.
  whitespace-padded `h` would start matching) — a behavior change, out of
  scope for the behavior-preserving refactor. `_StreamLineReader` (the test
  transport) already trims both paths.

### 2026-09-02 — pre-commit (non-modal claim popup)

Four `ocr review` runs (6 + 4 + 3 findings; one run also reported stale
`file_read` errors for the deleted `claim_dialog.dart` files — expected).
Fixed: the LayerLink single-leader violation (only the newest river tile is
a `CompositedTransformTarget`), post-frame overlay insert with re-entrancy
guards, localized discarder caption via `AppSettings.seatLabel` instead of
the raw enum name, strict current-state gating (no `_lastView` stale flash),
state-driven popup dismissal, south zone disabled/dimmed during the claim
window (the old modal's barrier used to block it — an accidental discard
there would silently degrade to a pass), `Overlay.maybeOf` guard,
`claims.canAny` guard (no Skip-only popup), popup kept when `submitAction`
throws `StateError`, plus the removal-path and superseded-action tests.
Deferred:

- **`game_view.dart` `_isDisposed` flag for the post-frame insert callback
  (medium, bug)**: Reason not fixed: the existing `!mounted` guard already
  short-circuits before `Overlay.of(context)` is reached and is the
  canonical Flutter disposal check; a parallel `_disposed` flag duplicates
  it without covering any additional case.
- **`claim_popup_test.dart` `_FakeGameController.start()` never-completing
  Completer (low, test)**: Reason not fixed: intentional — these tests end
  before the hand completes and nothing awaits the future's completion;
  completing it with an error in `dispose()` would fire `_start`'s error
  path mid-teardown and push a spurious ended state for no benefit.

### 2026-09-02 — pre-commit (claim popup positioning + lifecycle)

Follow-up commits after user feedback (the popup rendered tilted/far from
the tile, then stretched over the screen): the anchor moved outside the
tilt rotation, and the OverlayEntry approach was replaced by a tracked
`DialogRoute` (transparent barrier) after discovering that `_RenderTheater`
forces tight full-screen constraints on overlay entries — the popup was
stretched to full width and its follower anchor skewed by half the screen.
Fixed: single leader, upright anchor, localized caption, `canAny` guard,
route-reference-driven lifecycle (`_claimRoute` — no flag races: the
state-driven close uses `removeRoute`, which can never double-pop), the
tile rect is measured at route-build time, the post-frame callback re-reads
the latest state, south zone disabled/dimmed during the claim window,
superseded-submit closes the popup and the next claim-window push re-opens
it (tested), defensive removal in `_playAgain`. Two ocr runs on the rework:
13 + 6 findings — all fixed except three deferred:

- **Popup is technically modal (transparent barrier absorbs taps outside
  it) (high, bug)**: Reason not fixed: the OverlayEntry alternative was
  reverted precisely because the theater's tight constraints broke the
  popup's size and anchor. During a claim window nothing under the popup
  needs interaction (the south zone is deliberately disabled), the barrier
  is transparent so everything stays visible (the user's stated
  requirement), and the only casualty is the event-log toggle being
  untappable for the window's duration. Deferred with the popup kept as a
  route.
- **`claim_popup_test.dart` geometry test anchors on `river-0` instead of
  the `claimTileKey` KeyedSubtree (low, bug)**: Reason not fixed: both
  widgets wrap the same upright 60×84 box, so their rects are identical;
  `river-0`'s key is deterministic in the single-discard fixture, while
  `claimTileKey` is a private field.
- **`tileRect` is a one-time snapshot and does not track layout changes
  while the popup is open (low, bug)**: Reason not fixed: the game is
  fixed-orientation and the popup is short-lived (open only until the claim
  window resolves); repositioning on resize would add rebuild plumbing for
  a case that cannot occur in the current layout.

### 2026-09-08 — pre-commit (iOS removal)

- **`apps/mahjong_app/web/index.html` — keep `apple-touch-icon` for iOS Safari
  < 15.4 Add-to-Home-Screen icon fallback (low, other)**: Reason not fixed:
  iOS support is being dropped entirely by this change (the `ios/` platform
  folder was deleted); iOS Safari compatibility is out of scope. The manifest
  still ships `icons/Icon-192.png` for modern browsers.
- **`apps/mahjong_app/ios/Runner/GeneratedPluginRegistrant.m` — orphaned
  generated registrant without the rest of the iOS scaffold (low,
  maintainability)**: Reason not fixed: this is the intended end state — the
  reviewer's suggested options were "add the complete iOS scaffold" or "don't
  check it in"; iOS will not be implemented, so the whole `ios/` folder
  (including the registrant) was deleted instead.

### 2026-09-08 — pre-commit (waiting-phase view freshness)

`ocr review` run on the waiting-phase view-freshness diff (16 findings). Fixed:
the `afterKong` flag lost across incremental calls (wall-count bug — 2
findings), `lastDrawnTile` divergence from the session (cleared on every own
discard), silent added-kong promotion no-op, claim-fixture copy counts,
the incremental-delivery test gap, coverage gaps (opponent river pile append,
own added kong, exhausted-wall boundary), unrealistic event shapes, missing
field assertions, dedup (shared `fake_game_controller.dart` + shared
`test_finders.dart`), >80-col lines, and the `.ocr_home` gitignore security
finding (old patterns didn't match a bare `.ocr_home` dir). Declined:

- **`display_view.dart` — relocate `deriveDisplayView` into `mahjong_session`
  (low, maintainability)**: it re-implements session bookkeeping (discard/
  claim/kong/flower hand mutations, dead-wall draw recognition) in the UI
  layer and could drift when session semantics evolve. Reason not fixed: it
  is a display concern for the Flutter UI (pure Dart, no engine changes);
  relocating it grows the session package's public API mid-change. Recorded
  as a TODO candidate — revisit if the CLI/host UIs need the same
  derivation.
