extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const JUMP_VELOCITY := 4.5
const MOUSE_SENSITIVITY := 0.002
const GRAVITY := 9.8

const COSMETIC_COLORS := [
	Color(0.12, 0.45, 0.46),
	Color(0.75, 0.31, 0.18),
	Color(0.85, 0.64, 0.18),
	Color(0.43, 0.22, 0.48),
]

@export var camera_path: NodePath = "Camera3D"

@onready var camera: Camera3D = get_node(camera_path)
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var camper_model: Node3D = $CamperModel
@onready var animation_player: AnimationPlayer = camper_model.get_node("AnimationPlayer")
@onready var grab_controller: Node3D = $Camera3D/GrabController
@onready var view_model: Node3D = $Camera3D/ViewModel
@onready var hud: CanvasLayer = $HUD

var _camera_pitch := 0.0
var _current_animation := "idle"
var action_animation := ""
var aim_pitch := 0.0
var _action_timer := 0.0


func _enter_tree() -> void:
	if name.is_valid_int():
		set_multiplayer_authority(int(name))


func _ready() -> void:
	_apply_cosmetic_color()
	if is_multiplayer_authority():
		camper_model.visible = false
		view_model.visible = true
		camera.current = true
		hud.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		camper_model.visible = true
		view_model.visible = false
		camera.current = false
		hud.visible = false
		grab_controller.process_mode = Node.PROCESS_MODE_DISABLED


func _apply_cosmetic_color() -> void:
	var mesh := camper_model.find_children("*", "MeshInstance3D", true, false)
	if mesh.is_empty():
		return

	var cosmetic_index := 0
	if name.is_valid_int():
		cosmetic_index = int(name) % COSMETIC_COLORS.size()

	var material := StandardMaterial3D.new()
	material.albedo_color = COSMETIC_COLORS[cosmetic_index]
	material.roughness = 0.75
	mesh[0].set_surface_override_material(0, material)


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion:
		rotation.y -= event.relative.x * MOUSE_SENSITIVITY
		_camera_pitch = clamp(_camera_pitch - event.relative.y * MOUSE_SENSITIVITY, -1.2, 1.2)
		aim_pitch = _camera_pitch
		camera.rotation.x = _camera_pitch
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("grab"):
		action_animation = "grab"
		_action_timer = 0.0
	elif event.is_action_released("grab"):
		action_animation = ""
		_action_timer = 0.0
	elif event.is_action_pressed("interact"):
		action_animation = "hammer"
		_action_timer = 1.67


func _physics_process(delta: float) -> void:
	if _action_timer > 0.0:
		_action_timer -= delta
		if _action_timer <= 0.0:
			action_animation = ""
			_action_timer = 0.0

	if is_multiplayer_authority():
		_process_local_movement(delta)
	else:
		camera.rotation.x = aim_pitch
	_update_animation()


func _process_local_movement(delta: float) -> void:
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


func _update_animation() -> void:
	var target_animation := "idle"
	if action_animation != "":
		target_animation = action_animation
	elif not is_on_floor():
		target_animation = "jump"
	elif Vector2(velocity.x, velocity.z).length() > 6.0:
		target_animation = "run"
	elif Vector2(velocity.x, velocity.z).length() > 0.5:
		target_animation = "walk"

	if target_animation != _current_animation:
		_current_animation = target_animation
		animation_player.play(_current_animation)
