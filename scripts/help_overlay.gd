extends CanvasLayer

signal closed

@onready var panel: Control = $Control/Panel
@onready var close_button: Button = $Control/Panel/PanelContainer/VBox/CloseButton


func _ready() -> void:
	$Control.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.visible = false
	visible = false
	close_button.pressed.connect(_on_close_pressed)


func show_help() -> void:
	visible = true
	panel.visible = true
	close_button.grab_focus()


func hide_help() -> void:
	panel.visible = false
	visible = false


func _on_close_pressed() -> void:
	hide_help()
	closed.emit()
