extends CanvasLayer

@onready var phase_label: Label = $Control/Panel/VBox/PhaseLabel
@onready var timer_label: Label = $Control/Panel/VBox/TimerLabel
@onready var wind_label: Label = $Control/Panel/VBox/WindLabel

var _storm_director: Node3D


func _ready() -> void:
	await get_tree().process_frame
	_storm_director = get_tree().get_first_node_in_group("storm_director")
	if _storm_director:
		_storm_director.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(_storm_director.get_phase_name())


func _process(_delta: float) -> void:
	if _storm_director == null:
		return

	phase_label.text = _storm_director.get_phase_name()
	timer_label.text = "Time left: %d" % int(ceil(_storm_director.get_time_remaining()))
	wind_label.text = "Wind: %.1f" % _storm_director._current_wind_strength


func _on_phase_changed(phase_name: String) -> void:
	phase_label.text = phase_name
