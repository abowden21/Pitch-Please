extends CanvasLayer

@onready var level_label: Label = $Control/Panel/VBox/LevelLabel
@onready var phase_label: Label = $Control/Panel/VBox/PhaseLabel
@onready var step_label: Label = $Control/Panel/VBox/StepRow/StepLabel
@onready var step_count_label: Label = $Control/Panel/VBox/StepRow/StepCountLabel
@onready var pip_row: HBoxContainer = $Control/Panel/VBox/PipRow
@onready var instruction_label: Label = $Control/Panel/VBox/InstructionLabel
@onready var timer_label: Label = $Control/Panel/VBox/StatsRow/TimerStat/TimerLabel
@onready var wind_label: Label = $Control/Panel/VBox/StatsRow/WindStat/WindLabel
@onready var stats_row: HBoxContainer = $Control/Panel/VBox/StatsRow

const PIP_DONE := Color("#8ed9be")
const PIP_CURRENT := Color("#ffc456")
const PIP_UPCOMING := Color(0.557, 0.851, 0.745, 0.22)

var _storm_director: Node3D
var _setup_manager: Node3D


func _ready() -> void:
	await get_tree().process_frame
	_storm_director = get_tree().get_first_node_in_group("storm_director")
	_setup_manager = get_tree().get_first_node_in_group("setup_manager")
	level_label.text = "LEVEL %02d   /   %s" % [GameState.current_level + 1, GameState.get_level_name().to_upper()]
	if _storm_director:
		_storm_director.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(_storm_director.get_phase_name())
	if _setup_manager:
		_setup_manager.step_changed.connect(_update_step)
		_update_step(_setup_manager.get_completed_step_count())


func _process(_delta: float) -> void:
	if _storm_director == null or not stats_row.visible:
		return
	var seconds_left := ceili(_storm_director.get_time_remaining())
	timer_label.text = "%02d:%02d" % [seconds_left / 60, seconds_left % 60]
	wind_label.text = "Wind %.1f" % _storm_director._current_wind_strength


func _update_step(step: int) -> void:
	step_label.text = _setup_manager.get_current_step_name()
	instruction_label.text = _setup_manager.get_current_instruction()
	step_count_label.text = "%02d / %02d" % [step + 1, pip_row.get_child_count()]
	for pip in pip_row.get_children():
		var index := pip.get_index()
		pip.self_modulate = PIP_DONE if index < step else (PIP_CURRENT if index == step else PIP_UPCOMING)


func _on_phase_changed(phase_name: String) -> void:
	phase_label.text = phase_name
	stats_row.visible = _storm_director.current_phase != _storm_director.Phase.SETUP
