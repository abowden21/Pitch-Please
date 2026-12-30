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

const SETUP_HARD_CAP := 240.0

var current_phase: Phase = Phase.SETUP
var time_in_phase := 0.0
var _wind_time := 0.0
var _wind_direction := 0.0
var _target_wind_strength := 1.0
var _current_wind_strength := 1.0
var _setup_manager: Node3D


func _ready() -> void:
	add_to_group("storm_director")
	_setup_manager = get_tree().get_first_node_in_group("setup_manager")
	wind_area.wind_source_path = wind_source.get_path()
	wind_area.wind_attenuation_factor = 0.05
	_enter_phase(Phase.SETUP)


func _physics_process(delta: float) -> void:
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


func _check_phase_transition() -> void:
	if current_phase == Phase.SETUP:
		var setup_complete: bool = _setup_manager != null and _setup_manager.is_setup_complete()
		if not setup_complete and time_in_phase < SETUP_HARD_CAP:
			return

	if time_in_phase < PHASE_DURATIONS[current_phase]:
		return

	match current_phase:
		Phase.SETUP:
			_enter_phase(Phase.GUST_FRONT)
		Phase.GUST_FRONT:
			_enter_phase(Phase.LULL)
		Phase.LULL:
			_enter_phase(Phase.STORM)
		Phase.STORM:
			_enter_phase(Phase.RESULTS)
			storm_finished.emit()
		Phase.RESULTS:
			_enter_phase(Phase.SETUP)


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
	wind_source.rotation.y = _wind_direction
