extends Node
## Persistent Settings Autoload backed by user://settings.cfg (ConfigFile).
## Emits settings_changed for real-time updates to Player, Camera3D, HUD, AudioServer, and Video.

const CONFIG_PATH: String = "user://settings.cfg"

const REMAPPABLE_ACTIONS: Array[String] = [
	"move_forward",
	"move_back",
	"move_left",
	"move_right",
	"jump",
	"slide",
	"dash",
	"shoot",
	"melee",
	"parry",
	"toggle_camera",
	"weapon_1",
	"weapon_2",
	"weapon_3",
]

const ACTION_LABELS: Dictionary = {
	"move_forward": "Move Forward",
	"move_back": "Move Back",
	"move_left": "Move Left",
	"move_right": "Move Right",
	"jump": "Jump / Double Jump",
	"slide": "Slide",
	"dash": "Dash / Dodge",
	"shoot": "Shoot",
	"melee": "Melee Combo",
	"parry": "Parry / Block",
	"toggle_camera": "Toggle FPS / TPS",
	"weapon_1": "Weapon 1 (Pistol)",
	"weapon_2": "Weapon 2 (Rifle)",
	"weapon_3": "Weapon 3 (Shotgun)",
}

signal settings_changed

# Controls
var mouse_sensitivity: float = 1.0
var invert_y: bool = false
var default_camera_mode: int = 0 # 0 = FPS, 1 = TPS

# Gameplay & HUD
var fov: float = 95.0
var screen_shake: float = 1.0 # 0.0 .. 1.0
var hitstop_enabled: bool = true
var crosshair_style: int = 0 # 0 = Cross, 1 = Dot, 2 = Circle
var crosshair_color: Color = Color(1.0, 0.96, 0.9, 0.95)
var show_fps_ping: bool = false

# Audio (0.0 .. 1.0 linear)
var master_volume: float = 1.0
var sfx_volume: float = 0.85
var music_volume: float = 0.65

# Video
var window_mode: int = 0 # 0 = Windowed, 1 = Fullscreen
var vsync: bool = true
var render_scale: float = 1.0 # 0.5 .. 1.0
var glow_enabled: bool = true

# Snapshot of original project.godot InputMap events for Reset to Defaults
var _default_bindings: Dictionary = {}


func _ready() -> void:
	_ensure_audio_buses()
	_snapshot_default_bindings()
	load_settings()
	apply_all()


func _ensure_audio_buses() -> void:
	for bus_name in ["SFX", "Music"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _snapshot_default_bindings() -> void:
	_default_bindings.clear()
	for action in REMAPPABLE_ACTIONS:
		if InputMap.has_action(action):
			var copies: Array[InputEvent] = []
			for ev in InputMap.action_get_events(action):
				copies.append(ev.duplicate())
			_default_bindings[action] = copies


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return

	mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", 1.0)), 0.1, 5.0)
	invert_y = bool(cfg.get_value("controls", "invert_y", false))
	default_camera_mode = clampi(int(cfg.get_value("controls", "default_camera_mode", 0)), 0, 1)

	fov = clampf(float(cfg.get_value("gameplay", "fov", 95.0)), 70.0, 120.0)
	screen_shake = clampf(float(cfg.get_value("gameplay", "screen_shake", 1.0)), 0.0, 1.0)
	hitstop_enabled = bool(cfg.get_value("gameplay", "hitstop_enabled", true))
	crosshair_style = clampi(int(cfg.get_value("gameplay", "crosshair_style", 0)), 0, 2)
	var col_val = cfg.get_value("gameplay", "crosshair_color", Color(1.0, 0.96, 0.9, 0.95))
	if col_val is Color:
		crosshair_color = col_val
	show_fps_ping = bool(cfg.get_value("gameplay", "show_fps_ping", false))

	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.65)), 0.0, 1.0)

	window_mode = clampi(int(cfg.get_value("video", "window_mode", 0)), 0, 1)
	vsync = bool(cfg.get_value("video", "vsync", true))
	render_scale = clampf(float(cfg.get_value("video", "render_scale", 1.0)), 0.5, 1.0)
	glow_enabled = bool(cfg.get_value("video", "glow_enabled", true))

	# Load custom keybinds
	if cfg.has_section("keybinds"):
		for action in REMAPPABLE_ACTIONS:
			if cfg.has_section_key("keybinds", action):
				var encoded: String = str(cfg.get_value("keybinds", action, ""))
				var ev: InputEvent = _decode_input_event(encoded)
				if ev != null and InputMap.has_action(action):
					InputMap.action_erase_events(action)
					InputMap.action_add_event(action, ev)


func save_settings() -> void:
	var cfg := ConfigFile.new()

	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("controls", "default_camera_mode", default_camera_mode)

	cfg.set_value("gameplay", "fov", fov)
	cfg.set_value("gameplay", "screen_shake", screen_shake)
	cfg.set_value("gameplay", "hitstop_enabled", hitstop_enabled)
	cfg.set_value("gameplay", "crosshair_style", crosshair_style)
	cfg.set_value("gameplay", "crosshair_color", crosshair_color)
	cfg.set_value("gameplay", "show_fps_ping", show_fps_ping)

	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "music_volume", music_volume)

	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "glow_enabled", glow_enabled)

	for action in REMAPPABLE_ACTIONS:
		if InputMap.has_action(action):
			var events: Array[InputEvent] = InputMap.action_get_events(action)
			if not events.is_empty():
				cfg.set_value("keybinds", action, _encode_input_event(events[0]))

	cfg.save(CONFIG_PATH)


func reset_to_defaults() -> void:
	mouse_sensitivity = 1.0
	invert_y = false
	default_camera_mode = 0

	fov = 95.0
	screen_shake = 1.0
	hitstop_enabled = true
	crosshair_style = 0
	crosshair_color = Color(1.0, 0.96, 0.9, 0.95)
	show_fps_ping = false

	master_volume = 1.0
	sfx_volume = 0.85
	music_volume = 0.65

	window_mode = 0
	vsync = true
	render_scale = 1.0
	glow_enabled = true

	for action in _default_bindings.keys():
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
			for ev in _default_bindings[action]:
				InputMap.action_add_event(action, ev.duplicate())

	apply_all()
	save_settings()


func apply_all() -> void:
	apply_audio()
	apply_video()
	settings_changed.emit()


func apply_audio() -> void:
	_set_bus_linear("Master", master_volume)
	_set_bus_linear("SFX", sfx_volume)
	_set_bus_linear("Music", music_volume)


func _set_bus_linear(bus_name: String, linear_val: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped: float = clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))


func apply_video() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not OS.has_feature("web"):
		var target_mode: int = DisplayServer.WINDOW_MODE_FULLSCREEN if window_mode == 1 else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)
		var target_vsync: int = DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != target_vsync:
			DisplayServer.window_set_vsync_mode(target_vsync)

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)

	apply_glow_to_tree(get_tree().current_scene)


func apply_glow_to_tree(root: Node) -> void:
	if root == null:
		return
	if root is WorldEnvironment:
		var we := root as WorldEnvironment
		if we.environment != null:
			we.environment.glow_enabled = glow_enabled
	for child in root.get_children():
		apply_glow_to_tree(child)


func remap_action(action: String, new_event: InputEvent) -> void:
	if not InputMap.has_action(action) or new_event == null:
		return
	var clean_ev: InputEvent = new_event.duplicate()
	if clean_ev is InputEventMouseButton:
		(clean_ev as InputEventMouseButton).double_click = false
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, clean_ev)
	save_settings()
	settings_changed.emit()


func get_action_binding_text(action: String) -> String:
	if not InputMap.has_action(action):
		return "UNBOUND"
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	if events.is_empty():
		return "UNBOUND"
	var ev: InputEvent = events[0]
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
			MOUSE_BUTTON_XBUTTON1:
				return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2:
				return "Mouse 5"
			_:
				return "Mouse %d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventKey:
		var kev := ev as InputEventKey
		var code: int = kev.physical_keycode if kev.physical_keycode != 0 else kev.keycode
		return OS.get_keycode_string(code)
	return ev.as_text()


func _encode_input_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var kev := ev as InputEventKey
		var code: int = kev.physical_keycode if kev.physical_keycode != 0 else kev.keycode
		return "key:%d" % code
	if ev is InputEventMouseButton:
		return "mouse:%d" % (ev as InputEventMouseButton).button_index
	return ""


func _decode_input_event(encoded: String) -> InputEvent:
	if encoded.begins_with("key:"):
		var code: int = int(encoded.substr(4))
		if code > 0:
			var kev := InputEventKey.new()
			kev.physical_keycode = code
			return kev
	elif encoded.begins_with("mouse:"):
		var btn: int = int(encoded.substr(6))
		if btn > 0:
			var mev := InputEventMouseButton.new()
			mev.button_index = btn
			mev.double_click = false
			return mev
	return null
