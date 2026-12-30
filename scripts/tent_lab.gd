extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const SPAWN_POSITIONS := [
	Vector3(0, 0.2, 6),
	Vector3(2, 0.2, 6),
	Vector3(-2, 0.2, 6),
	Vector3(0, 0.2, 8),
]

@export var tent_path: NodePath = "Tent"

@onready var players: Node3D = $Players
@onready var spawner: MultiplayerSpawner = $MultiplayerSpawner
@onready var tent: Node3D = get_node(tent_path)


func _ready() -> void:
	_setup_players()
	if not multiplayer.is_server():
		multiplayer.server_disconnected.connect(_on_server_disconnected)
		multiplayer.connection_failed.connect(_on_server_disconnected)
	var cloth: SoftBody3D = tent.get_node("TentCloth")
	cloth.parent_collision_ignore = NodePath()


func _on_server_disconnected() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _setup_players() -> void:
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			multiplayer.peer_connected.connect(_on_peer_connected)
			multiplayer.peer_disconnected.connect(_on_peer_disconnected)
			_spawn_player(1)
			for peer_id in multiplayer.get_peers():
				_spawn_player(peer_id)
	else:
		_spawn_player(1)


func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		_spawn_player(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var player := players.get_node_or_null(str(peer_id))
	if player:
		player.queue_free()

	var tent_network := get_tree().get_first_node_in_group("tent_network")
	if tent_network:
		tent_network._release_remote_grab(peer_id)


func _spawn_player(peer_id: int) -> void:
	if players.has_node(str(peer_id)):
		return

	var player := PLAYER_SCENE.instantiate()
	player.name = str(peer_id)
	player.position = SPAWN_POSITIONS[players.get_child_count() % SPAWN_POSITIONS.size()]
	players.add_child(player, true)
