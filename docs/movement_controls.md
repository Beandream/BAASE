# Movement prototype controls

## Controls

| Action | Input |
| --- | --- |
| Move | W / A / S / D or arrow keys |
| Jump / wall kick | Space |
| Sprint | Shift |
| Slide | Hold C |
| Look | Mouse |
| Zoom camera in / out | Mouse wheel up / down |
| Toggle mouse capture | Escape |

Movement is relative to camera yaw. A wall kick uses Space while touching a wall or within the wall-contact grace window. Holding C keeps the player sliding, including when landing, if there is enough speed.

## Main tuning values

These values are exported by `player/player.gd` and can be adjusted on the Player instance in the Godot Inspector.

| Setting | Default | Purpose |
| --- | ---: | --- |
| Move speed | 6.0 | Normal ground movement speed |
| Sprint speed | 10.0 | Speed while sprinting |
| Acceleration | 25.0 | Ground steering response |
| Friction | 30.0 | Ground slowdown without input |
| Max step height | 0.4 | Maximum small lip the grounded step assist clears |
| Jump velocity | 8.5 | Regular jump launch speed |
| Gravity multiplier | 2.2 | Gravity strength applied by the controller |
| Jump buffer time | 0.15 s | Early jump input grace period |
| Slide entry boost | 1.25× | Speed multiplier when a slide begins |
| Slide friction | 2.0 | Speed loss while sliding |
| Slide slope acceleration | 1.25× | Downhill acceleration multiplier |
| Wall-kick upward velocity | 8.5 | Vertical launch from a wall kick |
| Wall-kick outward speed | 6.0 | Push away from the wall |
| Wall-contact grace time | 0.2 s | Time after leaving a wall during which a kick remains available |
| Feedback volume | -14 dB | Baseline movement effect volume |

## Test scenes

Open a scene and press **F6** to run it:

- `movement_test.tscn` — jump, slide, wall-kick combo course and height tower.
- `movement_base_test.tscn` — compact base with a second floor and access ramp.
- `movement_slope_test.tscn` — open ground with mild, moderate, and steep slopes.
