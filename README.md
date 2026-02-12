# Tipsy Taxi (Godot 3D)

**Tipsy Taxi** is a third-person 3D driving game made in **Godot** where you play a *drunk taxi driver* chasing the highest score.

## Premise
Pick up passengers, deliver them fast, and stay as impaired as possible without blowing the run.

## Objective
Get the **highest score** by:
- Delivering the **most passengers**
- In the **lowest total time**
- While maintaining the **highest level of impairment**

## Core Score System
- **Impairment = Score Multiplier**
  - The more impaired you are, the bigger your multiplier.
  - Driving poorly risks crashes, penalties, missed pickups, or run-ending failures (depending on mode rules).

## Game Modes
### Endless / Arcade (First Mode)
- Infinite loop of pickups and drop-offs
- Your goal is to keep the run alive and push score as high as possible
- Difficulty ramps over time (traffic, tighter timers, more complex routes, etc.)

## Controls (Planned)
- Drive: WASD / Left Stick
- Brake/Reverse: S / Trigger
- Handbrake: Space / Button
- Camera: Mouse / Right Stick
- Interact (Pickup/Dropoff): E / Button

## Tech
- Engine: **Godot (3D)**
- Perspective: **Third-person chase camera**
- Focus: Responsive arcade driving + impairment mechanics

## Roadmap (High-Level)
- [ ] Arcade loop: spawn → pickup → deliver → score
- [ ] Impairment meter + multiplier tuning
- [ ] UI: timer, multiplier, passengers delivered, streak
- [ ] Difficulty scaling + hazards
- [ ] Leaderboard / high score save

## License
TBD.