# TODO

## Priority 1 — Gameplay

- [x] **Multi-hand chaining (D1)** — 連莊 rotation: dealer stays on win/draw, rotates on loss. Carry 連莊台 across hands. "Play Again" continues with the next hand instead of restarting the same seed. Touches: `GameSession` (multi-hand loop), `HandResult` (already has `nextDealer`/`nextLianZhuangTai`), `GameController` + UI (Play Again flows into next hand, not a restart). CLI `mahjong_cli.dart` local mode would need a "play N hands" or "play until quit" loop.

  **Done (2026-07-26, partial):** `LocalGameController` now chains hands — `GameState.handNumber`, `GameController.continueToNextHand()`, multi-hand loop in `start()` with per-hand seed (`_seed + handNumber - 1`) + carried dealer/連莊台, `result_widget.dart` shows "Hand N". `_playAgain()` tries `continueToNextHand()` first, falls back to factory-recreate for Host/Client. Networked modes (Host/Client) still single-hand (deferred). CLI local mode multi-hand loop still TODO. Full round (四圈, D2) still deferred.

- [~] **Special-hand patterns (D3)** — add patterns one at a time, each with a golden test file:
  - [x] 對對胡 (all pungs)
  - [ ] 七對 (seven pairs)
  - [x] 清一色 (one suit)
  - [x] 混一色 (one suit + honors)
  - [x] 字一色 (all honors)
  - [x] 三暗刻 (three concealed triplets)
  - [x] 四暗刻 (four concealed triplets)
  - [ ] 三同刻 (three identical triplets)
  - [ ] 三步高 (three step chow)
  - [ ] 一色三同順 (same suit three identical chows)
  - [ ] 三色三同順 (three suits same chow sequence)
  - [x] 五門齊 (all five types)
  - [x] 全求人 (fully melded)
  - [x] 半求人 (half melded)
  Touches: `HuDetector` (`HandPattern` list), `Scorer` (tai values), golden JSON files.

  **Done (2026-07-30, partial):** 10 of 14 patterns implemented in `packages/mahjong_engine/lib/hand_patterns.dart` (`HandPattern` class + `handPatterns` list). `Scorer` iterates the list and adds tai per match. 5 golden files added (`hand_allpungs_duiduihu`, `hand_allchows_pinghu`, `hand_fullflush_qingyise`, `hand_halfflush_hunyise`, `hand_allhonors_ziyise`). Remaining 4 (三同刻, 三步高, 一色三同順, 三色三同順) need cross-meld comparison; 七對 needs pair-based detection.

## Priority 2 — Correctness

- [ ] **View.allMelds information leakage** — other seats' concealed kongs expose full tile data over the wire. Redact per-seat: concealed kongs should show as "kong" without tile identity to non-owners. Touches: `View` construction in `GameSession._buildView`, `protocol.dart` (`_encodeView`/`_decodeView` for the `allMelds` field).

## Priority 3 — Polish

- [ ] **Bot AI chow threshold** — bots always take any available chow without comparing against a Pass baseline. Add a simple isolation-score threshold so bots only chow when it improves their hand. Touches: `HeuristicBot` chow decision logic.

- [ ] **Tile image assets (D6)** — replace text labels (`Tile.shortName`) with tile images. Touches: `hand_widget.dart`, `discard_piles_widget.dart`, `opponent_zone_widget.dart`, `game_view.dart` center tile. Needs asset files (PNG/SVG) for all 34+8 tile types.