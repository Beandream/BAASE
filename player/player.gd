extends CharacterBody3D

@export_group("Movement")
@export var move_speed: float = 6.0
@export var sprint_speed: float = 10.0
@export var acceleration: float = 25.0
@export var friction: float = 30.0
@export var rotation_speed: float = 10.0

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

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	standing_collision_transform = collision_shape.transform
	standing_visual_transform = visual.transform

	if collision_shape.shape is CapsuleShape3D:
		var capsule := collision_shape.shape.duplicate() as CapsuleShape3D
		collision_shape.shape = capsule
		standing_capsule_height = capsule.height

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

	move_and_slide()
	if not is_sliding and not was_on_floor and is_on_floor() and Input.is_action_pressed("slide"):
		if Vector2(velocity.x, velocity.z).length() >= slide_min_speed:
			_begin_slide()
	_update_wall_kick_contact(delta)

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
