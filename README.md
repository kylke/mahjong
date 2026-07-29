# Taiwanese Mahjong (台灣麻將)

A Flutter game for Android + iOS + web, playable against bots and/or with other humans over LAN. Built on a pure Dart rules engine with no Flutter/IO/network deps. (Web — Local mode works in a browser; Join mode works on web too: WebSocket client transport + host dual-listen (TCP + WebSocket) so browser clients can join desktop/mobile hosts; Host mode can't run in a browser and is disabled via a `kIsWeb` guard; see [`context/decisions.md`](./context/decisions.md) § "Web browser support build history".)

## Status

| Block | Package | Description | Status |
|---|---|---|---|
| 1 | `mahjong_engine` | Tiles, wall, hand, claims, hu detector, scorer | Done — 112 tests |
| 2 | `mahjong_session` | Game session (turn loop, claims, 連莊, 流局) | Done — 17 tests |
| 3 | `mahjong_bots` | Heuristic bot players (deterministic) | Done — 5 tests |
| 6 | `mahjong_cli` | Console app (1 human + 3 bots) | Done — 2 tests |
| 4 | `mahjong_net` | TCP networking transport | Done — 10 tests |
| 5 | `mahjong_host` | Host assembly (bots + local human + net humans) | Done — 9 tests |
| — | `mahjong_host` | `LocalGame` split (web compat — local-only, no `dart:io`) | Done — 4 tests |
| 7 | `mahjong_net` | LAN transport fixes (0.0.0.0 bind) | Done — 0 tests (mDNS removed) |
| 8 | `mahjong_cli` | CLI client mode (connect to host) | Done — 10 tests |
| 9 | `mahjong_cli` | CLI host mode (host networked game) | Done — 2 tests |
| — | `mahjong_cli` | Deterministic CLI subprocess smoke tests (local + host/client, full input vocabulary, determinism, result invariants) | Done — 12 tests |
| — | `mahjong_net` | Disconnect handling (onDisconnect, removeSeat) | Done — 5 tests |
| — | `mahjong_session` | Disconnect handling (replacePlayer, onPlayerError) | Done — 5 tests |
| — | `mahjong_host` | Disconnect handling (bot substitution) | Done — 3 tests |
| — | `mahjong_cli` | Disconnect handling (friendly host-disconnect) | Done — 1 test |
| — | `apps/mahjong_app` | Flutter app skeleton (spec in `blocks.md`, build history in `decisions.md`) | Done — all 9 steps complete |

**199 tests passing**, `dart analyze` clean across all packages.

## Quick start

```bash
# Install dependencies
for pkg in packages/*/; do (cd "$pkg" && dart pub get); done
(cd apps/mahjong_app && flutter pub get)

# Run all tests + analyze
./tool/check.sh

# Play the CLI locally (you are East, vs 3 bots)
cd packages/mahjong_cli
dart run bin/mahjong_cli.dart 42

# Host a networked game (1 host + 1 remote human, 2 bots)
# On machine A:
dart run bin/mahjong_cli.dart host --humans 2 --seed 42

# On machine B (same LAN, use the IP/port printed by the host):
dart run bin/mahjong_cli.dart join --host 192.168.1.50 --port 54321

# Host with 4 humans (no bots):
dart run bin/mahjong_cli.dart host --humans 4

# Play the web app (Local + Join modes work in a browser)
cd apps/mahjong_app
flutter run -d chrome

# Or build a static web bundle:
flutter build web
# Output: build/web/ — serve with any static file server
```

## Documentation

All design docs are in [`context/`](./context/):

- [`README.md`](./context/README.md) — Project overview and locked decisions
- [`mahjong_rules.md`](./context/mahjong_rules.md) — Canonical game rules (bilingual EN + 繁中)
- [`architecture.md`](./context/architecture.md) — Layered design, package layout, dependency graph
- [`blocks.md`](./context/blocks.md) — Specs for each build block
- [`conventions.md`](./context/conventions.md) — Naming, RNG/determinism, action vocabulary, code style
- [`testing.md`](./context/testing.md) — Test strategy, golden replay, test inventory
- [`decisions.md`](./context/decisions.md) — Locked decisions, open questions, deferred items
- [`decisions.md`](./context/decisions.md) — Locked decisions, open questions, deferred items, change log, app skeleton build history
- [`view.md`](./context/view.md) — Visual layout spec for the game screen (4-quadrant table, landscape)

**AI agents**: read [`AGENTS.md`](./AGENTS.md) before writing any code.

## Architecture

```
┌───────────────────────────────────┐
│  Flutter UI (later)               │
├───────────────────────────────────┤
│  Block 5: HostedGame assembly     │
├───────────────────────────────────┤
│  Block 4+7: Networking (net)      │
├───────────────────────────────────┤
│  Block 3: Bot Players             │
├───────────────────────────────────┤
│  Block 2: Game Session            │
├───────────────────────────────────┤
│  Block 1: Rules Engine (pure Dart)│
└───────────────────────────────────┘
```

The engine (Block 1) is pure Dart with zero IO/Flutter/network deps. Everything above consumes it. This purity is what makes every block independently testable.