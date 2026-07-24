# Combat Battle Map — Size-Agnostic Design

Design-only proposal for a logical battle map larger than the visible tile window,
with mouse-drag pan. Compatible with today’s tile-based production combat and with
Direction 2 continuous `world_position` later.

**Status:** design only — **implement after Direction 2** (PO decision 2026-07-24).  
**Related:** `combat-directions.md` §4 (D2) + §4.11 (grid vs open reassessment), `implementation-plan.md` Phase D hub scroll note
(UX precedent; different scene).

---

## 0. Locked product decisions (2026-07-24)

| Topic | Decision |
|-------|----------|
| **Zoom** | Yes in v1 if simple: default zoom + mouse/wheel zoom with clamps (cannot zoom out past fitting the whole map in the viewport; cannot zoom in past a max tile scale). |
| **Pan** | Mouse-drag only for v1. Optional later: **Space** (or a button) to recenter on the player — recommended as a cheap accessibility/UX add after pan+zoom feel solid. |
| **Resolution camera** | Soft-follow the **player** during playback, with manual pan overriding follow until recenter / next turn. |
| **Targeting** | Must **see** a tile to click it (no off-screen targeting). Pan/zoom until the tile is in view, then click. |
| **Multi-fight** | **Hybrid of aggro + gated rooms:** enemies can have aggro radii (dormant until player enters); clearing an enemy / trigger can unlock a door into another room with new foes. Prefer one encounter session when possible; see §5. |
| **Fog** | Demo = **full map visible** (just larger than screen). Design fog-of-war as a later overlay; pan must not imply fog. |
| **Geometry** | Demo = open rectangle. Data model must allow walls / obstacles later (`walkable` mask). |
| **Schedule** | **Do not implement battle-map pan/zoom until Direction 2 migration is further along** (after spike swap or explicit go-ahead). |

## 1. Problem / goals / non-goals

### Problem (today)

| Layer | Behavior |
|-------|----------|
| Logic | `CombatTurnManager.grid_size` defaults to `Vector2i(8, 8)`; `GridUtils` / resolution already take `grid_size` as a parameter |
| View | `CombatGridView` instantiates **one Panel + Button per tile**, sizes itself to the full board (`TILE_SIZE=48`, `GAP=2`), and sits in a `CenterContainer` |
| Data | `EncounterCatalog` hardcodes spawn tiles; **no** `map_size` / walkable mask / rooms |
| Layout | Arena HUD: left column (header + **centered fixed grid** + log) \| right planning sidebar (scrolls; Lock In / Retreat pinned) |

The developer may still *author* compact demo fights that look like 8×8, but the product
goal is a **logical map that can exceed the viewport**, with pan to explore, and uniform
handling of any size from data.

### Goals

1. **Size-agnostic logic + view contract** — encounter data supplies `map_size`; turn
   manager, pathing, and grid view all consume it the same way for 8×8 and 32×24.
2. **Viewport ≠ map** — when map pixel extent > map viewport, player can **mouse-drag pan**
   beyond the initially visible edges (and optionally edge-pan / keyboard later).
3. **Future layout language** — rooms/regions, pathways, spawn anchors, walkable masks so
   multi-room / multi-fight pathways can be authored without rewriting combat UI.
4. **Works before Direction 2** — production stays tile-snapped for planning/resolution;
   D2 float positions plug into the same camera + map root without a second pan system.
5. **Preserve arena chrome** — sidebar, log, dialogue overlay, interludes stay
   **viewport-fixed** (same pattern as hub: map scrolls, overlays do not).

### Non-goals (this design)

- Implementing code, art, or fog of war.
- Requiring Direction 2 continuous sim to ship pan.
- Replacing the planning grid with freeform real-time movement.
- Making the Home Hub scroll system share code with combat (inspiration only).
- Full wall-clock scrub / cinematic camera language (Phase D; can reuse pan later).
- Instant support for 128×128+ dense Control trees without a virtualization path.

---

## 2. Pros / cons of approaches

### A) Viewport camera over a large Control / Node2D map (pan offset / Camera2D)

**Idea:** Build (or draw) the full logical map once under a **map root**. A fixed-size
**map viewport** clips what the player sees. Pan = `map_root.position` offset (Control) or
`Camera2D` (Node2D SubViewport). Sidebar / HUD stay outside the viewport.

| Pros | Cons |
|------|------|
| Matches product mental model: “big board, small window” | Full instantiate of all tiles still costs memory/CPU at large sizes |
| Simple clamp math: `pan ∈ [0, map_px − viewport_px]` | Control + Camera2D mixing needs a clear tree choice |
| Same pan API for tile markers, VFX, D2 float markers | Drag vs tile-click needs gesture disambiguation |
| Mirrors planned hub scroll (map root + fixed CanvasLayer chrome) | Rebuild-all on `map_size` change if still Panel-per-tile |

**Fit:** Best default for this project’s current scale (demo → mid teens of tiles per side,
occasional 24–32). Prefer **Control map root + position offset** inside a clipping
`SubViewportContainer` or `Control` with `clip_contents`, keeping combat on the existing
CanvasLayer HUD path. Use Node2D/`Camera2D` only if the map art layer becomes Sprite2D-heavy
and leaves the Control HUD.

### B) Virtualized tile window (only instantiate visible tiles + buffer)

**Idea:** Only create Control nodes for tiles in `visible_rect ∪ buffer`. On pan, recycle
or spawn/despawn tiles; logical `grid_size` remains full.

| Pros | Cons |
|------|------|
| Scales to 64×64+ Control trees | More complex (pool, dirty overlays, marker reparent) |
| Lower draw/input node count | Highlights / trails / ghosts must key by tile id, not node lifetime |
| Same logical API as A | Easy to desync pan scroll vs unit marker positions |

**Fit:** **Defer until measured need.** Ship A first; add B when profiling shows
Panel/Button counts hurting (rough trigger: ≥~40×40 or heavy per-tile styling). Design
data model so B is a view optimization, not a logic change.

### C) Keep fixed 8×8 logical arena but “fake” pan with scrolling background

**Idea:** Logic stays 8×8; art/parallax scrolls under a fake border to imply a larger world.

| Pros | Cons |
|------|------|
| Tiny UI change | **Fails product goals** — cannot path beyond 8×8, cannot host multi-room fights |
| | Spawns/AI/bounds stay fake; future content fights the lie |
| | Breaks trust when player expects to walk into the “corridor” |

**Verdict: reject** as architecture. Optional decorative parallax *behind* a real larger
map is fine later; it must not substitute for `map_size`.

### Interaction with Direction 2 (`world_position` vs tile planning grid)

From `combat-directions.md` §4:

- `world_position: Vector2` in **tile units** (float); `grid_position` derived for planning UI.
- Planning stays tile-snapped; resolution slides continuously.

**Implications for the battle map:**

| Concern | Tile-era (now) | After D2 |
|---------|----------------|----------|
| Map extent | `map_size` in tiles | Same; clamp continuous positions to map AABB (or walkable mask) |
| Marker placement | `_tile_to_pixel(grid_position)` | `_world_to_pixel(world_position)` using same TILE pitch |
| Camera follow | Optional snap to actor tile during playback | Optional smooth follow of float position (same pan clamp) |
| Pathing / planning highlights | Full grid or reachable set | Unchanged (still tile grid) |
| Occupancy | Tile occupancy | Circle separation; map walls still tile/mask based |

**Principle:** Treat the map as a **world space in tile units**. The view converts
`tile → pixel` or `float_tile → pixel` with one pitch constant. Pan operates in **pixel /
world space**, never in “page of 8×8 chunks” unless virtualization (B) needs a window for
instantiation only.

---

## 3. Recommended architecture

### 3.1 Scene / view structure

```
CombatArena (Node2D)
└─ CanvasLayer / HUD
   ├─ MainHBox
   │  ├─ LeftColumn
   │  │  ├─ Header / Status (fixed)
   │  │  ├─ MapViewport (Control, clip_contents=true, size_flags expand)
   │  │  │  └─ CombatBattleMap (Control)          ← pans via position offset
   │  │  │     ├─ CombatGridView / TileLayer      ← logical size = map_size
   │  │  │     ├─ UnitMarkerLayer
   │  │  │     └─ CombatVfxLayer (child as today)
   │  │  └─ CombatLog (fixed)
   │  └─ CombatPlanningSidebar (fixed)
   └─ Dialogue overlays (fixed, above)
```

- **MapViewport** size ≈ “what used to look like an 8×8 board” (~398² at current tile pitch),
  or flexible with left column. Developer can still *see* ~8×8 at once while
  `map_size` is larger.
- **CombatBattleMap** `custom_minimum_size` / intrinsic size =
  `map_size * (TILE_SIZE+GAP) − GAP`.
- **Pan offset** applied to `CombatBattleMap.position` (negative scroll). Clamp so the map
  never shows empty void past edges (unless intentionally letterboxed for tiny maps).

### 3.2 Data model

Introduce an encounter/map payload (catalog dict now; `.tres` when catalogs migrate):

```gdscript
# Conceptual — not implemented
class CombatMapDef:
    map_size: Vector2i              # required; width × height in tiles
    walkable: PackedByteArray       # optional; length = w*h, 1=walkable; empty = all walkable
    regions: Array[CombatRegionDef] # optional rooms / corridors / fight pockets
    spawn_anchors: Dictionary       # id → Vector2i (or Vector2 for D2)
    # e.g. "player", "enemy_1", "reinforce_west"

class CombatRegionDef:
    region_id: String
    rect: Rect2i                    # or polygon later
    tags: PackedStringArray         # "fight", "corridor", "safe", "gated"
    unlock_flag: String             # optional progression / interlude gate
```

**Encounter catalog responsibilities (evolved):**

- `get_map_def(encounter_id) -> CombatMapDef` (default `8×8` all-walkable for current demos).
- `build_enemies` / player spawn read **anchors** instead of magic `Vector2i(6, 3)`.
- Validate spawns ∈ bounds ∧ walkable at load (fail loud in debug).

**Turn manager:**

- `setup_encounter(..., map_def)` sets `grid_size = map_def.map_size`.
- Pass walkable into pathing when present (`GridUtils` gains blocked-from-mask helpers;
  today’s `blocked_tiles` already exists for occupancy).

### 3.3 Viewport vs map; clamp; drag UX

| Rule | Detail |
|------|--------|
| Viewport size | Layout-driven (left column expand); not hard-tied to 8 tiles forever |
| Map size | From data; pixel size = f(`map_size`, TILE_SIZE, GAP) |
| Clamp | If `map_px ≤ viewport_px` on an axis → center, no pan on that axis |
| Drag | RMB or MMB preferred for pan; **or** LMB drag with threshold so clicks still target tiles |
| Gesture | `press` → if movement > N px before release → pan (consume); else → tile click |
| Wheel (optional later) | Zoom discrete steps; out of scope for v1 |
| Follow-on-focus | During resolution playback, optional `soft_follow(combatant)` that pans toward active mover if outside a center dead-zone; disable while user is mid-drag |

**Input conflict with sidebar:** pan only when pointer is over `MapViewport`. Sidebar /
log keep default Control behavior.

### 3.4 API sketch (view)

```text
CombatBattleMap / CombatGridView
  configure(map_size: Vector2i, walkable_mask = {})
  get_map_pixel_size() -> Vector2
  set_pan(offset: Vector2) / get_pan()
  pan_by(delta: Vector2)          # clamped
  ensure_tile_visible(tile: Vector2i, margin_px: float)
  ensure_world_visible(pos: Vector2, ...)   # D2-ready
  tile_at_local_pos(local: Vector2) -> Vector2i
  # existing: highlights, trails, ghosts, refresh_units, tweens…
```

Logic stays in tile (or float tile) space; **only the map shell knows pan**.

---

## 4. API / file touch list (phased; D2 not required)

### S — Wire size through + viewport shell (ship pan for N×M ≤ ~16×16)

| File | Change |
|------|--------|
| `combat/data/encounter_catalog.gd` | Add `get_map_size` / spawn anchors; default 8×8 |
| `combat/core/combat_turn_manager.gd` | `setup_*` accepts / sets `grid_size` from encounter |
| `combat/ui/combat_grid_view.gd` | `configure(grid_size)`; rebuild; expose pixel size |
| `combat/scenes/combat_arena.tscn` | Replace `CenterContainer` with clipping `MapViewport` |
| `combat/scenes/combat_arena.gd` | Init map size; drag pan; clamp; pass size into targeting loops (already uses `turn_manager.grid_size`) |
| Tests | Seed / smoke: non-8×8 bounds for blink/walk |

**Done when:** a 12×10 encounter pans; 8×8 still centered; sidebar unchanged.

### M — Map def + walkable + anchors + follow camera

| File | Change |
|------|--------|
| New `combat/data/combat_map_def.gd` (or catalog section) | `map_size`, walkable, regions, anchors |
| `grid_utils.gd` / resolution | Honor non-walkable as permanent blocked |
| `combat_grid_view.gd` | Dim / non-clickable unwalkable tiles |
| `combat_resolution_playback.gd` | Optional `ensure_tile_visible` on move steps |
| `combat_vfx_layer.gd` | No API change if parented under map root (pans free) |
| Arena | Soft follow toggle during playback |

**Done when:** corridor map with blocked walls; camera nudges to keep mover on-screen.

### L — Multi-region / multi-fight pathway + virtualization if needed

| File | Change |
|------|--------|
| Interlude / encounter flow | Region unlocks, reinforce spawns at anchors |
| `GameStateManager` / receipts | See §5 recommendation |
| View | Optional tile virtualization (approach B) |
| Art layer | Background under tiles (still pans with map) |

### What becomes easier after Direction 2

- Playback follow uses float samples instead of tile snaps (smoother).
- Knockback / dash past tile centers still stays on-map via AABB clamp in tile units.
- Wall-clock scrub + camera moves for interludes share one pan/follow controller.
- Does **not** unblock size-agnostic maps — S/M can land first.

---

## 5. Multi-fight pathway model

Future: long pathway, multiple isolated fights on one authored map.

### Option (1) — One combat session with soft zones

All enemies exist in one `CombatTurnManager` session; distant packs are inactive until the
player enters a region (AI gated / sleep).

| Pros | Cons |
|------|------|
| One receipt, one interlude timeline, continuous HP/points fantasy | AI/pathing cost if all units “think” every turn |
| Camera/map continuity is free | Simultaneous planning across distant fights is confusing |
| | Win condition ambiguous (clear all vs clear zone?) |

### Option (2) — Chained encounters sharing map art / camera

Separate encounters (`EncounterCatalog` ids); scene may not unload — arena reloads
combatants / `map_def` focus rect, **keeps pan camera** and map art. Each fight emits a
receipt or a staged partial receipt.

| Pros | Cons |
|------|--------|
| Matches today’s receipt / hub / calendar boundaries | Need “multi-stage combat” session state in GSM |
| Interludes stay per-encounter | Continuity of HP between stages must be explicit |
| AI scoped to active fight | Risk of scene reload flashing unless carefully reused |

### Option (3) — Single encounter with gated regions

One encounter id and one receipt at the end; regions unlock via interludes / flags;
reinforcements spawn at anchors when gates open; inactive enemies are not in
`combatants` until unlocked.

| Pros | Cons |
|------|------|
| Best fit for **current** systems: one `active_encounter_id`, one `CombatReceipt`, C3 interludes, calendar day already spent on enter | Authoring complexity (gates, spawn waves) |
| Player feels one journey; demo intro can grow without GSM surgery | Mid-path retreat / save semantics need a rule |
| Camera stays on one map | Soft-lock if gate logic bugs |

### Recommendation for this project

**Hybrid (PO 2026-07-24):** combine **aggro radii** (dormant combatants until the player
enters range — soft “A”) with **gated rooms** (defeat / trigger unlocks a door and may
spawn or activate the next pack — “C”). Prefer **one encounter id / one receipt** for a
pathway when story/calendar allow; use **chained encounters (2)** only when hub needs
distinct receipts/flags.

Authoring sketch:
- Inactive enemies exist on the map (or spawn at anchors) but AI/queue is disabled until
  `aggro` or `region_unlocked`.
- Doors / gates flip `walkable` or region tags; interludes can narrate the unlock.
- Aggro does **not** force off-screen targeting — player must pan to see and click tiles.

**Retreat / receipt:** Retreat = fail receipt for the whole encounter (today). Optional
later: checkpoint flags per cleared room without splitting receipts until PO asks.

---

## 6. Risks

| Risk | Mitigation |
|------|------------|
| **Drag vs tile click** | Movement threshold; prefer RMB/MMB pan; targeting mode still uses click |
| **Sidebar / log scroll conflict** | Pan only over MapViewport; don’t use ScrollContainer for the map |
| **Performance 64×64+** | Cap authored sizes early; add virtualization (B) when profiled; avoid StyleBoxFlat-per-paint thrash |
| **Highlight loops O(w×h)** | Arena Walk/Blink currently paints **every** tile — change to reachable / range sets only (important once maps grow) |
| **Fog of war later** | Keep fog as overlay keyed by tile; pan reveals nothing without visibility query |
| **AI pathing cost** | BFS already O(tiles); use region bounds or hierarchical goals; sleep inactive regions (model 3) |
| **Shake vs pan** | Today shake moves whole `hud`; keep shake on HUD or MapViewport only, not sidebar |
| **D2 float off-grid** | Clamp to walkable continuous region; planning UI still snaps |
| **Catalog migration** | Design dict-shaped `CombatMapDef` so `.tres` migration is mechanical |

---

## 7. Open questions — answered / remaining

### Answered (2026-07-24) — see §0

Zoom yes (clamped); pan = drag; soft-follow player + manual override; visible-to-target;
aggro + gated hybrid; no fog in demo; open rect demo / walls later; **implement after D2**.

### Still open (non-blocking)

1. **Default visible window:** Keep ~8×8 tiles at default zoom, or grow MapViewport with
   window size?
2. **Tiny maps:** Letterbox center or stretch tiles when map < viewport?
3. **Soft max authored size** before virtualization (e.g. 24×24)?
4. **Unwalkable look:** missing tiles, dim tiles, or props?
5. **Retreat mid-pathway:** always full fail, or partial after clearing a room?
6. **Shared map resource** across hub hotspots vs one map def per encounter?
7. **Space-to-recenter:** ship with pan v1 or first polish pass after?

---

## Appendix A — Current code anchors

- `CombatGridView`: builds full `grid_size` Panel/Button grid; `custom_minimum_size` = full board.
- `CombatTurnManager.DEFAULT_GRID_SIZE = (8, 8)`; `setup_demo_encounter` does not set size from data.
- `EncounterCatalog`: spawns at fixed tiles; player spawn `Vector2i(1, 3)` in `CombatantState.from_player_profile`.
- Arena layout: `GridCenter` → `CenterContainer` → `CombatGridView` (~398×398).
- Hub scroll (`implementation-plan.md` Phase D): map root larger than viewport; chrome fixed —
  **same UX pattern**, different scene; do not block combat map on hub implementation.

## Appendix B — Approach summary

| Approach | Verdict |
|----------|---------|
| A — Full map + clipped viewport + pan | **Adopt for v1** |
| B — Virtualized tiles | **Defer**; design-compatible |
| C — Fake pan on 8×8 logic | **Reject** |
| Multi-fight | **Aggro + gated rooms hybrid** on one encounter when possible; chain receipts when hub needs splits |
| Schedule | **After Direction 2** |
