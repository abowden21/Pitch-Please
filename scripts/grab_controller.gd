extends Node3D

const RAY_LENGTH := 6.0
const DEFAULT_GRAB_DISTANCE := 2.5
const GRAB_DISTANCE_MIN := 0.8
const GRAB_DISTANCE_MAX := 5.0
const SCROLL_STEP := 0.25

@export var camera_path: NodePath = ".."

@onready var camera: Camera3D = get_node(camera_path)
@onready var hand_anchor: StaticBody3D = $HandAnchor

var _grabbed_soft_body: SoftBody3D = null
var _grabbed_point_index := -1
var _grabbed_rigid_body: RigidBody3D = null
var _active_joint: PinJoint3D = null
var _grab_distance := DEFAULT_GRAB_DISTANCE


func _ready() -> void:
	hand_anchor.global_position = camera.global_position + camera.global_transform.basis.z * _grab_distance


func _unhandled_input(event: InputEvent) -> void:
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


func _physics_process(delta: float) -> void:
	hand_anchor.global_position = camera.global_position + camera.global_transform.basis.z * _grab_distance


func _try_grab() -> void:
	var space_state := get_world_3d().direct_space_state
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * RAY_LENGTH)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var result := space_state.intersect_ray(query)

	if result.is_empty():
		return

	var collider: Object = result["collider"]
	var hit_position: Vector3 = result["position"]

	if collider is SoftBody3D:
		_grab_soft_body(collider as SoftBody3D, hit_position)
	elif collider is RigidBody3D and collider.is_in_group("grabbable"):
		_grab_rigid_body(collider as RigidBody3D, hit_position)


func _release_grab() -> void:
	if _grabbed_soft_body and _grabbed_point_index >= 0:
		_grabbed_soft_body.set_point_pinned(_grabbed_point_index, false)
		_grabbed_soft_body = null
		_grabbed_point_index = -1

	if _active_joint:
		_active_joint.queue_free()
		_active_joint = null

	if _grabbed_rigid_body:
		_grabbed_rigid_body.linear_damp = 0.0
		_grabbed_rigid_body = null


func _grab_soft_body(soft_body: SoftBody3D, hit_position: Vector3) -> void:
	var local_hit := soft_body.global_transform.affine_inverse() * hit_position
	var closest_index := -1
	var closest_distance := INF

	for i in range(soft_body.point_count):
		var point_position: Vector3 = soft_body.get_point_transform(i)
		var distance := point_position.distance_to(local_hit)
		if distance < closest_distance:
			closest_distance = distance
			closest_index = i

	if closest_index < 0:
		return

	_grabbed_soft_body = soft_body
	_grabbed_point_index = closest_index
	soft_body.set_point_pinned(closest_index, true, hand_anchor.get_path())


func _grab_rigid_body(rigid_body: RigidBody3D, hit_position: Vector3) -> void:
	_grabbed_rigid_body = rigid_body
	rigid_body.linear_damp = 2.0

	hand_anchor.global_position = hit_position

	var joint := PinJoint3D.new()
	joint.node_a = hand_anchor.get_path()
	joint.node_b = rigid_body.get_path()
	joint.global_position = hit_position
	add_child(joint)
	_active_joint = joint
