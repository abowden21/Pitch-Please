extends Node3D

const WIND_BASE_STRENGTH := 2.0
const WIND_GUST_STRENGTH := 4.5
const WIND_GUST_FREQUENCY := 0.16
const WIND_DIRECTION_CHANGE_SPEED := 0.04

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
var _wind_time := 0.0
var _wind_direction := 0.0


func _ready() -> void:
	_setup_cloth()
	_setup_wind()


func _physics_process(delta: float) -> void:
	_update_wind(delta)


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

	_pin_marker_to_cloth("TentPole/PoleTop")
	_pin_marker_to_cloth("PegFL/Anchor")
	_pin_marker_to_cloth("PegFR/Anchor")
	_pin_marker_to_cloth("PegBL/Anchor")
	_pin_marker_to_cloth("PegBR/Anchor")


func _setup_wind() -> void:
	wind_area.wind_source_path = wind_source.get_path()
	wind_area.wind_force_magnitude = WIND_BASE_STRENGTH
	wind_area.wind_attenuation_factor = 0.05


func _update_wind(delta: float) -> void:
	_wind_time += delta
	_wind_direction += WIND_DIRECTION_CHANGE_SPEED * delta

	var gust: float = sin(_wind_time * TAU * WIND_GUST_FREQUENCY)
	var noise: float = randf() * 0.35
	var strength: float = WIND_BASE_STRENGTH + WIND_GUST_STRENGTH * max(0.0, gust) + noise
	wind_area.wind_force_magnitude = strength

	wind_source.rotation.y = _wind_direction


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
	return pole_top.global_position.y > 1.2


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
