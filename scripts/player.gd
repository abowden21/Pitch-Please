extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const JUMP_VELOCITY := 4.5
const MOUSE_SENSITIVITY := 0.002
const GRAVITY := 9.8

@export var camera_path: NodePath = "Camera3D"

@onready var camera: Camera3D = get_node(camera_path)
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var grab_controller: Node3D = $Camera3D/GrabController
@onready var hud: CanvasLayer = $HUD

var _camera_pitch := 0.0


func _enter_tree() -> void:
	if name.is_valid_int():
		set_multiplayer_authority(int(name))


func _ready() -> void:
	if is_multiplayer_authority():
		body_mesh.visible = false
		camera.current = true
		hud.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		body_mesh.visible = true
		camera.current = false
		hud.visible = false
		grab_controller.process_mode = Node.PROCESS_MODE_DISABLED


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion:
		rotation.y -= event.relative.x * MOUSE_SENSITIVITY
		_camera_pitch = clamp(_camera_pitch - event.relative.y * MOUSE_SENSITIVITY, -1.2, 1.2)
		camera.rotation.x = _camera_pitch
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	var speed := SPRINT_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()
