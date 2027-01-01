# Project Overview / 專案概述

## What we're building

A **Taiwanese Mahjong** game for **Android + web**, playable against bots and/or with other humans over **LAN**. First milestone is the **core mechanics** only (no graphics); UI comes later. The codebase must be structured from day one to scale toward the full game.

台灣麻將遊戲，支援 Android 與網頁，可對機器人或在區域網路與真人對玩。第一階段只做核心機制（無圖形），日後再加 UI。程式碼結構自始即預留擴展空間。

## Key decisions (locked in)

| Area | Decision |
|---|---|
| Platform | **Flutter** (single Dart codebase → Android + web; iOS not supported) |
| Core engine | **Pure shared logic library** in Dart; no Flutter / no IO / no network deps |
| LAN architecture | **Host-authoritative** — one device hosts (rules + bots), others are thin clients |
| Bots (v1) | **Simple heuristic bots** (rule-based, deterministic with seed) |
| Testing strategy | **Golden / recorded games** — replay deterministic action streams as e2e fixtures |
| v1 scope | **Single hand (一局)** only; special hands beyond standard 5-melds+pair are deferred |
| Tai cap | **10 台** (per `mahjong_rules.md`) |
| 連莊 | Engine/bookkeeping supported; `LocalGameController` chains hands (Local mode), full round + networked-mode chaining still a later milestone |
| Language for rules doc | Bilingual EN + 繁中 (see `mahjong_rules.md`) |

## Source of truth

- **Rules**: [`mahjong_rules.md`](./mahjong_rules.md) — canonical game rules. If code and doc disagree, the doc wins (until explicitly amended).
- **Architecture**: [`architecture.md`](./architecture.md) — system layout, package boundaries, block plan.
- **Blocks / milestones**: [`blocks.md`](./blocks.md) — responsibilities + key design decisions per e2e-testable block (full API surface in the code; layout in `architecture.md`, widget specs in `view.md`, tests in `testing.md`).
- **Testing strategy**: [`testing.md`](./testing.md) — golden-replay approach, fixtures, CI commands.
- **Conventions**: [`conventions.md`](./conventions.md) — naming, RNG/determinism, action vocabulary, code style.
- **Review findings not applied**: [`review_not_applied.md`](./review_not_applied.md) — code review findings deliberately not fixed, with reasons.
- **Decisions log**: [`decisions.md`](./decisions.md) — locked choices, open questions, deferred items, change log, and Flutter app skeleton build history (commit hashes per step).
- **Visual spec**: [`view.md`](./view.md) — visual layout, information density, and interaction patterns for the game screen (4-quadrant table layout, landscape, image tiles via `TileImage` — sizes + asset source in §11).

## Non-goals (v1)

- No graphics / no animations / no tile assets. (*Tile images since
  2026-08-27 — see [`view.md`](./view.md) §11; no asset-based animations —
  the table-river settle motion ([`view.md`](./view.md) §6) is the one
  Flutter-native exception.)*
- No full match (四圈) — single hand only.
- No special-hand scoring beyond standard 5-melds+pair (slots reserved in scorer).
- No internet play — LAN only.
- No ranking, accounts, or persistence.
- No late-join — all seats must be present before the hand starts.

## How to use these docs

When working on a block:
1. Read [`blocks.md`](./blocks.md) § for that block.
2. Check [`architecture.md`](./architecture.md) for where it fits.
3. Follow [`conventions.md`](./conventions.md) for naming/determinism.
4. Write the e2e test described in [`testing.md`](./testing.md) **before** fleshing out the implementation.
5. If a rule is ambiguous, consult [`mahjong_rules.md`](./mahjong_rules.md); if still unclear, log it in [`decisions.md`](./decisions.md) under "Open questions".
6. Before committing: run `ocr review` (OpenCodeReview CLI) on your workspace diff, fix findings that make sense, document findings deliberately not fixed in [`review_not_applied.md`](./review_not_applied.md) with reasons.

## Setup

```bash
# Install dependencies for all packages
for pkg in packages/*/; do (cd "$pkg" && dart pub get); done
(cd apps/mahjong_app && flutter pub get)

# Run all tests + analyze (auto-adapts to read-only SDK/HOME machines —
# see context/testing.md § "CI command")
./tool/check.sh
```

## Current status

Blocks 1, 2, 3, 4, 5, 6, 7, 8, 9 are done (rules engine, game session, bots, CLI, networking transport, host assembly, LAN transport fixes, CLI client mode, CLI host mode — 247 tests passing across the 6 dart packages, +72 in `apps/mahjong_app` = 319 total, verified 2027-01-01). All 15 special-hand patterns are implemented (D3 complete — see `TODO.md`). Disconnect handling is done (client→bot substitution, host→friendly message). The Flutter app skeleton is done — `apps/mahjong_app/` all 9 steps complete, spec in [`blocks.md`](./blocks.md) ("Flutter app skeleton" section), build history in [`decisions.md`](./decisions.md) § "Flutter app skeleton build history". Tile graphics are done (2026-08-27) — tiles render as images from the samoheen/mahjong-tiles Hong Kong set (CC0), see [`view.md`](./view.md) §11 and [`blocks.md`](./blocks.md) § "Tile graphics". See [`decisions.md`](./decisions.md) § "Current status" for details.