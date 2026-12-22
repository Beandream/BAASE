# Player movement integration

The player controller is the owner of its velocity and movement state. Other gameplay systems should observe the public API below rather than writing `velocity` or `is_sliding` directly.

## Read movement state

- `get_movement_mode()` returns `MovementMode.GROUNDED`, `MovementMode.AIRBORNE`, or `MovementMode.SLIDING`.
- `is_grounded()` reports whether the controller is on a walkable floor.
- `get_horizontal_speed()` returns horizontal speed in world units per second.
- `movement_mode_changed(mode)` emits when the mode changes. Query `get_movement_mode()` after connecting to get the current value; the signal is not an initial-state notification.

```gdscript
func _ready() -> void:
    player.movement_mode_changed.connect(_on_movement_mode_changed)

func _on_movement_mode_changed(mode: int) -> void:
    if mode == player.MovementMode.SLIDING:
        print("Player started sliding")
```

## Apply external motion

Both methods queue world-space motion for the next physics tick and add to existing momentum:

- `apply_external_impulse(impulse)` applies a one-time velocity change, suitable for a bounce pad or knockback.
- `queue_external_acceleration(acceleration)` applies acceleration for the next physics tick. Call it each physics tick while a continuous force, such as wind, is active.

```gdscript
# One-shot bounce or knockback
player.apply_external_impulse(Vector3.UP * 7.0)

# Continuous wind, called from the area's _physics_process
player.queue_external_acceleration(wind_acceleration)
```

These methods do not replace player input, jumping, sliding, or wall-kick logic. The controller still applies its own gravity, steering, and friction.
