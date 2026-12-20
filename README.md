# Mage Surfers

Source/Quake-style surf movement in Godot 4.5. You play a wizard surfing an
endless, procedurally built track down from a stormy castle top into a dungeon,
killing goblins on the way. Kills score points, and kills made while fast score
far more. Treasure chests along the track give run-long items through a
gambling-style loot roll.

The core loop, in arcade mode:

1. **PLAY -- Arcade** from the Esc menu drops you onto a fresh seeded track.
2. Surf the ramps (CS-style air strafing) and keep your speed up. Speed builds
   the **flow multiplier**; landing on a pad or getting hit drains it.
3. Shoot goblins on towers, pads and floating platforms. Each kill scores
   `100 x flow x speed tier`.
4. Ride through **chests** to roll items that stack for the rest of the run.
5. A fall ends the run (`fall_ends_run`), shows your score and best, and
   restarts you on the same seed a few seconds later.

## Run

    ./run.sh          # play
    ./run.sh edit     # open the editor
    ./run.sh test     # headless tests
    ./run.sh bake     # seed levels/ from the tables in tools/maps.gd
    ./run.sh art      # regenerate the castle kit in art/ via headless Blender

**On a Mac** (or anywhere Godot is not at the Linux paths `run.sh` expects),
point it at your Godot 4.5 binary:

    GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./run.sh
    GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./run.sh test

Or just open the folder in Godot 4.5 and press **F5**.

This is a Godot **4.5** project (`config_version=5`). `/usr/bin/godot3` is also
installed; opening this project with it rewrites `project.godot` into the Godot 3
format and silently drops the main scene, the input map and the 120 Hz physics
tick, leaving nothing to play.

The desktop integration now points at 4.5, so the menu and double-clicking are
safe: `~/.local/bin/godot4` symlinks the 4.5 binary, `godot4.desktop` is the
default handler for Godot projects, and the Godot 3 menu entry is relabelled
"legacy". To undo, delete `~/.local/share/applications/godot{3,4}.desktop`.

If the config ever gets clobbered again the tells are `config_version=4`, a
`_global_script_classes` block, and a `.import/` folder next to `.godot/`. Check
for a stray editor first -- `pgrep -af godot3` -- because a *running* Godot 3
editor rewrites the file repeatedly, so restoring it while that is open does
nothing.

Controls:

| Key | Action |
|---|---|
| **WASD** | move (on foot); in the air, A/D strafe -- never W |
| **mouse** | look |
| **space** | jump; hold to bunnyhop. With Double Jump, press again in the air |
| **shift** | sprint on foot (air-dash in the air when `air_dash` is on) |
| **LMB** | fire the current weapon |
| **RMB** | zoom |
| **1 / 2** | staff / arcane shotgun |
| **V** | first / third person |
| **R** | last checkpoint · **T** restart run |
| **G** | toggle story / arcade · **M** next map · **L** lobby |
| **E** | talk |
| **Esc** | menu: play modes, maps, rain, weapon, movement tuning, quit |
| **click / space** | during a loot roll: skip the spin, then continue |

To surf: walk off the start platform onto the ramp, then hold *one* strafe key
and sweep the mouse smoothly in that same direction. Never press W in the air --
it caps your speed.

## Layout

Grouped by feature, each scene next to its script, everything snake_case.

    main.tscn / main.gd     entry point: Course, Player, HUD; run state, score,
                            best scores; adds Atmosphere, LootRoll and Menu
    blocks/                 reusable level pieces (scene + script each),
                            incl. chest, skiff, curved_ramp
    course/                 course.tscn (the level list), level.gd (level root),
                            endless.gd (the seeded track generator)
    levels/                 the actual levels, one scene each
    player/                 player.tscn/gd (movement, weapons, item effects),
                            wizard.tscn (third-person rig),
                            viewmodel.tscn (first-person hand + weapons),
                            fireball, flow (multiplier + score),
                            items.gd (the item table), inventory.gd,
                            strafe_log.gd (debug CSV of your strafing)
    world/                  sky.tres, atmosphere.gd (storm, rain, depth fog)
    ui/                     hud, menu (Esc), loot_roll (chest reel + item row),
                            crosshair, speed lines, dialogue
    audio/                  sfx.gd, the synthesised sounds, kenney/ (CC0 packs)
    tools/                  authoring-only: layout tables, baker, sound maker
    tests/                  headless checks

## Editing levels

Levels are ordinary scenes made of ordinary nodes. Nothing is generated at
runtime.

    ./run.sh edit

then open `levels/castle_approach.tscn`. Drag the pieces with the gizmo,
change their properties in the Inspector, save. To add a piece, drag a scene
from `blocks/` in the FileSystem dock straight into the viewport.

| Block | What it is |
|---|---|
| `wave.tscn` | The facing pair of ramps that makes a channel. The piece you place most. `walls`, `gap`, `angle`, `width`, `length`. Origin is mid-channel at the ramps' low edge. |
| `ramp.tscn` | A single wall, when you want one side only. Origin sits on its low edge -- the lip you fall off. |
| `platform.tscn` | A flat pad. Origin is the centre of the top face. |
| `bounce_pad.tscn` | Throws you upward on touch, keeping the speed you arrived with. `launch` in m/s; height is roughly `launch^2 / 40`. |
| `boost_pad.tscn` | Shoves you along the way it points. Rotate to aim -- the push follows its -Z, same as the gizmo's blue arrow. |

| `coin.tscn` | Gold. Bursts out of dead goblins; collected by distance, not overlap, so a pass at speed cannot tunnel through it. |
| `goblin_archer.tscn` | Shoots arrows at you, leading its shots partly. `fire_range`, `fire_interval`, `lead`. Drop it anywhere; it finds the player itself. |

Three more: `finish.tscn` (the wall and gateway; its trigger always fills the
opening), `hazard.tscn` (a volume that sends you to your last checkpoint) and
`checkpoint.tscn` (a `Marker3D` -- put them under the level's `Checkpoints`
node, read in tree order). `decor.tscn` scatters scenery from a seed so it costs
one node rather than a hundred.

### You are not obliged to use any of them

The player collides with **any** static geometry. A plain `CSGBox3D` with
`use_collision` on, rotated past 45 degrees, surfs exactly like a `Ramp` does --
verified, not assumed. So if a block is in your way, drop a CSG box in the level
and drag its handles instead. The blocks only exist to save you repeating the
angle/width arithmetic; they are not a framework you have to build inside.

Levels *instance* these scenes, so editing `blocks/ramp.tscn` changes every ramp
in every level at once.

Each ramp's transform is entirely yours -- move it, yaw it, pitch it. The ramp's
own tilt lives on a generated child, so dragging the node can never put the face
at an angle that stops working. Those generated children are given no `owner`,
so they are rebuilt on load and never bloat the .tscn: a ramp saves as a
transform and a few numbers.

### Adding a level

Duplicate a scene in `levels/`, edit it, then open `course/course.tscn` and drop
it into the **`levels`** array. That array is the play order, and **M** cycles
through it. The root node's `level_name` and `blurb` are what the
HUD shows.

One gotcha: Godot only writes values that *differ* from a script's defaults, so
a ramp left at the default width of 45 stores nothing for it. Changing that
default in `blocks/ramp.gd` therefore moves every ramp still using it. Set the
value on the node if you want it pinned.

### Roughing out a layout from a table

`tools/maps.gd` holds tables and `./run.sh bake` turns each into a level scene --
a way to sketch a long course quickly rather than placing forty ramps by hand.
It refuses to overwrite an existing level; `./run.sh bake --force` regenerates
and **discards any hand editing**. Nothing reads those tables at runtime.

## Running it in the editor

**F5** plays (the main scene is set), **F8** stops.

To tune the feel while playing: with the game running, switch the Scene dock
from *Local* to *Remote*, select Player, and edit the exported values in the
Inspector -- they apply live, so you can feel `air_accel` change mid-ride.
Remote edits are not saved, so copy anything you like back into the defaults in
`player/player.gd`.

Editing `project.godot` by hand while the editor is open will get overwritten
when it saves -- close it first.

## Where the feel lives

`player/player.gd`. Two functions do all the work:

- `_accelerate()` -- Quake's accelerate. Adds speed along your wish direction
  only until your *projection* onto it hits a cap. On the ground the cap is your
  run speed. In the air it is `air_cap` (0.8 m/s), so once you are fast, nearly
  any sideways wish direction is still "under cap" and keeps paying out. That
  loophole is air-strafing.
- `_clip_velocity_to_surfaces()` -- removes the into-the-ramp component of your
  velocity each tick, leaving the along-the-ramp component. Godot will *not* do
  this for you: `move_and_slide()` in grounded mode slides your position along a
  wall but leaves `velocity` untouched, so without this the ramp holds you up
  and you never accelerate.

Dials worth turning, all exported on the Player node:

| Var | Default | Effect |
|---|---|---|
| `air_accel` | 150 | Forgiveness. Surf servers run 100-150; CS:GO is 12. |
| `air_cap` | 0.8 | The surf constant (Source's 30 u/s). Speed gain per tick. |
| `gravity` | 20 | Source's 800 u/s². Higher = faster slide down the ramp. |
| `max_velocity` | 89 | Per-axis speed cap, Source's `sv_maxvelocity` (3500 u/s). Turning radius grows with speed squared, so a lower cap (~40) makes high-speed steering far easier. |
| `soft_speed` / `soft_drag` | 24 / 0 | Optional brake above `soft_speed`; off by default, like a CS server. Raise `soft_drag` to make speed build more slowly. |
| `max_speed` | 7 | Ground run speed only. Does not cap air speed. |
| `friction` | 5 | Ground only. Never applied on ramps or in air. |

**Tuning while playing:** the Esc menu has a **Movement tuning** panel beside
it with live sliders for top speed, drag start, drag strength, air accelerate,
air speed cap and gravity, each showing m/s and u/s. Changes apply at once and
last until you quit; **Reset to defaults** puts them back. When a set of numbers
feels right, copy them into the defaults in `player/player.gd`.

## The lobby

`levels/lobby.tscn` is where the game starts, and it is **fully authored** --
every wall, pillar, portal and marker is a real node saved in the scene file.
Nothing about it is generated at runtime. Walls are `CSGBox3D` with
`use_collision` on: one node each, drag the handles to resize, no script.

Layout: a main hall with the vendor on a dais in the north-west corner, a portal
room through the north arch holding the tutorial portals, and the level portals
through the south arch. **L** returns here from anywhere.

- `blocks/portal.tscn` -- drag a level scene into `target_level`, type a
  `label`. Leave the target empty and it says "not built yet" rather than
  silently doing nothing. Two are left unwired deliberately, as slots.
- `blocks/vendor.tscn` -- set `vendor_name` and the `lines` array in the
  Inspector. Walk close, press **E** to step through them.

Play order is the `levels` array on `course/course.tscn`, not filenames.

## The level

**Castle Approach** is level 1 and the default: three short carves broken up by
two flat pads, ending at a castle gateway roughly 330m out. Ride a few seconds,
drop onto a pad, hop off it, ride again. Crossing the gate stops the clock and
shows your time, whether it beat your best, and the top speed you hit. **T**
runs it again, **M** moves on. Best times are per-map and in memory only.

Two bits of layout are load-bearing, both learned the hard way:

- **Each pad butts directly against the start of the next ramp, with no gap.**
  Pads are where you can end up stationary, and a standing jump covers far less
  ground than a ride does. A gap there strands anyone who stops, permanently, at
  that checkpoint. Every gap is on the ramp-to-pad side instead, where you
  arrive falling and the pad is a wide target underneath you.
- **Alternating single walls must run left, right, left.** Riding a left wall
  slides you rightwards, so the next thing to catch has to be the right wall.
  Level 1 currently uses "both" walls throughout, but the Novice map alternates
  and the ordering is not arbitrary -- get it backwards and the ramp throws you
  away from the one you are meant to land on.

The finish is a wall spanning the channel with a gateway through it, and the
trigger fills exactly that opening -- so clearing the level means flying through
the gate, and a gate-sized trigger is honest because the wall is the only other
way past. The opening is as wide as the channel plus a margin, and the wall sits
close behind the last segment: riders leave a ramp still carrying sideways
velocity and drift outward all the way to the wall, so a long run-out lets even
a good line wander into stone. The opening runs from the pad floor upward, so a
rider who fell short can walk in.

## Endless

`levels/endless.tscn` (menu → **Endless**) is the one level built at runtime,
by `course/endless.gd`: ramps, pads and goblins laid out from a seed while you
ride, following the rules in `LEVELS.md`, getting harder over the first ~40
pieces. **T** replays the same seed; loading it again rolls a new one (shown in
the HUD). Play it in arcade mode (**G**) so a fall ends the run and the score
counts. `test_endless` checks same-seed determinism, streaming, and that every
generated checkpoint catches a falling player across three seeds.

**Breach walls** (`blocks/breach_wall.gd`): on about 3 in 10 two-wall waves a
cobblestone wall crosses the channel with a blasted hole -- left face, right
face or high centre, ringed in light, smaller the deeper you are. Thread it:
+5 m/s, XP and THREADED!. Miss: you smash through, the stones burst away and it
costs 12% of your speed. No collision -- it checks you crossing its plane -- so
it never stops a run dead. Walls, roof, ribs and castle use a generated
**cobblestone** material (`world/cobble.gd`, cellular noise, triplanar).

Every run starts in the **keep** (`_castle()`): a walled courtyard on the
castle top with towers, braziers and the brief over the gate. Jump through the
gate and you are heading down into the dungeon: from the second wave on, a
vaulted roof closes over the track, and the atmosphere is fully underground
after 450 m of descent (`descent_depth`). The Fireball reaches 55 m at level 1,
+20 m per level, so it does not open fire the moment you spawn.

The track turns for real: some waves arc 25-40 degrees (`turn` on
`blocks/curved_ramp.gd`) and everything after them is built in a rotated frame,
never more than `max_heading` (70) off the start direction. Inside a piece the
coordinates are still "track space" (z = how far along), so checkpoints, the
fall check and distance use `course.progress_of()` rather than world z. Every
~6 pieces a **mob pad** (`_arena`) packs 6-24 goblins onto a wide pad to bhop
through. Mob pads are dressed as a **goblin camp** (`_camp`): a campfire ringed
by extra goblins, tents, crates and a hut along the edges; small pads get a
lookout camp. Camps roll on their own generator, so they never change a seed's
track. Stone **canyon walls** run outboard of every wave; they are scenery,
with no collision. Every fourth deep wave has a cobblestone **arch**
(`stone_arch`, also the castle gate), square to the track and under the roof.

## Auto weapons, XP and the swarm

`player/arsenal.gd` fires every weapon you own by itself (`auto_attack` on the
Player turns that off); the left mouse button fires an aimed shot on top.

**Top speed grows with your level on Endless**: 28 m/s (~1100 u/s) at level 1,
+3.5 m/s per level (`start_speed_cap`, `speed_cap_per_level` on the level),
eased rather than clipped. The HUD shows the current cap under the XP bar.
Hand-built maps are not capped. Waves are ~30% smaller than they were (faces
28 m, `ramp_width`), closer to CS surf next to the wizard. Chests only drift to
you inside 7 m, the first is guaranteed by wave 6, then about 1 wave in 14.
Kills are XP (2 + your speed tier); levels take 30, 59, 96, 141... XP, so each one is harder to reach than the last; each level pauses for a pick of three cards (`ui/level_up.gd`,
keys **1-3** or click), weapons weighted over items.

| Weapon | What it does | Levels buy |
|---|---|---|
| **Fireball** (start) | A fireball at the nearest enemy every 1.4 s, leading movers | more fireballs, faster, +20 m reach |
| **Orbiting Flames** | Flames circle you and burn what they touch | more flames, wider |
| **Fire Nova** | Ring of fire kills everything near you | bigger, more often |
| **Storm Call** | Lightning strikes enemies within 90 m | more strikes |
| **Fire Trail** | Burning ground behind you | wider, burns longer |
| **Cone of Fire** | Breathes fire ahead along your travel, only when something is in it | longer, wider, more often |

Quick Cast speeds all of them; Big Bolts widens every area.

**Wisps** (`blocks/wisp.gd`) never chase. `course/director.gd` hangs packs of
them over the track ahead (`centre_at()` on the level gives the centre line),
each patrolling back and forth across it: moving targets to shoot or thread
between, costing speed if you fly into one. Packs come every ~90 m at the
start, tightening to ~30 m and growing to 5-6 by 3 km. **Bombers** (orange,
pulsing) blow up when you pass within 5 m and throw you sideways -- shot first,
the blast clears the pack around them. **Elites** (big and gold, every 400 m)
take 6 hits and drop a chest, with hit-stop on the kill. Every kill shoves you
`kill_boost` (0.5) m/s forward and shakes the camera; 3+ kills in 2.5 s show a
streak counter. Speed milestones (1000 u/s, 2000...) and passing your saved
best distance are called out on screen.

Under the roof the dungeon is dressed: stone ribs across the vault, torches
bracketed to the walls (alternating sides), red banners. The roof is measured from the highest point of the wave under it (a ridge's
crest included) and comes down from 55 m near the castle to 26 m deep below;
`test_endless` checks it never comes within 20 m of a wave, and no rain
falls under it (`sheltered()`). The fireball sound is synthesised in
`tools/make_sounds.py`: an air rush, low rumble and crackle.
`test_arsenal` checks every weapon kills, gold
levels you up, wisps arrive, the swarm grows, and Endless turns and has mob
pads.

## Arcade score and flow

`player/flow.gd` owns the run score. The **flow multiplier** (1 to 8) rises
while you are fast (above `flow_speed`, 18 m/s) and airborne or surfing, and
drains while you are slow or standing on a pad. A kill adds to it; an arrow hit
or a fall takes it away. Each kill scores `kill_base (100) x flow x speed tier`,
where the speed tier (1-5) comes from your current speed -- so a kill at full
flow and full speed is worth up to 40x one made standing still.

`main.gd` decides how a run ends: with `fall_ends_run` on (the default) a fall
ends the run and restarts it on the same seed; off, a fall sends you to the last
checkpoint and the run ends on a 3-minute clock (`arcade_run_seconds`). Best
scores are saved per map.

**Health** (`player.gd`): 100 HP. Arrows take 8, a wisp touch 12 (elites
24), a bomber blast 20, smashing a breach wall 5. Hits within 0.2 s count once.
It regenerates 3/s after 5 s unhit, and each level-up heals 20. Running out
costs the same as a fall (`died` signal, handled in `main.gd`). You start with
no auto weapon; the first level-up offers one.

**Slide**: Shift on the ground above 8 m/s. Friction nearly off, slopes pull
you along, the camera drops, and starting one kicks +3 m/s (1.2 s cooldown).
Below 8 m/s Shift is still a sprint. **Threading** a breach-wall hole now
gives +12 m/s with an FOV punch. **Floating chests** hang over the channel on
about 1 wave in 7. The Esc menu's **Weather** switch turns off rain, lightning
and thunder together.

**Fire Wave** (`player/fire_wave.gd`, right mouse): a wall of flame rolls 70 m
ahead along your view and burns everything it passes; 4 s cooldown, shown by
the icon right of the speedometer. Zoom moved to middle mouse and Z (bound in
code, so an open editor cannot write `project.godot` back). **Breach-wall
runes** (`blocks/breach_rune.gd`): shoot the glowing mark with your staff,
shotgun or Fire Wave and the wall bursts open; auto weapons ignore it.

**Pixel icons** for every weapon, item and the Fire Wave live in `art/icons/`,
drawn by `python3 tools/make_icons.py` and shown through `ui/icons.gd` on
level-up cards, the chest roll, the item row and the weapon row.

`./run.sh bench` rides Endless with every weapon maxed and prints frame cost.
Lights past 170 m and small props past 320 m are not drawn, the track builds
one piece per tick, and kills drop at most two coins (same gold).

The clock starts when you leave the start (on Endless, when you pass under the
gate), not while you stand in the courtyard. That is also when an **attempt**
counts. The **Hall of Runs** board on the courtyard's left wall shows attempts,
best score, furthest distance, most kills and the last six runs, saved in
`user://scores.cfg` with the bests.

**Particles** come from `player/sparks.gd`: `Sparks.burst()` for hits, kills,
novas and impacts, `Sparks.trail()` for the staff fireball's embers, the Fire
Wave and sliding. Additive GPU particles, no lights.

**Sounds:** the punchy ones (shotgun, shells, fire whoosh, kills, wall crash,
coins, wisp zaps) are CC0 recordings from Kenney's sound packs in
`audio/kenney/`; `audio/sfx.gd` picks a random take and fades long takes out.

## Weapons

Pick in the Esc menu (**Weapon**) or with **1** / **2** at any time.

| Weapon | Fire rate | What it does |
|---|---|---|
| **Staff** | 0.45 s | One fireball, effectively unlimited range. The sniper. |
| **Arcane Shotgun** | 0.8 s | 9 purple bolts in an 8° cone, 45 m range. Each bolt can kill one goblin, so one blast clears a cluster. |

Both fire from `_shoot_fireball()` in `player/player.gd`; the shotgun's pellets
are ordinary `Fireball`s made smaller, purple, short-lived and stretched into
streaks. The first-person shotgun (a double barrel with violet rune bands,
muzzle flash and ejected glowing shells) is built in code by
`_build_shotgun()` in `player/viewmodel.gd`, over the scene's old model. Dials:
`shotgun_cooldown`, `shotgun_pellets`, `shotgun_spread`, `shotgun_range`.

## Chests and items

`blocks/chest.tscn` is a glowing treasure chest. Ride through it (a 4 m
distance check, so it is fair at speed) and `ui/loot_roll.gd` takes over:

1. The game pauses and a reel of item cards spins, slowing over ~3 s. Each card
   ticks as it crosses the centre marker and tints the band behind it.
2. The reel stops, then the band **charges up through the rarity tiers** --
   common, rare, epic, legendary -- as far as the tier you won, rising in pitch.
3. Reveal: a flash in the rarity colour, the item name and its stack count.
   Epic shakes the screen a little; legendary shakes it hard, with thunder.
   A legendary often sits right next to the winner, as a near miss.

Click or space skips the spin; click again (or wait 2.6 s) to continue. The
prize is rolled **before** the reel moves, so skipping never changes it. Held
items show as coloured chips at the bottom left and **reset when a run starts**.

Odds are 60 / 27 / 10 / 3 % (common / rare / epic / legendary). A chest's `luck`
shifts weight toward the top tiers, and the endless track raises it the deeper
you go. In the endless track a chest comes on the 3rd ramp, then on ~15% of
ramps (on the ramp face, mid-height) and half of the pads. Chests roll on their
own random generator, so they never change the track a seed builds.

| Item | Rarity | Effect (per stack) |
|---|---|---|
| Swift Boots | common | +4% air strafe gain and top speed |
| Quick Cast | common | fire 10% faster |
| Thick Robe | common | arrows cost 25% less speed |
| Gold Magnet | common | +60% coin pull range |
| Big Bolts | rare | bolts 35% bigger, easier to land |
| Extra Pellets | rare | +3 shotgun bolts |
| Flow Keeper | rare | multiplier drains 30% slower |
| Double Jump | epic | one extra jump in the air (not while on a ramp) |
| Piercing Bolts | epic | bolts pass through 2 more goblins |
| Chain Lightning | legendary | every kill zaps the 2 nearest goblins |
| Phoenix Feather | legendary | once per run, a killing blow leaves you at 30 HP |
| Ember Boots | rare | sliding drops fire patches (the Fire Trail, at least level 1) |
| Second Wind | common | threading a hole or breaking a wall heals 15 |
| Vampiric Bolts | rare | every kill heals 1 |
| Momentum | rare | weapons fire 20% faster above 40 m/s |
| Rune Breaker | common | breaking a wall sets off a fire nova (18 m, +6 m a stack) |
| Glass Cannon | epic | +50% weapon area, 30 less max HP (never below 20) |
| Lucky Coin | common | +0.2 chest luck |

**Adding an item:** add a row to `ITEMS` in `player/items.gd`, then read
`player.item("your_id")` (the stack count) wherever it should take effect.
The existing effects live in `player.gd` (movement, cooldowns, hits, chain),
`fireball.gd` (pierce), `flow.gd` (Flow Keeper) and `blocks/coin.gd` (magnet).

## Menu, rain and atmosphere

The Esc menu pauses the game and is also the title screen. Everything is on one
page, nothing nested: Arcade, Chill Surf (endless, no score), Lobby, Quickplay,
a **Rain** switch, the **Weapon** picker, Maps, Settings (volume) and, beside it,
the movement tuning panel.

`world/atmosphere.gd` runs the weather: a storm with rain, lightning and thunder
on the castle top, fading into dark fog, torchlight and dripping as the endless
track descends. The Rain switch turns off the rain particles and rain sound;
lightning stays.

## Third person and the wizard

**V** toggles; third person is the default.

In **first person** you see `player/viewmodel.tscn`: a gloved hand holding the
current weapon -- the staff (faceted crystal in gold prongs, soft blue glow) or
the shotgun (gold flared muzzle, purple crystals). It trails mouse turns, tilts
into strafes, bobs on foot, tucks in at speed and kicks back when you fire. Its
materials skip the depth test, so it never clips into a ramp you are pressed
against, and it scales with the speed FOV so it stays the same size on screen.
In third person the wizard still carries the staff whichever weapon you pick. The player tilts the whole model
onto the ramp face (`model_bank`) and leans it into the strafe (`model_lean`) --
without that, standing bolt upright on a 52° wall reads as stuck to it rather
than carving. First person is still the more precise way to ride.

`player/wizard.tscn` is an authored rig -- every mesh, pivot and material is an
ordinary node you can select, retexture or swap. `wizard.gd` only poses it; it
builds nothing. The script deliberately does **not** animate in the editor,
because posing real saved nodes there would bake whatever frame you saved on.

It animates procedurally rather than playing baked clips, because every pose is
a function of live state: the cloak and hat streaming and fluttering faster the
quicker you go, arms tucked when idle and thrown wide to balance while a ramp is
holding you, the staff swung back out of the way at speed. A canned loop cannot
know any of that, so it reads as a puppet sliding around.

On the ground it runs properly: hips swing, **knees fold on the back half of the
stride** (a straight leg swinging backwards reads as a mannequin being dragged),
the shoulders twist against the hips and the head holds its line against the
shoulders. That last pair is cheap and is most of what makes a run look like a
run. Stride length is fixed so the cycle speeds up with you rather than the feet
skating. Landing squashes the body briefly. In the air the legs stop cycling and
brace instead.

Cloak and hat are both two-segment, and the lower half lags the upper, so they
bend into a curve rather than swinging as one rigid slab.

`ui/speed_lines.tscn` draws radial streaks rushing outward past about 18 m/s,
mostly while airborne. Surf has no other cue for speed once the scenery is far
away -- FOV widens, but the world can be empty for hundreds of metres, so 800
and 2500 u/s otherwise look nearly identical.

## Tests

Headless, no window needed:

    ./run.sh test

- `test_combat` checks goblins fire, arrows cost speed, fireballs aim and kill,
  coins drop and get collected at speed, firing works *while surfing*, and a
  shot carries 300m. Each of these fails silently otherwise -- an archer that
  never shoots looks exactly like one out of range, and a fireball that dies on
  spawn looks exactly like a missed shot.
- `test_wizard` checks every pivot the animation script poses still exists in
  the rig, and that the run cycle and riding pose are genuinely different
  shapes. A renamed pivot otherwise leaves the wizard frozen mid-pose, which is
  impossible to diagnose from a screenshot.
- `test_lobby` checks the lobby loads first, the spawn is solid ground, the
  portals are wired, the vendor talks, and walking into a portal travels.
- `test_blocks` loads every block scene, checks it builds, and checks the pads
  actually move the player. A pad that silently does nothing looks exactly like
  one you placed slightly wrong, which is miserable to debug in the editor.
- `test_level` checks Level 1 structurally: every checkpoint must catch a player
  who simply falls from it, and the gate must fire when crossed. It is
  deliberately not a surf AI -- a bot good enough to play a platforming level is
  its own project, and when it fails you cannot tell whether the level or the
  bot is at fault. That ambiguity hid a reversed zigzag here for several runs.
- `test_surf` drives the whole loop (spawn, walk off, ride) on Novice; ~1100 u/s.
- `test_climb` checks the invariant that makes the game playable: strafing
  up-slope must hold or gain altitude, or every segment is an inevitable slide
  into the gap. y should rise slowly while vz stays at 30.
- `test_speed` rides Velocity with an optimal-strafe bot and prints the top
  speed it reaches.
- `test_endless` checks the seeded track: same seed same track, every
  checkpoint catches a fall, towers and platforms stay clear of the surf line,
  enemies keep increasing, no snags on any ramp shape, torches only below the
  castle top, and streaming builds ahead and frees behind. It takes ~7 minutes.
- `test_flow` checks the flow multiplier and kill scoring.
- `test_modes` checks story respawns, arcade run endings (clock and fall), best
  scores, and that the fall score card clears itself.
- `test_menu` checks the menu pauses and unpauses, every map has a button, and
  the tuning sliders, rain switch, weapon picker and first-person view work.
- `test_items` checks chest odds and luck, that a chest gives exactly one item,
  the full loot roll (pause, spin, the card under the marker is the prize,
  unpause), every item's effect, chests on the endless track, and that a new
  run clears the inventory.

Tests pick maps with `SurfCourse.index_of("name")`, never a bare index -- adding
a map shifts every index after it, and an index-based test goes on passing while
silently measuring the wrong course. They also respawn *after* rebuilding, since
the scene spawns the player on the default map first.

The bots are worth understanding before trusting them. A bot holding a fixed
yaw sits exactly perpendicular to its own velocity, where the strafe only
cancels gravity and speed pins to a constant -- that looks like a broken map but
is a broken bot. `test_speed` instead re-aims every tick to sit just inside
`velocity.dot(wish_dir) < air_cap`, which is the window a human is hunting with
the mouse, and it narrows as 1/v. That is why surf gets harder the faster you go.

## Not done yet

- More classes (a knight with a bunnyhop-in spin attack is the next idea).
- Third-person model holding the shotgun.
- Big goblin crowds on the track for the shotgun to clear.
- Goblins fighting each other on the ground.
- Wizard is primitives (`player/wizard.gd`), swap freely -- the collider is a
  plain capsule and nothing depends on the art.

`ARCADE_PLAN.md` holds the original plan for the flow score, towers and floating
platforms.
