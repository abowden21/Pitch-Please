extends CanvasLayer

@onready var status_label: Label = $Control/Panel/VBox/StatusLabel
@onready var host_button: Button = $Control/Panel/VBox/HostButton
@onready var invite_button: Button = $Control/Panel/VBox/InviteButton
@onready var leave_button: Button = $Control/Panel/VBox/LeaveButton


func _ready() -> void:
	SteamManager.lobby_status_changed.connect(_on_status_changed)
	host_button.pressed.connect(_on_host_pressed)
	invite_button.pressed.connect(_on_invite_pressed)
	leave_button.pressed.connect(_on_leave_pressed)
	_update_ui(SteamManager.get_status_text())


func _on_status_changed(status: String) -> void:
	_update_ui(status)


func _on_host_pressed() -> void:
	SteamManager.host_lobby()


func _on_invite_pressed() -> void:
	SteamManager.open_invite_dialog()


func _on_leave_pressed() -> void:
	SteamManager.leave_lobby()


func _update_ui(status: String) -> void:
	status_label.text = status
	invite_button.disabled = SteamManager.lobby_id <= 0
	leave_button.disabled = SteamManager.lobby_id <= 0
	host_button.disabled = SteamManager.lobby_id > 0
