# TODO

## Priority 1 — Gameplay

- [x] **Multi-hand chaining (D1)** — 連莊 rotation: dealer stays on win/draw, rotates on loss. Carry 連莊台 across hands. "Play Again" continues with the next hand instead of restarting the same seed. Touches: `GameSession` (multi-hand loop), `HandResult` (already has `nextDealer`/`nextLianZhuangTai`), `GameController` + UI (Play Again flows into next hand, not a restart). CLI `mahjong_cli.dart` local mode would need a "play N hands" or "play until quit" loop.

  **Done (2026-07-26, partial):** `LocalGameController` now chains hands — `GameState.handNumber`, `GameController.continueToNextHand()`, multi-hand loop in `start()` with per-hand seed (`_seed + handNumber - 1`) + carried dealer/連莊台, `result_widget.dart` shows "Hand N". `_playAgain()` tries `continueToNextHand()` first, falls back to factory-recreate for Host/Client. Networked modes (Host/Client) still single-hand (deferred). CLI local mode multi-hand loop still TODO. Full round (四圈, D2) still deferred.

- [x] **Special-hand patterns (D3)** — add patterns one at a time, each with a golden test file:
  - [x] 對對胡 (all pungs)
  - [x] 七對 (seven pairs)
  - [x] 清一色 (one suit)
  - [x] 混一色 (one suit + honors)
  - [x] 字一色 (all honors)
  - [x] 三暗刻 (three concealed triplets)
  - [x] 四暗刻 (four concealed triplets)
  - [x] 三同刻 (three identical triplets)
  - [x] 三步高 (three step chow)
  - [x] 一色三同順 (same suit three identical chows)
  - [x] 三色三同順 (three suits same chow sequence)
  - [x] 五門齊 (all five types)
  - [x] 全求人 (fully melded)
  - [x] 半求人 (half melded)
  Touches: `HuDetector` (`HandPattern` list), `Scorer` (tai values), golden JSON files.

  **Done (2026-07-30, partial):** 10 of 14 patterns implemented in `packages/mahjong_engine/lib/hand_patterns.dart` (`HandPattern` class + `handPatterns` list). `Scorer` iterates the list and adds tai per match. 5 golden files added (`hand_allpungs_duiduihu`, `hand_allchows_pinghu`, `hand_fullflush_qingyise`, `hand_halfflush_hunyise`, `hand_allhonors_ziyise`). Remaining 4 (三同刻, 三步高, 一色三同順, 三色三同順) need cross-meld comparison; 七對 needs pair-based detection.

  **Done (verified 2026-08-27):** **all 15 patterns are implemented** in `hand_patterns.dart` — the 5 "remaining" ones (七對, 三同刻, 三步高, 一色三同順, 三色三同順) plus 半求人 are all present and scored, with 9 additional golden fixtures (`hand_seven_pairs_qidui`, `hand_samenumber_triplepungs_santongke`, `hand_consecutive_pungs_sanbugao`, `hand_onesuit_three_identical_chows_yisestongsun`, `hand_threesuits_same_chow_sansesantongsun`, etc. — 14 golden files total). The checklist items above are now checked to match the code. **D3 is fully complete** — earlier doc notes ("10 of 14") are stale.

## Priority 2 — Correctness

- [ ] **View.allMelds information leakage** — other seats' concealed kongs expose full tile data over the wire. Redact per-seat: concealed kongs should show as "kong" without tile identity to non-owners. Touches: `View` construction in `GameSession._buildView`, `protocol.dart` (`_encodeView`/`_decodeView` for the `allMelds` field).

## Priority 3 — Polish

- [x] **Bot AI chow threshold** — **Done 2026-08-27:** `HeuristicBot` now claims a chow only when both hand tiles the meld consumes are loose — isolation score ≤ 1 (at most one same-suit neighbor each, never keepers/pairs); among qualifying melds it picks the least-isolating one, otherwise passes. New `mahjong_bots/test/unit/bot_chow_test.dart` (3 tests: claims a junk-hand chow, passes on a hand it would fragment, deterministic per view). Note: the originally-envisaged pass-baseline per-tile comparison degenerated in practice (the locked-meld bonus dominates, so it claims fragmenting chows too — debug values in git history); the isolation threshold is the principled reduction and matches the item's own wording.

- [x] **Tile image assets (D6)** — **Done 2026-08-27:** tiles render as images from the samoheen/mahjong-tiles Hong Kong set (CC0) — rasterized to 1x/2x/3x PNGs in `apps/mahjong_app/assets/tiles/` by `tool/make_tile_assets.sh`; `lib/ui/tile_image.dart` (`TileImage`/`HandTile` + `Tile`→asset mapping, no default keys — duplicate kinds repeat as siblings); rewired `hand_widget.dart`, `opponent_zone_widget.dart`, `game_view.dart` (center + top bar), `claim_dialog.dart`, `kong_dialog.dart`. Widget tests locate tiles by widget predicate; new `test/tile_image_test.dart`. Specs in `view.md` §11/§13, notes in `blocks.md` § "Tile graphics".

## Priority 4 — Docs hygiene (observed 2026-08-27)

- [x] **Stale test counts everywhere** — **Fixed 2026-08-27:** `AGENTS.md` + `context/README.md` now say "215 tests passing (verified 2026-08-27)"; `context/testing.md` inventory reconciled (engine 122, session 17, bots 7, net 10, host 16, CLI 27 = 215 packages + 16 app = **231 total**; 14 golden fixtures listed; per-file table corrected).
- [x] **`context/blocks.md` + `decisions.md` D3 entries stale** — **Fixed 2026-08-27:** blocks.md Block 1 out-of-scope note states all 15 patterns done; decisions.md status header, locked decision L9, and deferred D3 all updated (5 formerly-"remaining" patterns confirmed implemented with golden files). Change-log entry appended.
- [x] **`context/testing.md` golden-file list outdated** — **Fixed 2026-08-27:** all 14 fixtures now listed (added 七對, 三同刻, 三步高, 一色三同順, 三色三同順).
- [x] **Stray untracked `package-lock.json` at repo root** — empty (`packages: {}`), created by a stray `npm install`. **Resolved 2026-08-27:** added `package-lock.json` + `node_modules/` to `.gitignore` ("Node" section); file no longer shows as untracked.
- [x] **README.md status table per-package test counts stale** — **Fixed 2026-08-27:** table now reflects actual per-package counts (engine 122, session 17, bots 7, net 10, host 16, CLI 27, app 16; 215 + 16 = 231 total); removed the duplicate `decisions.md` doc-list line.

## Priority 5 — Environment notes (observed 2026-08-27, this machine)

- [x] **`tool/check.sh` broken on a read-only Flutter SDK** — **Resolved 2026-08-27:** all three known read-only-SDK failure modes are now handled automatically inside `check.sh` (see the resilience entry below): (1) the wrapper `update_engine_version.sh` writes, (2) the flutter_tools cache lockfile (`FLUTTER_ALREADY_LOCKED=true`), and (3) the **periodic version check** writing `bin/cache/flutter_version_check.stamp` — which hard-crashes `flutter analyze/test` when it fires and was only discovered later on 2026-08-27 (`--no-version-check` added to the snapshot invocations in commit `094fb1c`). Kept below as reference for *manual* `flutter_tools.snapshot` invocations on this machine:

  Manual invocation recipe (add `--no-version-check` to any snapshot call):
  ```bash
  export W=/home/pierre/Documents/prog/mahjong
  export DART=/home/pierre/Documents/SDKs/Flutter/flutter/bin/cache/dart-sdk/bin/dart
  export TOOL=HOME=$W/.dart_home TMPDIR=$W/.dart_home FLUTTER_ALREADY_LOCKED=true \
         PATH=/home/pierre/Documents/SDKs/Flutter/flutter/bin/cache/dart-sdk/bin:/usr/bin:/bin
  # packages:
  (cd packages/mahjong_engine && env $TOOL $DART analyze && env $TOOL $DART test)
  # app (flutter_tools.snapshot called directly with real dart):
  (cd apps/mahjong_app && env $TOOL $DART --packages=/home/pierre/Documents/SDKs/Flutter/flutter/packages/flutter_tools/.dart_tool/package_config.json \
      /home/pierre/Documents/SDKs/Flutter/flutter/bin/cache/flutter_tools.snapshot --suppress-analytics --no-version-check analyze)
  (cd apps/mahjong_app && env $TOOL $DART --packages=/home/pierre/Documents/SDKs/Flutter/flutter/packages/flutter_tools/.dart_tool/package_config.json \
      /home/pierre/Documents/SDKs/Flutter/flutter/bin/cache/flutter_tools.snapshot --suppress-analytics --no-version-check test)
  ```
  Also note: CLI subprocess e2e tests (`cli_piped_test`, `cli_smoke_test`, `cli_host_*`) spawn `'dart'` from `PATH`; with the wrapper first on PATH they fail (exit 1 from the stamp write). The real dart-sdk `bin` must precede the flutter wrapper on `PATH` for those tests.
- [x] **Fix `tool/check.sh` resilience (optional)** — **Done 2026-08-27:** `check.sh` now (1) prefers the dart-sdk binary bundled in the Flutter SDK over the `bin/dart` wrapper, (2) exports `FLUTTER_ALREADY_LOCKED=true`, (3) redirects `HOME`/`TMPDIR` to a self-cleaning scratch dir inside the workspace when `$HOME` is read-only, pinning `PUB_CACHE` to the real user cache (avoids the stale-`package_config.json` pitfall below), (4) prepends the real dart-sdk `bin` to `PATH` so CLI subprocess e2e tests get a working `dart`, and (5) invokes `flutter_tools.snapshot` directly for app analyze/test (falls back to plain `flutter` on standard installs), and (6) passes `--no-version-check` on those calls so the periodic version-check stamp write (`flutter_version_check.stamp`, discovered later the same day) cannot crash the run. Verified end-to-end: **exit 0, all 7 packages pass, 231 tests green, no leftover scratch dirs**.
- [x] **`flutter run -d chrome` fails on this machine (diagnosed 2026-08-27)** — not caused by the docs commit (`4a0eefd` touched no code). Two independent environment causes:
  1. **Chrome is not installed** — no `google-chrome`/`chromium` binary on PATH, so `-d chrome` fails with "No supported devices found". Only the `linux` desktop device exists. Install Chrome/Chromium, or use `flutter run -d linux`, or `flutter build web` + serve `build/web/`.
  2. **Read-only SDK + read-only HOME break the wrapper** — the `flutter`/`dart` wrappers die on the engine-stamp write, and `flutter_tools` needs a writable HOME for its config. Working recipe (verified: `flutter build web` produces a fresh `build/web/main.dart.js`):
     ```bash
     export W=~/Documents/prog/mahjong SDK=/home/pierre/Documents/SDKs/Flutter/flutter
     mkdir -p $W/.flutter_home $W/.dart_home
     cd $W/apps/mahjong_app
     env FLUTTER_ALREADY_LOCKED=true HOME=$W/.flutter_home PUB_CACHE=$HOME/.pub-cache \
         TMPDIR=$W/.dart_home PATH=$SDK/bin/cache/dart-sdk/bin:/usr/bin:/bin \
       $SDK/bin/cache/dart-sdk/bin/dart pub get
     env FLUTTER_ALREADY_LOCKED=true HOME=$W/.flutter_home PUB_CACHE=$HOME/.pub-cache \
         TMPDIR=$W/.dart_home \
       $SDK/bin/cache/dart-sdk/bin/dart --packages=$SDK/packages/flutter_tools/.dart_tool/package_config.json \
       $SDK/bin/cache/flutter_tools.snapshot --suppress-analytics run -d linux   # or build web
     rm -rf $W/.flutter_home $W/.dart_home
     ```
     **Pitfall:** if `pub get` runs with a `HOME` override but *without* `PUB_CACHE=$HOME/.pub-cache`, the app's `.dart_tool/package_config.json` gets rewritten to point at `.dart_home/.pub-cache/...` (inside the scratch HOME). Every later build then fails with `Error reading '.../vector_math_64.dart': No such file or directory`. Fix: re-run `pub get` with `PUB_CACHE` pointing at the real cache. `PUB_CACHE` must also be set explicitly because a custom `HOME` moves the default cache location.

## Priority 6 — Observations from the 2026-09-02 overnight refactor run (TODO candidates)

Recorded by the overnight behavior-preserving refactor run (commits `8ed8011`..`a20de85`, 247 packages + 47 app = 294 tests green at HEAD). Observations only — nothing was changed for these:

- [ ] **Flaky CLI host subprocess test** — `test/e2e/cli_host_test.dart` ("host with 1 human") failed once during the night's full check with `SocketException: Write failed (OS Error: Broken pipe, errno = 32), port = 0`; passed on immediate re-run and in the next full `check.sh`. Subprocess timing race under load. Candidate fix: retry tolerance in the test or a deterministic host-ready handshake (e.g. wait for the printed port line instead of a fixed delay).
- [ ] **`_decodeMeld` added-kong round-trip is lossy (now test-documented)** — `Meld` stores only `concealed`, so an 加槓 decodes as a melded kong (大明槓). The protocol round-trip test asserts this explicitly as lossy. Adding a `variant` field to `Meld` (engine change + wire-format addition) would make the round-trip lossless and retire the long-standing `_decodeMeld` note in `decisions.md` § "Known limitations".
- [ ] **Value-equality coverage continues** — `GameState` (`apps/mahjong_app/lib/game_controller.dart`) and `LineReader` (`packages/mahjong_cli/lib/line_reader.dart`) still lack `==`; with the new `GameEvent`/`View` equality, a deep `GameState ==` could simplify controller-test assertions the same way.
- [ ] **`dart format` CI guard** — several engine files had pre-existing format drift (normalized during the 2026-09-02 run). Candidate: add `dart format --set-exit-if-changed --output=none` to `tool/check.sh` (or CI) to keep the tree format-clean.
- [ ] **`session.dart` barrel narrowing could continue** — after dropping `Wall`/`Rng` (commit `488b7c8`), the barrel still re-exports `hand_result.dart`/`events.dart` engine-side breadth; check whether any consumer actually needs each re-export before trimming further.
- [ ] **Commit-message convention divergence** — the 2026-09-02 overnight run used `refactor:`/`test:` prefixes per its task brief; `AGENTS.md` documents `block-N:`/`fix:`. Either amend `AGENTS.md` to bless `refactor:`/`test:`/`docs:` for non-feature work, or leave feature-only `block-N:` in place — pick one so future agents don't have to guess.