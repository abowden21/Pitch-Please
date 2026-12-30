extends Node3D

const GROUND_SIZE := Vector2(80.0, 80.0)

@onready var camera: Camera3D = $Camera3D
@onready var sun: DirectionalLight3D = $Sun

var _camera_yaw := 0.0
var _camera_pitch := -0.25


func _ready() -> void:
	print("Pitch Please: project initialized.")
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_horizon_color = Color(0.72, 0.78, 0.86)
	sky_material.ground_horizon_color = Color(0.42, 0.44, 0.47)
	sky.sky_material = sky_material
	environment.sky = sky
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


func _process(delta: float) -> void:
	_camera_yaw += delta * 0.03
	camera.transform.origin = Vector3(
		cos(_camera_yaw) * 24.0,
		10.0,
		sin(_camera_yaw) * 24.0
	)
	camera.look_at(Vector3.ZERO, Vector3.UP)
