# Critter Rally (prototype)

A Godot 4.5 prototype of a 3D racer where you ride a big critter around a floating track full of gaps.
The focus is the **riding feel**: a heavy mount that builds momentum, keeps it through jumps, turns wide at speed,
and lets you redirect all that speed by kicking off walls.

## Controls
| Action | Keyboard | Gamepad |
|---|---|---|
| Accelerate | W / Up | RT |
| Brake / reverse | S / Down | LT (or B) |
| Steer | A D / Left Right | Left stick / D-pad |
| Sprint (all fours, uses stamina) | Shift / L | X |
| Tongue (hold to swing on posts) | E / J | RB / LB |
| Jump / wall kick | Space / K | A |
| Respawn at checkpoint | T | Y |
| Restart race | R | Back |
| Toggle help | H / F1 | |
| Quit | Esc | |

## Mechanics
- **Momentum:** acceleration tapers off toward top speed; steering hard at speed scrubs a little speed; airborne you keep your speed.
- **Jump:** hold for a higher jump, tap for a hop. Coyote time and input buffering make timing forgiving.
- **Wall kick:** jump into a wall and the critter grabs it for a moment (yellow bar). Press jump again to kick off.
  You keep (slightly increase) your speed. Hold left/right while kicking to choose the direction: that's how you take
  the 90-degree corners without slowing down.
- **Boost pads on walls (orange):** wall-kick off them for a big speed boost.
- **Sprint & stamina:** the critter normally runs upright on its hind legs. Hold sprint and it leans forward onto all
  fours and runs faster, draining stamina. Stamina refills after a short pause; if you drain it completely the critter is
  out of breath: slower, can't sprint, and the bar refills much more slowly.
- **Tongue slingshot:** lash your critter's tongue at a rival ahead: you're yanked forward with a boost and they lose
  speed (and spin out briefly). Lash a pink-topped **tongue post** on the inside of a corner and hold the button to swing
  round it; let go to fling out with a boost. Rivals do all of this to you too.
- **Rivals:** three AI critters (Bramble, Plum, Soot) race you; your position is shown top right.
- **Floor boost pads:** run over them for a short boost.
- Fall off and you respawn at the last checkpoint with a rolling start. 3 laps, lap/best times shown.

## Project layout
- `scripts/critter.gd` – movement controller (all the tuning values are exported at the top)
- `scripts/critter_visual.gd` – primitive critter + rider, gallop/lean/squash animation, particles
- `scripts/chase_camera.gd` – chase cam (lag, speed FOV, shake)
- `scripts/level.gd` – builds the track from boxes/wedges, checkpoints, boost pads
- `scripts/main.gd` – input map, environment, race loop
- `scripts/hud.gd`, `scripts/sfx.gd` – HUD and procedurally generated sound effects
- `tests/bot.gd` – headless test pilot: `godot --headless --path . -- --bot` drives 3 laps and logs it

## Export
`godot --headless --path . --export-release "Windows Desktop" build/CritterRally.exe` (needs the 4.5.1 export templates).
