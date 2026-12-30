extends Node3D

const RAY_LENGTH := 6.0
const DEFAULT_GRAB_DISTANCE := 2.5
const GRAB_DISTANCE_MIN := 0.8
const GRAB_DISTANCE_MAX := 5.0
const SCROLL_STEP := 0.25

@export var camera_path: NodePath = ".."

@onready var camera: Camera3D = get_node(camera_path)
@onready var hand_anchor: StaticBody3D = $HandAnchor
@onready var interaction_hint: Label = get_node_or_null("../../HUD/InteractionHint")

var _tent_network: Node3D
var _tent: Node3D
var _grabbed_soft_body: SoftBody3D = null
var _grabbed_point_index := -1
var _grabbed_rigid_body: RigidBody3D = null
var _rigid_grab_offset := Vector3.ZERO
var _grab_distance := DEFAULT_GRAB_DISTANCE
var _remote_grab_active := false
var _hint_timer := 0.0


func _ready() -> void:
	call_deferred("_setup_tent_network")
	hand_anchor.global_position = _hand_target()


func _setup_tent_network() -> void:
	_tent_network = get_tree().get_first_node_in_group("tent_network")
	_tent = get_tree().get_first_node_in_group("tent")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		_try_drive_peg()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_try_grab()
			else:
				_release_grab()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_grab_distance = clamp(_grab_distance + SCROLL_STEP, GRAB_DISTANCE_MIN, GRAB_DISTANCE_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_grab_distance = clamp(_grab_distance - SCROLL_STEP, GRAB_DISTANCE_MIN, GRAB_DISTANCE_MAX)
		if _remote_grab_active and _tent_network and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_tent_network.update_grab_distance.rpc_id(1, _grab_distance)


func _physics_process(delta: float) -> void:
	hand_anchor.global_position = _hand_target()
	if _grabbed_rigid_body:
		pull_rigid_body(_grabbed_rigid_body, _rigid_grab_offset, hand_anchor.global_position)
		if _tent and _grabbed_rigid_body == _tent.get_node("TentPole"):
			_tent.assist_pole_upright()
	_hint_timer -= delta
	if _hint_timer <= 0.0 and interaction_hint:
		_hint_timer = 0.12
		_update_interaction_hint()


func _hand_target() -> Vector3:
	var target := camera.global_position - camera.global_transform.basis.z * _grab_distance
	target.y = maxf(target.y, 0.08)
	return target


func _try_drive_peg() -> void:
	if not _tent or _grabbed_rigid_body or _grabbed_soft_body or _remote_grab_active:
		return
	var best_peg := _aimed_peg()
	if best_peg:
		if multiplayer.is_server():
			_tent.drive_peg(best_peg)
		elif _tent_network:
			_tent_network.request_drive_peg.rpc_id(1, best_peg.get_path())


func _aimed_peg() -> RigidBody3D:
	if not _tent:
		return null
	var origin := camera.global_position
	var end := origin - camera.global_basis.z * 3.5
	var best_peg: RigidBody3D = null
	var best_distance := 0.28
	for peg: RigidBody3D in _tent.pegs:
		var anchor := peg.get_node("Anchor") as Node3D
		var closest := Geometry3D.get_closest_point_to_segment(anchor.global_position, origin, end)
		var distance := closest.distance_to(anchor.global_position)
		if distance < best_distance:
			best_distance = distance
			best_peg = peg
	return best_peg


func _update_interaction_hint() -> void:
	interaction_hint.text = ""
	if _grabbed_rigid_body or _grabbed_soft_body or _remote_grab_active:
		interaction_hint.text = "Release left click to place"
		return
	if _aimed_peg():
		var peg := _aimed_peg()
		var index: int = _tent.pegs.find(peg)
		interaction_hint.text = "Peg driven · LMB to move" if index >= 0 and _tent._peg_driven[index] else "E · Drive peg"
		return
	var hit := _aim_hit()
	if hit.is_empty():
		return
	var collider: Object = hit["collider"]
	if _tent and collider == _tent.get_node("TentPole"):
		interaction_hint.text = "LMB · Lift pole"
	elif collider is SoftBody3D:
		interaction_hint.text = "LMB · Pull corner" if _tent and _tent.find_corner_near(hit["position"]) >= 0 else "LMB · Grab fabric"
	elif collider is RigidBody3D and collider.is_in_group("grabbable"):
		interaction_hint.text = "LMB · Grab"


func _try_grab() -> void:
	var result := _aim_hit()
	if result.is_empty():
		return
	var collider: Object = result["collider"]
	var hit_position: Vector3 = result["position"]
	if collider is SoftBody3D:
		_grab_soft_body(collider as SoftBody3D, hit_position)
	elif collider is RigidBody3D and collider.is_in_group("grabbable"):
		_grab_rigid_body(collider as RigidBody3D, hit_position)


func _aim_hit() -> Dictionary:
	var space_state := get_world_3d().direct_space_state
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * RAY_LENGTH)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var result := space_state.intersect_ray(query)
	# Corners are small and can fold behind a neighboring panel. Aim at the
	# actual simulated corner to select it reliably through the cloth.
	if _tent:
		var cloth: SoftBody3D = _tent.cloth
		var corner_hit := Vector3.ZERO
		var corner_distance := 0.28
		for index: int in _tent.get_corner_point_indices():
			var point: Vector3 = _tent.get_cloth_point_global(index)
			var closest := Geometry3D.get_closest_point_to_segment(point, origin, origin + direction * RAY_LENGTH)
			var distance := point.distance_to(closest)
			var visible: bool = result.is_empty() or result["collider"] == cloth or origin.distance_to(result["position"]) >= origin.distance_to(point) - 0.1
			if not result.is_empty() and result["collider"] is RigidBody3D:
				var hit_body: RigidBody3D = result["collider"]
				visible = visible or (_tent.pegs.has(hit_body) and hit_body.global_position.distance_to(point) < 0.35)
			if distance < corner_distance and visible and origin.distance_to(point) < RAY_LENGTH:
				corner_distance = distance
				corner_hit = point
		if corner_distance < 0.28:
			return {"collider": cloth, "position": corner_hit}
	# The pole is narrow and can lie directly underneath the cloth. Give it a
	# small aim tolerance without selecting it through nearby solid objects.
	if _tent:
		var pole := _tent.get_node("TentPole") as RigidBody3D
		var axis := pole.global_basis.y.normalized()
		var closest := Geometry3D.get_closest_points_between_segments(
			origin, origin + direction * RAY_LENGTH,
			pole.global_position - axis, pole.global_position + axis
		)
		var ray_distance := origin.distance_to(closest[0])
		var unobstructed := result.is_empty() or result["collider"] is SoftBody3D or origin.distance_to(result["position"]) >= ray_distance - 0.1
		if closest[0].distance_to(closest[1]) < 0.2 and unobstructed:
			return {"collider": pole, "position": closest[1]}
	return result


func _release_grab() -> void:
	if _remote_grab_active and _tent_network:
		_tent_network.request_release.rpc_id(1)
		_remote_grab_active = false
		return

	if _grabbed_soft_body and _grabbed_point_index >= 0:
		var attached := false
		if _tent and _grabbed_soft_body == _tent.get_node("TentCloth"):
			var corner_indices: Array[int] = _tent.get_corner_point_indices()
			if corner_indices.has(_grabbed_point_index):
				attached = _tent.attach_corner_to_nearest_peg(_grabbed_point_index)

		if not attached:
			if _tent and _grabbed_soft_body == _tent.get_node("TentCloth"):
				_tent.release_cloth_point(_grabbed_point_index)
			else:
				_grabbed_soft_body.set_point_pinned(_grabbed_point_index, false)
		_grabbed_soft_body = null
		_grabbed_point_index = -1

	if _grabbed_rigid_body:
		if _tent and _grabbed_rigid_body == _tent.get_node("TentPole"):
			_tent.try_plant_pole()
		_grabbed_rigid_body.linear_damp = 0.0
		_grabbed_rigid_body = null


func _grab_soft_body(soft_body: SoftBody3D, hit_position: Vector3) -> void:
	var local_hit := soft_body.global_transform.affine_inverse() * hit_position
	var point_index := _find_closest_soft_body_point(soft_body, local_hit)
	if _tent and soft_body == _tent.get_node("TentCloth"):
		var corner: int = _tent.find_corner_near(hit_position)
		if corner >= 0:
			point_index = corner
	if point_index < 0:
		return

	if not multiplayer.is_server():
		if _tent_network:
			_tent_network.request_grab_soft_body.rpc_id(1, soft_body.get_path(), point_index, _grab_distance)
			_remote_grab_active = true
		return

	_grabbed_soft_body = soft_body
	_grabbed_point_index = point_index
	if _tent and soft_body == _tent.get_node("TentCloth"):
		_tent.mark_cloth_point_held(point_index)
	if _tent and soft_body == _tent.get_node("TentCloth"):
		_tent.pin_cloth_to(point_index, hand_anchor)
	else:
		soft_body.set_point_pinned(point_index, true, hand_anchor.get_path())


func _grab_rigid_body(rigid_body: RigidBody3D, hit_position: Vector3) -> void:
	if not multiplayer.is_server():
		if _tent_network:
			_tent_network.request_grab_rigid_body.rpc_id(1, rigid_body.get_path(), rigid_body.to_local(hit_position), _grab_distance)
			_remote_grab_active = true
		return

	_grabbed_rigid_body = rigid_body
	if _tent and rigid_body == _tent.get_node("TentPole"):
		_tent.set_pole_held()
	elif _tent:
		_tent.set_peg_held(rigid_body)
	rigid_body.linear_damp = 2.0
	_rigid_grab_offset = rigid_body.to_local(hit_position)
	rigid_body.sleeping = false


static func pull_rigid_body(body: RigidBody3D, local_offset: Vector3, target: Vector3) -> void:
	var offset := body.global_basis * local_offset
	var acceleration := (target - (body.global_position + offset)) * 28.0 - body.linear_velocity * 10.0
	acceleration = acceleration.limit_length(55.0)
	body.apply_central_force(acceleration * body.mass)


func _find_closest_soft_body_point(soft_body: SoftBody3D, local_position: Vector3) -> int:
	var closest_index := -1
	var closest_distance := INF

	for index in range(soft_body.point_count):
		var point_position := PhysicsServer3D.soft_body_get_point_global_position(soft_body.get_physics_rid(), index)
		var distance := point_position.distance_to(soft_body.to_global(local_position))
		if distance < closest_distance:
			closest_distance = distance
			closest_index = index

	return closest_index
