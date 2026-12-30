extends AudioStreamPlayer

const SAMPLE_RATE := 44100
const DURATION := 2.0
const FILTER_AMOUNT := 0.12

var _storm_director: Node3D


func _ready() -> void:
	_create_wind_loop()
	call_deferred("_setup_storm_director")
	play()


func _exit_tree() -> void:
	stop()
	stream = null


func _setup_storm_director() -> void:
	_storm_director = get_tree().get_first_node_in_group("storm_director")


func _process(_delta: float) -> void:
	if _storm_director == null:
		return

	var wind_strength: float = _storm_director._current_wind_strength
	var normalized_strength := clampf(wind_strength / 10.0, 0.0, 1.0)
	volume_db = linear_to_db(0.08 + normalized_strength * 0.75)
	pitch_scale = 0.85 + normalized_strength * 0.4


func _create_wind_loop() -> void:
	var sample_count := int(SAMPLE_RATE * DURATION)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	var filtered_value := 0.0
	for index in range(sample_count):
		var noise := randf() * 2.0 - 1.0
		filtered_value = lerpf(filtered_value, noise, FILTER_AMOUNT)
		var sample := int(clampf(filtered_value, -1.0, 1.0) * 32767.0)
		data[index * 2] = sample & 0xFF
		data[index * 2 + 1] = (sample >> 8) & 0xFF

	var wind_stream := AudioStreamWAV.new()
	wind_stream.format = AudioStreamWAV.FORMAT_16_BITS
	wind_stream.mix_rate = SAMPLE_RATE
	wind_stream.stereo = false
	wind_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind_stream.loop_begin = 0
	wind_stream.loop_end = sample_count
	wind_stream.data = data
	stream = wind_stream
