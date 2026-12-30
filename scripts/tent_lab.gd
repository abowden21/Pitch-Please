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
@onready var tent_lab_props: Node3D = $Props


func _ready() -> void:
	_setup_players()
	_apply_level_theme()
	if not multiplayer.is_server():
		multiplayer.server_disconnected.connect(_on_server_disconnected)
		multiplayer.connection_failed.connect(_on_server_disconnected)
	var cloth: SoftBody3D = tent.get_node("TentCloth")
	cloth.parent_collision_ignore = NodePath()


func _apply_level_theme() -> void:
	var sun := tent.get_node("Sun") as DirectionalLight3D
	var world_environment := tent.get_node("WorldEnvironment") as WorldEnvironment
	if sun == null or world_environment == null:
		return

	var environment := world_environment.environment
	if environment == null or environment.sky == null:
		return

	var sky_material := environment.sky.sky_material as ProceduralSkyMaterial
	if sky_material == null:
		return

	match GameState.current_level:
		0:
			sun.light_color = Color(1.0, 0.88, 0.68)
			sun.light_energy = 1.25
			sky_material.sky_top_color = Color(0.36, 0.56, 0.86)
			sky_material.sky_horizon_color = Color(0.92, 0.74, 0.49)
			sky_material.ground_horizon_color = Color(0.48, 0.44, 0.34)
			_set_prop_visibility(true, true, false, false, true, true, true, false, false)
		1:
			sun.light_color = Color(1.0, 0.62, 0.38)
			sun.light_energy = 0.95
			sky_material.sky_top_color = Color(0.16, 0.22, 0.38)
			sky_material.sky_horizon_color = Color(0.75, 0.40, 0.26)
			sky_material.ground_horizon_color = Color(0.25, 0.21, 0.17)
			_set_prop_visibility(true, true, true, true, true, true, true, false, false)
		2:
			sun.light_color = Color(0.52, 0.62, 0.88)
			sun.light_energy = 0.55
			sky_material.sky_top_color = Color(0.05, 0.07, 0.14)
			sky_material.sky_horizon_color = Color(0.18, 0.22, 0.34)
			sky_material.ground_horizon_color = Color(0.07, 0.09, 0.13)
			_set_prop_visibility(true, true, false, false, true, true, true, true, true)


func _on_server_disconnected() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _set_prop_visibility(
	tree_1: bool,
	tree_2: bool,
	tree_3: bool,
	tree_4: bool,
	rock_1: bool,
	rock_2: bool,
	rock_3: bool,
	rock_4: bool,
	rock_5: bool
) -> void:
	var tree_states := [tree_1, tree_2, tree_3, tree_4]
	for index in range(tree_states.size()):
		var tree := tent_lab_props.get_node_or_null("PineTree%d" % (index + 1)) as Node3D
		if tree:
			tree.visible = tree_states[index]

	var rock_states := [rock_1, rock_2, rock_3, rock_4, rock_5]
	for index in range(rock_states.size()):
		var rock := tent_lab_props.get_node_or_null("Rock%d" % (index + 1)) as Node3D
		if rock:
			rock.visible = rock_states[index]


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
