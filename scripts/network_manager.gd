extends Node
## Autoload singleton managing WebSocket multiplayer sessions, dedicated headless server mode,
## map selection sync, peers, RTT ping, and match scores (Browser / itch.io + Render.com ready).

const DEFAULT_PORT: int = 8080
const DEFAULT_LOCAL_URL: String = "ws://127.0.0.1:8080"
const MAX_CLIENTS: int = 8

const MAPS: Array[Dictionary] = [
	{
		"id": "foundry",
		"name": "INDUSTRIAL FOUNDRY",
		"path": "res://scenes/maps/map_foundry.tscn",
	},
	{
		"id": "rooftops",
		"name": "NEON CYBER ROOFTOPS",
		"path": "res://scenes/maps/map_rooftops.tscn",
	},
	{
		"id": "colosseum",
		"name": "RETRO CYBER COLOSSEUM",
		"path": "res://scenes/maps/map_colosseum.tscn",
	},
]

signal game_started(is_solo: bool)
signal dedicated_server_started(port: int, map_idx: int)
signal peer_list_changed
signal scores_updated(scores: Dictionary)
signal kill_event(killer_name: String, victim_name: String, weapon: String)
signal status_message(text: String)
signal map_changed(map_idx: int)

var is_solo_practice: bool = false
var is_dedicated_server: bool = false
var local_player_name: String = "V-UNIT"
var selected_map_index: int = 0
var current_ping_ms: int = 0

# peer_id (int) -> { "name": String, "score": int, "deaths": int, "accent": Color }
var players: Dictionary = {}

var _ping_timer: float = 0.0

const ACCENT_PALETTE: Array[Color] = [
	Color(0.0, 0.9, 1.0),   # Neon Cyan
	Color(1.0, 0.22, 0.16), # Ultrakill Red
	Color(1.0, 0.55, 0.05), # Industrial Orange
	Color(0.75, 0.25, 1.0), # Plasma Violet
	Color(0.2, 1.0, 0.45),  # Acid Green
	Color(1.0, 0.9, 0.15),  # Hazard Yellow
]


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	# Lightweight WebSocket RTT ping for client HUD telemetry
	if multiplayer.multiplayer_peer == null or is_solo_practice or multiplayer.is_server():
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = 1.5
		_rpc_ping.rpc_id(1, Time.get_ticks_msec())


func should_autostart_headless_server() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	for arg in OS.get_cmdline_args():
		if arg == "--server" or arg == "--headless":
			return true
	for arg in OS.get_cmdline_user_args():
		if arg == "--server" or arg == "--headless":
			return true
	return false


func get_env_port(fallback: int = DEFAULT_PORT) -> int:
	var env_port: String = OS.get_environment("PORT").strip_edges()
	if env_port.is_valid_int():
		var parsed: int = env_port.to_int()
		if parsed > 0 and parsed <= 65535:
			return parsed
	return fallback


func get_env_map_index(fallback: int = 0) -> int:
	var env_map: String = OS.get_environment("MAP_INDEX").strip_edges()
	if env_map.is_valid_int():
		return clampi(env_map.to_int(), 0, MAPS.size() - 1)
	return clampi(fallback, 0, MAPS.size() - 1)


func set_selected_map(map_idx: int) -> void:
	var clamped: int = clampi(map_idx, 0, MAPS.size() - 1)
	selected_map_index = clamped
	map_changed.emit(selected_map_index)
	if multiplayer.multiplayer_peer != null and multiplayer.is_server():
		_sync_map_rpc.rpc(selected_map_index)


func get_selected_map_path() -> String:
	return str(MAPS[clampi(selected_map_index, 0, MAPS.size() - 1)]["path"])


func get_selected_map_name() -> String:
	return str(MAPS[clampi(selected_map_index, 0, MAPS.size() - 1)]["name"])


func start_dedicated_server(port: int = -1, map_idx: int = -1) -> Error:
	_reset_session()
	is_dedicated_server = true
	is_solo_practice = false

	var listen_port: int = port if port > 0 else get_env_port(DEFAULT_PORT)
	selected_map_index = clampi(map_idx, 0, MAPS.size() - 1) if map_idx >= 0 else get_env_map_index(0)

	# Disable audio output overhead in headless/dedicated mode
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx != -1:
		AudioServer.set_bus_mute(master_idx, true)

	var ws := WebSocketMultiplayerPeer.new()
	var err: Error = ws.create_server(listen_port)
	if err != OK:
		push_error("[Server] Failed to bind WebSocket server on port %d (err=%d)" % [listen_port, err])
		return err

	multiplayer.multiplayer_peer = ws
	print("[Server] ULTRABLADE WebSocket dedicated server listening on port %d (map: %s)" % [listen_port, get_selected_map_name()])
	map_changed.emit(selected_map_index)
	dedicated_server_started.emit(listen_port, selected_map_index)
	return OK


func host_game(port: int = -1, player_name: String = "HOST", map_idx: int = -1) -> Error:
	if OS.has_feature("web"):
		status_message.emit("BROWSERS CANNOT HOST — JOIN A WSS:// SERVER OR PLAY SOLO")
		return ERR_UNAVAILABLE

	_reset_session()
	if map_idx >= 0:
		selected_map_index = clampi(map_idx, 0, MAPS.size() - 1)
	is_solo_practice = false
	is_dedicated_server = false
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = "V1-HOST"

	var listen_port: int = port if port > 0 else get_env_port(DEFAULT_PORT)
	var ws := WebSocketMultiplayerPeer.new()
	var err: Error = ws.create_server(listen_port)
	if err != OK:
		status_message.emit("FAILED TO START WEBSOCKET SERVER ON PORT %d" % listen_port)
		return err

	multiplayer.multiplayer_peer = ws
	_register_player(1, local_player_name)
	map_changed.emit(selected_map_index)
	status_message.emit("HOSTING WS://0.0.0.0:%d (%s)" % [listen_port, get_selected_map_name()])
	game_started.emit(false)
	return OK


func join_game(server_url: String = DEFAULT_LOCAL_URL, player_name: String = "GUEST") -> Error:
	_reset_session()
	is_solo_practice = false
	is_dedicated_server = false
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = "V2-GUEST"

	var clean_url: String = normalize_ws_url(server_url)
	var ws := WebSocketMultiplayerPeer.new()
	var err: Error = ws.create_client(clean_url)
	if err != OK:
		status_message.emit("FAILED TO CONNECT TO %s" % clean_url)
		return err

	multiplayer.multiplayer_peer = ws
	status_message.emit("CONNECTING TO %s..." % clean_url)
	return OK


func normalize_ws_url(raw_input: String) -> String:
	var s: String = raw_input.strip_edges()
	if s.is_empty():
		return DEFAULT_LOCAL_URL
	if s.begins_with("https://"):
		return "wss://" + s.substr(8)
	if s.begins_with("http://"):
		return "ws://" + s.substr(7)
	if s.begins_with("ws://") or s.begins_with("wss://"):
		return s
	# Local IP / localhost defaults to ws:// with port 8080; remote domain defaults to wss://
	var is_local: bool = s.begins_with("127.") or s.begins_with("localhost") or s.begins_with("192.168.") or s.begins_with("10.")
	if is_local:
		if ":" in s:
			return "ws://" + s
		return "ws://%s:%d" % [s, DEFAULT_PORT]
	return "wss://" + s


func start_solo_practice(player_name: String = "V1-SOLO", map_idx: int = -1) -> Error:
	_reset_session()
	if map_idx >= 0:
		selected_map_index = clampi(map_idx, 0, MAPS.size() - 1)
	is_solo_practice = true
	is_dedicated_server = false
	local_player_name = player_name.strip_edges()
	if local_player_name.is_empty():
		local_player_name = "V1-SOLO"

	var offline_peer := OfflineMultiplayerPeer.new()
	multiplayer.multiplayer_peer = offline_peer
	_register_player(1, local_player_name)
	map_changed.emit(selected_map_index)
	status_message.emit("SOLO PRACTICE: %s" % get_selected_map_name())
	game_started.emit(true)
	return OK


func disconnect_session() -> void:
	_reset_session()
	status_message.emit("DISCONNECTED")


func _reset_session() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	players.clear()
	is_solo_practice = false
	is_dedicated_server = false
	current_ping_ms = 0


func _register_player(peer_id: int, p_name: String) -> void:
	var color_idx: int = players.size() % ACCENT_PALETTE.size()
	players[peer_id] = {
		"name": p_name,
		"score": 0,
		"deaths": 0,
		"accent": ACCENT_PALETTE[color_idx],
	}
	peer_list_changed.emit()
	scores_updated.emit(players)


func get_player_accent(peer_id: int) -> Color:
	if players.has(peer_id):
		return players[peer_id]["accent"]
	return ACCENT_PALETTE[abs(peer_id) % ACCENT_PALETTE.size()]


func get_player_name(peer_id: int) -> String:
	if players.has(peer_id):
		return str(players[peer_id]["name"])
	if peer_id == 0:
		return "ARENA"
	if peer_id < 0:
		return "DUMMY"
	return "PEER-%d" % peer_id


func record_kill(killer_id: int, victim_id: int, weapon: String = "WEAPON") -> void:
	if not multiplayer.is_server():
		return
	if killer_id > 0 and killer_id != victim_id and players.has(killer_id):
		players[killer_id]["score"] = int(players[killer_id]["score"]) + 1
	if victim_id > 0 and players.has(victim_id):
		players[victim_id]["deaths"] = int(players[victim_id]["deaths"]) + 1
	_sync_players_rpc.rpc(players)
	_broadcast_kill_rpc.rpc(get_player_name(killer_id), get_player_name(victim_id), weapon)


@rpc("any_peer", "unreliable")
func _rpc_ping(client_timestamp_ms: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	_rpc_pong.rpc_id(sender_id, client_timestamp_ms)


@rpc("authority", "unreliable")
func _rpc_pong(client_timestamp_ms: int) -> void:
	current_ping_ms = maxi(0, Time.get_ticks_msec() - client_timestamp_ms)


@rpc("authority", "call_local", "reliable")
func _sync_map_rpc(map_idx: int) -> void:
	selected_map_index = clampi(map_idx, 0, MAPS.size() - 1)
	map_changed.emit(selected_map_index)


@rpc("any_peer", "reliable")
func _submit_player_info_rpc(p_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	_register_player(sender_id, p_name)
	_sync_map_rpc.rpc_id(sender_id, selected_map_index)
	_sync_players_rpc.rpc(players)


@rpc("authority", "call_local", "reliable")
func _sync_players_rpc(synced_players: Dictionary) -> void:
	players = synced_players.duplicate(true)
	peer_list_changed.emit()
	scores_updated.emit(players)


@rpc("authority", "call_local", "reliable")
func _broadcast_kill_rpc(killer_name: String, victim_name: String, weapon: String) -> void:
	kill_event.emit(killer_name, victim_name, weapon)


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		print("[Server] Peer connected: %d" % id)
		if not players.has(id):
			_register_player(id, "UNIT-%d" % id)
		_sync_map_rpc.rpc_id(id, selected_map_index)
		_sync_players_rpc.rpc_id(id, players)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		print("[Server] Peer disconnected: %d" % id)
	if players.has(id):
		players.erase(id)
		peer_list_changed.emit()
		scores_updated.emit(players)
		if multiplayer.is_server():
			_sync_players_rpc.rpc(players)


func _on_connected_to_server() -> void:
	_submit_player_info_rpc.rpc_id(1, local_player_name)
	status_message.emit("CONNECTED TO WEBSOCKET SERVER")
	game_started.emit(false)


func _on_connection_failed() -> void:
	_reset_session()
	status_message.emit("CONNECTION FAILED — CHECK WSS:// URL")


func _on_server_disconnected() -> void:
	_reset_session()
	status_message.emit("SERVER DISCONNECTED")
