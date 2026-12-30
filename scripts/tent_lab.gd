extends Node3D

@export var player_path: NodePath = "Player"
@export var tent_path: NodePath = "Tent"

@onready var player: CharacterBody3D = get_node(player_path)
@onready var tent: Node3D = get_node(tent_path)


func _ready() -> void:
	var cloth: SoftBody3D = tent.get_node("TentCloth")
	cloth.parent_collision_ignore = player.get_path()

	player.global_position = Vector3(0, 0.2, 6)
	player.rotation.y = PI
