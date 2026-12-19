extends Control
## 4-Tab Retro Settings Menu wired directly to SettingsManager for live updates and persistence.

signal closed

@onready var sens_slider: HSlider = $Center/Panel/Margin/VBox/Tabs/Controls/Margin/VBox/SensRow/SensSlider
@onready var sens_val_lbl: Label = $Center/Panel/Margin/VBox/Tabs/Controls/Margin/VBox/SensRow/SensVal
@onready var invert_y_check: CheckBox = $Center/Panel/Margin/VBox/Tabs/Controls/Margin/VBox/InvertYCheck
@onready var cam_mode_opt: OptionButton = $Center/Panel/Margin/VBox/Tabs/Controls/Margin/VBox/CamRow/CamModeOpt
@onready var keybind_list: VBoxContainer = $Center/Panel/Margin/VBox/Tabs/Controls/Margin/VBox/KeybindScroll/KeybindList

@onready var fov_slider: HSlider = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/FovRow/FovSlider"
@onready var fov_val_lbl: Label = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/FovRow/FovVal"
@onready var shake_slider: HSlider = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/ShakeRow/ShakeSlider"
@onready var shake_val_lbl: Label = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/ShakeRow/ShakeVal"
@onready var hitstop_check: CheckBox = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/HitstopCheck"
@onready var crosshair_style_opt: OptionButton = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/CrosshairRow/StyleOpt"
@onready var crosshair_color_btn: ColorPickerButton = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/ColorRow/ColorBtn"
@onready var fps_ping_check: CheckBox = $"Center/Panel/Margin/VBox/Tabs/Gameplay & HUD/Margin/VBox/FpsPingCheck"

@onready var master_slider: HSlider = $Center/Panel/Margin/VBox/Tabs/Audio/Margin/VBox/MasterRow/MasterSlider
@onready var master_val_lbl: Label = $Center/Panel/Margin/VBox/Tabs/Audio/Margin/VBox/MasterRow/MasterVal
@onready var sfx_slider: HSlider = $Center/Panel/Margin/VBox/Tabs/Audio/Margin/VBox/SfxRow/SfxSlider
@onready var sfx_val_lbl: Label = $Center/Panel/Margin/VBox/Tabs/Audio/Margin/VBox/SfxRow/SfxVal
@onready var music_slider: HSlider = $Center/Panel/Margin/VBox/Tabs/Audio/Margin/VBox/MusicRow/MusicSlider
@onready var music_val_lbl: Label = $Center/Panel/Margin/VBox/Tabs/Audio/Margin/VBox/MusicRow/MusicVal

@onready var win_mode_opt: OptionButton = $Center/Panel/Margin/VBox/Tabs/Video/Margin/VBox/WinModeRow/WinModeOpt
@onready var vsync_check: CheckBox = $Center/Panel/Margin/VBox/Tabs/Video/Margin/VBox/VsyncCheck
@onready var scale_slider: HSlider = $Center/Panel/Margin/VBox/Tabs/Video/Margin/VBox/ScaleRow/ScaleSlider
@onready var scale_val_lbl: Label = $Center/Panel/Margin/VBox/Tabs/Video/Margin/VBox/ScaleRow/ScaleVal
@onready var glow_check: CheckBox = $Center/Panel/Margin/VBox/Tabs/Video/Margin/VBox/GlowCheck

@onready var reset_btn: Button = $Center/Panel/Margin/VBox/Footer/ResetButton
@onready var back_btn: Button = $Center/Panel/Margin/VBox/Footer/BackButton

var _listening_action: String = ""
var _keybind_buttons: Dictionary = {}
var _populating: bool = false


func _ready() -> void:
	_setup_dropdowns()
	_build_keybind_rows()
	_connect_signals()
	refresh_from_manager()


func _setup_dropdowns() -> void:
	cam_mode_opt.clear()
	cam_mode_opt.add_item("FPS (First-Person)")
	cam_mode_opt.add_item("TPS (Third-Person)")

	crosshair_style_opt.clear()
	crosshair_style_opt.add_item("Cross")
	crosshair_style_opt.add_item("Dot")
	crosshair_style_opt.add_item("Circle")

	win_mode_opt.clear()
	win_mode_opt.add_item("Windowed")
	win_mode_opt.add_item("Fullscreen")
	if OS.has_feature("web"):
		win_mode_opt.disabled = true


func _build_keybind_rows() -> void:
	for child in keybind_list.get_children():
		child.queue_free()
	_keybind_buttons.clear()

	for action in SettingsManager.REMAPPABLE_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)

		var lbl := Label.new()
		lbl.text = str(SettingsManager.ACTION_LABELS.get(action, action))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 30)
		btn.text = SettingsManager.get_action_binding_text(action)
		btn.pressed.connect(_on_remap_button_pressed.bind(action))
		row.add_child(btn)

		keybind_list.add_child(row)
		_keybind_buttons[action] = btn


func _connect_signals() -> void:
	sens_slider.value_changed.connect(_on_sens_changed)
	sens_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())
	invert_y_check.toggled.connect(_on_invert_y_toggled)
	cam_mode_opt.item_selected.connect(_on_cam_mode_selected)

	fov_slider.value_changed.connect(_on_fov_changed)
	fov_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())
	shake_slider.value_changed.connect(_on_shake_changed)
	shake_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())
	hitstop_check.toggled.connect(_on_hitstop_toggled)
	crosshair_style_opt.item_selected.connect(_on_crosshair_style_selected)
	crosshair_color_btn.color_changed.connect(_on_crosshair_color_changed)
	fps_ping_check.toggled.connect(_on_fps_ping_toggled)

	master_slider.value_changed.connect(_on_master_changed)
	master_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())
	sfx_slider.value_changed.connect(_on_sfx_changed)
	sfx_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())
	music_slider.value_changed.connect(_on_music_changed)
	music_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())

	win_mode_opt.item_selected.connect(_on_win_mode_selected)
	vsync_check.toggled.connect(_on_vsync_toggled)
	scale_slider.value_changed.connect(_on_scale_changed)
	scale_slider.drag_ended.connect(func(_changed: bool): SettingsManager.save_settings())
	glow_check.toggled.connect(_on_glow_toggled)

	reset_btn.pressed.connect(_on_reset_pressed)
	back_btn.pressed.connect(_on_back_pressed)


func refresh_from_manager() -> void:
	_populating = true
	sens_slider.value = SettingsManager.mouse_sensitivity
	sens_val_lbl.text = "%.2f" % SettingsManager.mouse_sensitivity
	invert_y_check.button_pressed = SettingsManager.invert_y
	cam_mode_opt.selected = SettingsManager.default_camera_mode

	fov_slider.value = SettingsManager.fov
	fov_val_lbl.text = "%d°" % int(round(SettingsManager.fov))
	shake_slider.value = SettingsManager.screen_shake * 100.0
	shake_val_lbl.text = "%d%%" % int(round(SettingsManager.screen_shake * 100.0))
	hitstop_check.button_pressed = SettingsManager.hitstop_enabled
	crosshair_style_opt.selected = SettingsManager.crosshair_style
	crosshair_color_btn.color = SettingsManager.crosshair_color
	fps_ping_check.button_pressed = SettingsManager.show_fps_ping

	master_slider.value = SettingsManager.master_volume
	master_val_lbl.text = "%d%%" % int(round(SettingsManager.master_volume * 100.0))
	sfx_slider.value = SettingsManager.sfx_volume
	sfx_val_lbl.text = "%d%%" % int(round(SettingsManager.sfx_volume * 100.0))
	music_slider.value = SettingsManager.music_volume
	music_val_lbl.text = "%d%%" % int(round(SettingsManager.music_volume * 100.0))

	win_mode_opt.selected = SettingsManager.window_mode
	vsync_check.button_pressed = SettingsManager.vsync
	scale_slider.value = SettingsManager.render_scale
	scale_val_lbl.text = "%d%%" % int(round(SettingsManager.render_scale * 100.0))
	glow_check.button_pressed = SettingsManager.glow_enabled

	for action in _keybind_buttons.keys():
		var btn: Button = _keybind_buttons[action]
		btn.text = SettingsManager.get_action_binding_text(action)
	_listening_action = ""
	_populating = false


func is_listening_for_keybind() -> bool:
	return not _listening_action.is_empty()


func _on_remap_button_pressed(action: String) -> void:
	if not _listening_action.is_empty() and _keybind_buttons.has(_listening_action):
		_keybind_buttons[_listening_action].text = SettingsManager.get_action_binding_text(_listening_action)
	_listening_action = action
	if _keybind_buttons.has(action):
		_keybind_buttons[action].text = "Press any key..."


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _listening_action.is_empty():
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_ESCAPE:
			_cancel_listening()
			get_viewport().set_input_as_handled()
			return
		SettingsManager.remap_action(_listening_action, kev)
		_finish_listening()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		var mev := (event as InputEventMouseButton).duplicate() as InputEventMouseButton
		mev.double_click = false
		SettingsManager.remap_action(_listening_action, mev)
		_finish_listening()
		get_viewport().set_input_as_handled()


func _cancel_listening() -> void:
	if _keybind_buttons.has(_listening_action):
		_keybind_buttons[_listening_action].text = SettingsManager.get_action_binding_text(_listening_action)
	_listening_action = ""


func _finish_listening() -> void:
	if _keybind_buttons.has(_listening_action):
		_keybind_buttons[_listening_action].text = SettingsManager.get_action_binding_text(_listening_action)
	_listening_action = ""


func _on_sens_changed(val: float) -> void:
	sens_val_lbl.text = "%.2f" % val
	if _populating:
		return
	SettingsManager.mouse_sensitivity = val
	SettingsManager.settings_changed.emit()


func _on_invert_y_toggled(on: bool) -> void:
	if _populating:
		return
	SettingsManager.invert_y = on
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_cam_mode_selected(idx: int) -> void:
	if _populating:
		return
	SettingsManager.default_camera_mode = idx
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_fov_changed(val: float) -> void:
	fov_val_lbl.text = "%d°" % int(round(val))
	if _populating:
		return
	SettingsManager.fov = val
	SettingsManager.settings_changed.emit()


func _on_shake_changed(val: float) -> void:
	shake_val_lbl.text = "%d%%" % int(round(val))
	if _populating:
		return
	SettingsManager.screen_shake = val / 100.0
	SettingsManager.settings_changed.emit()


func _on_hitstop_toggled(on: bool) -> void:
	if _populating:
		return
	SettingsManager.hitstop_enabled = on
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_crosshair_style_selected(idx: int) -> void:
	if _populating:
		return
	SettingsManager.crosshair_style = idx
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_crosshair_color_changed(col: Color) -> void:
	if _populating:
		return
	SettingsManager.crosshair_color = col
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_fps_ping_toggled(on: bool) -> void:
	if _populating:
		return
	SettingsManager.show_fps_ping = on
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_master_changed(val: float) -> void:
	master_val_lbl.text = "%d%%" % int(round(val * 100.0))
	if _populating:
		return
	SettingsManager.master_volume = val
	SettingsManager.apply_audio()
	SettingsManager.settings_changed.emit()


func _on_sfx_changed(val: float) -> void:
	sfx_val_lbl.text = "%d%%" % int(round(val * 100.0))
	if _populating:
		return
	SettingsManager.sfx_volume = val
	SettingsManager.apply_audio()
	SettingsManager.settings_changed.emit()


func _on_music_changed(val: float) -> void:
	music_val_lbl.text = "%d%%" % int(round(val * 100.0))
	if _populating:
		return
	SettingsManager.music_volume = val
	SettingsManager.apply_audio()
	SettingsManager.settings_changed.emit()


func _on_win_mode_selected(idx: int) -> void:
	if _populating:
		return
	SettingsManager.window_mode = idx
	SettingsManager.apply_video()
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_vsync_toggled(on: bool) -> void:
	if _populating:
		return
	SettingsManager.vsync = on
	SettingsManager.apply_video()
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_scale_changed(val: float) -> void:
	scale_val_lbl.text = "%d%%" % int(round(val * 100.0))
	if _populating:
		return
	SettingsManager.render_scale = val
	SettingsManager.apply_video()
	SettingsManager.settings_changed.emit()


func _on_glow_toggled(on: bool) -> void:
	if _populating:
		return
	SettingsManager.glow_enabled = on
	SettingsManager.apply_video()
	SettingsManager.save_settings()
	SettingsManager.settings_changed.emit()


func _on_reset_pressed() -> void:
	SettingsManager.reset_to_defaults()
	refresh_from_manager()


func _on_back_pressed() -> void:
	_cancel_listening()
	SettingsManager.save_settings()
	closed.emit()
