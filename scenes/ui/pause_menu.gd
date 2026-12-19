extends CanvasLayer
## Multiplayer-safe in-game Pause Menu (does NOT set get_tree().paused = true).
## Disables local input & releases mouse cursor while open; embeds SettingsMenu.

signal resume_requested
signal disconnect_requested

@onready var pause_root: Control = $PauseRoot
@onready var settings_menu: Control = $SettingsMenu
@onready var resume_btn: Button = $PauseRoot/Center/Panel/Margin/VBox/ResumeBtn
@onready var settings_btn: Button = $PauseRoot/Center/Panel/Margin/VBox/SettingsBtn
@onready var lobby_btn: Button = $PauseRoot/Center/Panel/Margin/VBox/LobbyBtn
@onready var quit_btn: Button = $PauseRoot/Center/Panel/Margin/VBox/QuitBtn


func _ready() -> void:
	visible = false
	settings_menu.visible = false
	resume_btn.pressed.connect(_on_resume_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	lobby_btn.pressed.connect(_on_lobby_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)
	settings_menu.closed.connect(_on_settings_closed)


func open_pause() -> void:
	visible = true
	pause_root.visible = true
	settings_menu.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_pause() -> void:
	visible = false
	pause_root.visible = true
	settings_menu.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_open() -> bool:
	return visible


func handle_escape_press() -> bool:
	if not visible:
		return false
	if settings_menu.visible:
		if settings_menu.has_method("is_listening_for_keybind") and settings_menu.is_listening_for_keybind():
			return true
		_on_settings_closed()
		return true
	_on_resume_pressed()
	return true


func _on_resume_pressed() -> void:
	close_pause()
	resume_requested.emit()


func _on_settings_pressed() -> void:
	pause_root.visible = false
	settings_menu.refresh_from_manager()
	settings_menu.visible = true


func _on_settings_closed() -> void:
	settings_menu.visible = false
	pause_root.visible = true


func _on_lobby_pressed() -> void:
	visible = false
	settings_menu.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	disconnect_requested.emit()


func _on_quit_pressed() -> void:
	get_tree().quit()
