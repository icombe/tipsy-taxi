# Tipsy Taxi v2 (Godot 3D)

**Tipsy Taxi** is a third-person arcade driving game made in **Godot 4** where you play a *drunk taxi driver* chasing a high score.

> This is the **v2 polish branch** (`v2-polish`), a separate copy of the game. The original 4.6 build lives untouched in `tipsy-taxi-(4.6)`.

## The loop
1. Find the passenger (follow the arrow / minimap), pull up and pick them up.
2. Race the fare timer to the glowing gold drop-off beacon. The timer is based on trip distance, so long trips get more time.
3. Get paid: base fare + time bonus + tip, multiplied by **impairment**, your **fare streak** and your **wanted level**.
4. Miss a fare and you get a **strike**. Three strikes and the shift is over. Get busted by the cops and it's over too.

## Systems
- **Impairment = multiplier.** Drink (E / Left Mouse) to raise your multiplier. The car gets wobblier, and above ~55% impairment the police start to notice.
- **Wanted level (1–5 stars).** Heat comes from drunk driving, hitting pedestrians and smashing stuff. Each star brings more cops and raises the score multiplier (+25% per star).
  - **Busted:** stay slow near a cop for too long and the bust meter fills.
  - **Evade:** get well clear of every cop and stay away to drop a star and earn an escape bonus.
  - **Fight back:** ram cops to wreck them for big points.
- **Style combos.** Drifts, airtime, near-misses, smashing props and grabbing pickups all chain into a combo (up to x6). It banks after 3 s of no new stunts. A hard crash drops the whole chain.
- **Drift boost.** Hold the handbrake through a corner to charge a level I (blue sparks) or level II (orange sparks) boost, then release it.
- **Pickups.** Cash (style points), clocks (+6 s on the current fare) and nitro cans (instant boost) are scattered around town and respawn.
- **Physics props.** Cones, boxes, benches, lamp posts, hay bales, parked cars and more can all be knocked around and scored.
- **Ranks.** Rookie Cabbie → Night Owl → Road Menace → Public Nuisance → Tipsy Legend → Taxi Deity. Higher ranks mean tighter fare timers.
- **Records.** The best score, most fares and shifts worked are saved and shown on the title screen. Audio volumes are saved too.

## Controls
| Action | Key |
| --- | --- |
| Drive / steer | WASD or arrow keys |
| Handbrake / drift | Space |
| Drink | E or Left Mouse |
| Look around | Hold Right Mouse |
| Reset car | R |
| Horn | H |

## Project layout
- `Scripts/Autoloads/`: `GameState` (heat, combos, strikes, ranks, save file), `Sfx` (procedural sound effects), `Fx` (particle bursts), plus the original `ScoreManager`, `GlobalActions` and `DeliveryTimer`.
- `Scripts/Car/`: arcade car controller (sphere-based) and chase camera (speed FOV, shake, collision).
- `Scripts/Police/`: police car AI and the spawn/chase/bust/evade manager.
- `Scripts/World/`: road graph sampler, world dresser (turns static props into physics props, paints road markings, spawns pickups) and pickups.
- `Scripts/NPC/`: passengers, fares and drop-off zones.
- `Scripts/GUI/`: HUD (wanted stars, combo box, speedometer, minimap, banners), score popups, game-over stats.

## Tech
- Engine: **Godot 4.6+** (Forward+)
- Art: Kenney-style low-poly assets
