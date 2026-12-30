extends CanvasLayer

@onready var level_label: Label = $Control/Panel/VBox/LevelLabel
@onready var phase_label: Label = $Control/Panel/VBox/PhaseLabel
@onready var step_label: Label = $Control/Panel/VBox/StepLabel
@onready var instruction_label: Label = $Control/Panel/VBox/InstructionLabel
@onready var timer_label: Label = $Control/Panel/VBox/TimerLabel
@onready var wind_label: Label = $Control/Panel/VBox/WindLabel

var _storm_director: Node3D
var _setup_manager: Node3D


func _ready() -> void:
	await get_tree().process_frame
	_storm_director = get_tree().get_first_node_in_group("storm_director")
	_setup_manager = get_tree().get_first_node_in_group("setup_manager")
	if _storm_director:
		_storm_director.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(_storm_director.get_phase_name())


func _process(_delta: float) -> void:
	if _storm_director == null:
		return

	level_label.text = "Level %d: %s" % [GameState.current_level + 1, GameState.get_level_name()]
	phase_label.text = _storm_director.get_phase_name()
	timer_label.text = "Time left: %d" % int(ceil(_storm_director.get_time_remaining()))
	wind_label.text = "Wind: %.1f" % _storm_director._current_wind_strength

	if _setup_manager:
		step_label.text = "Step %d/5: %s" % [
			_setup_manager.get_completed_step_count() + 1,
			_setup_manager.get_current_step_name()
		]
		instruction_label.text = _setup_manager.get_current_instruction()


func _on_phase_changed(phase_name: String) -> void:
	phase_label.text = phase_name
