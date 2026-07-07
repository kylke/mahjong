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
- **`cli_client_session.dart` — no try-catch around `await for` loop**: Stream errors from `transport.events` propagate uncaught. Reason not fixed: the caller in `bin/mahjong_cli.dart` wraps `session.run()` in a try-catch, so errors are handled. Adding a second catch here would mask the error from the caller. The current design lets the caller decide how to handle errors.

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