extends Node3D

const SYNC_INTERVAL := 0.1
const GRAB_DISTANCE := 2.5
const PLAYER_ROOT_PATH := "/root/TentLab/Players"
const GrabController := preload("res://scripts/grab_controller.gd")

@onready var tent: Node3D = get_parent()
@onready var cloth: SoftBody3D = tent.get_node("TentCloth")
@onready var pole: RigidBody3D = tent.get_node("TentPole")
@onready var pegs: Array[RigidBody3D] = [
	tent.get_node("PegFL"),
	tent.get_node("PegFR"),
	tent.get_node("PegBL"),
	tent.get_node("PegBR"),
]
@onready var wind_area: Area3D = tent.get_node("WindArea")
@onready var wind_source: Marker3D = tent.get_node("WindArea/WindSource")

var _sync_accumulator := 0.0
var _client_markers: Array[Marker3D] = []
var _client_cloth_targets := PackedVector3Array()
var _client_body_targets: Array = []
var _remote_grabs := {}


func _ready() -> void:
	add_to_group("tent_network")
	set_multiplayer_authority(1)

	if not multiplayer.is_server():
		_setup_client_proxy()


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_update_remote_grabs()
		_sync_accumulator += delta
		if _sync_accumulator >= SYNC_INTERVAL:
			_sync_accumulator = 0.0
			_send_snapshot()
	else:
		var blend := 1.0 - exp(-18.0 * delta)
		for index in range(_client_markers.size()):
			if index < _client_cloth_targets.size():
				_client_markers[index].global_position = _client_markers[index].global_position.lerp(_client_cloth_targets[index], blend)
			PhysicsServer3D.soft_body_move_point(cloth.get_physics_rid(), index, _client_markers[index].global_position)
		if _client_body_targets.size() == 5:
			pole.global_transform = pole.global_transform.interpolate_with(_client_body_targets[0], blend)
			for index in range(pegs.size()):
				pegs[index].global_transform = pegs[index].global_transform.interpolate_with(_client_body_targets[index + 1], blend)


func _setup_client_proxy() -> void:
	for peg in pegs:
		peg.freeze = true
	pole.freeze = true

	for index in range(cloth.point_count):
		var marker := Marker3D.new()
		add_child(marker, true)
		marker.global_position = cloth.to_global(cloth.get_point_transform(index))
		_client_markers.append(marker)
		cloth.set_point_pinned(index, true)


func _send_snapshot() -> void:
	var cloth_points := PackedVector3Array()
	for index in range(cloth.point_count):
		cloth_points.append(cloth.to_local(PhysicsServer3D.soft_body_get_point_global_position(cloth.get_physics_rid(), index)))

	var body_transforms: Array = [
		pole.global_transform,
		pegs[0].global_transform,
		pegs[1].global_transform,
		pegs[2].global_transform,
		pegs[3].global_transform,
	]

	_apply_tent_snapshot.rpc(cloth_points, body_transforms, wind_area.wind_force_magnitude, wind_source.rotation.y, tent._pole_planted, tent._peg_driven)


func _update_remote_grabs() -> void:
	for peer_id in _remote_grabs.keys():
		var state: Dictionary = _remote_grabs[peer_id]
		var anchor: StaticBody3D = state["anchor"]
		if state["type"] == "rigid_body" and state["rigid_body"] == pole:
			tent.assist_pole_upright()
		var player := _get_remote_player(peer_id)
		if player == null:
			continue
		var camera := player.get_node("Camera3D") as Camera3D
		anchor.global_position = camera.global_position - camera.global_basis.z * float(state["distance"])
		anchor.global_position = Vector3(anchor.global_position.x, maxf(anchor.global_position.y, 0.08), anchor.global_position.z)
		if state["type"] == "rigid_body":
			GrabController.pull_rigid_body(state["rigid_body"], state["offset"], anchor.global_position)


func _get_remote_player(peer_id: int) -> Node3D:
	var players_root := get_node_or_null(PLAYER_ROOT_PATH)
	if players_root == null:
		return null
	return players_root.get_node_or_null(str(peer_id))


@rpc("authority", "unreliable")
func _apply_tent_snapshot(
	cloth_points: PackedVector3Array,
	body_transforms: Array,
	wind_strength: float,
	wind_direction: float,
	planted: bool,
	driven: Array
) -> void:
	if multiplayer.is_server():
		return

	_client_cloth_targets.clear()
	for point in cloth_points:
		_client_cloth_targets.append(cloth.to_global(point))
	_client_body_targets = body_transforms

	wind_area.wind_force_magnitude = wind_strength
	wind_source.rotation.y = wind_direction
	wind_source.position = Vector3(sin(wind_direction) * 5.0, 0.0, cos(wind_direction) * 5.0)
	tent.apply_pitch_state(planted, driven)


@rpc("any_peer", "reliable")
func request_grab_soft_body(soft_body_path: NodePath, point_index: int, distance: float) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if _remote_grabs.has(peer_id):
		_release_remote_grab(peer_id)

	var soft_body := get_node_or_null(soft_body_path) as SoftBody3D
	if soft_body != cloth or point_index < 0 or point_index >= cloth.point_count:
		return

	var player := _get_remote_player(peer_id)
	if player == null:
		return

	var anchor := StaticBody3D.new()
	add_child(anchor, true)
	var camera := player.get_node("Camera3D") as Camera3D
	anchor.global_position = camera.global_position - camera.global_basis.z * clampf(distance, 0.8, 5.0)

	tent.mark_cloth_point_held(point_index)
	tent.pin_cloth_to(point_index, anchor)
	_remote_grabs[peer_id] = {
		"type": "soft_body",
		"soft_body": soft_body,
		"point_index": point_index,
		"anchor": anchor,
		"distance": clampf(distance, 0.8, 5.0),
	}


@rpc("any_peer", "reliable")
func request_grab_rigid_body(rigid_body_path: NodePath, offset: Vector3, distance: float) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if _remote_grabs.has(peer_id):
		_release_remote_grab(peer_id)

	var rigid_body := get_node_or_null(rigid_body_path) as RigidBody3D
	if rigid_body == null or not rigid_body.is_in_group("grabbable"):
		return

	var player := _get_remote_player(peer_id)
	if player == null:
		return

	var anchor := StaticBody3D.new()
	add_child(anchor, true)
	var camera := player.get_node("Camera3D") as Camera3D
	anchor.global_position = camera.global_position - camera.global_basis.z * clampf(distance, 0.8, 5.0)

	if rigid_body == pole:
		tent.set_pole_held()
	else:
		tent.set_peg_held(rigid_body)
		rigid_body.freeze = false
	rigid_body.sleeping = false

	_remote_grabs[peer_id] = {
		"type": "rigid_body",
		"rigid_body": rigid_body,
		"anchor": anchor,
		"offset": offset.limit_length(2.0),
		"distance": clampf(distance, 0.8, 5.0),
	}


@rpc("any_peer", "unreliable")
func update_grab_distance(distance: float) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and _remote_grabs.has(peer_id):
		_remote_grabs[peer_id]["distance"] = clampf(distance, 0.8, 5.0)


@rpc("any_peer", "reliable")
func request_drive_peg(peg_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var player := _get_remote_player(multiplayer.get_remote_sender_id())
	var peg := get_node_or_null(peg_path) as RigidBody3D
	if player and pegs.has(peg) and player.global_position.distance_to(peg.global_position) <= 4.5:
		tent.drive_peg(peg)


@rpc("any_peer", "reliable")
func request_release() -> void:
	if not multiplayer.is_server():
		return

	var peer_id := multiplayer.get_remote_sender_id()
	if not _remote_grabs.has(peer_id):
		return
	_release_remote_grab(peer_id)


func _release_remote_grab(peer_id: int) -> void:
	if not _remote_grabs.has(peer_id):
		return

	var state: Dictionary = _remote_grabs[peer_id]
	var anchor: StaticBody3D = state["anchor"]

	if state["type"] == "soft_body":
		var soft_body: SoftBody3D = state["soft_body"]
		var point_index: int = state["point_index"]
		var attached := false
		if soft_body == cloth:
			var corner_indices: Array[int] = tent.get_corner_point_indices()
			if corner_indices.has(point_index):
				attached = tent.attach_corner_to_nearest_peg(point_index)
		if not attached:
			if soft_body == cloth:
				tent.release_cloth_point(point_index)
			else:
				soft_body.set_point_pinned(point_index, false)
	elif state["type"] == "rigid_body" and state["rigid_body"] == pole:
		tent.try_plant_pole()

	anchor.queue_free()
	_remote_grabs.erase(peer_id)
