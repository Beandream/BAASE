extends Node3D

@export var cube_scene: PackedScene
@export var grid_size := 2.0
@export var max_distance := 100.0
@export var place_action := "click"

@onready var ghost_cube_scene = preload("res://building/ghost_cube.tscn")
var ghost_cube: MeshInstance3D

var result := {}

func _ready() -> void:
	ghost_cube = ghost_cube_scene.instantiate()
	$Builds.add_child(ghost_cube)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(place_action):
		place_cube_from_camera()
	if event.is_action_pressed("right_click"):
		remove_cube()

func _physics_process(_delta: float) -> void:
	raycast()
	place_cube_from_camera(true)

func remove_cube() -> void:
	pass

func raycast() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or cube_scene == null or ghost_cube == null:
		result = {}
		return

	# Use viewport center for a crosshair/reticle, or get_viewport().get_mouse_position() for cursor picking.
	var screen_pos := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := camera.project_ray_origin(screen_pos)
	var ray_end := ray_origin + camera.project_ray_normal(screen_pos) * max_distance

	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.exclude = [$Player.get_rid()] # Add player RID here if this script isn't on the player node

	result = get_world_3d().direct_space_state.intersect_ray(query)

func place_cube_from_camera(debug:= false) -> void:

	if result.is_empty():
		return

	var hit_point: Vector3 = result.position
	var hit_normal: Vector3 = result.normal.normalized()

	var target_pos := hit_point + hit_normal * (grid_size * 0.5)
	var snapped_pos := (target_pos / grid_size).floor() * grid_size + Vector3.ONE * (grid_size * 0.5)
	
	ghost_cube.global_position = snapped_pos
	
	if (debug == true):
		return
	
	var cube := cube_scene.instantiate() as Node3D
	$Builds.add_child(cube)
	cube.global_position = snapped_pos
	
