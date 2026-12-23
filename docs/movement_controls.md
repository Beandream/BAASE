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

## Island flight (`Main.tscn`)

Walk to the steering helm and press **E** to pilot the main island. Press **E** again to stop and leave the helm.

| Action | Input |
| --- | --- |
| Move forward / reverse | W / S |
| Steer left / right | A / D |
| Rise / descend | Space / C |
| Zoom camera | Mouse wheel (farther out while flying) |

Flight is currently unlimited and stops when the player leaves the helm. The camera can zoom much farther out while piloting, and falling below the landmass respawns the player at the starting point. Nearby floating cloud banks are visual-only and have no collision or flight penalty.

## Island mooring and bridges (`Main.tscn`)

Aim at an upper surface of any connected island and press **F** to place an anchor. Aim at a nearby unattached island's upper surface and press **F** again to moor it and build a walkable bridge. Existing anchors and walkable surfaces across the full connected island chain count for range, so additions can extend the chain. Right-click cancels a pending anchor. The span must be close enough, non-overlapping, and level enough for the player to cross. Islands keep their current position and orientation; the bridge and islands travel with the main landmass.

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
