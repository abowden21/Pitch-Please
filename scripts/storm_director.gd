extends Node3D

signal phase_changed(phase_name: String)
signal storm_finished

enum Phase {
	SETUP,
	GUST_FRONT,
	LULL,
	STORM,
	RESULTS,
}

const PHASE_NAMES := {
	Phase.SETUP: "Set up camp",
	Phase.GUST_FRONT: "Gust front",
	Phase.LULL: "Catch your breath",
	Phase.STORM: "Storm",
	Phase.RESULTS: "Results",
}

const PHASE_DURATIONS := {
	Phase.SETUP: 75.0,
	Phase.GUST_FRONT: 45.0,
	Phase.LULL: 25.0,
	Phase.STORM: 90.0,
	Phase.RESULTS: 15.0,
}

const WIND_RANGES := {
	Phase.SETUP: Vector2(0.5, 1.5),
	Phase.GUST_FRONT: Vector2(3.0, 6.0),
	Phase.LULL: Vector2(1.0, 2.0),
	Phase.STORM: Vector2(5.0, 9.0),
	Phase.RESULTS: Vector2(0.5, 1.0),
}

const LEVEL_WIND_SCALES := [
	0.75,
	1.0,
	1.35,
]

@export var tent_path: NodePath = "../Tent"

@onready var tent: Node3D = get_node(tent_path)
@onready var wind_area: Area3D = tent.get_node("WindArea")
@onready var wind_source: Marker3D = tent.get_node("WindArea/WindSource")

const READY_GRACE_SECONDS := 5.0

var current_phase: Phase = Phase.SETUP
var time_in_phase := 0.0
var _wind_time := 0.0
var _wind_direction := 0.0
var _target_wind_strength := 1.0
var _current_wind_strength := 1.0
var _setup_manager: Node3D
var _ready_time := 0.0


func _ready() -> void:
	add_to_group("storm_director")
	_setup_manager = get_node("../SetupManager")
	wind_area.wind_source_path = wind_source.get_path()
	wind_area.wind_attenuation_factor = 0.05
	_enter_phase(Phase.SETUP)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		time_in_phase += delta
		return
	time_in_phase += delta
	_wind_time += delta
	_wind_direction += delta * 0.035

	_update_wind(delta)
	_check_phase_transition()


func get_phase_name() -> String:
	return PHASE_NAMES[current_phase]


func get_time_remaining() -> float:
	return max(0.0, PHASE_DURATIONS[current_phase] - time_in_phase)


func _enter_phase(phase: Phase) -> void:
	current_phase = phase
	time_in_phase = 0.0
	_target_wind_strength = WIND_RANGES[phase].x
	phase_changed.emit(get_phase_name())
	if multiplayer.is_server() and multiplayer.get_peers().size() > 0:
		_sync_phase.rpc(phase)


@rpc("authority", "reliable")
func _sync_phase(phase: int) -> void:
	current_phase = phase as Phase
	time_in_phase = 0.0
	phase_changed.emit(get_phase_name())
	if current_phase == Phase.RESULTS:
		storm_finished.emit()


func _check_phase_transition() -> void:
	if current_phase == Phase.SETUP:
		if _setup_manager.is_ready_for_storm():
			_ready_time += get_physics_process_delta_time()
		else:
			_ready_time = 0.0
		if _ready_time < READY_GRACE_SECONDS:
			return
		_enter_phase(Phase.GUST_FRONT)
		return
	if current_phase == Phase.RESULTS:
		return

	if time_in_phase < PHASE_DURATIONS[current_phase]:
		return

	match current_phase:
		Phase.GUST_FRONT:
			_enter_phase(Phase.LULL)
		Phase.LULL:
			_enter_phase(Phase.STORM)
		Phase.STORM:
			_enter_phase(Phase.RESULTS)
			storm_finished.emit()


func _update_wind(delta: float) -> void:
	var wind_range: Vector2 = WIND_RANGES[current_phase]
	var level_scale: float = LEVEL_WIND_SCALES[GameState.current_level]
	var gust: float = max(0.0, sin(_wind_time * TAU * 0.14))
	var noise: float = randf() * 0.3
	_target_wind_strength = lerpf(wind_range.x, wind_range.y, gust) * level_scale + noise

	_current_wind_strength = lerpf(
		_current_wind_strength,
		_target_wind_strength,
		clamp(delta * 3.0, 0.0, 1.0)
	)

	wind_area.wind_force_magnitude = _current_wind_strength
	wind_source.position = Vector3(sin(_wind_direction) * 5.0, 0.0, cos(_wind_direction) * 5.0)
	wind_source.rotation.y = _wind_direction
