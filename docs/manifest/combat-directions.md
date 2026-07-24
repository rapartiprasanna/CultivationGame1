# Combat System — Directions & Redesign Notes

Decision record from the **2026-07-16 combat design review**. The active work plan is
**Direction 1**, tracked as **Phase C5b** in `implementation-plan.md`. This file holds the
rationale, the locked point-economy rules (including realm-tier cost scaling), the full
upgrade spec for Direction 2, and archived notes for Directions 3–4.

| Direction | Verdict |
|-----------|---------|
| **1 — Polished simultaneous planning** | ✅ **ADOPTED** — implementation checklist = Phase C5b |
| **2 — Continuous simulation upgrade** | 🟡 Candidate upgrade after C5b; full spec in §4 (keep current) |
| **3 — Sequential tactics turn-based** | 📦 Archived fallback (likely discarded) |
| **4 — ATB / timeline hybrid** | 📦 Archived fallback (likely discarded) |
| Real-time action (Zelda / LoL style) | ❌ Rejected — see §7 |

---

## 1. Review findings (what prompted this)

1. **Point spam:** default player `swiftness = 10` with Punch at 1 pt → 10 punches/turn is
   legal, boring, and repetitive. Target: **1–3 meaningful actions per turn**, with Walk
   (1 pt/tile) and Block (1 pt) kept cheap/granular as the "time texture" of a turn.
2. **NPC approach bug:** `CombatTurnManager._generate_basic_npc_queue` paths **onto the
   player's tile** (`GridUtils.get_manhattan_path` includes the destination tile). The final
   step is permanently blocked, so the soft-block wait/retry burns every remaining tick, and
   leftover-fill never queues Punch because the planned end tile equals the player's tile and
   fails `is_melee_adjacent` (a tile is not adjacent to itself). Net effect: the enemy walks
   up to the player and does nothing all turn.
3. **Movement feel:** the grid should be a **planning aid only** — actual motion is a
   continuous slide from tile to tile. Attacks have a hidden range (adjacency band at the
   execution instant) and can legitimately **miss** if the target moved. Misses must read as
   "I gambled on their position", which requires planning-phase UI support (ghosts, threat
   rings).
4. **No technique VFX:** punches/beams need procedural effects (slash arcs, beam lines,
   impact bursts) with per-technique color/size — no sprite sheets.
5. **Paradigm question resolved:** keep **simultaneous planning + simultaneous resolution**.
   It is the project's most defensible unique mechanic, matches the asset-minimalism
   constraint, and everything already built (interludes, playback, damage model, calendar
   hooks) survives. Real-time rejected (§7); sequential fallbacks archived (§5–6).

---

## 2. Point economy — locked design rules

### 2.1 Demo reprice (implemented by C5b.1)

Engine rule (unchanged): `point_cost = windup_points + duration_points`
(`CombatAction.get_total_point_cost`). Reprices are therefore expressed as windup/duration
changes. Melee damage already scales with `windup_points`
(`attack_points = maxi(1, windup)` in `_prepare_melee_job`), so damage-per-point is
preserved automatically; `technique_power` is a playtest knob afterwards.

| Action | Old (w/d = cost) | New (w/d = cost) | Notes |
|--------|------------------|------------------|-------|
| Walk | 0/1 = 1 pt/tile | **unchanged** | Fine-grained movement is the point currency's time axis |
| Block | 0/1 = 1 pt | **unchanged** | Merged windows unchanged |
| Punch | 1/0 = 1 | **3/0 = 3** | 2–3 punches max/turn; longer windup = real interrupt window |
| Qi Beam | 2/2 = 4 | **3/3 = 6** | "Commit most of your turn" power play; 3 pulses now |
| Blink | 2/0 = 2 | **4/0 = 4** | Also fixes spec drift — §4.9 table claimed 5 pts, engine computed 2 |

Budgets stay where they are (player 10; bandit 6; rival 8; sentinel 7). Do **not** solve
spam by shrinking budgets — a ~10-point budget keeps walk/block granularity and the
per-fighter `time_per_point` mapping meaningful.

### 2.2 Long-term rule: realm-tier technique cost scaling (LOCKED)

The budget **will** grow with cultivation (swiftness 30+ late game), which would recreate
punch spam. The chosen fix (decision 2026-07-16 — do not re-litigate):

- **Techniques carry a realm tier.** Point cost scales **up** with tier; damage-per-point
  ("quality") also scales up, super-linearly enough that higher-tier techniques are strictly
  better per point than spamming low-tier ones.
- **Budget growth buys speed and flexibility, not spam.** A realm-appropriate loadout should
  always land around **1–3 major actions per turn**, at every realm.
- **Quality is multi-axis:** beyond damage-per-point, higher tiers get better `stability`,
  `interrupt_value`, `penetration`, and heavier VFX presence — so adopting them feels like
  power, not just bigger numbers.

**Worked example.** A Foundation-realm player with budget 30:
- Spam path: 10 × mortal Punch (3 pt, power 1.0/pt) → 30 pts of ~1.0 quality.
- Intended path: 3 × tier-2 "Crashing Palm" (9 pt, power ~1.4/pt) → 30 pts of ~1.4 quality,
  ~40% more damage, plus better stability/interrupts and stronger presence.
Rough tuning guide: each realm tier ≈ **+30–50% damage-per-point** and cost scaled to keep
2–4 uses per realm-appropriate budget.

**Implementation hooks (future, not C5b):** `realm_tier: int` on `CombatAction`; derive
cost/power baselines via `CultivationScaler`; sort the skill palette by tier.

**Known pitfall to revisit:** `DamageCalculator.calculate_final_damage` floors every hit at
1 damage. Against a vastly stronger defender, many tiny hits bypass mitigation via the floor
(10 spam hits = 10 guaranteed damage). When cross-realm fights exist, revisit the floor
(e.g. floor per *turn* not per hit, or allow true zeroes on lopsided matchups).

---

## 3. Direction 1 — polished simultaneous planning (ADOPTED)

Canonical checklist: `implementation-plan.md` → **Phase C5b**. Six workstreams, in order:

1. **C5b.1 Point economy reprice** (§2.1 above) — S.
2. **C5b.2 NPC melee approach bug fix** (§1 item 2) — S. Path to the first tile that is
   melee-adjacent to the target, not onto the target; leftover-fill then queues Punch.
3. **C5b.3 Movement intents + live re-pathing** — M–L, the structural core. Queued movement
   becomes an *intent* (`GO_TO_TILE` / `APPROACH_TARGET` / `RETREAT_FROM_TARGET`) resolved
   tick-by-tick with fresh pathing around current occupancy; kills the whole
   frozen-path bug class (moving obstacles, mutual claims, moved targets).
4. **C5b.4 Sliding presentation (Tier 1)** — S–M. Continuous constant-speed marker tweens,
   concurrent same-timestamp movers. Logic stays tile-based.
5. **C5b.5 Procedural technique VFX layer** — M. Slash arcs / beam lines / impact bursts /
   hit-stop / shake, tinted+scaled per technique via `vfx_color` / `vfx_scale`.
6. **C5b.6 Planning readability pass** — S–M ✅. Enemy ghosts, threat rings, honest miss
   feedback.

**Deliberate non-feature — no free auto-approach:** approach and retreat must cost the same
currency, or kiting/fleeing strategies collapse. Convenience comes from intents (one click =
"approach X", points charged for what actually happens), not from free movement. The
Aggressive default-substitution system already covers "I forgot to close the gap".

**Exit checkpoint after C5b:** playtest 1v1 + 1v2.
- Planning feels great → consider Direction 2 upgrade (§4).
- Planning still feels like homework → re-read §5/§6 before building more techniques.

---

## 4. Direction 2 — continuous simulation upgrade (candidate; full spec)

**Concept:** replace the event-group resolver with a **fixed-timestep simulation** over the
turn. Combatants have float positions and slide continuously; "the grid is only a planning
aid" becomes literally true. Attacks get real radii; movement gets real steering. This is
the best long-term home for cones, dashes, projectiles with travel time, and knockback.

**Preconditions:** C5b complete (especially C5b.3 — intents port 1:1 into steering targets)
and the Direction 1 fun validated. Do this as a spike branch first; it rewrites the resolver
core.

### 4.1 Simulation core
- Fixed timestep: `dt = turn_duration / N`, e.g. **0.05 s → 60 ticks per 3 s turn**
  (tunable; keep N an int constant).
- Engine stays a **pure RefCounted class, no physics engine, no scene tree** — do *not*
  use `CharacterBody2D`/physics; determinism + headless seed tests require a hand-rolled
  loop with fixed iteration order (sort combatants by id each tick).
- Logic remains instant per lock-in (loop over N ticks synchronously), recording a sample
  stream for playback — same contract as today's `playback_steps`.

### 4.2 Data changes
- `CombatantState.world_position: Vector2` in **tile units** (float); `grid_position`
  becomes derived (`Vector2i(world_position.round())`) and is kept only for planning UI /
  save compatibility.
- Walk speed per fighter = `(1 tile per point) × (points per second)` =
  `swiftness / turn_duration` tiles/sec while a move action is active (10 pts / 3 s →
  ~3.33 tiles/s). The "fast cultivator moves visibly faster" fantasy falls out for free.
- Collision body: circle, radius **~0.45 tile units** per combatant.

### 4.3 Action scheduling
- Replace `CombatTimeline` event emission with a **per-fighter action cursor**: each fighter
  consumes its queue on its own local clock (`time_per_point` unchanged). Windup/duration
  are point-time intervals; boundary crossings (windup end, duration ticks, duration end)
  fire when the global tick crosses them.
- **Simultaneity window:** with continuous time, exact-same-instant events are rare; define
  fist-clash semantics as "hits landing within the same tick" and keep the snapshot-then-
  apply damage pattern from `_resolve_simultaneous_damage`.

### 4.4 Movement & collision
- Each move tick: steer toward the intent goal (same intent types as C5b.3). Local
  avoidance: if the direct step is blocked by another body, slide around it
  (perpendicular component); if fully enclosed, wait. No occupancy grid — replaced by a
  minimum-separation constraint between circles.
- `APPROACH_TARGET` stops inside attack range (see 4.5); `RETREAT_FROM_TARGET` maximizes
  distance. Unspent move point-time → floating (floor), same refund rule as today.
- Blink destination must respect separation; land on the nearest free point otherwise.

### 4.5 Range & hit model
- Punch: Euclidean radius **~1.5 tile units** at the execution instant (replaces 8-way tile
  adjacency; band chosen to match the old diagonal reach).
- Beam: distance-from-point-to-segment ≤ ~0.5 tile units during each pulse tick (replaces
  Bresenham tile list).
- Out-of-range at execution → same miss + Aggressive/Defensive substitution rules as today.

### 4.6 Interrupts & blocks
Rules unchanged: interrupts checked at hit instants against the target's active
windup/duration window; block windows become time intervals on the fighter's local clock
(merged consecutive blocks unchanged). `DamageCalculator` untouched.

### 4.7 Playback
- Engine records **keyframe samples** (per-tick positions + discrete events) instead of
  per-tile MOVE steps; `CombatResolutionPlayback` becomes an interpolating sampler over the
  stream. Wall-clock scrub (the old Phase D wish) becomes nearly free.
- Interlude compatibility: `pause()` / `resume()` / `step_boundary` map to tick indices —
  the C3 interlude controller does not change.

### 4.8 What survives / what is replaced
| Component | Fate |
|-----------|------|
| `DamageCalculator`, mitigation layers, stats | ✅ Unchanged |
| Planning UI / sidebar / interludes / receipts | ✅ Unchanged (grid preview stays) |
| Movement intents (C5b.3) | ✅ Port 1:1 into steering targets |
| VFX layer (C5b.5) | ✅ Unchanged (fires on sampled events) |
| `CombatTimeline` / `CombatTimelineEvent` | ❌ Replaced by per-fighter cursors |
| `_resolve_movement_ticks`, occupancy checks | ❌ Replaced by steering + separation |
| `GridUtils` adjacency for hit checks | ❌ Replaced by radii (kept for planning UI) |
| Seed tests | 🔁 Ported to fixed-dt sim + add determinism test (same input → same result) |

### 4.9 Migration order
1. Spike branch: sim loop skeleton (ticks, per-fighter cursors, float walk, no combat).
2. Port movement intents → steering; visual check via sampled playback.
3. Port damage events (punch radius, beam segment), blocks, interrupts.
4. Port substitution + floating refunds (+ seed/determinism coverage alongside).
5. Playback interpolator (`CombatContinuousPlayback`): sample lerp + event ticks; pause/`step_boundary` ↔ tick indices. Keep tile `CombatResolutionPlayback` until step 6.
6. ✅ Swap engines behind `CombatTurnManager` (public API unchanged); emit continuous playback signal. Old timeline/tile engine retained unused (not deleted).

### 4.10 Risks
- Collision jostle tuning (units orbiting each other) — mitigate with generous stop radii.
- Readability: continuous positions can feel mushy on a grid overlay — keep planning
  strictly tile-snapped, only resolution slides.
- Test surface reset — budget as much time for test porting as for the engine.

### 4.11 OPEN — Grid planning aid vs fully open continuous space (reassess)

**Context (2026-07-24):** Walk pathing is moving to **8-way / diagonal** steps (Chebyshev
BFS; see `GridUtils`). Direction 2 already simulates float positions and Euclidean radii.
The product question is whether to **keep a tile grid for planning/targeting** or eventually
**drop tiles** and use a fully open plane (click anywhere; actions use continuous ranges /
cones / angles only).

| Keep tile planning (current Direction 1–2 path) | Fully open continuous |
|-------------------------------------------------|------------------------|
| Clear click targets; easy threat rings / ghosts | Feels more natural / less board-game |
| Point budget maps cleanly to tiles | Harder UX: “where can I stand?” needs range discs |
| Demo + catalogs already tile-authored | More AI / pathing / obstacle complexity |
| D2 still uses grid as planning aid | Overlaps Zelda-like feel we rejected for *real-time*, but turn-based open space is different |

**Interim decision:** keep the grid for planning; allow diagonal tile steps; let D2 own
continuous resolution. **Do not remove the tile system** until after D2 is playable and a
focused playtest compares “snap-to-tile click” vs “free click + radius preview.”

**When to reopen:** after Direction 2 swap + battle-map pan/zoom; if players still feel
movement is sticky/artificial despite float resolution and diagonals.

**Related:** `combat-battle-map-design.md` (pan/zoom after D2); production `GridUtils`
8-way pathing.

---

## 5. Direction 3 — sequential tactics turn-based (ARCHIVED)

**Concept:** Into the Breach / Fire Emblem structure — player turn (move + 1–2 actions),
then enemy turn with **telegraphed intents** drawn on the grid. Windups become cross-turn
telegraphs ("bandit is charging Qi Beam along this line"); interrupts become "break the
channel before it resolves".

- **Pros:** every simultaneity bug vanishes structurally (one unit moves at a time);
  action-per-turn cap solves point spam by construction; resolver *simplifies* massively;
  telegraph-reading is proven fun; art cost identical.
- **Cons:** loses fist-clash simultaneity, the timeline identity, and the "faster cultivator
  literally acts more in the same instant" fantasy; tactics grids are a crowded genre
  (uniqueness drop); planning sidebar / point budget UI mostly discarded.
- **Effort:** M — mostly deletion plus enemy-intent UI.
- **Revisit if:** after C5b, planning still feels like homework rather than strategy, or
  the simultaneous resolver keeps generating bug tails as techniques grow.

## 6. Direction 4 — ATB / timeline hybrid (ARCHIVED)

**Concept:** Grandia-style individual initiative on a **visible shared timeline**; each
activation = one action; big techniques sit visibly "in windup" on the bar and can be pushed
back / cancelled by hits before they fire. Swiftness = more frequent activations. Grid and
movement remain (movement is an action on your activation).

- **Pros:** one-action-per-activation kills spam structurally; windup/interrupt flavor is
  *the* core mechanic (very cultivation-flavored); sequential resolution = simple engine;
  rare in the current market.
- **Cons:** planning-phase identity gone (no simultaneous queue outguessing); turn-order
  scheduler + timeline UI are new builds; point budget economy replaced by activation speed.
- **Effort:** M–L — damage/interrupt/stat code ports; scheduler and timeline bar UI are new.
- **Revisit if:** the windup/interrupt flavor tests well but simultaneity keeps hurting.

## 7. Rejected — real-time action combat (Zelda / LoL style)

Ruled out for this project (decision 2026-07-16):
- Ground-up rewrite: player controller, enemy AI state machines, hitboxes, dodge/iframes —
  nothing in `combat/` survives.
- Real-time combat lives or dies on animation and game feel → directly contradicts the
  asset-minimalism constraint (manifest §1); a stiff real-time fight reads worse than a
  clean turn-based one.
- Lowest market uniqueness (saturated action-roguelite space).
- The one thing it buys — visceral immediacy — is approximated by sliding resolution
  playback + VFX (C5b.4/C5b.5) at a fraction of the cost.
