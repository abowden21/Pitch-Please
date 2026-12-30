extends CanvasLayer

signal closed

@onready var close_button: Button = $Control/Panel/PanelContainer/VBox/CloseButton


func _ready() -> void:
	$Control.mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	close_button.pressed.connect(hide_help)


func show_help() -> void:
	visible = true
	close_button.grab_focus()


func hide_help() -> void:
	visible = false
	closed.emit()
