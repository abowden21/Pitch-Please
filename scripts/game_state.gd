extends Node

const LEVEL_NAMES := [
	"Meadow Camp",
	"Pine Ridge",
	"Storm Point",
]

const LEVEL_COUNT := 3

var current_level := 0


func reset_levels() -> void:
	current_level = 0


func advance_level() -> void:
	current_level = (current_level + 1) % LEVEL_COUNT


func get_level_name() -> String:
	return LEVEL_NAMES[current_level]


func get_level_index() -> int:
	return current_level
