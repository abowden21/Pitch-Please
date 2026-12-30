extends Node

const APP_ID := 480
const GAME_TAG := "pitch_please_v1"
const MAX_PLAYERS := 4

signal lobby_status_changed(status: String)
signal multiplayer_ready

var lobby_id: int = 0
var is_host := false
var steam_id: int = 0
var steam_enabled := false
var _created_lobby_id := 0
var _pending_lobby := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_initialize_steam()
	_connect_steam_signals()
	_check_command_line()


func _process(_delta: float) -> void:
	if steam_enabled:
		Steam.run_callbacks()


func host_lobby() -> void:
	if not steam_enabled or _pending_lobby or lobby_id != 0:
		return

	_pending_lobby = true
	lobby_status_changed.emit("Creating lobby...")
	Steam.createLobby(Steam.LOBBY_TYPE_FRIENDS_ONLY, MAX_PLAYERS)


func join_lobby(requested_lobby_id: int) -> void:
	if not steam_enabled or _pending_lobby or lobby_id != 0:
		return
	if requested_lobby_id <= 0:
		return

	_pending_lobby = true
	lobby_status_changed.emit("Joining lobby...")
	Steam.joinLobby(requested_lobby_id)


func open_invite_dialog() -> void:
	if not steam_enabled or lobby_id <= 0:
		return
	Steam.activateGameOverlayInviteDialog(lobby_id)


func leave_lobby() -> void:
	if multiplayer.multiplayer_peer is SteamMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

	if lobby_id != 0:
		Steam.leaveLobby(lobby_id)

	lobby_id = 0
	_created_lobby_id = 0
	is_host = false
	_pending_lobby = false
	lobby_status_changed.emit("Left lobby")


func _initialize_steam() -> void:
	var response: Dictionary = Steam.steamInitEx(APP_ID, false)
	steam_enabled = response.get("status", 1) == Steam.STEAM_API_INIT_RESULT_OK
	if steam_enabled:
		steam_id = Steam.getSteamID()
		lobby_status_changed.emit("Steam ready")
	else:
		lobby_status_changed.emit("Steam unavailable")


func _connect_steam_signals() -> void:
	Steam.lobby_created.connect(_on_lobby_created)
	Steam.lobby_joined.connect(_on_lobby_joined)
	Steam.join_requested.connect(_on_join_requested)
	multiplayer.connected_to_server.connect(func() -> void:
		lobby_status_changed.emit("Connected to host")
		multiplayer_ready.emit()
	)
	multiplayer.connection_failed.connect(func() -> void:
		lobby_status_changed.emit("Connection failed")
		leave_lobby()
	)
	multiplayer.server_disconnected.connect(func() -> void:
		lobby_status_changed.emit("Host disconnected")
		leave_lobby()
	)


func _check_command_line() -> void:
	var args := OS.get_cmdline_args()
	var index := args.find("+connect_lobby")
	if index >= 0 and index + 1 < args.size() and args[index + 1].is_valid_int():
		join_lobby(int(args[index + 1]))


func _on_lobby_created(result: int, created_id: int) -> void:
	_pending_lobby = false
	if result != Steam.RESULT_OK:
		lobby_status_changed.emit("Failed to create lobby")
		return

	_created_lobby_id = created_id
	Steam.setLobbyData(created_id, "game", GAME_TAG)
	Steam.setLobbyData(created_id, "lobby_name", "Pitch Please")
	lobby_status_changed.emit("Lobby created")


func _on_lobby_joined(joined_id: int, _permissions: int, _locked: bool, response: int) -> void:
	_pending_lobby = false
	if response != Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS:
		lobby_status_changed.emit("Failed to join lobby")
		return

	lobby_id = joined_id
	var owner_id := Steam.getLobbyOwner(lobby_id)
	is_host = owner_id == steam_id

	if not is_host and Steam.getLobbyData(lobby_id, "game") != GAME_TAG:
		lobby_status_changed.emit("Incompatible lobby")
		leave_lobby()
		return

	_setup_multiplayer_peer(owner_id)
	lobby_status_changed.emit("In lobby" if is_host else "Joined lobby")


func _on_join_requested(requested_lobby_id: int, _friend_id: int) -> void:
	join_lobby(requested_lobby_id)


func _setup_multiplayer_peer(owner_id: int) -> void:
	var peer := SteamMultiplayerPeer.new()
	if is_host:
		peer.create_host(0)
	else:
		peer.create_client(owner_id, 0)

	peer.server_relay = true
	multiplayer.multiplayer_peer = peer
