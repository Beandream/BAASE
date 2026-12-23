extends Node3D

@export_group("Island Flight")
@export var flight_speed: float = 9.0
@export var vertical_flight_speed: float = 4.5
@export var flight_turn_speed: float = 0.75
@export var flight_acceleration: float = 8.0
@export var flight_camera_max_zoom: float = 120.0
@export var flight_camera_zoom_step: float = 6.0
@export var helm_interaction_range: float = 3.5
@export var kill_plane_offset: float = -60.0

@onready var player: CharacterBody3D = $Player
@onready var landmass_root: Node3D = $World/LandmassRoot
@onready var helm: Node3D = $World/LandmassRoot/Helm
@onready var controls_hud: CanvasLayer = $ControlsHUD
@onready var helm_prompt: Label = $IslandFlightHUD/HelmPrompt
@onready var flight_panel: PanelContainer = $IslandFlightHUD/FlightPanel
@onready var mooring_controller: Node = $MooringController

var _is_piloting: bool = false
var _is_near_helm: bool = false
var _normal_camera_max_zoom: float = 15.0
var _normal_camera_zoom_step: float = 1.0
var _player_spawn_local_transform: Transform3D
var _forward_speed: float = 0.0
var _vertical_speed: float = 0.0

func _ready() -> void:
	_normal_camera_max_zoom = player.max_zoom
	_normal_camera_zoom_step = player.zoom_step
	_player_spawn_local_transform = landmass_root.global_transform.affine_inverse() * player.global_transform
	_update_hud()

func _process(_delta: float) -> void:
	_is_near_helm = player.global_position.distance_to(helm.global_position) <= helm_interaction_range
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	if event is InputEventKey and event.echo:
		return

	if _is_piloting:
		_exit_helm()
	elif _is_near_helm:
		_enter_helm()

	get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if not _is_piloting:
		_check_kill_plane()
		return

	var forward_input := Input.get_axis("backward", "forward")
	var turn_input := Input.get_axis("strafe_left", "strafe_right")
	var vertical_input := Input.get_axis("slide", "jump")

	_forward_speed = move_toward(_forward_speed, forward_input * flight_speed, flight_acceleration * delta)
	_vertical_speed = move_toward(_vertical_speed, vertical_input * vertical_flight_speed, flight_acceleration * delta)

	landmass_root.rotate_y(-turn_input * flight_turn_speed * delta)
	var forward_direction := -landmass_root.global_basis.z.normalized()
	landmass_root.global_position += (
		forward_direction * _forward_speed + Vector3.UP * _vertical_speed
	) * delta

func _enter_helm() -> void:
	_is_piloting = true
	_forward_speed = 0.0
	_vertical_speed = 0.0
	player.set_controls_enabled(false)
	player.set_camera_max_zoom(flight_camera_max_zoom)
	player.set_camera_zoom((_normal_camera_max_zoom + flight_camera_max_zoom) * 0.5)
	player.set_camera_zoom_step(flight_camera_zoom_step)
	player.set_camera_collision_enabled(false)
	mooring_controller.set_enabled(false)
	player.reparent(landmass_root, true)
	_update_hud()

func _exit_helm() -> void:
	_is_piloting = false
	_forward_speed = 0.0
	_vertical_speed = 0.0
	player.reparent(self, true)
	player.set_camera_max_zoom(_normal_camera_max_zoom)
	player.set_camera_zoom_step(_normal_camera_zoom_step)
	player.set_camera_collision_enabled(true)
	mooring_controller.set_enabled(true)
	player.set_controls_enabled(true)
	_update_hud()

func _check_kill_plane() -> void:
	var kill_plane_y := landmass_root.global_position.y + kill_plane_offset
	if player.global_position.y < kill_plane_y:
		var spawn_transform := landmass_root.global_transform * _player_spawn_local_transform
		player.respawn_at(spawn_transform)

func _update_hud() -> void:
	controls_hud.visible = not _is_piloting
	flight_panel.visible = _is_piloting
	helm_prompt.visible = not _is_piloting and _is_near_helm
