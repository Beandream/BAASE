extends CharacterBody3D

## High-level locomotion mode for other gameplay systems to observe.
enum MovementMode { GROUNDED, AIRBORNE, SLIDING }
signal movement_mode_changed(mode: MovementMode)

@export_group("Movement")
@export var move_speed: float = 6.0
@export var sprint_speed: float = 10.0
@export var acceleration: float = 25.0
@export var friction: float = 30.0
@export var rotation_speed: float = 10.0
@export_range(0.0, 0.6, 0.05) var max_step_height: float = 0.4

@export_group("Jump & Gravity")
@export var jump_velocity: float = 8.5
@export var gravity_multiplier: float = 2.2
@export var air_friction: float = 4.0
@export var jump_buffer_time: float = 0.15

@export_group("Slide")
@export var slide_entry_boost_multiplier: float = 1.25
@export var slide_min_speed: float = 2.0
@export var slide_steering: float = 2.5
@export var slide_friction: float = 2.0
@export var slide_slope_acceleration_multiplier: float = 1.25
@export var slide_collision_height: float = 1.1

@export_group("Wall Kick")
@export var wall_kick_upward_velocity: float = 8.5
@export var wall_kick_outward_speed: float = 6.0
@export var wall_kick_tangent_retention: float = 0.9
@export var wall_kick_grace_time: float = 0.2

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var min_pitch_deg: float = -70.0
@export var max_pitch_deg: float = 45.0

@export_group("Camera Zoom")
@export var zoom_step: float = 1.0
@export var min_zoom: float = 2.0
@export var max_zoom: float = 15.0
@export var zoom_speed: float = 5.0

@export_group("Movement Feedback")
@export_range(-30.0, 0.0) var feedback_volume_db: float = -14.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var visual: Node3D = $Visual
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var target_zoom: float = 8.0
var is_sliding: bool = false
var jump_buffer_remaining: float = 0.0
var wall_contact_grace_remaining: float = 0.0
var last_wall_normal: Vector3 = Vector3.ZERO
var wall_kick_available: bool = false
var wall_kick_consumed: bool = false
var standing_collision_transform: Transform3D
var standing_visual_transform: Transform3D
var standing_capsule_height: float = 2.0
var _pending_external_impulse: Vector3 = Vector3.ZERO
var _pending_external_acceleration: Vector3 = Vector3.ZERO
var _controls_enabled: bool = true
var _default_camera_collision_mask: int = 1
var _last_published_movement_mode: MovementMode = MovementMode.AIRBORNE
var jump_dust: CPUParticles3D
var landing_dust: CPUParticles3D
var slide_puff: CPUParticles3D
var wall_kick_burst: CPUParticles3D
var slide_trail: CPUParticles3D
var jump_audio: AudioStreamPlayer3D
var landing_audio: AudioStreamPlayer3D
var slide_audio: AudioStreamPlayer3D
var wall_kick_audio: AudioStreamPlayer3D

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_default_camera_collision_mask = camera_arm.collision_mask
	standing_collision_transform = collision_shape.transform
	standing_visual_transform = visual.transform

	if collision_shape.shape is CapsuleShape3D:
		var capsule := collision_shape.shape.duplicate() as CapsuleShape3D
		collision_shape.shape = capsule
		standing_capsule_height = capsule.height

	_last_published_movement_mode = get_movement_mode()
	_setup_movement_feedback()

func get_movement_mode() -> MovementMode:
	if is_sliding:
		return MovementMode.SLIDING
	return MovementMode.GROUNDED if is_on_floor() else MovementMode.AIRBORNE

func is_grounded() -> bool:
	return is_on_floor()

func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

## Add an immediate velocity change without replacing controller-managed momentum.
func apply_external_impulse(impulse: Vector3) -> void:
	_pending_external_impulse += impulse

## Queue acceleration for the next physics tick; call each tick for a continuous force.
func queue_external_acceleration(acceleration: Vector3) -> void:
	_pending_external_acceleration += acceleration

## Pause locomotion while another system controls the player, such as a vehicle helm.
func set_controls_enabled(enabled: bool) -> void:
	if _controls_enabled == enabled:
		return

	_controls_enabled = enabled
	if not enabled:
		if is_sliding:
			_end_slide()
		velocity = Vector3.ZERO
		jump_buffer_remaining = 0.0

## Change the furthest camera zoom another system can request.
func set_camera_max_zoom(new_max_zoom: float) -> void:
	max_zoom = maxf(new_max_zoom, min_zoom)
	target_zoom = clampf(target_zoom, min_zoom, max_zoom)

func set_camera_zoom(new_zoom: float) -> void:
	target_zoom = clampf(new_zoom, min_zoom, max_zoom)

func set_camera_zoom_step(new_zoom_step: float) -> void:
	zoom_step = maxf(new_zoom_step, 0.01)

func set_camera_collision_enabled(enabled: bool) -> void:
	camera_arm.collision_mask = _default_camera_collision_mask if enabled else 0

## Return the player to a safe transform and clear stale movement state.
func respawn_at(spawn_transform: Transform3D) -> void:
	if is_sliding:
		_end_slide()
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	_pending_external_impulse = Vector3.ZERO
	_pending_external_acceleration = Vector3.ZERO
	jump_buffer_remaining = 0.0
	wall_contact_grace_remaining = 0.0
	last_wall_normal = Vector3.ZERO
	wall_kick_available = false
	wall_kick_consumed = false
	_controls_enabled = true

func _setup_movement_feedback() -> void:
	var dust_color := Color(0.82, 0.78, 0.66, 0.85)
	jump_dust = _create_particle_effect("JumpDust", dust_color, 12, 0.28, 1.0, 2.2, 55.0, Vector3(0, -2.0, 0), true)
	landing_dust = _create_particle_effect("LandingDust", dust_color, 18, 0.36, 1.2, 3.0, 65.0, Vector3(0, -2.6, 0), true)
	slide_puff = _create_particle_effect("SlidePuff", dust_color, 14, 0.25, 1.0, 2.8, 70.0, Vector3(0, -2.0, 0), true)
	wall_kick_burst = _create_particle_effect("WallKickBurst", Color(0.38, 0.78, 1.0, 0.95), 12, 0.22, 1.5, 3.5, 50.0, Vector3(0, -1.0, 0), true)
	slide_trail = _create_particle_effect("SlideTrail", Color(0.78, 0.86, 0.72, 0.55), 20, 0.28, 0.2, 0.9, 50.0, Vector3(0, -0.5, 0), false)
	slide_trail.position = Vector3(0, -0.75, 0.35)

	jump_audio = _create_audio_player("JumpPop", "res://assets/audio/jump_pop.wav", feedback_volume_db - 5.0)
	landing_audio = _create_audio_player("LandingThud", "res://assets/audio/landing_thud.wav", feedback_volume_db - 7.0)
	slide_audio = _create_audio_player("SlideWhoosh", "res://assets/audio/slide_whoosh.wav", feedback_volume_db - 3.0)
	wall_kick_audio = _create_audio_player("WallKickPop", "res://assets/audio/wall_kick_pop.wav", feedback_volume_db)

func _create_particle_effect(node_name: String, tint: Color, amount: int, lifetime: float, velocity_min: float, velocity_max: float, spread: float, particle_gravity: Vector3, one_shot: bool) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = node_name
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = one_shot
	particles.explosiveness = 1.0 if one_shot else 0.0
	particles.local_coords = false
	particles.emitting = false

	particles.direction = Vector3.UP
	particles.spread = spread
	particles.initial_velocity_min = velocity_min
	particles.initial_velocity_max = velocity_max
	particles.gravity = particle_gravity
	particles.scale_amount_min = 0.55
	particles.scale_amount_max = 1.1
	particles.color = tint

	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.12
	particle_mesh.height = 0.24
	var mesh_material := StandardMaterial3D.new()
	mesh_material.albedo_color = tint
	mesh_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tint.a < 1.0:
		mesh_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_mesh.material = mesh_material
	particles.mesh = particle_mesh
	particles.position = Vector3(0, -0.75, 0)
	add_child(particles)
	return particles

func _create_audio_player(node_name: String, stream_path: String, volume: float) -> AudioStreamPlayer3D:
	var audio := AudioStreamPlayer3D.new()
	audio.name = node_name
	audio.stream = load(stream_path)
	audio.volume_db = volume
	audio.unit_size = 8.0
	audio.max_distance = 40.0
	add_child(audio)
	return audio

func _emit_particles(particles: CPUParticles3D, at_position: Vector3) -> void:
	particles.global_position = at_position
	particles.emitting = false
	particles.restart()
	particles.emitting = true

func _play_jump_feedback() -> void:
	_emit_particles(jump_dust, global_position + Vector3.DOWN * 0.9)
	jump_audio.play()

func _play_landing_feedback() -> void:
	_emit_particles(landing_dust, global_position + Vector3.DOWN * 0.9)
	landing_audio.play()

func _play_slide_feedback() -> void:
	_emit_particles(slide_puff, global_position + Vector3.DOWN * 0.65)
	slide_audio.play()

func _play_wall_kick_feedback() -> void:
	var effect_position := global_position - last_wall_normal * 0.45 + Vector3.UP * 0.25
	_emit_particles(wall_kick_burst, effect_position)
	wall_kick_audio.play()

func _unhandled_input(event: InputEvent) -> void:
	# Toggle mouse capture with Escape (ui_cancel)
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	# Zoom camera with mouse wheel
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom = clamp(target_zoom - zoom_step, min_zoom, max_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom = clamp(target_zoom + zoom_step, min_zoom, max_zoom)

	
	# Orbit camera when mouse is captured
	if event is InputEventMouseMotion:
		camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		camera_pivot.rotation.x -= event.relative.y * mouse_sensitivity
		camera_pivot.rotation.x = clamp(
			camera_pivot.rotation.x,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)
		camera_pivot.rotation.z = 0.0

func _process(delta: float) -> void:
	# Smoothly interpolate spring arm length toward target zoom
	camera_arm.spring_length = lerp(camera_arm.spring_length, target_zoom, zoom_speed * delta)


func _physics_process(delta: float) -> void:
	if not _controls_enabled:
		velocity = Vector3.ZERO
		return

	velocity += _pending_external_impulse
	_pending_external_impulse = Vector3.ZERO
	velocity += _pending_external_acceleration * delta
	_pending_external_acceleration = Vector3.ZERO

	var was_on_floor := is_on_floor()
	if not was_on_floor:
		velocity.y -= gravity * gravity_multiplier * delta

	var input_dir := Input.get_vector("strafe_left", "strafe_right", "forward", "backward")
	var direction := Vector3(input_dir.x, 0.0, input_dir.y)
	direction = direction.rotated(Vector3.UP, camera_pivot.global_rotation.y).normalized()

	if Input.is_action_just_pressed("jump"):
		jump_buffer_remaining = jump_buffer_time
	else:
		jump_buffer_remaining = maxf(jump_buffer_remaining - delta, 0.0)

	if not is_sliding and Input.is_action_just_pressed("slide") and is_on_floor():
		if Vector2(velocity.x, velocity.z).length() >= slide_min_speed:
			_begin_slide()

	var wall_kicked_this_frame := false
	if is_sliding:
		_steer_slide(direction, delta)
		_apply_slide_friction_and_slope(delta)

		if jump_buffer_remaining > 0.0 and is_on_floor() and _can_stand_up():
			_end_slide()
			velocity.y = jump_velocity
			jump_buffer_remaining = 0.0
			_play_jump_feedback()
		elif jump_buffer_remaining > 0.0 and _can_wall_kick() and _can_stand_up():
			_end_slide()
			_perform_wall_kick()
			jump_buffer_remaining = 0.0
			wall_kicked_this_frame = true
		elif not Input.is_action_pressed("slide") and _can_stand_up():
			_end_slide()
	else:
		if jump_buffer_remaining > 0.0 and is_on_floor():
			velocity.y = jump_velocity
			jump_buffer_remaining = 0.0
			_play_jump_feedback()
		elif jump_buffer_remaining > 0.0 and _can_wall_kick():
			_perform_wall_kick()
			jump_buffer_remaining = 0.0
			wall_kicked_this_frame = true

		if not wall_kicked_this_frame:
			var target_speed: float = sprint_speed if Input.is_action_pressed("sprint") else move_speed
			if direction != Vector3.ZERO:
				var current_forward_speed := maxf(Vector3(velocity.x, 0.0, velocity.z).dot(direction), 0.0)
				target_speed = maxf(target_speed, current_forward_speed)
				velocity.x = move_toward(velocity.x, direction.x * target_speed, acceleration * delta)
				velocity.z = move_toward(velocity.z, direction.z * target_speed, acceleration * delta)

				var target_angle: float = atan2(-direction.x, -direction.z)
				visual.rotation.y = lerp_angle(visual.rotation.y, target_angle, rotation_speed * delta)
			else:
				var active_friction := friction if is_on_floor() else air_friction
				velocity.x = move_toward(velocity.x, 0.0, active_friction * delta)
				velocity.z = move_toward(velocity.z, 0.0, active_friction * delta)

	var vertical_speed_before_move := velocity.y
	if was_on_floor:
		_try_step_up(delta)
	move_and_slide()

	if not was_on_floor and is_on_floor() and vertical_speed_before_move < -2.0:
		_play_landing_feedback()
	if not is_sliding and not was_on_floor and is_on_floor() and Input.is_action_pressed("slide"):
		if Vector2(velocity.x, velocity.z).length() >= slide_min_speed:
			_begin_slide()
	_update_wall_kick_contact(delta)
	slide_trail.emitting = is_sliding
	var movement_mode := get_movement_mode()
	if movement_mode != _last_published_movement_mode:
		_last_published_movement_mode = movement_mode
		movement_mode_changed.emit(movement_mode)

func _try_step_up(delta: float) -> bool:
	if max_step_height <= 0.0 or velocity.y > 0.01:
		return false

	var horizontal_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if horizontal_motion.length_squared() <= 0.000001:
		return false

	var start_transform := global_transform
	var forward_collision := KinematicCollision3D.new()
	if not test_move(start_transform, horizontal_motion, forward_collision):
		return false
	if forward_collision.get_normal().dot(Vector3.UP) >= cos(floor_max_angle):
		return false

	var move_direction := horizontal_motion.normalized()
	var backoff_distance := maxf(safe_margin * 2.0, 0.05)
	var lift_transform := start_transform.translated(-move_direction * backoff_distance)
	if test_move(lift_transform, Vector3.UP * max_step_height):
		return false

	var raised_transform := lift_transform.translated(Vector3.UP * max_step_height)
	var probe_distance := maxf(max_step_height * 2.0, 0.6)
	var probe_motion := move_direction * probe_distance
	if test_move(raised_transform, probe_motion):
		return false

	var landing_transform := raised_transform.translated(probe_motion)
	var floor_collision := KinematicCollision3D.new()
	if not test_move(landing_transform, Vector3.DOWN * (max_step_height + 0.05), floor_collision):
		return false
	if floor_collision.get_normal().dot(Vector3.UP) < cos(floor_max_angle):
		return false

	var step_height := max_step_height + floor_collision.get_travel().y
	if step_height < 0.02 or step_height > max_step_height + 0.01:
		return false

	global_position += Vector3.UP * (step_height + 0.01)
	return true

func _update_wall_kick_contact(delta: float) -> void:
	if is_on_wall():
		last_wall_normal = get_wall_normal().normalized()
		wall_contact_grace_remaining = wall_kick_grace_time
		if not wall_kick_consumed:
			wall_kick_available = true
	else:
		wall_contact_grace_remaining = maxf(wall_contact_grace_remaining - delta, 0.0)
		wall_kick_consumed = false
		if wall_contact_grace_remaining <= 0.0:
			wall_kick_available = false

func _can_wall_kick() -> bool:
	return wall_kick_available and wall_contact_grace_remaining > 0.0 and not last_wall_normal.is_zero_approx()

func _perform_wall_kick() -> void:
	var wall_normal := Vector3(last_wall_normal.x, 0.0, last_wall_normal.z).normalized()
	if wall_normal.is_zero_approx():
		return

	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var tangent_velocity := horizontal_velocity - wall_normal * horizontal_velocity.dot(wall_normal)
	var kicked_velocity := tangent_velocity * wall_kick_tangent_retention + wall_normal * wall_kick_outward_speed
	velocity.x = kicked_velocity.x
	velocity.z = kicked_velocity.z
	velocity.y = maxf(velocity.y, wall_kick_upward_velocity)

	var target_angle := atan2(-kicked_velocity.x, -kicked_velocity.z)
	visual.rotation.y = target_angle
	wall_kick_available = false
	wall_kick_consumed = true
	wall_contact_grace_remaining = 0.0
	_play_wall_kick_feedback()

func _begin_slide() -> void:
	var capsule := collision_shape.shape as CapsuleShape3D
	if capsule == null:
		return

	var slide_height := clampf(slide_collision_height, capsule.radius * 2.0, standing_capsule_height)
	var height_difference := standing_capsule_height - slide_height
	var horizontal_velocity := Vector2(velocity.x, velocity.z) * slide_entry_boost_multiplier
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.y
	capsule.height = slide_height
	collision_shape.position.y = standing_collision_transform.origin.y - height_difference * 0.5
	visual.position.y = standing_visual_transform.origin.y - height_difference * 0.5
	visual.scale.y = standing_visual_transform.basis.get_scale().y * slide_height / standing_capsule_height
	is_sliding = true
	_play_slide_feedback()

func _steer_slide(direction: Vector3, delta: float) -> void:
	if direction == Vector3.ZERO:
		return

	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var speed := horizontal_velocity.length()
	if speed <= 0.0:
		return

	var steering_weight := clampf(slide_steering * delta, 0.0, 1.0)
	var steered_direction := horizontal_velocity.normalized().slerp(direction, steering_weight).normalized()
	velocity.x = steered_direction.x * speed
	velocity.z = steered_direction.z * speed
	var target_angle := atan2(-steered_direction.x, -steered_direction.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, target_angle, rotation_speed * delta)

func _apply_slide_friction_and_slope(delta: float) -> void:
	if is_on_floor():
		var downhill_acceleration := Vector3.DOWN * gravity
		downhill_acceleration = downhill_acceleration.slide(get_floor_normal())
		velocity += downhill_acceleration * slide_slope_acceleration_multiplier * delta

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed <= 0.0:
		return

	var remaining_speed := maxf(horizontal_speed - slide_friction * delta, 0.0)
	var friction_ratio := remaining_speed / horizontal_speed
	velocity.x *= friction_ratio
	velocity.z *= friction_ratio

func _can_stand_up() -> bool:
	var capsule := collision_shape.shape as CapsuleShape3D
	if capsule == null:
		return true

	var slide_height := capsule.height
	var slide_position_y := collision_shape.position.y
	capsule.height = standing_capsule_height
	collision_shape.position.y = standing_collision_transform.origin.y

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = collision_shape.global_transform.translated(Vector3.UP * 0.01)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var overlaps := get_world_3d().direct_space_state.intersect_shape(query, 1)

	capsule.height = slide_height
	collision_shape.position.y = slide_position_y
	return overlaps.is_empty()

func _end_slide() -> void:
	var capsule := collision_shape.shape as CapsuleShape3D
	if capsule != null:
		capsule.height = standing_capsule_height
	collision_shape.position.y = standing_collision_transform.origin.y
	visual.position.y = standing_visual_transform.origin.y
	visual.scale.y = standing_visual_transform.basis.get_scale().y
	is_sliding = false
