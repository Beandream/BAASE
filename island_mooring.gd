extends Node

@export_group("Mooring and Bridges")
@export var max_anchor_distance: float = 25.0
@export var anchor_ray_distance: float = 500.0
@export_range(0.0, 45.0, 1.0) var max_anchor_surface_angle_degrees: float = 35.0
@export_range(1.0, 35.0, 1.0) var max_bridge_slope_degrees: float = 18.0
@export var bridge_width: float = 3.0
@export var bridge_deck_thickness: float = 0.28

@onready var player: CharacterBody3D = $"../Player"
@onready var camera: Camera3D = $"../Player/CameraPivot/SpringArm3D/Camera3D"
@onready var landmass_root: Node3D = $"../World/LandmassRoot"
@onready var unattached_islands: Node3D = $"../World/UnattachedIslands"
@onready var hud: CanvasLayer = $"../IslandMooringHUD"
@onready var status_label: RichTextLabel = $"../IslandMooringHUD/Instructions/Status"

const ANCHOR_SCENE: PackedScene = preload("res://props/mooring_anchor.tscn")

var _enabled: bool = true
var _source_anchor: Node3D
var _source_island: StaticBody3D
var _feedback_text: String = ""
var _feedback_time_remaining: float = 0.0

func _process(delta: float) -> void:
	if _feedback_time_remaining > 0.0:
		_feedback_time_remaining = maxf(_feedback_time_remaining - delta, 0.0)
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if not _enabled:
		return

	if event.is_action_pressed("cancel_anchor"):
		if _source_anchor != null:
			_cancel_pending_anchor()
			get_viewport().set_input_as_handled()
		return

	if not event.is_action_pressed("place_anchor"):
		return
	if event is InputEventKey and event.echo:
		return

	_try_place_anchor()
	get_viewport().set_input_as_handled()

func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	hud.visible = enabled

func _try_place_anchor() -> void:
	var hit := _raycast_island()
	if hit.is_empty():
		_set_feedback("Aim at an island surface.")
		return

	var island := _find_island_body(hit.get("collider") as Node)
	if island == null:
		_set_feedback("Aim at one of the islands.")
		return
	if not _is_walkable_surface(hit):
		_set_feedback("Place anchors on the island's upper surface, not a side face.")
		return

	if _source_anchor == null:
		if not landmass_root.is_ancestor_of(island):
			_set_feedback("Place the first anchor on your landmass.")
			return

		_source_island = island
		_source_anchor = _create_anchor(island, hit)
		_set_feedback("Anchor set. Aim at a nearby island's upper surface and press F to moor it and build a bridge; the nearest connected island can be used as the bridge start.")
		return

	if not unattached_islands.is_ancestor_of(island):
		_set_feedback("Aim at a nearby, unattached island for the second anchor.")
		return

	var target_position: Vector3 = hit.position + hit.normal.normalized() * 0.04
	var connection_anchor := _find_nearest_bridge_anchor(target_position)
	var source_position: Vector3
	var source_surface: Dictionary = {}
	var source_island: StaticBody3D
	if connection_anchor != null:
		source_position = connection_anchor.global_position
	else:
		source_surface = _find_nearest_walkable_landmass_surface(target_position)
		if source_surface.is_empty():
			_set_feedback("No connected island surface is close and level enough for this bridge.")
			return
		source_position = source_surface["position"]
		source_island = source_surface["island"]

	if _would_overlap_landmass(island):
		_set_feedback("The islands overlap. Move the landmass before attaching them.")
		return

	var extended_existing_chain := connection_anchor != _source_anchor
	if connection_anchor == null:
		connection_anchor = _create_anchor(source_island, source_surface["hit"])
	var target_anchor := _create_anchor(island, hit)
	island.reparent(landmass_root, true)
	_create_walkable_bridge(source_position, target_anchor.global_position)

	_source_anchor = null
	_source_island = null
	if extended_existing_chain:
		_set_feedback("Bridge built from the nearest valid point in your connected island chain.")
	else:
		_set_feedback("Bridge built. The island is moored and walkable.")

func _raycast_island() -> Dictionary:
	var center := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := camera.project_ray_origin(center)
	var ray_direction := camera.project_ray_normal(center)
	var query := PhysicsRayQueryParameters3D.create(
		ray_origin,
		ray_origin + ray_direction * anchor_ray_distance
	)
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return player.get_world_3d().direct_space_state.intersect_ray(query)

func _find_island_body(hit_node: Node) -> StaticBody3D:
	var current := hit_node
	while current != null:
		if current is StaticBody3D:
			var island := current as StaticBody3D
			if landmass_root.is_ancestor_of(island) or unattached_islands.is_ancestor_of(island):
				return island
		current = current.get_parent()
	return null

func _get_landmass_anchors() -> Array[Node3D]:
	var anchors: Array[Node3D] = []
	for candidate in landmass_root.find_children("MooringAnchor", "Node3D", true, false):
		if candidate is Node3D:
			anchors.append(candidate as Node3D)
	return anchors

func _find_nearest_bridge_anchor(target_position: Vector3) -> Node3D:
	var nearest_anchor: Node3D
	var nearest_distance := INF
	for anchor in _get_landmass_anchors():
		var anchor_position := anchor.global_position
		var distance := anchor_position.distance_to(target_position)
		if distance > max_anchor_distance or distance < 0.5:
			continue
		if not _is_bridge_span_walkable(anchor_position, target_position):
			continue
		if distance < nearest_distance:
			nearest_anchor = anchor
			nearest_distance = distance
	return nearest_anchor

func _get_landmass_islands() -> Array[StaticBody3D]:
	var islands: Array[StaticBody3D] = []
	for child in landmass_root.get_children():
		if not child is StaticBody3D:
			continue
		var mesh_instance := child.find_child("MeshInstance3D", true, false) as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			islands.append(child as StaticBody3D)
	return islands

func _find_nearest_walkable_landmass_surface(target_position: Vector3) -> Dictionary:
	var nearest_surface: Dictionary = {}
	var nearest_distance := INF
	var sample_divisions := 6
	var space_state := player.get_world_3d().direct_space_state

	for island in _get_landmass_islands():
		var mesh_instance := island.find_child("MeshInstance3D", true, false) as MeshInstance3D
		var world_bounds: AABB = mesh_instance.get_aabb() * mesh_instance.global_transform
		for x_index in range(sample_divisions + 1):
			var sample_x := lerpf(
				world_bounds.position.x,
				world_bounds.end.x,
				float(x_index) / float(sample_divisions)
			)
			for z_index in range(sample_divisions + 1):
				var sample_z := lerpf(
					world_bounds.position.z,
					world_bounds.end.z,
					float(z_index) / float(sample_divisions)
				)
				if Vector2(sample_x - target_position.x, sample_z - target_position.z).length() > max_anchor_distance:
					continue

				var ray_start := Vector3(sample_x, world_bounds.end.y + 2.0, sample_z)
				var ray_end := Vector3(sample_x, world_bounds.position.y - 2.0, sample_z)
				var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
				query.collision_mask = player.collision_mask
				query.exclude = [player.get_rid()]
				query.collide_with_areas = false
				query.collide_with_bodies = true
				var surface_hit := space_state.intersect_ray(query)
				if surface_hit.is_empty() or surface_hit.get("collider") != island:
					continue
				if not _is_walkable_surface(surface_hit):
					continue

				var surface_position: Vector3 = surface_hit.position + surface_hit.normal.normalized() * 0.04
				var distance := surface_position.distance_to(target_position)
				if distance > max_anchor_distance or distance >= nearest_distance:
					continue
				if not _is_bridge_span_walkable(surface_position, target_position):
					continue

				nearest_distance = distance
				nearest_surface = {
					"island": island,
					"hit": surface_hit,
					"position": surface_position
				}

	return nearest_surface

func _is_bridge_span_walkable(start: Vector3, finish: Vector3) -> bool:
	var horizontal_distance := Vector2(finish.x - start.x, finish.z - start.z).length()
	if horizontal_distance < 1.0:
		return false
	var allowed_height_delta := tan(deg_to_rad(max_bridge_slope_degrees)) * horizontal_distance
	return absf(finish.y - start.y) <= allowed_height_delta

func _is_walkable_surface(hit: Dictionary) -> bool:
	var surface_normal: Vector3 = hit.get("normal", Vector3.UP).normalized()
	var minimum_up_dot := cos(deg_to_rad(max_anchor_surface_angle_degrees))
	return surface_normal.dot(Vector3.UP) >= minimum_up_dot

func _create_anchor(island: StaticBody3D, hit: Dictionary) -> Node3D:
	var anchor := ANCHOR_SCENE.instantiate() as Node3D
	anchor.name = "MooringAnchor"
	island.add_child(anchor)
	var normal: Vector3 = hit.normal.normalized()
	anchor.global_transform = Transform3D(
		Basis(Quaternion(Vector3.UP, normal)),
		hit.position + normal * 0.04
	)
	return anchor

func _would_overlap_landmass(target_island: StaticBody3D) -> bool:
	var mesh_instance := target_island.find_child("MeshInstance3D", true, false) as MeshInstance3D
	if mesh_instance == null or mesh_instance.mesh == null:
		return false

	var connected_islands := _get_landmass_islands()
	var convex_shape := mesh_instance.mesh.create_convex_shape()
	if convex_shape == null:
		return false

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = convex_shape
	query.transform = mesh_instance.global_transform
	query.collision_mask = 1
	query.exclude = [target_island.get_rid(), player.get_rid()]
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var overlaps := player.get_world_3d().direct_space_state.intersect_shape(query, 64)
	for overlap in overlaps:
		var collider := overlap.get("collider") as Node
		if collider is StaticBody3D and connected_islands.has(collider):
			return true
	return false

func _create_walkable_bridge(start: Vector3, finish: Vector3) -> void:
	var span := finish - start
	var span_length := span.length()
	var bridge_length := span_length + 0.3
	var bridge_basis := Basis.looking_at(span.normalized(), Vector3.UP)
	var bridge := StaticBody3D.new()
	bridge.name = "WalkableMooringBridge"
	landmass_root.add_child(bridge)
	bridge.global_transform = Transform3D(
		bridge_basis,
		(start + finish) * 0.5 + bridge_basis.y * (bridge_deck_thickness * 0.5 + 0.04)
	)

	var deck_material := StandardMaterial3D.new()
	deck_material.albedo_color = Color(0.3, 0.19, 0.12, 1)
	deck_material.roughness = 0.82
	var rail_material := StandardMaterial3D.new()
	rail_material.albedo_color = Color(0.62, 0.37, 0.18, 1)
	rail_material.metallic = 0.12
	rail_material.roughness = 0.58

	_add_bridge_box(
		bridge,
		"Deck",
		Vector3(bridge_width, bridge_deck_thickness, bridge_length),
		Vector3.ZERO,
		deck_material,
		true
	)

	var rail_offset := bridge_width * 0.5 - 0.12
	var rail_height := 0.92
	for side in [-1.0, 1.0]:
		_add_bridge_box(
			bridge,
			"Handrail",
			Vector3(0.16, 0.16, bridge_length),
			Vector3(side * rail_offset, rail_height, 0.0),
			rail_material,
			false
		)

	var post_count := maxi(2, ceili(bridge_length / 3.0))
	for post_index in range(post_count + 1):
		var post_z := lerpf(
			-bridge_length * 0.5,
			bridge_length * 0.5,
			float(post_index) / float(post_count)
		)
		for side in [-1.0, 1.0]:
			_add_bridge_box(
				bridge,
				"RailPost",
				Vector3(0.16, 0.72, 0.16),
				Vector3(side * rail_offset, 0.48, post_z),
				rail_material,
				false
			)

func _add_bridge_box(
	parent: StaticBody3D,
	component_name: String,
	size: Vector3,
	local_position: Vector3,
	material: Material,
	add_collision: bool
) -> void:
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = component_name
	visual.mesh = box_mesh
	visual.position = local_position
	parent.add_child(visual)

	if add_collision:
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		var collision := CollisionShape3D.new()
		collision.name = "%sCollision" % component_name
		collision.shape = box_shape
		collision.position = local_position
		parent.add_child(collision)

func _cancel_pending_anchor() -> void:
	_source_anchor.queue_free()
	_source_anchor = null
	_source_island = null
	_set_feedback("Pending anchor cancelled.")

func _set_feedback(message: String) -> void:
	_feedback_text = "[font_size=16][color=#f0bd73][b]BRIDGE RIG[/b][/color][/font_size]\n" + message
	_feedback_time_remaining = 3.0
	_update_hud()

func _update_hud() -> void:
	if not is_instance_valid(status_label):
		return
	if _feedback_time_remaining > 0.0:
		status_label.text = _feedback_text
	elif _source_anchor != null:
		status_label.text = "[font_size=16][color=#f0bd73][b]BRIDGE RIG[/b][/color][/font_size]\nAnchor set. Aim at a nearby island's upper surface and press [color=#f0bd73]F[/color] to moor it and build a bridge. Any connected island can extend the chain. Right-click cancels."
	else:
		status_label.text = "[font_size=16][color=#f0bd73][b]BRIDGE RIG[/b][/color][/font_size]\nAim at any connected island's upper surface and press [color=#f0bd73]F[/color] to place an anchor."
