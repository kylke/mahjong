# Visual Specification / 視覺規格

> Describes the visual layout, information density, and interaction patterns for
> the Flutter app's game screen. This is the spec for the **next UI iteration**
> (4-zone table layout). The current skeleton uses a simpler vertical layout
> (noted in `blocks.md` § "Flutter app skeleton" → "Out of scope for the
> skeleton"); this document supersedes it for future UI work.

## 1. Overview

The game screen is a **landscape-only** 4-zone table layout mirroring a real
mahjong table, viewed from the South player's (your) perspective. Tiles are
rendered as **images** (since 2026-08-27): face artwork from the
samoheen/mahjong-tiles Hong Kong set (CC0) rasterized to 1x/2x/3x PNGs by
`tool/make_tile_assets.sh` into `apps/mahjong_app/assets/tiles/`, layered on
an ivory tile body drawn by the `TileImage` widget
(`apps/mahjong_app/lib/ui/tile_image.dart`). Tiles are 5:7 (height =
width × 1.4); see §11 for the per-context sizes. `Tile.shortName` text labels
remain in the event log and CLI only.

### Design principles

- **Spatial fidelity**: each player occupies a zone, discards face the center
  — just like a real table.
- **Active player is obvious**: the current player's zone is highlighted,
  others are dimmed.
- **Minimal text, maximum clarity**: tiles are images (artwork is
  self-identifying); remaining text labels are short — bilingual seat names
  (`西 (West)`), suit group labels (萬/筒/條/字), contextual action buttons.
- **No asset-based animations** in v1 (exceptions, all Flutter-native: the
  active-player border highlight transition, the timer countdown, and the
  ~250 ms table-river settle motion (the newest discard shrinks from big to
  small on its own cell — size + position glide, no travel, no tilt change)
  — added 2026-08-27, see §6).

## 2. Screen layout (landscape)

The game screen is an `AppScreen` scaffold: a Material **AppBar** showing the
current phase label (e.g. "Your turn", "Waiting…") with a back button, above
the layout below:

```
┌─────────────────────────────────────────────────────────────────┐
│ (AppBar: ◀ back │ current phase label, e.g. "Your turn")        │
├─────────────────────────────────────────────────────────────────┤
│  TOP BAR: ▶ 東 (East) turn │ Wall: 62 │ Last: 西 ▣ │ ⏱ 58s      │
│  (optional status-message line, if statusMessage != null)       │
├─────────────────────────────────────────────────────────────────┤
│                      西 (West) — across                         │
│  Melds: (s4 s5 s6)                                              │
├──────────┬──────────────────────────────────────┬───────────────┤
│          │                                      │               │
│ 南 (South)│   ▣ ▢        ┌─────┐                 │  北 (North)   │
│          │  ▢ ▢ ▢  ▢    │  W  │ newest discard: │               │
│ Melds:   │   ▢  ▢       └─────┘ big, on its     │  Melds:       │
│ (中中中)  │              scatter cell (tilted)   │  (W W W)      │
│          │     (every tile lands on a cell)     │               │
├──────────┴──────────────────────────────────────┴───────────────┤
│  東 (East) — you                                                │
│  Melds (p5 p5 p5) (s4 s5 s6)      花: [f春] [s蘭]               │
│  [m1][m2][m3][m5][p1][p4][p8][p9][s1][s8][s9][S][W] ▸[s8*]      │
│        (single hand line; drawn tile detached at right end)     │
│                                        [Hu] [Kong]              │
├─────────────────────────────────────────────────────────────────┤
│  ▼ Event log (tap to expand)                                    │
└─────────────────────────────────────────────────────────────────┘
```

Zone placement is **relative to your seat**: bottom = you, left = the player
who plays after you (`seat.next`), top = the seat across (`seat.next.next`),
right = the player before you (`seat.previous`). The diagram shows the
default local/host game where you are 東 (East); a client seated elsewhere
sees their own seat at the bottom with the labels rotated (see §3).

### Zone proportions (landscape)

| Zone | Height | Width | Notes |
|---|---|---|---|
| App bar | Material AppBar height (~56px) | 100% | Phase label + back button (`AppScreen`) |
| Top bar | Intrinsic (~28px) | 100% | Compact single line; fixed, always visible |
| Status message | One text line | 100% | Only when `statusMessage != null` |
| Across zone (top) | Fixed 80px | 100% | Full width — melds on the left (discards live on the center river) |
| Middle row | Flex 38 | 100% | 3 columns of the row width: left ~18%, center ~64%, right ~18% |
| South zone (you) | Flex 30 | 100% | Full width — hand + melds + flowers + actions |
| Event log toggle | ~26px collapsed; expands by a 100px log | 100% | Collapsed bar; expands downward |

The middle and south rows split the space left after the fixed-height rows
**38 : 30** (~56% / ~44% of it).

## 3. Quadrant placement

The screen is divided into 4 zones matching a real mahjong table viewed from
YOUR seat — placement is relative, not compass-fixed:

```
    ┌───────────────────────────────┐
    │       西 (West) — across      │  full width
    ├────────┬──────────────┬───────┤
    │南(South)│  table river │北(North)│  side columns
    │        │  (discards)  │       │
    ├────────┴──────────────┴───────┤
    │      東 (East) — you          │  full width
    └───────────────────────────────┘
```
(local/host default — you are 東 (East))

Turn order is **counter-clockwise**: 東 (East) → 南 (South) → 西 (West) →
北 (North) → 東 (East). The player to your LEFT plays after you; the player
across plays two turns after you; the player to your RIGHT played before
you. In the default local game (you are 東): 南 (South) is to your left,
西 (West) is across, 北 (North) is to your right — exactly like sitting at
the East side of a real table. A client seated elsewhere sees their own seat
at the bottom with the same relative arrangement.

The center area (between the two side columns) holds the **table river** —
all discarded tiles. Claims are surfaced as a popup anchored just
below the newest discard (§8), not as in-center indicators. This gives the
top and bottom zones
maximum horizontal space for their hands and melds, while the side columns
are compact.

### Seat labels

All seat labels are **bilingual Chinese + English**. Positions assume the
default local/host game (you are 東 (East)); a client seated elsewhere gets
the same layout rotated per the relative rule above:

| Seat | Label | Wind | Position on screen (you = 東) |
|---|---|---|---|
| `Seat.east` | `東 (East)` | East wind | Bottom zone (you) |
| `Seat.south` | `南 (South)` | South wind | Left side column (plays after you) |
| `Seat.west` | `西 (West)` | West wind | Top zone — across |
| `Seat.north` | `北 (North)` | North wind | Right side column (plays before you) |

> **Localization (2026-08-22):** All UI labels (seat labels, phase labels,
> action hints, event-log toggle, result-screen buttons, settings screen) are
> now localized via `AppSettings` (`apps/mahjong_app/lib/settings.dart`). The
> `AppLanguage` enum (en / zh) selects English-only or Chinese-only labels at
> runtime; the bilingual `東 (East)` form above is the English-locale rendering.
> See `blocks.md` § "Flutter app skeleton" → settings for details.

The first hand's dealer (莊家) is always 東 (East); the dealer then follows
the rotation in `HandResult.nextDealer` (連莊 keeps the same dealer). A
dealer marker (小 chip icon or `莊` label) appears next to the current
dealer's seat label.

## 4. Per-zone content

Examples assume the default local game where you are 東 (East); every seat's
zone renders identically (positions are relative — see §3).

### Across seat (top, full width)

| Element | Position | Data source | Format |
|---|---|---|---|
| Seat label | Top-left | Seat mapping | Across seat's label (e.g. `西 (West)`) + `莊` if dealer |
| Melds | Left side, below seat label | `View.allMelds[acrossSeat]` | Tile images (24px), one group per meld. Discarded tiles do not appear here — they live on the center river |
| Active indicator | Zone border | `View.currentTurn == acrossSeat` | Colored border + full opacity (see §5) |
| Thinking indicator | Next to seat label | `View.currentTurn == acrossSeat` | `AppSettings.thinkingLabel` — `Thinking…` / `思考中…` (see §5) |

### Side seats (left + right columns, narrow)

| Element | Position | Data source | Format |
|---|---|---|---|
| Seat label | Top of column | Seat mapping | Left: `南 (South)`, right: `北 (North)` (local default) + `莊` if dealer |
| Melds | Below seat label | `View.allMelds[seat]` | Tile images (24px), one group per meld, vertically stacked. Discarded tiles do not appear here — they live on the center river |
| Active indicator | Column border | `View.currentTurn == seat` | Colored border + full opacity (see §5) |
| Thinking indicator | Below seat label | `View.currentTurn == seat` | `AppSettings.thinkingLabel` — `Thinking…` / `思考中…` (see §5) |

**Note**: opponent concealed hands are **never** shown (only the player's own
concealed tiles are available in `View.concealed`).

### You (bottom, full width)

| Element | Position | Data source | Format |
|---|---|---|---|
| Seat label | Top-left | `View.seat` | Your seat's label (e.g. `東 (East) — you` in local mode) |
| Discard hint | Right of the seat label, same header row | UI state (`_selectedTile != null`) | "Press again to discard" (再點一次以棄牌) — `AppSettings.discardHint`, `labelSmall`, secondary color; only while a tile is selected (see §8); lives in the header row so it never changes the hand line's width |
| Flowers + Melds | Single lines **above** the hand line | `View.flowers` + `View.melds` | Image tiles — one group per meld (30px tiles), then one line of flowers (26px tiles), each with a small bold primary label (`Melds` / `花`); each line is centered when it fits and scrolls horizontally when wide |
| Concealed hand | Single line below the meld/flower lines | `View.concealed` | One sorted line (萬 → 筒 → 條 → winds → dragons), **no suit labels** |
| Drawn tile marker | Far-right end of the hand line | `View.lastDrawnTile` | Detached from the sort with a gap + `primaryContainer` tint (image-era replacement for the `*` suffix) |
| Selected tile | Inline with hand | UI state | Distinct highlight (see §8) |
| Action buttons | Right side of zone | `View.isMyTurn` + `ClaimOptions` | Contextual (see §8) |

> **Waiting-phase freshness (2026-09-08):** the session builds a `View` only
> when it asks a seat to act; between action requests the controllers
> broadcast event-only `GameState.waiting` snapshots. `GameView` no longer
> renders the stale cached view during that stretch — it derives a current
> display view by applying the newly broadcast events to the cached one
> (`deriveDisplayView`, `lib/ui/display_view.dart`): an own discard leaves the
> hand immediately and clears the drawn-tile marker, own claims/kongs move
> tiles into the melds line, opponent melds (`allMelds`) and the wall count
> stay current, and `currentTurn` follows `TurnStarted`. Replacement
> (dead-wall) draws don't tick the wall — they're recognized by their `Drawn`
> event immediately following a `KongDeclared` (`afterKong` threaded across
> incremental calls, since controllers push one event per snapshot).

### Hand line

The concealed hand renders as a **single sorted line** (2026-08-27, replaces
the grouped suit rows):

- Sort order (mirrors `Tile.compareTo` / the CLI): 萬 1-9 → 筒 1-9 → 條 1-9 →
  winds 東南西北 → dragons 中發白.
- No suit labels — the tile artwork is self-identifying.
- The drawn tile is detached from the sort and rendered at the far-right end
  with a gap + tint (real-table convention); it remains part of
  `View.concealed`.
- Each hand-area line (melds, flowers, and the concealed hand) is **centered**
  when narrower than the available width, and scrolls horizontally (overflow
  starts at the left edge) when wider; melds and flowers each render as their
  own single line **above** the hand.
- Opponent hands are never shown — `View.concealed` exists only for the local
  player, so this layout is the current player's only.

## 5. Active player indicator

The active player (whose turn it is, per `View.currentTurn`) is visually
distinguished from the 3 inactive players:

### Border highlight + dim

| State | Visual |
|---|---|
| Active zone | Colored border (theme primary, 2px), full opacity, slightly elevated shadow |
| Inactive zones | No border, reduced opacity (~60%), flat |

The transition between active/inactive is immediate (no animation in v1 — just
a `setState` rebuild when `currentTurn` changes).

### "Thinking…" / "思考中…" indicator

When a **bot** player's turn is in progress (their zone is highlighted but
no action has been submitted yet — i.e. the client is waiting for the next
`GameEvent`), their zone shows `AppSettings.thinkingLabel` below the seat label.

For the **human** player's turn, no "thinking" text is shown — the action
buttons and hand tappability indicate it's their turn.

### Your turn vs waiting

| State | Your zone | Action buttons |
|---|---|---|
| `isMyTurn == true` | Highlighted border, full opacity | Enabled (Hu/Kong visible if available, tiles tappable) |
| `isMyTurn == false` | Dimmed | Disabled (greyed out, not tappable) |
| `isClaimWindow == true` | Dimmed + disabled — the claim popup takes over (see §8) | Disabled (not tappable during the claim window — an accidental discard would silently degrade to a pass); the claim popup is anchored below the newest discard |

## 6. Center area — the table river

The center of the screen (between the two side columns, below the across
zone) is the **table river**: all discarded tiles live here (2026-08-27), thrown at
random like on a real table — discarded tiles no longer appear in the player
sections.

| Element | When shown | Data source | Format |
|---|---|---|---|
| Newest discard | Always (while it is the latest) | `riverTilesFromEvents` event replay | Tile image rendered big (60×84) directly on its jittered scatter cell — centered on the cell, clamped so it never leaves the section, keeping the random tilt it landed at; no border or highlight (size alone marks it) |
| Settled tiles | Every earlier discard still on the table | river replay | Small tile images (~26px) placed on a jittered grid covering the whole center section — cells are assigned by discard order so positions never shift as the pile grows (rare overflow tiles wrap around and share cells; they never vanish); each tile keeps the random tilt (±45°) it landed at |
| Claim indicator | `View.isClaimWindow == true` | `View.claims` | Claim popup (transparent-barrier dialog route) anchored just below the newest (big) discard (see §8) |

River rules:

- Each discard lands **directly on its scatter cell** — big (60×84, the size
  the old center tile had), centered on the cell, clamped so it never leaves
  the section — with the random tilt it keeps for its whole life on the
  table. When the next discard arrives, the previous tile **shrinks back**
  onto the same cell (~250 ms size + position glide, Flutter-native;
  centered throughout, no travel, no tilt change).
- Claimed or deal-in-won tiles leave the river entirely (the session removes
  them); the previous tile then becomes the newest and renders big on its
  own cell.
- Cells are assigned by discard order and derived deterministically from the
  hand number (layout in `lib/ui/river_layout.dart`), so positions and tilts
  are stable across rebuilds. There is no center exclusion area anymore
  (2026-09-02) — the jittered grid covers the whole center section and
  every cell is handed out.
- No ownership marking: tiles are unmarked (2026-08-27 user choice), and the
  "discarded by" label was removed too (2026-09-02 user choice — the UI is
  clear enough); who discarded what is visible in the top bar ("Last: …")
  and the event log only.

## 7. Top bar

A fixed-height bar at the top of the screen:

```
▶ 東 (East) turn │ Wall: 62 │ ⏱ 58s │ Last: 西 ▣(tile image)
```

| Element | Data source | Format | Notes |
|---|---|---|---|
| Turn arrow | `View.currentTurn` + zone position | `▶` (right), `◀` (left), `▲` (up), `▼` (down) — points toward the active player's zone | Reinforces spatial awareness |
| Turn label | `View.currentTurn` | `東 (East) turn` | Bilingual seat label + "turn" |
| Wall count | `View.wallRemaining` | `Wall: 62` | Live tiles remaining in the wall |
| Action timer | `View.actionTimeoutSeconds` | `⏱ 58s` | Only for remote clients; absent for local mode. Red + bold at ≤5s, "Time's up!" at 0 |
| Last discard | Newest river entry (the `riverTilesFromEvents` replay — the newest river tile, shown big on its scatter cell) | `Last: 西` + mini tile image (14px) | Bilingual seat + tile image; hidden while the river is empty (e.g. after a claim) |
| Status message | `GameState.statusMessage` | Full-width text below the bar (if non-null) | E.g. "Waiting for 2 player(s)…", "Host IP: 192.168.1.5:54321" |

## 8. Action interactions

### Your turn (`GamePhase.myTurn`)

**Discarding a tile** — tap-to-select, tap again to discard:

1. Tap a tile in your hand → tile is **selected** (distinct highlight:
   `secondaryContainer` background + 2px secondary border — the border is
   painted on top of the tile via `foregroundDecoration`, so selection
   never changes the tile's layout size and the hand line never shifts).
2. A hint appears in the **south header**, right of the seat label:
   "Press again to discard" (再點一次以棄牌 — `AppSettings.discardHint`,
   `labelSmall`, secondary color). It renders in the header row, not the
   actions column, so its appearance cannot change the hand line's width.
3. Tap the same tile again → `submitAction(Discard(selectedTile))`.
4. Tapping a different tile re-selects. Tapping the selected tile again
   discards it.

**Hu button** — visible when `HuDetector.isWinning(view.hand)` is true. Tap →
`submitAction(Hu())`.

**Kong button** — visible when `canDeclareKong` or `canAddKong` is true for any
concealed tile. Tap → opens kong dialog (see below).

**Kong dialog** — `AlertDialog` listing:
- Declare kong (暗槓) tiles: leading tile image + `Declare kong (concealed)`
- Add kong (加槓) tiles: leading tile image + `Add kong (to existing pung)`
- Cancel button (falls back to discard first tile, matching CLI behavior)

### Claim window (`GamePhase.claimWindow`)

When an opponent discards a tile you can claim, a **claim popup** appears
anchored just below the newest (big) river tile (2026-09-02 — replaced the
centered modal `AlertDialog`; the first OverlayEntry implementation was
itself replaced the same day: the app Overlay forces full-screen tight
constraints on its entries, which stretched the popup over the screen and
skewed the follower anchor). `GameView` owns a `GlobalKey _claimTileKey` plus
a `DialogRoute<Action?>? _claimRoute`: while `phase == claimWindow` and the
pending view has claimable options (`claims.canAny` + `lastDiscard != null`),
a post-frame callback re-reads the latest state and pushes the route built by
`buildClaimPopupRoute` (`claim_popup.dart`; `DialogRoute<Action?>` with
`barrierColor: Colors.transparent` — nothing greyed out,
`barrierDismissible: false`, `RouteSettings(name: 'claim-popup')`). The route
builder measures the big tile's upright on-screen rect via `tileKey`
(`localToGlobal` at route-build time — `TableRiverWidget` attaches the key to
the newest tile with a `KeyedSubtree` OUTSIDE the tilt rotation) and
positions the popup with a plain `Positioned(left:, top:, width: 240)` inside
a full-screen Stack — centered under the tile, clamped horizontally, 6px
below the tile's bottom. Because the barrier is transparent, the rest of the
screen stays **visible but not tappable** for the window's duration.
Lifecycle is route-reference driven: when the claim window ends while the
route is open, `_closeClaimPopup()` calls `route.navigator?.removeRoute(...)`
(the route completes with null — no action submitted); a superseded action
(`StateError` from `submitAction`) closes the popup and the next
claim-window push re-opens it. The popup widget (`ClaimPopup`, a stateless
presenter) never dismisses itself — it reports the chosen action through
`onAction`.

| Button | Condition | Action |
|---|---|---|
| Hu 🏆 | `claims.canHu` | `submitAction(Hu())` |
| Pung | `claims.canPung` | `submitAction(ClaimPung(lastDiscard))` |
| Kong | `claims.canKong` | `submitAction(ClaimKong(lastDiscard))` |
| Chow | `claims.canChow` | `submitAction(ClaimChow(lastDiscard, chowMelds[n]))` — one row per candidate meld |
| Skip | Always | `submitAction(Pass())` |

The popup is a compact Material card (elevation 6, fixed 240px width in game
usage) with no caption (2026-09-02 — the discarder is already visible in the
top bar "Last: <seat>"; no header tile image either — the anchored big discard
itself sits directly above). Claim labels are **single-language** via
`AppSettings` getters (`huLabel`, `pungLabel`, `kongLabel`, `chowLabel`,
`skipLabel`): the English name in English mode, only the character in
Chinese mode (胡/碰/槓/吃/過); the former bilingual "Pung (碰)" pairs were
dropped 2026-09-02. Claim rows carry no letter prefixes (2026-08-27 — the
CLI's P/K/c0/c1 keyboard identifiers do not apply to tap rows); Hu keeps its
trophy icon. Every row shows its tile combination through one shared `Wrap`
layout helper (`_optionRow` + 22px `_smallTile` in `claim_popup.dart`;
2026-09-08 — previously only chow showed tiles): Hu — trophy icon + label +
the winning tile; Pung — 3 copies of the claimed tile; Kong — 4 copies (the
real meld size); Chow — the 3 meld tiles. Kong dialog rows show the kongable
tile as a leading image.

While the claim window is open the south zone (hand + Hu/Kong buttons) is
**dimmed/disabled** (`isActivePhase = phase == myTurn` only), and the route's
transparent barrier absorbs taps outside the popup — an accidental discard
would silently degrade to a pass. The only other casualty of the barrier is
the event-log toggle, untappable for the window's duration.

### Waiting (`GamePhase.waiting`)

All action buttons are disabled. Tiles are not tappable. The event log and
opponent activity are visible. The hand and table render from the **derived
display view** (§4 — broadcast events applied to the cached view), so a tile
you discarded leaves your hand immediately instead of lingering until your
next draw, and opponent melds / the wall count stay current.

## 9. Event log panel

A **collapsible** panel below your zone, hidden by default:

```
▼ Event log (tap to expand)
```

When expanded (tap the toggle bar):

```
▲ Event log (tap to collapse)
  • === Hand started | Dealer: 東 (East), 連莊: 0
  • 西 (West) turn
  • 西 (West) drew
  • 西 (West) discarded m3
  • 南 (South) claimed: ClaimPung(m3)
  ...
```

| Property | Value |
|---|---|
| Default state | Collapsed (hidden) |
| Toggle | Tap the bar at the bottom |
| Capacity | Last 20 events (older events pruned) |
| Auto-scroll | Scrolls to bottom when new events arrive |
| Format | One line per `GameEvent`, formatted per `EventLogWidget._formatEvent` |
| Filtering | Events from your seat are suppressed (e.g. "南 (South) drew" is not shown — you know you drew) |
| Max height | ~15% of screen height when expanded |

## 10. Result screen

When `GameState.phase == GamePhase.ended`, the table is replaced by a centered
result screen (`ResultWidget`):

```
         🏆
   Winner: 南 (South) (自摸)

  Next dealer: 東 (East), 連莊: 0

  ┌─────────────────────┐
  │ Tai: 3              │
  │ [自摸: 1] [門清: 1]  │
  │ [三元牌刻子(中): 1]  │
  └─────────────────────┘

  ┌─────────────────────┐
  │ Payments             │
  │ 東 (East)    -8      │
  │ 南 (South)  +24      │
  │ 西 (West)    -8      │
  │ 北 (North)   -8      │
  └─────────────────────┘

  [Play Again]  [Back to Menu]
```

| Element | Data source | Format |
|---|---|---|
| Winner | `HandResult.winner` | `南 (South) (自摸)` — bilingual seat + win type label |
| Win type | `HandResult.winType` | 自摸 (self-draw) / 榮和 (deal-in) / 流局 (draw) |
| Next dealer | `HandResult.nextDealer` + `nextLianZhuangTai` | `東 (East), 連莊: 0` |
| Tai total | `ScoreResult.totalTai` | `Tai: 3` |
| Tai breakdown | `ScoreResult.taiBreakdown` | Chips: `[自摸: 1] [門清: 1] ...` |
| Payments | `ScoreResult.payments[seat]` | Per-seat row: `南 (South)  +24` (green for +, red for -) |
| Play Again | `controllerFactory` / `continueToNextHand` | Local mode: calls `controller.continueToNextHand()` to start the next hand (dealer + 連莊台 carried, new seed) without recreating the controller. Host/Client modes: `continueToNextHand` throws `UnsupportedError`, so `_playAgain` falls back to disposing + creating a fresh controller with the same seed. |
| Back to Menu | Navigator pop | Returns to `ModeSelectionView` |

The result screen also shows "Hand N" (1-based `GameState.handNumber`)
above the winner line.

If `result == null` (e.g. host disconnect): shows `statusMessage` (e.g.
"Connection to host lost") or "Game ended" as fallback.

## 11. Tile label reference

Tiles render as images in the app (see "Tile assets" below); the
`Tile.shortName` labels below remain in use by the event log and the CLI:

### Suit tiles (數牌)

| Suit | Labels | Count |
|---|---|---|
| 萬 (Manzu / Characters) | `m1` `m2` `m3` `m4` `m5` `m6` `m7` `m8` `m9` | 9 × 4 = 36 |
| 筒 (Pinzu / Dots) | `p1` `p2` `p3` `p4` `p5` `p6` `p7` `p8` `p9` | 9 × 4 = 36 |
| 條 (Souzu / Bamboo) | `s1` `s2` `s3` `s4` `s5` `s6` `s7` `s8` `s9` | 9 × 4 = 36 |

### Honor tiles (字牌)

| Type | Labels | Count |
|---|---|---|
| Winds (風牌) | `E` `S` `W` `N` | 4 × 4 = 16 |
| Dragons (三元牌) | `中` `發` `白` | 3 × 4 = 12 |

### Flower tiles (花牌)

| Type | Labels | Count |
|---|---|---|
| Flowers (花) | `f春` `f夏` `f秋` `f冬` | 4 |
| Seasons (季) | `s梅` `s蘭` `s竹` `s菊` | 4 |

### Tile assets (images)

Tiles are images since 2026-08-27. Face artwork comes from the
[samoheen/mahjong-tiles](https://github.com/samoheen/mahjong-tiles) Hong Kong
set (public domain CC0), rasterized by `tool/make_tile_assets.sh` into
`apps/mahjong_app/assets/tiles/` at 1x/2.0x/3.0x densities (60×84 base,
5:7 ratio). The artwork is face-only (transparent background); the `TileImage`
widget draws the ivory tile body (rounded gradient face + border + optional
shadow) and layers the artwork inside. Attribution: `assets/tiles/CREDITS.md`.
Mapping from `Tile` to asset: `lib/ui/tile_image.dart` (`tileAssetName`,
indexed by `Tile.id`).

### Image dimensions

Each tile slot uses these logical sizes (5:7 ratio, height = width × 1.4):

| Context | Width | Height | Notes |
|---|---|---|---|
| Your hand | 46px | 64.4px | Largest — primary interaction, elevated shadow |
| Opponent melds | 24px | 33.6px | Smaller — read-only, grouped per meld |
| Own melds (HandWidget) | 30px | 42px | Grouped per meld |
| Flowers | 26px | 36.4px | Own + opponents |
| Top bar "Last" | 14px | 19.6px | Inline mini tile |
| Claim popup | 22px | 30.8px | Per-row tile combinations: Hu winning tile, Pung 3 copies, Kong 4 copies, Chow 3 meld tiles (the anchored big discard sits directly above) |
| Kong dialog | 24px | 33.6px | Leading tile per option |
| Newest discard (big, on its river cell) | 60px | 84px | Emphasis — size alone marks it (no border box); centered on its jittered scatter cell, clamped to the section |
| Table river (settled tiles) | 26px | 36.4px | Jittered grid covering the whole center section (no excluded cells); cells assigned by discard order, random tilt per tile, no ownership marking |
| Result screen | N/A | N/A | Text only — no tiles shown |

Tile widgets carry no default key — identical tile kinds can legitimately
repeat as siblings (hand copies, pungs, river tiles), which would trip
Flutter's duplicate-key assertion. Callers needing lookup pass an explicit
context-unique key (`ValueKey('center-<shortName>')` for the newest river
discard — historical name; only the newest tile carries a key) and
`ValueKey('topbar-<shortName>')` for the top bar (the claim popup's row tiles
carry no key); the drawn-tile
highlight wrapper carries `ValueKey('tile-drawn-<shortName>')` (unique per
hand). Tests locate hand tiles via
`find.byWidgetPredicate` on `TileImage.tile`. Every `TileImage` sets a
semantics label with `Tile.displayName` for accessibility.

## 12. Data source mapping

Maps each visual element to the `View`, `GameEvent`, `GameState`, or
`HandResult` field that provides its data. During the waiting phase the
`View` itself is derived — `GameView` applies the broadcast `GameEvent`s
since the last captured view to keep the hand/melds/wall current
(`deriveDisplayView`, `lib/ui/display_view.dart`; see §4):

| Visual element | Data source | Field |
|---|---|---|
| Seat labels (all zones) | `View` | `seat` (your seat), `Seat.values` (opponents) |
| Active player zone | `View` | `currentTurn` |
| Your concealed hand | `View` | `concealed` |
| Your melds | `View` | `melds` |
| Your flowers | `View` | `flowers` |
| Drawn tile marker | `View` | `lastDrawnTile` |
| Opponent melds | `View` | `allMelds[seat]` |
| Tiles on the table (river) | `GameState.events` | Replayed from `Discarded` (add), `ClaimMade`/`HuDeclared` deal-in (remove) — the player-zone discard rows were removed 2026-08-27; river cells (position + random tilt) are layout-local, seeded by `GameState.handNumber` (`RiverLayout.compute`) — discard-order assignment unchanged (2026-08-27); every grid cell is used (no center exclusion zones, 2026-09-02) |
| Newest discard (big on its river cell) | `GameState.events` (river replay) | `tile` of the newest on-table discard (2026-08-27: the river replaced the per-seat/`View.lastDiscard` derivation); the `discarder` is not rendered in the center — ownership shows in the top bar ("Last: <seat>") + event log only (2026-09-02) |
| Claim options | `View` | `claims` (`ClaimOptions`) |
| Wall count | `View` | `wallRemaining` |
| Action timer | `View` | `actionTimeoutSeconds` |
| Your turn flag | `View` | `isMyTurn` |
| Claim window flag | `View` | `isClaimWindow` |
| Event log entries | `GameState` | `events` (list of `GameEvent`) |
| Status message | `GameState` | `statusMessage` |
| Game phase | `GameState` | `phase` (`GamePhase` enum) |
| Winner | `HandResult` | `winner` |
| Win type | `HandResult` | `winType` |
| Tai total | `ScoreResult` | `totalTai` |
| Tai breakdown | `ScoreResult` | `taiBreakdown` |
| Payments | `ScoreResult` | `payments[seat]` |
| Next dealer | `HandResult` | `nextDealer`, `nextLianZhuangTai` |

## 13. Color and style conventions

### Active player

| Element | Active | Inactive |
|---|---|---|
| Quadrant border | Theme primary, 2px | None |
| Quadrant opacity | 100% | 60% |
| Seat label | Bold + primary color | Normal + onSurface |
| Thinking indicator | `AppSettings.thinkingLabel` (onSurfaceVariant) | N/A |

### Tiles

| Element | Style |
|---|---|
| Normal tile (your hand) | `TileImage` 46px, ivory gradient body + border + elevated shadow, tappable |
| Drawn tile | Detached at the far-right end of the hand line: tinted wrapper + gap before the tile (`tile-drawn-<name>` key) |
| Selected tile | `secondaryContainer` background + 2px secondary border — the border paints on top via `foregroundDecoration`, so selection never changes the tile's layout size |
| Disabled tile (waiting) | Not tappable (no visual dim — images stay readable) |
| Melds/flowers line labels (`Melds`, `花`) | Small bold primary (12px) |
| Opponent meld tiles | 24px images in thin-bordered meld groups |
| River settled tiles | 26px images, unmarked (no ownership marking) |
| Newest discard (big on its river cell) | 60px image, no border — size alone marks it |
| Flower tiles | Face artwork images (the set includes all 8 flowers/seasons) |

### Timer

| Remaining | Style |
|---|---|
| > 5s | Normal (onSurface) |
| ≤ 5s | Red + bold |
| 0s | "Time's up!" in red |

### Payments (result screen)

| Value | Color |
|---|---|
| Positive (+) | Green |
| Negative (-) | Red |
| Zero | Normal (onSurface) |

### Status messages

| Type | Example | Style |
|---|---|---|
| Waiting for players | "Waiting for 2 player(s)…" | `bodySmall`, centered, `onSurfaceVariant` |
| Host IP | "Host IP: 192.168.1.5:54321" | `bodySmall`, centered, `onSurfaceVariant` |
| Connection lost | "Connection to host lost" | `titleMedium`, centered, error color |
| Action rejected | "Action rejected: <reason>" | `bodySmall`, centered, error color |

### Dealer marker

The dealer (莊家) has a `莊` label or small chip icon next to their seat label.
Color: theme primary. This persists for the entire hand (dealer doesn't change
mid-hand in v1).