extends CanvasLayer

signal closed

@onready var panel: Control = $Control/Panel
@onready var close_button: Button = $Control/Panel/PanelContainer/VBox/CloseButton


func _ready() -> void:
	panel.visible = false
	close_button.pressed.connect(_on_close_pressed)


func show_help() -> void:
	panel.visible = true


func hide_help() -> void:
	panel.visible = false


func _on_close_pressed() -> void:
	hide_help()
	closed.emit()
