extends Node3D

@export var cloth_path: NodePath = "TentCloth"
@export var pole_path: NodePath = "TentPole"
@export var peg_paths: Array[NodePath] = [
    "PegFL",
    "PegFR",
    "PegBL",
    "PegBR",
]
@export var wind_area_path: NodePath = "WindArea"
@export var wind_source_path: NodePath = "WindArea/WindSource"

@onready var cloth: SoftBody3D = get_node(cloth_path)
@onready var pole: RigidBody3D = get_node(pole_path)
@onready var pegs: Array[RigidBody3D] = [
    get_node(peg_paths[0]),
    get_node(peg_paths[1]),
    get_node(peg_paths[2]),
    get_node(peg_paths[3]),
]
@onready var wind_area: Area3D = get_node(wind_area_path)
@onready var wind_source: Marker3D = get_node(wind_source_path)

var _cloth_point_assignments := {}
var _held_cloth_points := {}
var _initial_cloth_points := PackedVector3Array()


func _ready() -> void:
	add_to_group("tent")
	_setup_cloth()


func _setup_cloth() -> void:
	cloth.linear_stiffness = 0.65
	cloth.simulation_precision = 8
	cloth.total_mass = 0.8
	cloth.damping_coefficient = 0.04
	cloth.pressure_coefficient = 0.0
	cloth.collision_layer = 1
	cloth.collision_mask = 1

	cloth.add_collision_exception_with(pole)
	for peg in pegs:
		cloth.add_collision_exception_with(peg)

	_initial_cloth_points.clear()
	for index in range(cloth.point_count):
		_initial_cloth_points.append(cloth.get_point_transform(index))

	var center_index := _find_closest_cloth_point(Vector3.ZERO)
	if center_index >= 0:
		var pole_top := pole.get_node("PoleTop") as Node3D
		cloth.set_point_pinned(center_index, true, pole_top.get_path())
		_cloth_point_assignments[center_index] = pole_top.get_path()
	_assign_corner_to_marker("PegFL/Anchor")
	_assign_corner_to_marker("PegFR/Anchor")
	_assign_corner_to_marker("PegBL/Anchor")
	_assign_corner_to_marker("PegBR/Anchor")


func _assign_corner_to_marker(marker_path: NodePath) -> void:
	var marker := get_node(marker_path) as Node3D
	if marker == null:
		return

	var local_marker_position := cloth.global_transform.affine_inverse() * marker.global_position
	var point_index := _find_closest_cloth_point(local_marker_position)
	if point_index < 0:
		return

	_cloth_point_assignments[point_index] = marker.get_path()


func _pin_marker_to_cloth(marker_path: NodePath) -> void:
	var marker := get_node(marker_path) as Node3D
	if marker == null:
		return

	var local_marker_position := cloth.global_transform.affine_inverse() * marker.global_position
	var point_index := _find_closest_cloth_point(local_marker_position)
	if point_index < 0:
		return

	cloth.set_point_pinned(point_index, true, marker.get_path())
	_cloth_point_assignments[point_index] = marker.get_path()


func _find_closest_cloth_point(local_position: Vector3) -> int:
	var closest_index := -1
	var closest_distance := INF

	for i in range(cloth.point_count):
		var point_position: Vector3 = cloth.get_point_transform(i)
		var distance := point_position.distance_to(local_position)
		if distance < closest_distance:
			closest_distance = distance
			closest_index = i

	return closest_index


func is_tent_raised() -> bool:
	var pole_top := get_node("TentPole/PoleTop") as Node3D
	return pole_top.global_position.y > 1.2 and pole.global_basis.y.dot(Vector3.UP) > 0.8


func try_plant_pole() -> bool:
	var axis := pole.global_basis.y.normalized()
	var base := pole.global_position - axis
	var center := global_position
	if axis.dot(Vector3.UP) < 0.85 or base.distance_to(center) > 0.75:
		return false
	pole.global_transform = Transform3D(Basis.IDENTITY, center + Vector3.UP * 1.03)
	pole.linear_velocity = Vector3.ZERO
	pole.angular_velocity = Vector3.ZERO
	pole.freeze = true
	return true


func release_cloth_point(point_index: int) -> void:
	_held_cloth_points.erase(point_index)
	if _cloth_point_assignments.has(point_index):
		var marker := get_node_or_null(_cloth_point_assignments[point_index]) as Node3D
		if marker and marker.name == "PoleTop":
			cloth.set_point_pinned(point_index, true, marker.get_path())
			return
	cloth.set_point_pinned(point_index, false)


func mark_cloth_point_held(point_index: int) -> void:
	_held_cloth_points[point_index] = true


func is_pole_planted() -> bool:
	return pole.freeze and is_tent_raised()


func assist_pole_upright() -> void:
	# Help a held pole rotate into its usable pitching orientation.
	var axis := pole.global_transform.basis.y.normalized()
	var correction := axis.cross(Vector3.UP)
	if axis.dot(Vector3.UP) < -0.98:
		correction = pole.global_transform.basis.x.normalized()
	# The thin pole has very low axial inertia. Bound angular speed directly
	# while held to avoid unstable torque feedback in the physics solver.
	pole.angular_velocity = (correction * 8.0).limit_length(8.0)


func get_corner_point_indices() -> Array[int]:
	var corner_indices: Array[int] = []
	for point_index in _cloth_point_assignments:
		var marker_path: NodePath = _cloth_point_assignments[point_index]
		var marker := get_node_or_null(marker_path) as Node3D
		if marker and marker.name == "Anchor":
			corner_indices.append(point_index)
	return corner_indices


func get_nearest_peg_anchor(world_position: Vector3) -> Node3D:
	var nearest_anchor: Node3D = null
	var nearest_distance := INF
	for peg in pegs:
		var anchor := peg.get_node("Anchor") as Node3D
		if anchor == null:
			continue
		var distance := anchor.global_position.distance_to(world_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_anchor = anchor
	return nearest_anchor


func attach_corner_to_nearest_peg(point_index: int) -> bool:
	_held_cloth_points.erase(point_index)
	if not _cloth_point_assignments.has(point_index):
		return false
	if point_index < 0 or point_index >= cloth.point_count:
		return false

	var point_position := cloth.to_global(cloth.get_point_transform(point_index))
	var anchor := get_nearest_peg_anchor(point_position)
	if anchor == null:
		return false
	if anchor.global_position.distance_to(point_position) > 0.85:
		return false

	cloth.set_point_pinned(point_index, true, anchor.get_path())
	_cloth_point_assignments[point_index] = anchor.get_path()
	return true


func get_pinned_corner_count() -> int:
	var pinned_count := 0
	for point_index in _cloth_point_assignments:
		if _held_cloth_points.has(point_index):
			continue
		if cloth.is_point_pinned(point_index):
			var marker_path: NodePath = _cloth_point_assignments[point_index]
			var marker := get_node_or_null(marker_path) as Node3D
			if marker and marker.name == "Anchor":
				pinned_count += 1
	return pinned_count


func get_tent_score() -> Dictionary:
	var raised := is_tent_raised()
	var anchored_peg_count := 0
	for point_index in _cloth_point_assignments:
		if _held_cloth_points.has(point_index):
			continue
		if not cloth.is_point_pinned(point_index):
			continue
		var marker_path: NodePath = _cloth_point_assignments[point_index]
		var marker := get_node_or_null(marker_path) as Node3D
		if marker and marker.name == "Anchor":
			anchored_peg_count += 1

	var total_distance := 0.0
	for index in range(cloth.point_count):
		if index < _initial_cloth_points.size():
			total_distance += cloth.get_point_transform(index).distance_to(_initial_cloth_points[index])
	var average_distance := total_distance / float(cloth.point_count)
	var fabric_integrity := clampf(1.0 - average_distance / 1.5, 0.0, 1.0)

	var score := 30.0 if raised else 0.0
	score += anchored_peg_count * 10.0
	score += fabric_integrity * 30.0

	return {
		"raised": raised,
		"anchored_peg_count": anchored_peg_count,
		"fabric_integrity": fabric_integrity,
		"score": score,
	}


func reattach_nearest_peg(point_index: int) -> bool:
	if not _cloth_point_assignments.has(point_index):
		return false

	var current_marker_path: NodePath = _cloth_point_assignments[point_index]
	var current_marker := get_node(current_marker_path) as Node3D
	if current_marker == null:
		return false

	var closest_peg_marker: Node3D = null
	var closest_distance := INF
	for peg_path in peg_paths:
		var peg := get_node(peg_path) as RigidBody3D
		if peg == null:
			continue
		var anchor := peg.get_node("Anchor") as Node3D
		if anchor == null:
			continue
		var distance := anchor.global_position.distance_to(current_marker.global_position)
		if distance < closest_distance:
			closest_distance = distance
			closest_peg_marker = anchor

	if closest_peg_marker == null:
		return false

	cloth.set_point_pinned(point_index, true, closest_peg_marker.get_path())
	_cloth_point_assignments[point_index] = closest_peg_marker.get_path()
	return true
