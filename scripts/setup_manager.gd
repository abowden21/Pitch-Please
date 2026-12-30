extends Node3D

signal step_changed(step_index: int)
signal setup_completed

const STEP_NAMES := [
	"Lift the tent fabric",
	"Raise the center pole",
	"Hook two corners",
	"Hook the remaining corners",
	"Survive the storm",
]

const STEP_INSTRUCTIONS := [
	"Grab the orange fabric and lift it off the ground.",
	"Hold the pole upright in the middle, then release near the ground to plant it.",
	"Pull two cloth corners onto their pegs.",
	"Pull the remaining two corners onto their pegs.",
	"Aim at each yellow peg and press E to drive it. Keep the tent standing through the storm.",
]

@export var tent_path: NodePath = "../Tent"
@export var players_path: NodePath = "../Players"
@export var storm_director_path: NodePath = "../StormDirector"

@onready var tent: Node3D = get_node(tent_path)
@onready var players: Node3D = get_node(players_path)
@onready var storm_director: Node3D = get_node(storm_director_path)

var current_step := 0
var completed_steps: Array[bool] = [false, false, false, false, false]


func _ready() -> void:
	add_to_group("setup_manager")


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	if current_step >= STEP_NAMES.size():
		return

	if _is_step_complete(current_step):
		completed_steps[current_step] = true
		current_step += 1
		if current_step >= STEP_NAMES.size():
			setup_completed.emit()
		else:
			step_changed.emit(current_step)
		if multiplayer.get_peers().size() > 0:
			_sync_step.rpc(current_step)


@rpc("authority", "reliable")
func _sync_step(step: int) -> void:
	current_step = clampi(step, 0, STEP_NAMES.size())
	for index in range(completed_steps.size()):
		completed_steps[index] = index < current_step
	step_changed.emit(current_step)


func is_ready_for_storm() -> bool:
	return current_step >= 4 and tent.is_pole_planted() and tent.are_all_corners_secured()


func get_current_step_name() -> String:
	if current_step >= STEP_NAMES.size():
		return "Camp secured"
	return STEP_NAMES[current_step]


func get_current_instruction() -> String:
	if current_step >= STEP_INSTRUCTIONS.size():
		return "The tent is ready."
	return STEP_INSTRUCTIONS[current_step]


func get_completed_step_count() -> int:
	var count := 0
	for complete in completed_steps:
		if complete:
			count += 1
	return count


func is_setup_complete() -> bool:
	return current_step >= STEP_NAMES.size()


func _is_step_complete(step_index: int) -> bool:
	match step_index:
		0:
			return _has_any_player_grabbed_cloth()
		1:
			return tent.is_pole_planted()
		2:
			return tent.get_pinned_corner_count() >= 2
		3:
			return tent.get_pinned_corner_count() >= 4
		4:
			return storm_director.current_phase == storm_director.Phase.STORM
	return false


func _has_any_player_grabbed_cloth() -> bool:
	for player in players.get_children():
		var grab_controller := player.get_node_or_null("Camera3D/GrabController") as Node3D
		if grab_controller == null:
			continue
		if grab_controller.get("_grabbed_soft_body") != null:
			return true
		if grab_controller.get("_remote_grab_active") == true:
			return true
	return false
