extends CharacterBody3D

@export_group("Movement")
@export var move_speed: float = 6.0
@export var sprint_speed: float = 10.0
@export var acceleration: float = 25.0
@export var friction: float = 30.0
@export var rotation_speed: float = 10.0

@export_group("Jump & Gravity")
@export var jump_velocity: float = 10.5
@export var gravity_multiplier: float = 1.5

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var min_pitch_deg: float = -70.0
@export var max_pitch_deg: float = 45.0

@export_group("Camera Zoom")
@export var zoom_step: float = 1.0
@export var min_zoom: float = 1.0
@export var max_zoom: float = 15.0
@export var zoom_speed: float = 5.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var visual: Node3D = $Visual

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var target_zoom: float = 8.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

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
	camera.h_offset = lerp(camera.h_offset, inverse_lerp(max_zoom, min_zoom - 2, target_zoom), zoom_speed * delta)


func _physics_process(delta: float) -> void:
	
	if not is_on_floor():
		velocity.y -= gravity * gravity_multiplier * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity
		

	var input_dir := Input.get_vector("strafe_left", "strafe_right", "forward", "backward")
	var direction: Vector3 = (camera_pivot.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	direction.y = 0.0
	direction = direction.normalized()
	
	var target_speed: float = sprint_speed if Input.is_action_pressed("sprint") else move_speed
	
	if direction != Vector3.ZERO:
		velocity.x = move_toward(velocity.x, direction.x * target_speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, direction.z * target_speed, acceleration * delta)
		
		var target_angle: float = atan2(-direction.x, -direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_angle, rotation_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)

	move_and_slide()
