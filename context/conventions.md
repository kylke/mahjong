# Conventions

## Language and docs

- **Code**: Dart, in English. Comments only where the user asks.
- **Rules doc** (`mahjong_rules.md`): bilingual EN + 繁中.
- **Tile names in code**: English identifiers with Chinese in docstrings only when helpful. See tile naming below.

## Tile naming

Use English pinyin-free names in code; the rules doc keeps the Chinese characters.

```dart
enum Suit { manzu, pinzu, souzu }       // 萬 筒 條
enum Honor { east, south, west, north, zhong, fa, bai }  // 東南西北 中發白
```

Flower tiles (`春 夏 秋 冬 梅 蘭 竹 菊`) are represented as `Tile` constants (e.g. `Tile.spring`) rather than a separate enum — see `tiles.dart`.

A `Tile` is a value object wrapping these. Equality is by identity of the underlying enum + index. `Tile.toString()` returns a short form like `m1`, `p5`, `s9`, `E`, `S`, `W`, `N`, `中`, `發`, `白`, `f春`, `s梅` — concise for tests and CLI.

## Seats and turn order

```dart
enum Seat { east, south, west, north }
```

`Seat.next` goes **counter-clockwise**: east → south → west → north → east. This matches the rules doc. Never use array-index `+1` modulo without going through `Seat.next`.

## Action vocabulary (defined once, reused everywhere)

Defined in `mahjong_engine` and re-exported by upper layers. Do **not** define parallel action types in session/bots/net.

```dart
sealed class Action {}
class Draw extends Action {}          // has == / hashCode
class Discard extends Action { final Tile tile; }
class ClaimChow extends Action { final Tile tile; final List<Tile> meld; }  // defensive copy of meld
class ClaimPung extends Action { final Tile tile; }
class ClaimKong extends Action { final Tile tile; }    // from discard (大明槓)
class DeclareKong extends Action { final Tile tile; }  // from own hand (暗槓)
class AddKong extends Action { final Tile tile; }      // 加槓 (pung → kong)
class Hu extends Action {}             // has == / hashCode
class Pass extends Action {}           // has == / hashCode
```

`KongVariant` is used when constructing a `Meld.kong(tile, variant)`. The action classes themselves don't carry the variant — the engine infers it from context (concealed kong → `DeclareKong`, discard claim → `ClaimKong`, pung promotion → `AddKong`).

The networking protocol serializes exactly these types (plus `GameEvent` types). No schema drift.

## Determinism and RNG

- **All randomness** goes through a single seedable RNG abstraction:
  ```dart
  class Rng {
    Rng(int seed);
    int nextInt(int max);
    double nextDouble();
    // ...
  }
  ```
  Wraps `dart:math.Random(seed)`.
- `Wall` takes an `Rng`. Bots take an `Rng` for gameplay decisions. No `Random()` without a seed anywhere in non-app code — **the one exception** is `HeuristicBot`'s think-delay jitter, which draws from its own dedicated `Random` (`delayRng`, unseeded by default, injectable for tests). It is deliberately kept outside the seeded game `Rng` so pacing never perturbs decisions, results, or replays (added 2026-08-27).
- **Tests never use `DateTime.now()` or unseeded `Random()`**. The only entropy source is the injected `Rng`.
- Golden files record the seed. Replaying with the same seed must produce the same result bit-for-bit.

## Error handling

- The engine throws on **illegal actions** (e.g. discarding a tile not in hand, claiming a chow from the wrong player). These are programmer errors, not user input.
- The session **validates** every action via `_validateAction` and throws `StateError` on illegal actions. In v1, an illegal action fails the test hard (no catch). A future iteration may catch and apply forfeit / 詐胡 penalties (see deferred D11).
- The network layer validates incoming `ClientAction` against the engine before applying; illegal actions get a `Rejected(reason)` event back to the client and the client's `requestAction` future resolves with a retry prompt (v1: just reject and close the connection; friendlier retry later).

## Code style

- Follow `dart format` defaults. Line length 80.
- `dart analyze --fatal-warnings` must pass for every package.
- No `dynamic`. No `any`. Use sealed classes / records where Dart supports them.
- Prefer `final` and `const` wherever possible.
- Public API is documented with `///` doc comments (one line is fine). Internal helpers are not.

## Package boundaries

- A package may not import another package's `src/`. Only `lib/<package>.dart` barrel exports.
- `mahjong_engine` exports: `tiles`, `wall`, `hand`, `claims`, `hu`, `scoring`, `action`, `seat` (via the `rules_engine.dart` barrel).
- `mahjong_session` exports: `player`, `game_session`, `events`, `view`, `hand_result` (via the `session.dart` barrel, which also re-exports `Action`, `Seat`, `Tile`, `Hand`, `Meld`, `Pair`, `HuDetector`, `Scorer`, `Wall`, `Rng`, `ClaimOptions`, `claimsFor`, `WinType`, `ScoreResult`, `WinContext` from the engine).
- `mahjong_bots` exports: `heuristic_bot` (via the `bots.dart` barrel; `Rng` is re-exported from `mahjong_engine`).
- `mahjong_net` exports: `protocol`, `host_server`, `host_connection`, `client_transport` (via the `mahjong_net.dart` barrel). Depends on `mahjong_engine` and `mahjong_session` (uses `Action`, `View`, `GameEvent`, `HandResult` types for serialization). `client_transport.dart` is an abstract class with a factory constructor that dispatches via conditional imports to `client_transport_io.dart` (TCP, `dart:io`) or `client_transport_web.dart` (WebSocket, `package:web` via `package:web/web.dart` — migrated from `dart:html` 2026-07-26; switched from the deprecated `web/helpers.dart` to `web/web.dart` in the cleanup pass, so `dart analyze` is now fully clean); a `client_transport_stub.dart` fallback throws `UnsupportedError`. `host_connection.dart` defines `abstract class HostConnection` (the common interface for inbound TCP `Socket` and `WebSocket` connections on the host side); `host_server.dart` uses it so `onConnection` emits `HostConnection` (not `Socket`) and `assignSeat` takes `HostConnection`. `HostServer.start({required int port, int? wsPort, ...})` dual-listens on TCP + WebSocket.
- `mahjong_host` exports: `hosted_game`, `local_game`, `seat_config`, `host_player_builder`, `net_client_player`, `local_human_player` (via the `mahjong_host.dart` barrel). `buildLocalPlayer(Seat, SeatConfig)` in `host_player_builder.dart` is shared by `LocalGame` and `HostedGame` to construct a `Player` from a `BotSeat`/`LocalHumanSeat` (returns `null` for `RemoteHumanSeat`). Depends on `mahjong_session`, `mahjong_bots`, `mahjong_net`.
- `mahjong_cli` is an executable package (`bin/mahjong_cli.dart`). Its barrel `lib/mahjong_cli.dart` exports `cli_player.dart` (`CliPlayer`), `cli_view.dart` (`CliView`), `cli_io.dart` (`promptAction`, `printEvent`, `LineReader`), `cli_client_session.dart` (`CliClientSession`), and `cli_host_session.dart` (`CliHostSession`). It depends on `mahjong_engine`, `mahjong_session`, `mahjong_bots` (local mode); `mahjong_net` (Block 8: client mode); `mahjong_host` (Block 9: host mode).

## Flutter / IO boundary

- `mahjong_engine` and `mahjong_session` must not import `dart:html`, `dart:io`, `package:flutter/*`, or any UI library.
- `mahjong_bots` must not import `dart:io` or Flutter (pure logic).
- `mahjong_net` is the first package allowed to import `dart:io` (for sockets) and `package:web` (for browser WebSockets, via conditional imports).
- `mahjong_cli` imports `dart:io` (stdin/stdout) and depends on `mahjong_session` + `mahjong_bots` (local mode). Block 8 added `mahjong_net` for client mode. Block 9 added `mahjong_host` for host mode. The CLI binary supports three subcommands: `[seed]` (local-only), `join` (networked client), and `host` (networked host).
- `mahjong_app` is the only package that imports Flutter. Its `lib/` contains pure Dart `GameController` classes (no Flutter import, testable with `dart test` or `flutter test`) and a `ui/` subdirectory of Flutter widgets (with widget tests under `test/widget/` run via `flutter test`). Depends on `mahjong_engine` + `mahjong_session` (direct, for test imports) + `mahjong_host` (local + host mode) + `mahjong_net` (client mode + HostServer). See `blocks.md` "Flutter app skeleton" spec for the full architecture.
- This boundary is enforced by `dart analyze` + import lint rules (add `import_lint` or a custom lint if desired; at minimum, code review enforces it).

## File naming

- `snake_case.dart` for files.
- One primary public class per file is the norm; small related types may share a file.
- Test files mirror `lib/` paths under `test/`, with `_test.dart` suffix.
- Golden files: `test/e2e/golden/<scenario_name>.json` (lowercase_snake).

## Commit / branch

- Git repo initialized on `master`.
- Commit messages: `block-1: add hu detector + golden selfdraw test` or `fix: description` style.
- `pubspec.lock` files **are** checked in — don't delete or regenerate them.
- Never commit generated golden files alongside code changes that would silently update them — regenerating goldens is a deliberate act, and the diff must be reviewed. (The `tool/regen_goldens.dart` script does not exist yet; goldens are currently hand-written.)