extends AudioStreamPlayer

const WIND_STREAM := preload("res://assets/audio/wind.wav")

var _storm_director: Node3D


func _ready() -> void:
	stream = WIND_STREAM
	call_deferred("_setup_storm_director")
	play()


func _exit_tree() -> void:
	stop()


func _setup_storm_director() -> void:
	_storm_director = get_tree().get_first_node_in_group("storm_director")


func _process(_delta: float) -> void:
	if _storm_director == null:
		return

	var wind_strength: float = _storm_director._current_wind_strength
	var normalized_strength := clampf(wind_strength / 10.0, 0.0, 1.0)
	volume_db = linear_to_db(0.08 + normalized_strength * 0.75)
	pitch_scale = 0.85 + normalized_strength * 0.4
