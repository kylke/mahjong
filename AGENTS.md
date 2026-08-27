# AGENTS.md — Guide for AI agents working on this codebase

## Start here

Read these files **in this order** before writing any code:

1. **`context/README.md`** — Project overview and locked decisions
2. **`context/mahjong_rules.md`** — Canonical game rules (bilingual EN + 繁中). If code and rules disagree, rules win.
3. **`context/architecture.md`** — Layered design, package layout, dependency graph, the `Player` seam
4. **`context/blocks.md`** — Responsibilities + key design decisions per block (full API surface lives in the code; layout in `architecture.md`, widget specs in `view.md`, tests in `testing.md`). Blocks 1-9 are **done**. The Flutter app skeleton is **done** (see the "Flutter app skeleton" section).
5. **`context/conventions.md`** — Naming, action vocabulary, RNG/determinism, package boundaries, code style
6. **`context/testing.md`** — Test strategy, golden replay, test inventory, CI commands
7. **`context/decisions.md`** — Locked decisions, open questions, deferred items, change log
8. **`context/view.md`** — Visual layout spec for the game screen (read before working on UI widgets)

## Current state

**Done (Blocks 1, 2, 3, 4, 5, 6, 7, 8, 9):** Rules engine, game session, heuristic bots, CLI, networking transport, host assembly, LAN transport fixes, CLI client mode, CLI host mode, disconnect handling (client→bot substitution, host→friendly message). All 15 special-hand patterns implemented (D3 complete — see `TODO.md`). 215 tests passing across 7 packages (verified 2026-08-27). `dart analyze` fully clean (0 issues, 0 infos across all packages).

**Done:** Flutter app skeleton — `apps/mahjong_app/` (all 9 steps complete: `GameController` seam + 3 controllers + Flutter scaffolding + mode selection screen + full game screen widgets + result screen).

The `apps/mahjong_app/` package is a Flutter app (Android + iOS + web) with the complete pure-Dart `GameController` layer (Phase A) and Flutter UI (Phase B — both done). Its full spec is in `blocks.md` ("Flutter app skeleton" section). The step-by-step execution history (commit hashes per step, post-skeleton changes) is in `context/decisions.md` § "Flutter app skeleton build history". The web browser support history is in `context/decisions.md` § "Web browser support build history". The architecture uses a `GameController` abstract seam (pure Dart, no Flutter import) with 3 implementations: `LocalGameController` (vs bots), `HostGameController` (host networked), `ClientGameController` (join remote). The UI is a thin Flutter shell rendering `GameState` from a stream + calling `submitAction` on button taps. Minimal text-based rendering first (no tile assets, no animations). Settings (language EN/繁中, theme light/dark/system, bot speed, action timeout) via `AppSettings` (`lib/settings.dart`) + `lib/ui/settings_view.dart` — added 2026-08-22; all UI labels are now localized. Multi-platform: Android + iOS + web (web — Local mode works in a browser; Join mode works on web too: `ClientTransport` uses conditional imports in `mahjong_net` — TCP on io, WebSocket via `package:web/web.dart` on web (migrated from `dart:html` 2026-07-26), and `HostServer` dual-listens on TCP + WebSocket via the `HostConnection` abstraction + `wsPort` parameter so browser clients can join desktop/mobile hosts; Host mode is disabled in the UI via a `kIsWeb` guard since browsers can't listen for inbound TCP/WS).

## Setup

```bash
# Install dependencies for all packages
for pkg in packages/*/; do (cd "$pkg" && dart pub get); done
(cd apps/mahjong_app && flutter pub get)
```

## Running tests

```bash
# Full check (analyze + test all packages) — run this before committing
./tool/check.sh

# Single package
cd packages/mahjong_engine && dart test
cd packages/mahjong_session && dart test
cd packages/mahjong_bots && dart test
cd packages/mahjong_cli && dart test
cd packages/mahjong_net && dart test
cd packages/mahjong_host && dart test
cd apps/mahjong_app && flutter test   # app package (controller + widget tests)

# Unit tests only (fast)
cd packages/mahjong_engine && dart test test/unit/

# E2E tests only
cd packages/mahjong_engine && dart test test/e2e/
```

> **Read-only SDK/HOME machines:** `./tool/check.sh` auto-detects that layout and switches to a resilient path (real dart-sdk binary, `FLUTTER_ALREADY_LOCKED=true`, scratch `HOME`/`TMPDIR` with pinned `PUB_CACHE`, direct `flutter_tools.snapshot` calls) — no manual env setup needed. See `context/testing.md` § "CI command" and `TODO.md` "Priority 5". The per-package commands above still assume a working `dart`/`flutter` on `PATH`.

## Playing the CLI

```bash
cd packages/mahjong_cli
dart run bin/mahjong_cli.dart          # default seed 42, local mode (1 human + 3 bots)
dart run bin/mahjong_cli.dart 999      # different deal, local mode

# Networked client mode (Block 8, implemented):
dart run bin/mahjong_cli.dart join --host 192.168.1.50 --port 54321
# --host and --port are required

# Networked host mode (Block 9, implemented):
dart run bin/mahjong_cli.dart host --humans 2 [--seed 42] [--port 0]
# Prints TCP port (CLI/desktop/mobile) + WebSocket port (browser clients)
```

Local mode: you are East (莊家/dealer), playing against 3 heuristic bots. Type a number to discard that tile, `h` for hu, `k` for kong (own turn only), `p` for pung, `g` for kong (claim window), `c0`/`c1`/etc for chow (indexed by available meld), `s` to skip a claim.

Host mode: you host a game with 1–4 humans (rest filled by bots). Other players connect via `join` from their machines on the same LAN. You are always East (dealer).

Client mode: connect to a host on your LAN. Requires `--host <IP>` and `--port <P>`.

## Playing the web app

```bash
cd apps/mahjong_app
flutter run -d chrome
```

This launches the app in a browser. Three modes are available:
- **Play vs Bots**: works on web (no networking).
- **Join Game**: works on web — connects to a host via WebSocket. The host must be a desktop/mobile app running with WebSocket support (the host's `HostServer` dual-listens on TCP + WebSocket).
- **Host Game**: disabled on web (browsers can't listen for inbound connections). Use the mobile or desktop app to host.

To build a static web bundle:
```bash
cd apps/mahjong_app
flutter build web
# Output: build/web/  (serve with any static file server, e.g. `python3 -m http.server -d build/web`)
```

## Key conventions

- **Pure engine**: `mahjong_engine` and `mahjong_session` have zero IO/Flutter/network deps. Never import `dart:io`, `dart:html`, or `package:flutter/*` in these packages.
- **No mocks of internals**: Tests use real engine + real session with `ScriptedPlayer`/`_FirstTileDiscarder`/`_WinSeeker` test doubles that implement the real `Player` interface.
- **Determinism**: All randomness goes through seeded `Rng`. Tests never use `DateTime.now()` or unseeded `Random()`.
- **Action vocabulary**: `Action` is a sealed class defined in `mahjong_engine`. Do not define parallel action types in other packages.
- **Barrel exports**: Import via `package:mahjong_engine/rules_engine.dart` or `package:mahjong_session/session.dart`, not via individual `src/` files.
- **Code style**: `dart format` defaults, line length 80. `dart analyze --fatal-warnings` must pass. No `dynamic`. Prefer `final`/`const`.
- **Comments**: Do not add comments unless explicitly asked.

## Before committing

1. **Run `ocr review`** — before any commit, run the [OpenCodeReview](https://github.com/alibaba/open-code-review) CLI against your workspace diff (staged + unstaged + untracked changes):

   ```bash
   ocr review --audience agent
   ```

   - `--audience agent` produces a summary-only report (no progress lines) suitable for automated follow-up. Use `--audience human` when reviewing interactively.
   - Reviews the current workspace diff by default (staged + unstaged + untracked). Use `--from <base> --to <branch>` to review a branch range, or `--commit <hash>` for a single commit.
   - Built-in review rules are used (no project-specific ruleset yet).
   - **Fix findings that make sense.** Document findings deliberately not fixed in [`context/review_not_applied.md`](./context/review_not_applied.md) with reasons — add a dated section per review run (see the file's header for the format).
2. Run `./tool/check.sh` — must pass with zero warnings.
3. **Run the context-keeper agent** — invoke the `context-keeper` subagent (`.opencode/agent/context-keeper.md`) to sync `context/` docs and `AGENTS.md` with the changes you just made. Give it the task summary + intended commit message. Apply its doc edits, then re-run `./tool/check.sh` if it touched any files. Skip for purely cosmetic changes that alter no semantic state.
4. Commit message style: `block-N: description` or `fix: description`.
5. Never commit secrets, credentials, or `.env` files.
6. `pubspec.lock` files **are** checked in — don't delete or regenerate them.