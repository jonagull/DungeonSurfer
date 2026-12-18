# Arcade plan: flow score, tower goblins, moving platforms

Goal: make arcade endless a kill-driven flow game. You surf, you kill goblins
on the way, and killing while fast pays the most. Score comes from kills, not
distance.

Scope of this pass: steps 1–4 below. Item pickups and the knight class are
**out of scope**; they come next.

Ground rules:
- Do not touch the surf physics constants in `player/player.gd` (air_accel,
  air_cap, gravity, friction, dash). The movement is tuned and stays as is.
- Everything generated in `course/endless.gd` must draw from its `_rng`, so the
  same seed still gives the same track.
- Run `./run.sh test` after each step. All existing tests must keep passing.

---

## Step 1: Flow multiplier and kill score (~45 min)

**New file `player/flow.gd`** (`class_name Flow`, a `Node`, child of Player in
`player/player.tscn`). It owns run score and flow.

State:
- `flow: float`, ranges from 1.0 to `max_flow`
- `score: int`
- `last_kill_points: int` (for the HUD popup)

Exports (starting values, tune in play):
- `max_flow := 8.0`
- `flow_speed := 18.0` (m/s horizontal; above this, flow builds)
- `flow_gain := 0.35` (per second while fast)
- `flow_decay := 1.2` (per second while slow, back toward 1.0)
- `kill_flow := 0.5` (added per kill)
- `hit_flow := 1.0` (removed per arrow hit)
- `kill_base := 100`

Rules, in `_physics_process`:
- Fast (`get_horizontal_speed() >= flow_speed`) and not on the floor: flow rises
  by `flow_gain * delta`.
- Otherwise flow falls by `flow_decay * delta`, never below 1.0.
- Standing on a pad counts as slow, so landing drains flow. That's intended.

Events:
- `on_kill()`: `points = round(kill_base * flow * player.get_multiplier())`.
  Add it to `score`, set `last_kill_points`, then `flow += kill_flow`. The
  existing speed tier `get_multiplier()` (1–5) stays, so a kill at speed pays
  twice: once through flow, once through the tier.
- `on_hit()`: `flow -= hit_flow`.
- `on_fall()`: `flow = 1.0`.
- `reset()`: flow = 1.0, score = 0.

Wiring:
- `player.gd`: `add_kill()` also calls `$Flow.on_kill()`. `take_hit()` calls
  `$Flow.on_hit()`. `reset_score()` calls `$Flow.reset()`.
- `main.gd`: `_score()` returns `_player.get_node("Flow").score`. Distance and
  coins no longer add to the score. Keep them in the summary text as stats.
  Coins remain a currency for the pickups pass later.

## Step 2: Falling and run end (~15 min)

**Default (option A):** in arcade, falling sends you to the last checkpoint and
calls `Flow.on_fall()`. The run continues. The run ends on a timer.

- `main.gd`: add `@export var arcade_run_seconds := 180.0`. When `_run_time`
  reaches it in arcade, end the run with title "TIME" and show the summary
  (score, kills, top speed, best flow).
- Add `@export var fall_ends_run := false`. When true, use **option B**: a fall
  ends the run (current behaviour) and the timer is off.

The user has not yet chosen between A and B, which is why it's a switch. Build
both, default A.

## Step 3: Goblin towers along the ramps (~30 min)

In `endless.gd` `_wave()`:

- New helper `_tower(piece, side, z_along, ramp)`. It builds a pillar: a
  `SurfPlatform` with a small top, e.g. `size = Vector3(6, 40, 6)`. It puts a
  `GoblinArcher` on top.
- Placement: outboard of the ramp's top edge, so it never blocks the surf line.
  - x = `±(gap + ramp_width * cos(angle) + 12)`, on the side of the ramp being
    ridden.
  - Top of the tower sits 8–15 m above the ramp's top edge at that z, so the
    goblin has a line of sight down onto the rider.
  - Spread z along the ramp's length, at least 40 m apart.
- Count per wave: `0` for the first 3 pieces, then
  `rng < 0.4 + 0.4*d` gives 1 tower, and a second roll at `0.3*d` gives another.
- Difficulty must keep climbing after piece 40 (`d` currently caps at 1.0). Add
  `extra = mini((_count - 40) / 30, 3)` extra tower rolls once `_count > 40`.
  Pickups will make long runs easier, so enemy count has to grow.
- Keep the existing pad goblins.

## Step 4: Moving goblin platforms (~30 min)

**New block `blocks/skiff.gd` + `blocks/skiff.tscn`** (`class_name Skiff`).

- An `AnimatableBody3D` with `sync_to_physics = true`, a flat deck
  (about 8×1×8, built in `_rebuild()` like `SurfPlatform`), and 1–2
  `GoblinArcher` children on the deck.
- It moves back and forth along local X: `position.x = base_x + sin(t * speed +
  phase) * travel`. Exports: `travel := 30.0`, `speed := 0.6`, `phase := 0.0`.
- `@tool` so it shows in the editor like the other blocks.

In `endless.gd` `_wave()`: after piece 6, with chance `0.25 + 0.35*d`, add one
skiff.
- Height: 20–30 m above the ramp's top edge, so it floats over the channel and
  never lands in the surf line.
- z: mid-ramp.
- `phase` and `speed` come from `_rng`.

Goblins already find the player themselves, and fireballs find anything in the
`enemies` group, so goblins on a skiff need no changes.

## Step 5: HUD (~20 min)

In `ui/hud.gd`, add `set_score(score: int, flow: float, popup: int)`, called
from `main.gd` `_process` in arcade:
- Score, top centre.
- Flow multiplier as a large `x3.4`. Colour moves from white (1.0) to
  orange (max).
- On a kill, a "+340" popup near the crosshair that fades over 0.6 s.
- Arcade timer counting down when option A is on.

## Step 6: Tests (~30 min)

- **New `tests/test_flow.gd` + `.tscn`**, added to the `test)` list in
  `run.sh`:
  - Flow stays at 1.0 while standing still.
  - Flow rises at high speed in the air, and never goes above `max_flow`.
  - The same kill scores more at high flow and speed than at 1.0 and
    standing still.
  - `on_fall()` resets flow to 1.0. `reset()` clears score.
- **Extend `tests/test_endless.gd`**, across `SEEDS`:
  - Still deterministic with towers and skiffs added.
  - Every checkpoint still catches a falling player (the existing check). Towers
    and skiffs must not break it.
  - No tower or skiff overlaps the space between the two ramp walls below the
    ramp's top edge.
  - Enemy count per 10 pieces after piece 40 is higher than for pieces 10–20.

---

## Done when

1. `./run.sh test` passes.
2. In play: press G for arcade, load Endless. Within the first 30 seconds you
   meet a tower goblin. Within 2 minutes you meet a skiff.
3. Killing a goblin at high speed shows a popup at least 3x bigger than a kill
   made while standing on a pad.
4. Landing on a pad visibly drains the flow number.

## Next, not in this pass

- Item pickups during a run (pickup radius, projectile size, movement buffs).
- Knight class: bunnyhop in, spin attack triggered by a full mouse turn.
- Goblins on the ground fighting each other.
