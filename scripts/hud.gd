extends CanvasLayer
## Retro Ultrakill-inspired HUD with customizable Crosshair (Cross/Dot/Circle + Color),
## Overcharge boost indicator, FPS/Ping telemetry overlay, hitmarkers, parry badge, vitals, and scoreboard.

@onready var damage_flash: ColorRect = $DamageFlash
@onready var parry_flash: ColorRect = $ParryFlash
@onready var crosshair_control: Control = $CrosshairControl
@onready var parry_banner: Label = $ParryBanner
@onready var death_banner: Label = $DeathBanner
@onready var score_label: Label = $TopBar/Panel/Margin/VBox/ScoreLabel
@onready var killfeed_label: Label = $TopBar/Panel/Margin/VBox/KillfeedLabel
@onready var telemetry_panel: PanelContainer = $TopRightTelemetry
@onready var telemetry_label: Label = $TopRightTelemetry/Margin/TelemetryLabel
@onready var overcharge_panel: PanelContainer = $BottomLeft/VBox/OverchargePanel
@onready var overcharge_bar: ProgressBar = $BottomLeft/VBox/OverchargePanel/Margin/VBox/OverchargeBar
@onready var overcharge_label: Label = $BottomLeft/VBox/OverchargePanel/Margin/VBox/OverchargeLbl
@onready var hp_bar: ProgressBar = $BottomLeft/VBox/HPPanel/Margin/VBox/HPBar
@onready var hp_value_label: Label = $BottomLeft/VBox/HPPanel/Margin/VBox/HPRow/HPValue
@onready var dash_pips: Array[ProgressBar] = [
	$BottomLeft/VBox/DashRow/Pip1,
	$BottomLeft/VBox/DashRow/Pip2,
	$BottomLeft/VBox/DashRow/Pip3,
]
@onready var weapon_labels: Array[Label] = [
	$BottomRight/VBox/WeaponPanel/Margin/VBox/W1,
	$BottomRight/VBox/WeaponPanel/Margin/VBox/W2,
	$BottomRight/VBox/WeaponPanel/Margin/VBox/W3,
]
@onready var cam_mode_label: Label = $BottomRight/VBox/CamTag/Margin/CamLabel

var _bound_player: Node = null
var _crosshair_spread: float = 0.0
var _hitmarker_timer: float = 0.0
var _hitmarker_is_kill: bool = false
var _parry_icon_timer: float = 0.0
var _damage_flash_alpha: float = 0.0
var _parry_flash_alpha: float = 0.0
var _killfeed_timer: float = 0.0
var _is_parrying_now: bool = false
var _is_blocking_now: bool = false
var _telemetry_timer: float = 0.0


func _ready() -> void:
	crosshair_control.draw.connect(_draw_crosshair)
	NetworkManager.scores_updated.connect(_on_scores_updated)
	NetworkManager.kill_event.connect(_on_kill_event)
	SettingsManager.settings_changed.connect(_on_settings_changed)
	_on_scores_updated(NetworkManager.players)
	_on_settings_changed()
	parry_banner.visible = false
	death_banner.visible = false
	overcharge_panel.visible = false
	killfeed_label.text = ""


func _on_settings_changed() -> void:
	telemetry_panel.visible = SettingsManager.show_fps_ping
	crosshair_control.queue_redraw()


func bind_player(player: Node) -> void:
	if _bound_player == player:
		return
	_bound_player = player
	player.health_changed.connect(_on_health_changed)
	player.dash_charges_changed.connect(_on_dash_charges_changed)
	player.weapon_changed.connect(_on_weapon_changed)
	player.camera_mode_changed.connect(_on_camera_mode_changed)
	player.hitmarker_triggered.connect(_on_hitmarker)
	player.parry_landed.connect(_on_parry_landed)
	player.damage_taken_local.connect(_on_damage_taken)
	player.recoil_kick.connect(_on_recoil_kick)
	player.block_state_changed.connect(_on_block_state_changed)
	if player.has_signal("overcharge_changed"):
		player.overcharge_changed.connect(_on_overcharge_changed)

	_on_health_changed(int(player.get("health")), 100)
	_on_weapon_changed(int(player.get("active_weapon_idx")), "PISTOL")
	_on_camera_mode_changed(bool(player.get("is_fps_mode")))
	_on_dash_charges_changed(3.0, 3)


func _process(delta: float) -> void:
	var needs_redraw: bool = false

	if _crosshair_spread > 0.01:
		_crosshair_spread = maxf(0.0, _crosshair_spread - delta * 28.0)
		needs_redraw = true

	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
		needs_redraw = true

	if _parry_icon_timer > 0.0:
		_parry_icon_timer = maxf(0.0, _parry_icon_timer - delta)
		parry_banner.visible = _parry_icon_timer > 0.0
		needs_redraw = true

	if _damage_flash_alpha > 0.0:
		_damage_flash_alpha = maxf(0.0, _damage_flash_alpha - delta * 2.4)
		damage_flash.color = Color(1.0, 0.1, 0.08, _damage_flash_alpha)

	if _parry_flash_alpha > 0.0:
		_parry_flash_alpha = maxf(0.0, _parry_flash_alpha - delta * 2.8)
		parry_flash.color = Color(0.2, 0.96, 1.0, _parry_flash_alpha)

	if _killfeed_timer > 0.0:
		_killfeed_timer = maxf(0.0, _killfeed_timer - delta)
		if _killfeed_timer <= 0.0:
			killfeed_label.text = ""

	if SettingsManager.show_fps_ping:
		_telemetry_timer -= delta
		if _telemetry_timer <= 0.0:
			_telemetry_timer = 0.25
			_update_telemetry_text()

	if needs_redraw:
		crosshair_control.queue_redraw()


func _update_telemetry_text() -> void:
	var fps: int = Engine.get_frames_per_second()
	var ping_str: String = "0ms"
	if NetworkManager.is_solo_practice:
		ping_str = "SOLO"
	elif multiplayer.is_server():
		ping_str = "HOST"
	else:
		ping_str = "%dms" % NetworkManager.current_ping_ms
	telemetry_label.text = "FPS: %d  |  PING: %s" % [fps, ping_str]


func _draw_crosshair() -> void:
	var center: Vector2 = crosshair_control.size * 0.5
	var gap: float = 7.0 + _crosshair_spread * 4.5
	var tick_len: float = 8.0
	var user_col: Color = SettingsManager.crosshair_color
	var base_col: Color = Color(0.15, 0.96, 1.0, 0.95) if _is_parrying_now else (Color(1.0, 0.65, 0.12, 0.95) if _is_blocking_now else user_col)

	match SettingsManager.crosshair_style:
		1:
			# Dot style
			crosshair_control.draw_circle(center, 3.2 + _crosshair_spread * 0.4, base_col)
		2:
			# Circle style
			crosshair_control.draw_circle(center, 2.0, base_col)
			crosshair_control.draw_arc(center, 9.0 + _crosshair_spread * 3.5, 0.0, TAU, 24, base_col, 2.0)
		_:
			# Cross style (default)
			crosshair_control.draw_circle(center, 2.0, base_col)
			crosshair_control.draw_line(center + Vector2(-gap - tick_len, 0), center + Vector2(-gap, 0), base_col, 2.0)
			crosshair_control.draw_line(center + Vector2(gap, 0), center + Vector2(gap + tick_len, 0), base_col, 2.0)
			crosshair_control.draw_line(center + Vector2(0, -gap - tick_len), center + Vector2(0, -gap), base_col, 2.0)
			crosshair_control.draw_line(center + Vector2(0, gap), center + Vector2(0, gap + tick_len), base_col, 2.0)

	# Block / Parry bracket arcs
	if _is_parrying_now or _is_blocking_now:
		var r: float = 24.0 if _is_parrying_now else 20.0
		var w: float = 3.0 if _is_parrying_now else 2.0
		crosshair_control.draw_arc(center, r, deg_to_rad(-40.0), deg_to_rad(40.0), 10, base_col, w)
		crosshair_control.draw_arc(center, r, deg_to_rad(140.0), deg_to_rad(220.0), 10, base_col, w)

	# Hitmarker red X
	if _hitmarker_timer > 0.0:
		var hm_col: Color = Color(1.0, 0.14, 0.12, 1.0) if _hitmarker_is_kill else Color(1.0, 0.35, 0.2, 0.95)
		var inner: float = 5.0
		var outer: float = 17.0 if _hitmarker_is_kill else 12.0
		var thick: float = 3.2 if _hitmarker_is_kill else 2.4
		crosshair_control.draw_line(center + Vector2(-outer, -outer), center + Vector2(-inner, -inner), hm_col, thick)
		crosshair_control.draw_line(center + Vector2(outer, -outer), center + Vector2(inner, -inner), hm_col, thick)
		crosshair_control.draw_line(center + Vector2(-outer, outer), center + Vector2(-inner, inner), hm_col, thick)
		crosshair_control.draw_line(center + Vector2(outer, outer), center + Vector2(inner, inner), hm_col, thick)

	# Distinct Parry Diamond Burst Icon
	if _parry_icon_timer > 0.0:
		var d: float = 28.0 + (0.45 - _parry_icon_timer) * 26.0
		var p_col := Color(0.15, 1.0, 1.0, clampf(_parry_icon_timer * 2.4, 0.0, 1.0))
		var pts := PackedVector2Array([
			center + Vector2(0, -d),
			center + Vector2(d, 0),
			center + Vector2(0, d),
			center + Vector2(-d, 0),
			center + Vector2(0, -d),
		])
		crosshair_control.draw_polyline(pts, p_col, 3.5)


func _on_health_changed(current: int, max_hp: int) -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = current
	hp_value_label.text = "%d / %d" % [current, max_hp]
	death_banner.visible = current <= 0


func _on_overcharge_changed(remaining: float, max_dur: float) -> void:
	overcharge_panel.visible = remaining > 0.01
	if remaining > 0.01:
		overcharge_bar.max_value = maxf(0.1, max_dur)
		overcharge_bar.value = remaining
		overcharge_label.text = "OVERCHARGE 1.25x  %.1fs" % remaining


func _on_dash_charges_changed(charges: float, _max_charges: int) -> void:
	for i in range(dash_pips.size()):
		dash_pips[i].value = clampf(charges - float(i), 0.0, 1.0)


func _on_weapon_changed(weapon_idx: int, _weapon_name: String) -> void:
	for i in range(weapon_labels.size()):
		if i == weapon_idx:
			weapon_labels[i].add_theme_color_override("font_color", Color(1.0, 0.56, 0.1, 1.0))
			weapon_labels[i].add_theme_font_size_override("font_size", 18)
		else:
			weapon_labels[i].add_theme_color_override("font_color", Color(0.48, 0.54, 0.62, 1.0))
			weapon_labels[i].add_theme_font_size_override("font_size", 14)


func _on_camera_mode_changed(is_fps: bool) -> void:
	cam_mode_label.text = "[V] CAM: FPS" if is_fps else "[V] CAM: TPS"


func _on_hitmarker(is_kill: bool) -> void:
	_hitmarker_is_kill = is_kill
	_hitmarker_timer = 0.28 if is_kill else 0.14
	crosshair_control.queue_redraw()


func _on_parry_landed() -> void:
	_parry_icon_timer = 0.45
	_parry_flash_alpha = 0.34
	parry_banner.visible = true
	crosshair_control.queue_redraw()


func _on_damage_taken(amount: int) -> void:
	_damage_flash_alpha = clampf(0.18 + float(amount) * 0.008, 0.18, 0.55)


func _on_recoil_kick(amount: float) -> void:
	_crosshair_spread = minf(6.0, _crosshair_spread + amount * 1.8)
	crosshair_control.queue_redraw()


func _on_block_state_changed(parrying: bool, blocking: bool) -> void:
	_is_parrying_now = parrying
	_is_blocking_now = blocking
	crosshair_control.queue_redraw()


func _on_scores_updated(scores: Dictionary) -> void:
	var parts: Array[String] = []
	for pid in scores.keys():
		var info: Dictionary = scores[pid]
		parts.append("%s: %d" % [str(info["name"]), int(info["score"])])
	if parts.is_empty():
		score_label.text = "ARENA SCORE: 0"
	else:
		score_label.text = "  //  ".join(parts)


func _on_kill_event(killer_name: String, victim_name: String, weapon: String) -> void:
	killfeed_label.text = "%s  [%s]  %s" % [killer_name, weapon, victim_name]
	_killfeed_timer = 3.5
