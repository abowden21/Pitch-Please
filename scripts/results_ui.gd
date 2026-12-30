extends CanvasLayer

const LOBBY_SCENE_PATH := "res://scenes/main_menu.tscn"
const GAME_SCENE_PATH := "res://scenes/tent_lab.tscn"

@onready var level_label: Label = $Control/Panel/PanelContainer/VBox/LevelLabel
@onready var score_label: Label = $Control/Panel/PanelContainer/VBox/ScoreLabel
@onready var raised_label: Label = $Control/Panel/PanelContainer/VBox/RaisedLabel
@onready var pegs_label: Label = $Control/Panel/PanelContainer/VBox/PegsLabel
@onready var fabric_label: Label = $Control/Panel/PanelContainer/VBox/FabricLabel
@onready var play_again_button: Button = $Control/Panel/PanelContainer/VBox/PlayAgainButton
@onready var lobby_button: Button = $Control/Panel/PanelContainer/VBox/LobbyButton
@onready var replay_button: Button = $Control/Panel/PanelContainer/VBox/ReplayButton

var _storm_director: Node3D
var _tent: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	play_again_button.pressed.connect(_on_play_again_pressed)
	replay_button.pressed.connect(_on_replay_pressed)
	lobby_button.pressed.connect(_on_lobby_pressed)

	await get_tree().process_frame
	_storm_director = get_tree().get_first_node_in_group("storm_director")
	_tent = get_tree().get_first_node_in_group("tent_network")
	if _tent:
		_tent = _tent.get_parent()
	if _storm_director:
		_storm_director.storm_finished.connect(_on_storm_finished)

	var is_host := multiplayer.is_server()
	play_again_button.disabled = not is_host
	replay_button.disabled = not is_host
	lobby_button.disabled = not is_host


func _on_storm_finished() -> void:
	if _tent == null or not multiplayer.is_server():
		return
	var score: Dictionary = _tent.get_tent_score()
	if multiplayer.get_peers().size() > 0:
		_show_results.rpc(score)
	else:
		_show_results(score)


@rpc("authority", "call_local", "reliable")
func _show_results(score: Dictionary) -> void:

	level_label.text = "Level %d · %s" % [GameState.current_level + 1, GameState.get_level_name()]
	score_label.text = "%d / 100" % int(score["score"])
	raised_label.text = "Tent raised: %s" % ("Yes" if score["raised"] else "No")
	pegs_label.text = "Anchored pegs: %d / 4" % score["anchored_peg_count"]
	fabric_label.text = "Fabric integrity: %d%%" % int(score["fabric_integrity"] * 100.0)
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if multiplayer.is_server():
		play_again_button.text = "Next Camp" if GameState.current_level + 1 < GameState.LEVEL_COUNT else "Play Again"
		play_again_button.grab_focus()
	else:
		play_again_button.text = "Waiting for host"
	get_tree().paused = true


func _on_play_again_pressed() -> void:
	if not multiplayer.is_server():
		return
	GameState.advance_level()
	restart_game.rpc(GameState.current_level)


func _on_replay_pressed() -> void:
	if multiplayer.is_server():
		restart_game.rpc(GameState.current_level)


func _on_lobby_pressed() -> void:
	if not multiplayer.is_server():
		return
	return_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func restart_game(level_index: int) -> void:
	GameState.current_level = level_index
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


@rpc("authority", "call_local", "reliable")
func return_to_lobby() -> void:
	get_tree().paused = false
	SteamManager.leave_lobby()
	get_tree().change_scene_to_file(LOBBY_SCENE_PATH)
