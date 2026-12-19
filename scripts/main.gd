extends Node3D
## Main match coordinator: drives the retro Lobby UI + Map Selector + Lobby Settings,
## WebSocket Host/Join (ws:// & wss://), headless dedicated server auto-start, and Pause Menu.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const DUMMY_SCENE_PATH: String = "res://scenes/dummy.tscn"
const HUD_SCENE_PATH: String = "res://scenes/hud.tscn"

@onready var map_container: Node3D = $MapContainer
@onready var players_root: Node3D = $Players
@onready var spawner: MultiplayerSpawner = $MultiplayerSpawner
@onready var lobby_camera_rig: Node3D = $LobbyCameraRig
@onready var lobby_camera: Camera3D = $LobbyCameraRig/LobbyCamera
@onready var lobby_layer: CanvasLayer = $LobbyUI
@onready var lobby_center: CenterContainer = $LobbyUI/CenterContainer
@onready var lobby_settings_menu: Control = $LobbyUI/LobbySettingsMenu
@onready var name_input: LineEdit = $LobbyUI/CenterContainer/Panel/Margin/VBox/NameRow/NameInput
@onready var map_selector: OptionButton = $LobbyUI/CenterContainer/Panel/Margin/VBox/MapRow/MapSelector
@onready var url_input: LineEdit = $LobbyUI/CenterContainer/Panel/Margin/VBox/JoinRow/UrlInput
@onready var status_label: Label = $LobbyUI/CenterContainer/Panel/Margin/VBox/StatusLabel
@onready var host_btn: Button = $LobbyUI/CenterContainer/Panel/Margin/VBox/ActionRow/HostButton
@onready var join_btn: Button = $LobbyUI/CenterContainer/Panel/Margin/VBox/ActionRow/JoinButton
@onready var solo_btn: Button = $LobbyUI/CenterContainer/Panel/Margin/VBox/SoloButton
@onready var settings_btn: Button = $LobbyUI/CenterContainer/Panel/Margin/VBox/SettingsButton
@onready var pause_menu: CanvasLayer = $PauseMenu

var arena: Node3D = null
var _loaded_map_idx: int = -1
var _hud: CanvasLayer = null
var _local_player: Node = null
var _spawn_counter: int = 0
var _in_match: bool = false


func _ready() -> void:
	NetworkManager.game_started.connect(_on_game_started)
	NetworkManager.dedicated_server_started.connect(_on_dedicated_server_started)
	NetworkManager.status_message.connect(_on_status_message)
	NetworkManager.map_changed.connect(_on_network_map_changed)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# Headless / Dedicated server auto-start (Render.com or CLI --headless / --server)
	if NetworkManager.should_autostart_headless_server():
		_boot_headless_server()
		return

	_populate_map_selector()
	map_selector.item_selected.connect(_on_map_selector_changed)
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	solo_btn.pressed.connect(_on_solo_pressed)
	settings_btn.pressed.connect(_on_lobby_settings_pressed)
	lobby_settings_menu.closed.connect(_on_lobby_settings_closed)

	pause_menu.resume_requested.connect(_on_pause_resumed)
	pause_menu.disconnect_requested.connect(_return_to_lobby)

	if OS.has_feature("web"):
		host_btn.disabled = true
		host_btn.text = "HOST (DESKTOP ONLY)"
		status_label.text = "WEB BUILD  •  ENTER WSS:// SERVER URL OR PLAY SOLO"

	lobby_settings_menu.visible = false
	load_map_by_index(NetworkManager.selected_map_index)

	if lobby_camera != null:
		lobby_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if ResourceLoader.exists(HUD_SCENE_PATH):
		var hud_scene: PackedScene = load(HUD_SCENE_PATH)
		if hud_scene != null:
			_hud = hud_scene.instantiate() as CanvasLayer
			add_child(_hud)
			_hud.visible = false


func _boot_headless_server() -> void:
	# Strip rendering/UI overhead on headless dedicated server
	if lobby_layer != null:
		lobby_layer.queue_free()
	if pause_menu != null:
		pause_menu.queue_free()
	if lobby_camera_rig != null:
		lobby_camera_rig.queue_free()

	_in_match = true
	var err: Error = NetworkManager.start_dedicated_server()
	if err != OK:
		push_error("[Server] Headless server failed to start, exiting.")
		get_tree().quit(1)


func _on_dedicated_server_started(_port: int, map_idx: int) -> void:
	load_map_by_index(map_idx)


func _populate_map_selector() -> void:
	map_selector.clear()
	for m in NetworkManager.MAPS:
		map_selector.add_item(str(m["name"]))
	map_selector.selected = NetworkManager.selected_map_index


func _on_map_selector_changed(idx: int) -> void:
	NetworkManager.set_selected_map(idx)


func _on_network_map_changed(map_idx: int) -> void:
	if map_selector != null and is_instance_valid(map_selector) and map_selector.selected != map_idx:
		map_selector.selected = map_idx
	load_map_by_index(map_idx)


func load_map_by_index(map_idx: int) -> void:
	var clamped: int = clampi(map_idx, 0, NetworkManager.MAPS.size() - 1)
	if clamped == _loaded_map_idx and arena != null:
		return
	_loaded_map_idx = clamped

	for child in map_container.get_children():
		child.queue_free()
	arena = null

	var map_path: String = str(NetworkManager.MAPS[clamped]["path"])
	if ResourceLoader.exists(map_path):
		var packed: PackedScene = load(map_path)
		if packed != null:
			arena = packed.instantiate() as Node3D
			map_container.add_child(arena)
			if not NetworkManager.is_dedicated_server:
				SettingsManager.apply_glow_to_tree(arena)


func _process(delta: float) -> void:
	if not _in_match and lobby_camera_rig != null and is_instance_valid(lobby_camera_rig):
		lobby_camera_rig.rotate_y(delta * 0.22)


func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server:
		return
	if not event.is_action_pressed("ui_cancel"):
		return

	if not _in_match:
		if lobby_settings_menu != null and lobby_settings_menu.visible:
			if lobby_settings_menu.has_method("is_listening_for_keybind") and lobby_settings_menu.is_listening_for_keybind():
				return
			_on_lobby_settings_closed()
			get_viewport().set_input_as_handled()
		return

	if pause_menu != null and pause_menu.is_open():
		if pause_menu.handle_escape_press():
			get_viewport().set_input_as_handled()
	elif pause_menu != null:
		pause_menu.open_pause()
		_set_local_player_paused(true)
		get_viewport().set_input_as_handled()


func _on_pause_resumed() -> void:
	_set_local_player_paused(false)


func _set_local_player_paused(paused_state: bool) -> void:
	if _local_player != null and is_instance_valid(_local_player):
		_local_player.set("is_paused_local", paused_state)


func _on_lobby_settings_pressed() -> void:
	lobby_center.visible = false
	lobby_settings_menu.refresh_from_manager()
	lobby_settings_menu.visible = true


func _on_lobby_settings_closed() -> void:
	lobby_settings_menu.visible = false
	lobby_center.visible = true


func _on_host_pressed() -> void:
	var port: int = NetworkManager.get_env_port(NetworkManager.DEFAULT_PORT)
	NetworkManager.host_game(port, name_input.text, map_selector.selected)


func _on_join_pressed() -> void:
	NetworkManager.join_game(url_input.text, name_input.text)


func _on_solo_pressed() -> void:
	NetworkManager.start_solo_practice(name_input.text, map_selector.selected)


func _on_status_message(text: String) -> void:
	if status_label != null and is_instance_valid(status_label):
		status_label.text = text


func _on_game_started(is_solo: bool) -> void:
	load_map_by_index(NetworkManager.selected_map_index)
	_in_match = true
	if lobby_layer != null:
		lobby_layer.visible = false
	if lobby_settings_menu != null:
		lobby_settings_menu.visible = false
	if lobby_center != null:
		lobby_center.visible = true
	if pause_menu != null:
		pause_menu.visible = false
	if _hud != null:
		_hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if multiplayer.is_server() and not NetworkManager.is_dedicated_server:
		_spawn_player_for_peer(1)
		if is_solo:
			_spawn_practice_dummy()


func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server() and _in_match:
		_spawn_player_for_peer(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var node: Node = players_root.get_node_or_null(str(peer_id))
	if node != null:
		node.queue_free()


func _on_server_disconnected() -> void:
	if not NetworkManager.is_dedicated_server:
		_return_to_lobby()


func _return_to_lobby() -> void:
	_in_match = false
	_local_player = null
	if pause_menu != null:
		pause_menu.visible = false
	NetworkManager.disconnect_session()
	for child in players_root.get_children():
		child.queue_free()
	if _hud != null:
		_hud.visible = false
	if lobby_layer != null:
		lobby_layer.visible = true
	if lobby_center != null:
		lobby_center.visible = true
	if lobby_settings_menu != null:
		lobby_settings_menu.visible = false
	if lobby_camera != null:
		lobby_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _spawn_player_for_peer(peer_id: int) -> void:
	if players_root.has_node(str(peer_id)):
		return
	var player: Node3D = PLAYER_SCENE.instantiate() as Node3D
	player.name = str(peer_id)
	players_root.add_child(player, true)
	var xform: Transform3D = get_next_spawn_transform()
	player.global_transform = xform
	if player.has_method("set_spawn_transform"):
		player.set_spawn_transform.rpc(xform)


func _spawn_practice_dummy() -> void:
	if not ResourceLoader.exists(DUMMY_SCENE_PATH):
		return
	if players_root.has_node("PracticeDummy"):
		return
	var dummy_scene: PackedScene = load(DUMMY_SCENE_PATH)
	if dummy_scene == null:
		return
	var dummy: Node3D = dummy_scene.instantiate() as Node3D
	dummy.name = "PracticeDummy"
	players_root.add_child(dummy, true)
	if arena != null and arena.has_method("get_dummy_spawn_position"):
		dummy.global_position = arena.get_dummy_spawn_position()
	else:
		dummy.global_position = Vector3(0.0, 0.4, -7.8)


func get_next_spawn_transform() -> Transform3D:
	if arena == null:
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))
	var xform: Transform3D = arena.get_spawn_transform_for_index(_spawn_counter)
	_spawn_counter += 1
	return xform


func get_random_spawn_transform() -> Transform3D:
	if arena == null:
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))
	return arena.get_random_spawn_transform()


func bind_local_player_to_hud(player: Node) -> void:
	_local_player = player
	if _hud != null and _hud.has_method("bind_player"):
		_hud.bind_player(player)
