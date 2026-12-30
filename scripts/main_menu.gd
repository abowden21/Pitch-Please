extends Control

const GAME_SCENE_PATH := "res://scenes/tent_lab.tscn"

@onready var status_label: Label = $Panel/VBox/StatusLabel
@onready var host_button: Button = $Panel/VBox/HostButton
@onready var invite_button: Button = $Panel/VBox/InviteButton
@onready var start_button: Button = $Panel/VBox/StartButton
@onready var solo_button: Button = $Panel/VBox/SoloButton
@onready var help_button: Button = $Panel/VBox/HelpButton
@onready var leave_button: Button = $Panel/VBox/LeaveButton
@onready var help_overlay: CanvasLayer = $HelpOverlay


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SteamManager.lobby_status_changed.connect(_on_lobby_status_changed)
	host_button.pressed.connect(_on_host_pressed)
	invite_button.pressed.connect(_on_invite_pressed)
	start_button.pressed.connect(_on_start_pressed)
	solo_button.pressed.connect(_on_solo_pressed)
	help_button.pressed.connect(_on_help_pressed)
	help_overlay.closed.connect(help_button.grab_focus)
	leave_button.pressed.connect(_on_leave_pressed)
	_update_ui(SteamManager.get_status_text())


func _on_lobby_status_changed(status: String) -> void:
	_update_ui(status)


func _on_host_pressed() -> void:
	_update_ui("Starting Steam...")
	SteamManager.host_lobby()


func _on_invite_pressed() -> void:
	SteamManager.open_invite_dialog()


func _on_start_pressed() -> void:
	if not multiplayer.is_server():
		return
	start_game.rpc(GAME_SCENE_PATH)


func _on_solo_pressed() -> void:
	# Solo play is local-only and must work with Steam closed or unavailable.
	GameState.reset_levels()
	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if help_overlay.visible and event.is_action_pressed("ui_cancel"):
		help_overlay.hide_help()


func _on_help_pressed() -> void:
	help_overlay.show_help()


func _on_leave_pressed() -> void:
	SteamManager.leave_lobby()


@rpc("authority", "call_local", "reliable")
func start_game(game_scene_path: String) -> void:
	GameState.reset_levels()
	get_tree().change_scene_to_file(game_scene_path)


func _update_ui(status: String) -> void:
	status_label.text = status
	var in_lobby := SteamManager.lobby_id > 0
	solo_button.visible = not in_lobby
	host_button.visible = not in_lobby
	invite_button.visible = in_lobby
	start_button.visible = in_lobby and SteamManager.is_host
	leave_button.visible = in_lobby
	if in_lobby and not SteamManager.is_host:
		status_label.text = "%s · Waiting for the host" % status
