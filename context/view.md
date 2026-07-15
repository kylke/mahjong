# Visual Specification / 視覺規格

> Describes the visual layout, information density, and interaction patterns for
> the Flutter app's game screen. This is the spec for the **next UI iteration**
> (4-quadrant table layout). The current skeleton uses a simpler vertical layout
> (see `blocks.md` "UI widgets — minimal first pass"); this document supersedes
> it for future UI work.

## 1. Overview

The game screen is a **landscape-only** 4-quadrant table layout mirroring a real
mahjong table, viewed from the South player's (your) perspective. Tiles are
rendered as **text labels** for v1 (`Tile.shortName`: `m1`, `p5`, `s9`, `中`,
`發`, `白`, etc.), with layout dimensions reserved for future tile image assets
(planned: 48×64px per tile).

### Design principles

- **Spatial fidelity**: each player occupies a quadrant, discards face the center
  — just like a real table.
- **Active player is obvious**: the current player's quadrant is highlighted,
  others are dimmed.
- **Minimal text, maximum clarity**: labels are short (`Tile.shortName`), seat
  names are bilingual (`西 (West)`), action buttons are contextual.
- **No animations** in v1 (except the active-player border highlight transition
  and the timer countdown — both CSS/Flutter-native, no asset-based animation).

## 2. Screen layout (landscape)

```
┌─────────────────────────────────────────────────────────────────┐
│  TOP BAR: ▶ 東 (East) turn │ Wall: 62 │ ⏱ 58s │ Last: 西 W    │
├──────────────┬───────────────────────────────┬──────────────────┤
│              │                               │                  │
│  西 (West)   │      北 (North)               │   東 (East)      │
│              │                               │                  │
│  Melds:      │  Melds:                       │  Melds:          │
│  (中 中 中)   │  (s4 s5 s6)                   │  (W W W)         │
│              │                               │                  │
│  Discards →  │  Discards ↓                   │  Discards ←      │
│  m3 p7 s2    │  m1 p2 E                      │  s8 發 N         │
│              │                               │                  │
├──────────────┴───────────────────────────────┴──────────────────┤
│                                                                 │
│                    CENTER: Last discard                         │
│                      ┌─────┐                                    │
│                      │  W  │  ← large, highlighted              │
│                      └─────┘                                    │
│                   discarded by 西                                │
│                                                                 │
├─────────────────────────────────────────────────────────────────┤
│  南 (South) — you                                               │
│  花: f春 s蘭                                                    │
│  Melds: (p5 p5 p5)                                              │
│  萬: m1 m2 m3 m5                                                │
│  筒: p1 p4 p8 p9                                                │
│  條: s1 s1 s8* s9                         [Hu] [Kong] [Discard] │
│  字: S W                                                         │
│  (* = drawn tile)                                               │
├─────────────────────────────────────────────────────────────────┤
│  ▼ Event log (tap to expand)                                    │
└─────────────────────────────────────────────────────────────────┘
```

### Zone proportions (landscape)

| Zone | Height | Notes |
|---|---|---|
| Top bar | ~6% | Fixed, always visible |
| Opponent quadrants (W/N/E) | ~35% | 3 columns: West ~20%, North ~60%, East ~20% |
| Center | ~12% | Last discard + claim indicator |
| Your quadrant (South) | ~32% | Hand + melds + flowers + action buttons |
| Event log toggle | ~2% | Collapsed bar; expands to ~15% when opened |

## 3. Quadrant placement

The screen is divided into 4 quadrants matching a real mahjong table viewed
from the South player's seat:

```
         北 (North) — across
              ↑
  西 (West)       東 (East)
    ← (you) →
              ↓
         南 (South) — you (bottom)
```

Turn order is **counter-clockwise**: 東 (East) → 南 (South) → 西 (West) →
北 (North) → 東 (East). The arrangement reflects this: from your perspective at
the bottom, West is to your left, North is across, East is to your right.

### Seat labels

All seat labels are **bilingual Chinese + English**:

| Seat | Label | Wind | Position |
|---|---|---|---|
| `Seat.east` | `東 (East)` | East wind | Right quadrant |
| `Seat.south` | `南 (South)` | South wind | Bottom quadrant (you) |
| `Seat.west` | `西 (West)` | West wind | Left quadrant |
| `Seat.north` | `北 (North)` | North wind | Top quadrant |

The dealer (莊家) is always 東 (East). A dealer marker (小 chip icon or `莊`
label) appears next to the dealer's seat label.

## 4. Per-quadrant content

### Opponent quadrants (西 / 北 / 東)

Each opponent quadrant shows:

| Element | Position | Data source | Format |
|---|---|---|---|
| Seat label | Top-left of quadrant | `View.currentTurn` (for active highlight) + seat mapping | `西 (West)` + `莊` if dealer |
| Melds | Below seat label | `View.allMelds[seat]` | `(m1 m2 m3)` per meld, space-separated |
| Discard row | Bottom of quadrant, facing center | `View.discards[seat]` | Tile labels left-to-right, wrapped if needed |
| Active indicator | Quadrant border | `View.currentTurn == seat` | Colored border + full opacity (see §5) |
| Thinking indicator | Below seat label | `View.currentTurn == seat && seat != mySeat` | `思考中...` text (see §5) |

**Note**: opponent concealed hands are **never** shown (only the player's own
concealed tiles are available in `View.concealed`).

### Your quadrant (南 / South)

| Element | Position | Data source | Format |
|---|---|---|---|
| Seat label | Top-left | `View.seat` | `南 (South) — you` |
| Flowers | Top row | `View.flowers` | `花: f春 s蘭` |
| Melds | Below flowers | `View.melds` | `(p5 p5 p5)` per meld |
| Concealed hand | Center of quadrant | `View.concealed` | Grouped by suit: 萬 / 筒 / 條 / 字 |
| Drawn tile marker | Inline with hand | `View.lastDrawnTile` | `*` suffix + highlight color |
| Selected tile | Inline with hand | UI state | Distinct highlight (see §8) |
| Action buttons | Right side of quadrant | `View.isMyTurn` + `ClaimOptions` | Contextual (see §8) |

### Hand grouping

Concealed tiles are grouped by category and sorted within each group (mirrors
CLI `CliView.renderHand`):

```
萬: m1 m2 m3 m5
筒: p1 p4 p8 p9
條: s1 s1 s8* s9
字: S W
```

Categories shown only if non-empty. Order: 萬 (manzu) → 筒 (pinzu) → 條 (souzu)
→ 字 (honors). The suit label (萬/筒/條/字) is bold + colored in the primary
theme color.

## 5. Active player indicator

The active player (whose turn it is, per `View.currentTurn`) is visually
distinguished from the 3 inactive players:

### Border highlight + dim

| State | Visual |
|---|---|
| Active quadrant | Colored border (theme primary, 2px), full opacity, slightly elevated shadow |
| Inactive quadrants | No border, reduced opacity (~60%), flat |

The transition between active/inactive is immediate (no animation in v1 — just
a `setState` rebuild when `currentTurn` changes).

### "思考中..." indicator

When a **bot** player's turn is in progress (their quadrant is highlighted but
no action has been submitted yet — i.e. the client is waiting for the next
`GameEvent`), their quadrant shows `思考中...` below the seat label.

For the **human** player's turn, no "thinking" text is shown — the action
buttons and hand tappability indicate it's their turn.

### Your turn vs waiting

| State | Your quadrant | Action buttons |
|---|---|---|
| `isMyTurn == true` | Highlighted border, full opacity | Enabled (Hu/Kong visible if available, tiles tappable) |
| `isMyTurn == false` | Dimmed | Disabled (greyed out, not tappable) |
| `isClaimWindow == true` | Highlighted border | Claim dialog auto-shown (see §8) |

## 6. Center area

The center of the screen (between the opponent quadrants and your quadrant)
shows:

| Element | When shown | Data source | Format |
|---|---|---|---|
| Last discarded tile | `View.lastDiscard != null` | `View.lastDiscard` + `View.discarder` | Large tile label (2× normal size) in a bordered box, highlighted |
| Discarder label | Below the tile | `View.discarder` | `discarded by 西 (West)` |
| Claim indicator | `View.isClaimWindow == true` | `View.claims` | "You can: Hu / Pung / Kong / Chow / Skip" — triggers claim dialog |

When no discard is in progress (`lastDiscard == null`), the center area is
empty or shows a subtle table center decoration (e.g. a thin divider line).

## 7. Top bar

A fixed-height bar at the top of the screen:

```
▶ 東 (East) turn │ Wall: 62 │ ⏱ 58s │ Last: 西 W
```

| Element | Data source | Format | Notes |
|---|---|---|---|
| Turn arrow | `View.currentTurn` + quadrant position | `▶` (right), `◀` (left), `▲` (up), `▼` (down) — points toward the active player's quadrant | Reinforces spatial awareness |
| Turn label | `View.currentTurn` | `東 (East) turn` | Bilingual seat label + "turn" |
| Wall count | `View.wallRemaining` | `Wall: 62` | Live tiles remaining in the wall |
| Action timer | `View.actionTimeoutSeconds` | `⏱ 58s` | Only for remote clients; absent for local mode. Red + bold at ≤5s, "Time's up!" at 0 |
| Last discard | `View.lastDiscard` + `View.discarder` | `Last: 西 W` | Bilingual seat + tile short name |
| Status message | `GameState.statusMessage` | Full-width text below the bar (if non-null) | E.g. "Waiting for 2 player(s)…", "Host IP: 192.168.1.5:54321" |

## 8. Action interactions

### Your turn (`GamePhase.myTurn`)

**Discarding a tile** — tap-to-select, then confirm:

1. Tap a tile in your hand → tile is **selected** (distinct highlight: secondary
   color background, slightly enlarged).
2. A **Discard** button appears (or becomes enabled) on the right side.
3. Tap **Discard** → `submitAction(Discard(selectedTile))`.
4. Tapping a different tile re-selects. Tapping the selected tile again
   deselects it.

This prevents accidental mis-taps (an improvement over the current direct
tap-to-discard).

**Hu button** — visible when `HuDetector.isWinning(view.hand)` is true. Tap →
`submitAction(Hu())`.

**Kong button** — visible when `canDeclareKong` or `canAddKong` is true for any
concealed tile. Tap → opens kong dialog (see below).

**Kong dialog** — `AlertDialog` listing:
- Declare kong (暗槓) tiles: `0) declare kong m5 (concealed)`
- Add kong (加槓) tiles: `1) add kong p5 (to existing pung)`
- Cancel button (falls back to discard first tile, matching CLI behavior)

### Claim window (`GamePhase.claimWindow`)

When an opponent discards a tile you can claim, a **claim dialog** auto-appears
(`AlertDialog`, non-dismissable):

| Button | Condition | Action |
|---|---|---|
| Hu (胡) | `claims.canHu` | `submitAction(Hu())` |
| Pung (碰) | `claims.canPung` | `submitAction(ClaimPung(lastDiscard))` |
| Kong (槓) | `claims.canKong` | `submitAction(ClaimKong(lastDiscard))` |
| Chow c0 (吃) | `claims.canChow` | `submitAction(ClaimChow(lastDiscard, chowMelds[0]))` |
| Chow c1 (吃) | `claims.canChow` + ≥2 melds | `submitAction(ClaimChow(lastDiscard, chowMelds[1]))` |
| Skip | Always | `submitAction(Pass())` |

Chow options are indexed (`c0`, `c1`, etc.) matching CLI behavior. Each chow
button shows the meld tiles: `Chow c0 (m3 m4 m5)`.

### Waiting (`GamePhase.waiting`)

All action buttons are disabled. Tiles are not tappable. The event log and
opponent activity are visible.

## 9. Event log panel

A **collapsible** panel below your quadrant, hidden by default:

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
| Play Again | `controllerFactory` | Disposes current controller, creates fresh one with same seed |
| Back to Menu | Navigator pop | Returns to `ModeSelectionView` |

If `result == null` (e.g. host disconnect): shows `statusMessage` (e.g.
"Connection to host lost") or "Game ended" as fallback.

## 11. Tile label reference

All tiles use `Tile.shortName` for text rendering:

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

### Reserved image dimensions

For future tile image assets, each tile label occupies a slot with these
dimensions (text labels fill the same slot):

| Context | Width | Height | Notes |
|---|---|---|---|
| Your hand | 48px | 64px | Largest — primary interaction |
| Opponent melds | 32px | 42px | Smaller — read-only |
| Discard piles | 28px | 38px | Smallest — compact rows |
| Center (last discard) | 64px | 84px | 2× hand size for emphasis |
| Result screen | N/A | N/A | Text only — no tiles shown |

## 12. Data source mapping

Maps each visual element to the `View`, `GameEvent`, `GameState`, or
`HandResult` field that provides its data:

| Visual element | Data source | Field |
|---|---|---|
| Seat labels (all quadrants) | `View` | `seat` (your seat), `Seat.values` (opponents) |
| Active player quadrant | `View` | `currentTurn` |
| Your concealed hand | `View` | `concealed` |
| Your melds | `View` | `melds` |
| Your flowers | `View` | `flowers` |
| Drawn tile marker | `View` | `lastDrawnTile` |
| Opponent melds | `View` | `allMelds[seat]` |
| Discard piles (all seats) | `View` | `discards[seat]` |
| Center: last discard | `View` | `lastDiscard`, `discarder` |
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
| Thinking indicator | `思考中...` (onSurfaceVariant) | N/A |

### Tiles

| Element | Style |
|---|---|
| Normal tile (your hand) | OutlinedButton, default theme |
| Drawn tile (`*`) | `primaryContainer` background + `*` suffix |
| Selected tile | `secondaryContainer` background, slightly enlarged (1.1×) |
| Disabled tile (waiting) | Greyed out, not tappable |
| Suit labels (萬/筒/條/字) | Bold + primary color |
| Opponent meld tiles | Smaller font (11px), bordered container |
| Discard pile tiles | Smallest font (11px), thin bordered container |
| Center last discard | 2× font size, highlighted border |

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