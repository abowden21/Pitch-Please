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
var _held_pin_positions := {}
var _held_pin_velocities := {}
var _initial_cloth_points := PackedVector3Array()
var _cloth_edges: Array[Vector2i] = []
var _corner_targets := {}
var _peg_driven: Array[bool] = [false, false, false, false]
var _peg_rings: Array[MeshInstance3D] = []
var _pole_planted := false
var _base_guide: Node3D
var _pin_targets := {}
var _wind_time := 0.0
var _corner_fatigue := {}
var _loose_corner_markers := {}
var _canvas_material: ShaderMaterial
var _pole_support_offsets := {}
var _cloth_neighbors: Array[Array] = []
var _pole_support_center := Vector3.ZERO
var _returning_support := {}


func _ready() -> void:
	add_to_group("tent")
	_setup_cloth()
	_setup_pitch_guides()


func _setup_cloth() -> void:
	cloth.linear_stiffness = 0.75
	cloth.simulation_precision = 16
	cloth.total_mass = 0.8
	cloth.damping_coefficient = 0.12
	cloth.pressure_coefficient = 0.0
	cloth.collision_layer = 1
	cloth.collision_mask = 1
	var material := cloth.get_surface_override_material(0) as ShaderMaterial
	if material:
		_canvas_material = material.duplicate() as ShaderMaterial
		cloth.set_surface_override_material(0, _canvas_material)

	cloth.add_collision_exception_with(pole)
	for peg in pegs:
		cloth.add_collision_exception_with(peg)

	_initial_cloth_points.clear()
	for index in range(cloth.point_count):
		_initial_cloth_points.append(cloth.get_point_transform(index))
		_cloth_neighbors.append([])
	# Store neighboring vertices of the regular cloth grid for stretch scoring.
	for a in range(_initial_cloth_points.size()):
		for b in range(a + 1, _initial_cloth_points.size()):
			var distance := _initial_cloth_points[a].distance_to(_initial_cloth_points[b])
			if distance > 0.01 and distance < 0.40:
				_cloth_edges.append(Vector2i(a, b))
				_cloth_neighbors[a].append(b)
				_cloth_neighbors[b].append(a)

	# A small curved patch distributes the pole's support across the fabric.
	# A single pinned vertex creates a needle-like peak when the pole rises.
	var pole_top := pole.get_node("PoleTop") as Node3D
	_pole_support_center = pole_top.global_position
	for index in range(_initial_cloth_points.size()):
		var rest := _initial_cloth_points[index]
		var radial := Vector2(rest.x, rest.z)
		if radial.length() > 0.61:
			continue
		var offset := Vector3(radial.x * 0.85, -maxf(0.0, radial.length() - 0.25) * 0.55, radial.y * 0.85)
		_pole_support_offsets[index] = offset
		pin_cloth_to(index, pole_top)
		_cloth_point_assignments[index] = pole_top.get_path()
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
	_corner_targets[point_index] = marker.get_path()


func _setup_pitch_guides() -> void:
	_base_guide = Node3D.new()
	_base_guide.name = "PolePlacementGuide"
	add_child(_base_guide)
	_add_guide_ring(_base_guide, 0.42, 0.38, Color("ffd169"))
	var label := Label3D.new()
	label.text = "POLE BASE"
	label.font_size = 32
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.position.y = 0.28
	_base_guide.add_child(label)
	for peg in pegs:
		# Loose pegs stay where the player finds them until picked up.
		peg.freeze = true
		var ring := _add_guide_ring(peg, 0.13, 0.10, Color("ffc456"))
		ring.position.y = -0.10
		_peg_rings.append(ring)


func _add_guide_ring(parent: Node3D, outer: float, inner: float, color: Color) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.outer_radius = outer
	mesh.inner_radius = inner
	mesh.rings = 32
	mesh.ring_segments = 8
	ring.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	ring.material_override = material
	parent.add_child(ring)
	ring.position.y = 0.025
	return ring


func set_peg_held(peg: RigidBody3D) -> void:
	var index := pegs.find(peg)
	if index < 0:
		return
	_peg_driven[index] = false
	peg.freeze = false
	_update_pitch_guides()


func drive_peg(peg: RigidBody3D) -> bool:
	var index := pegs.find(peg)
	if index < 0 or _peg_driven[index]:
		return false
	var position := peg.global_position
	position.y = global_position.y + 0.04
	peg.global_transform = Transform3D(Basis.IDENTITY, position)
	peg.linear_velocity = Vector3.ZERO
	peg.angular_velocity = Vector3.ZERO
	peg.freeze = true
	_peg_driven[index] = true
	_update_pitch_guides()
	return true


func _update_pitch_guides() -> void:
	if _base_guide:
		_base_guide.visible = not _pole_planted
	for index in range(_peg_rings.size()):
		var material := _peg_rings[index].material_override as StandardMaterial3D
		material.albedo_color = Color("8ed9be") if _peg_driven[index] else Color("ffc456")


func are_all_corners_secured() -> bool:
	return get_pinned_corner_count() == 4 and not _peg_driven.has(false)


func apply_pitch_state(planted: bool, driven: Array) -> void:
	_pole_planted = planted
	if driven.size() == _peg_driven.size():
		for index in range(driven.size()):
			_peg_driven[index] = driven[index]
	_update_pitch_guides()


func _pin_marker_to_cloth(marker_path: NodePath) -> void:
	var marker := get_node(marker_path) as Node3D
	if marker == null:
		return

	var local_marker_position := cloth.global_transform.affine_inverse() * marker.global_position
	var point_index := _find_closest_cloth_point(local_marker_position)
	if point_index < 0:
		return

	pin_cloth_to(point_index, marker)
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
	var horizontal := Vector2(base.x - center.x, base.z - center.z).length()
	if axis.dot(Vector3.UP) < 0.85 or horizontal > 0.9 or absf(base.y - center.y) > 1.1:
		return false
	pole.global_transform = Transform3D(Basis.IDENTITY, center + Vector3.UP * 1.03)
	pole.linear_velocity = Vector3.ZERO
	pole.angular_velocity = Vector3.ZERO
	pole.freeze = true
	_pole_planted = true
	_update_pitch_guides()
	return true


func release_cloth_point(point_index: int) -> void:
	_held_cloth_points.erase(point_index)
	if _cloth_point_assignments.has(point_index):
		var marker := get_node_or_null(_cloth_point_assignments[point_index]) as Node3D
		if marker and marker.name == "PoleTop":
			pin_cloth_to(point_index, marker)
			return
	_held_pin_positions.erase(point_index)
	_held_pin_velocities.erase(point_index)
	_pin_targets.erase(point_index)
	cloth.set_point_pinned(point_index, false)


func pin_cloth_to(point_index: int, target: Node3D) -> void:
	if _held_cloth_points.has(point_index):
		# Start at the fabric's current position instead of teleporting it to
		# the hand. This avoids a sharp impulse when grabbing near the pole.
		_held_pin_positions[point_index] = get_cloth_point_global(point_index)
		_held_pin_velocities[point_index] = Vector3.ZERO
		cloth.set_point_pinned(point_index, true)
		_pin_targets[point_index] = target
		return
	if _pole_support_offsets.has(point_index) and target == pole.get_node("PoleTop") and _held_pin_positions.has(point_index):
		_returning_support[point_index] = _held_pin_positions[point_index]
	_held_pin_positions.erase(point_index)
	_held_pin_velocities.erase(point_index)
	cloth.set_point_pinned(point_index, true)
	_pin_targets[point_index] = target
	var position := target.global_position
	if _pole_support_offsets.has(point_index) and target == pole.get_node("PoleTop"):
		position = _pole_support_center + Vector3(_pole_support_offsets[point_index])
		position.y = maxf(position.y, global_position.y + 0.06)
	if _returning_support.has(point_index):
		position = _returning_support[point_index]
	PhysicsServer3D.soft_body_move_point(cloth.get_physics_rid(), point_index, position)


func _physics_process(delta: float) -> void:
	if _canvas_material:
		_canvas_material.set_shader_parameter("wind_strength", wind_area.wind_force_magnitude)
	if not multiplayer.is_server():
		return
	_wind_time += delta
	var pole_top := pole.get_node("PoleTop") as Node3D
	_pole_support_center = _pole_support_center.move_toward(pole_top.global_position, 9.0 * delta)
	var rid := cloth.get_physics_rid()
	var wind_direction := global_position - wind_source.global_position
	wind_direction.y = 0.0
	wind_direction = wind_direction.normalized()
	var point_force := cloth.total_mass / maxf(1.0, float(cloth.point_count)) * wind_area.wind_force_magnitude * 2.0
	var points := PackedVector3Array()
	for index in range(cloth.point_count):
		points.append(PhysicsServer3D.soft_body_get_point_global_position(rid, index))
	# The cloth solver can pass through the thin ground collider. Keep free
	# vertices above the campsite floor so corners remain reachable.
	for index in range(cloth.point_count):
		if _pin_targets.has(index):
			continue
		var point := points[index]
		var flutter := sin(_wind_time * 5.0 + point.x * 3.0 + point.z * 4.0)
		var force := wind_direction * point_force * (1.0 + flutter * 0.25)
		force.y = point_force * flutter * 0.22
		PhysicsServer3D.soft_body_apply_point_force(rid, index, force)
		if point.y < global_position.y + 0.06:
			point.y = global_position.y + 0.06
			PhysicsServer3D.soft_body_move_point(rid, index, point)
		_smooth_pole_neighborhood(rid, index, points)
	# Explicitly move pinned vertices every physics tick. Node attachment paths
	# alone do not follow moving targets reliably during runtime pitching.
	for index in _pin_targets.keys():
		var target: Node3D = _pin_targets[index]
		if is_instance_valid(target):
			var position := target.global_position
			if _held_pin_positions.has(index):
				var current: Vector3 = _held_pin_positions[index]
				var velocity: Vector3 = _held_pin_velocities.get(index, Vector3.ZERO)
				var difference := position - current
				var desired := (difference * 12.0).limit_length(5.5)
				velocity = velocity.move_toward(desired, 18.0 * delta)
				var step := velocity * delta
				if difference.length_squared() < 0.000025 or step.dot(difference) >= difference.length_squared():
					position = position
					velocity = Vector3.ZERO
				else:
					position = current + step
				_held_pin_velocities[index] = velocity
				_held_pin_positions[index] = position
			if _pole_support_offsets.has(index) and target == pole.get_node("PoleTop"):
				position = _pole_support_center + Vector3(_pole_support_offsets[index])
				position.y = maxf(position.y, global_position.y + 0.06)
				if _returning_support.has(index):
					var returning := Vector3(_returning_support[index]).move_toward(position, 5.0 * delta)
					_returning_support[index] = returning
					if returning.distance_to(position) < 0.005:
						_returning_support.erase(index)
					position = returning
			PhysicsServer3D.soft_body_move_point(rid, index, position)
		else:
			_pin_targets.erase(index)
			cloth.set_point_pinned(index, false)
	_update_corner_loads(wind_direction, wind_area.wind_force_magnitude, delta)


func _smooth_pole_neighborhood(rid: RID, index: int, points: PackedVector3Array) -> void:
	var rest := _initial_cloth_points[index]
	if Vector2(rest.x, rest.z).length() > 1.3 or _cloth_neighbors[index].is_empty():
		return
	var average := Vector3.ZERO
	for neighbor: int in _cloth_neighbors[index]:
		average += points[neighbor]
	average /= float(_cloth_neighbors[index].size())
	var correction := average - points[index]
	var deviation := correction.length()
	if deviation > 0.09:
		# Remove isolated peaks gradually, keeping natural folds and pinned points.
		var adjustment := correction.normalized() * minf((deviation - 0.09) * 0.18, 0.02)
		var position := points[index] + adjustment
		position.y = maxf(position.y, global_position.y + 0.06)
		PhysicsServer3D.soft_body_move_point(rid, index, position)


func _update_corner_loads(wind_direction: Vector3, strength: float, delta: float) -> void:
	for index in _corner_targets:
		if not _pin_targets.has(index) or _held_cloth_points.has(index):
			_corner_fatigue[index] = 0.0
			continue
		var anchor: Node3D = _pin_targets[index]
		var peg := anchor.get_parent() as RigidBody3D
		var peg_index := pegs.find(peg)
		if peg_index < 0:
			continue
		var radial := anchor.global_position - global_position
		radial.y = 0.0
		var exposure := maxf(0.0, radial.normalized().dot(wind_direction))
		var load := strength * (0.55 + 0.45 * exposure)
		var resistance := 5.4 if _peg_driven[peg_index] else 2.0
		var fatigue := maxf(0.0, float(_corner_fatigue.get(index, 0.0)) + (load - resistance) * delta)
		_corner_fatigue[index] = fatigue
		if fatigue >= 2.0:
			# A loaded corner pulls free. The peg can be driven again during a lull.
			var loose := _loose_corner_markers.get(index) as Marker3D
			if loose == null:
				loose = Marker3D.new()
				add_child(loose)
				_loose_corner_markers[index] = loose
			var inward := (global_position - anchor.global_position).normalized()
			loose.global_position = anchor.global_position + inward * 0.25
			loose.global_position = Vector3(loose.global_position.x, global_position.y + 0.08, loose.global_position.z)
			pin_cloth_to(index, loose)
			_peg_driven[peg_index] = false
			_corner_fatigue[index] = 0.0
			_update_pitch_guides()


func mark_cloth_point_held(point_index: int) -> void:
	_held_cloth_points[point_index] = true


func is_pole_planted() -> bool:
	return _pole_planted and is_tent_raised()


func set_pole_held() -> void:
	_pole_planted = false
	pole.freeze = false
	_update_pitch_guides()


func assist_pole_upright() -> void:
	# Help a held pole rotate into its usable pitching orientation.
	var axis := pole.global_transform.basis.y.normalized()
	var correction := axis.cross(Vector3.UP)
	if axis.dot(Vector3.UP) < -0.98:
		correction = pole.global_transform.basis.x.normalized()
	# The thin pole has very low axial inertia. Bound angular speed directly
	# while held to avoid unstable torque feedback in the physics solver.
	pole.angular_velocity = (correction * 6.0).limit_length(6.0)


func get_corner_point_indices() -> Array[int]:
	var corner_indices: Array[int] = []
	for point_index in _cloth_point_assignments:
		var marker_path: NodePath = _cloth_point_assignments[point_index]
		var marker := get_node_or_null(marker_path) as Node3D
		if marker and marker.name == "Anchor":
			corner_indices.append(point_index)
	return corner_indices


func find_corner_near(world_position: Vector3) -> int:
	var best := -1
	var distance := 0.5
	for index in _corner_targets:
		var point := get_cloth_point_global(index)
		var candidate := point.distance_to(world_position)
		if candidate < distance:
			distance = candidate
			best = index
	return best


func get_cloth_point_global(index: int) -> Vector3:
	return PhysicsServer3D.soft_body_get_point_global_position(cloth.get_physics_rid(), index)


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

	var held_target := _pin_targets.get(point_index) as Node3D
	var point_position: Vector3 = _held_pin_positions.get(point_index, held_target.global_position if held_target else get_cloth_point_global(point_index))
	var target_path: NodePath = _corner_targets.get(point_index, NodePath())
	var anchor := get_node_or_null(target_path) as Node3D
	if anchor == null:
		return false
	if anchor.global_position.distance_to(point_position) > 0.85:
		return false

	pin_cloth_to(point_index, anchor)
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
			if marker and marker.name == "Anchor" and _pin_targets.get(point_index) == marker:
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
		if marker and marker.name == "Anchor" and _pin_targets.get(point_index) == marker:
			anchored_peg_count += 1

	var stretch := 0.0
	for edge in _cloth_edges:
		var rest := _initial_cloth_points[edge.x].distance_to(_initial_cloth_points[edge.y])
		var current := get_cloth_point_global(edge.x).distance_to(get_cloth_point_global(edge.y))
		stretch += clampf(current / rest - 1.6, 0.0, 1.0)
	var fabric_integrity := 1.0 - stretch / maxf(1.0, float(_cloth_edges.size()))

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

	pin_cloth_to(point_index, closest_peg_marker)
	_cloth_point_assignments[point_index] = closest_peg_marker.get_path()
	return true
