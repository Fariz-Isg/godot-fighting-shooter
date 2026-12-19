extends CharacterBody3D
## Warframe / Ultrakill-inspired cyber-fighter controller.
## Handles dual FPS/TPS camera, double jump, slide, wall-run, 3-charge i-frame dash,
## parry/block, gadgets (heal, overcharge, teleporter), SettingsManager live updates, and animation sync.

signal health_changed(current: int, max_hp: int)
signal dash_charges_changed(charges: float, max_charges: int)
signal weapon_changed(weapon_idx: int, weapon_name: String)
signal camera_mode_changed(is_fps: bool)
signal hitmarker_triggered(is_kill: bool)
signal parry_landed
signal damage_taken_local(amount: int)
signal recoil_kick(amount: float)
signal block_state_changed(is_parrying: bool, is_blocking: bool)
signal overcharge_changed(remaining: float, max_duration: float)

# Movement tuning
const WALK_SPEED: float = 11.8
const GROUND_ACCEL: float = 85.0
const GROUND_DECEL: float = 58.0
const AIR_ACCEL: float = 34.0
const GRAVITY: float = 27.0
const JUMP_VELOCITY: float = 10.8
const DOUBLE_JUMP_VELOCITY: float = 10.4

# Slide tuning
const SLIDE_BOOST_SPEED: float = 19.2
const SLIDE_MIN_SPEED: float = 6.0
const SLIDE_FRICTION: float = 7.5
const SLIDE_SLOPE_ACCEL: float = 28.0
const STAND_CAM_Y: float = 1.55
const SLIDE_CAM_Y: float = 0.85
const STAND_COL_HEIGHT: float = 1.85
const SLIDE_COL_HEIGHT: float = 1.15

# Wall-run tuning
const WALL_RUN_GRAVITY_SCALE: float = 0.16
const WALL_RUN_MIN_SPEED: float = 13.5
const WALL_RUN_MAX_FALL: float = -1.6
const WALL_JUMP_UP: float = 11.2
const WALL_JUMP_OUT: float = 12.2
const WALL_TILT_DEG: float = 11.5

# Dash tuning
const MAX_DASH_CHARGES: int = 3
const DASH_RECHARGE_TIME: float = 1.35
const DASH_SPEED: float = 27.0
const DASH_DURATION: float = 0.18
const DASH_EXIT_SPEED: float = 14.0
const DASH_IFRAME_DURATION: float = 0.25

# Camera tuning
const BASE_MOUSE_SENSITIVITY: float = 0.0024
const TPS_SPRING_LENGTH: float = 3.5
const TPS_SHOULDER_OFFSET: Vector3 = Vector3(0.62, 0.36, 0.0)

# Combat / Health / Parry tuning
const MAX_HEALTH: int = 100
const PARRY_WINDOW: float = 0.25
const PARRY_COOLDOWN: float = 0.35
const RESPAWN_DELAY: float = 2.0

# Synchronized state (replicated via MultiplayerSynchronizer)
@export var sync_camera_pitch: float = 0.0
@export var health: int = MAX_HEALTH
@export var anim_state: String = "Idle"
@export var action_anim: String = ""
@export var action_seq: int = 0
@export var is_parrying: bool = false
@export var is_blocking: bool = false
@export var is_dead: bool = false
@export var active_weapon_idx: int = 0

# Node references
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visuals: Node3D = $Visuals
@onready var parry_shield_mesh: MeshInstance3D = $Visuals/ParryShield
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var viewmodel_root: Node3D = $CameraPivot/SpringArm3D/Camera3D/ViewmodelRoot
@onready var fp_parry_flash: MeshInstance3D = $CameraPivot/SpringArm3D/Camera3D/ViewmodelRoot/ParryFlash
@onready var wall_ray_left: RayCast3D = $WallRayLeft
@onready var wall_ray_right: RayCast3D = $WallRayRight

var weapon_controller: Node = null
var melee_controller: Node = null

# Local state & multiplayer-safe pause gate
var is_fps_mode: bool = true
var is_paused_local: bool = false
var _camera_pitch: float = 0.0
var _double_jump_available: bool = true
var _is_sliding: bool = false
var _slide_dir: Vector3 = Vector3.ZERO
var _is_wall_running: bool = false
var _wall_normal: Vector3 = Vector3.ZERO
var _wall_side: int = 0
var _wall_detach_timer: float = 0.0

var _dash_charges: float = float(MAX_DASH_CHARGES)
var _dash_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _iframe_timer: float = 0.0

# Overcharge buff state
var _overcharge_timer: float = 0.0
var _overcharge_max_duration: float = 5.0
var _overcharge_mult: float = 1.0

# Parry / Block / Stagger timers
var _parry_window_timer: float = 0.0
var _parry_cooldown_timer: float = 0.0
var _stagger_timer: float = 0.0
var _shield_flash_timer: float = 0.0

# Camera feel
var _current_roll: float = 0.0
var _shake_intensity: float = 0.0
var _shake_decay: float = 16.0
var _hitstop_active: bool = false
var _respawn_timer: float = 0.0
var _peer_id: int = 1

# Animation sync tracking
var _last_seen_action_seq: int = 0
var _last_seen_weapon_idx: int = -1
var _last_seen_dead: bool = false


func _enter_tree() -> void:
	if name.is_valid_int():
		_peer_id = name.to_int()
		set_multiplayer_authority(_peer_id)


func _ready() -> void:
	add_to_group("players")
	weapon_controller = get_node_or_null("WeaponController")
	melee_controller = get_node_or_null("MeleeController")

	if visuals != null and visuals.has_method("apply_accent"):
		visuals.apply_accent(NetworkManager.get_player_accent(_peer_id))
	spring_arm.add_excluded_object(get_rid())

	if is_multiplayer_authority():
		is_fps_mode = (SettingsManager.default_camera_mode == 0)
		SettingsManager.settings_changed.connect(_on_settings_changed)
		camera.current = true
		camera.fov = SettingsManager.fov
		_apply_camera_mode_visibility()
		var main_node: Node = get_tree().current_scene
		if main_node != null and main_node.has_method("bind_local_player_to_hud"):
			main_node.bind_local_player_to_hud(self)
		health_changed.emit(health, MAX_HEALTH)
		dash_charges_changed.emit(_dash_charges, MAX_DASH_CHARGES)
		camera_mode_changed.emit(is_fps_mode)
		overcharge_changed.emit(0.0, _overcharge_max_duration)
	else:
		camera.current = false
		viewmodel_root.visible = false
		visuals.visible = true


func _on_settings_changed() -> void:
	if not is_multiplayer_authority():
		return
	if camera != null:
		camera.fov = SettingsManager.fov


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or is_dead or is_paused_local:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var rel: Vector2 = mm.screen_relative if mm.screen_relative != Vector2.ZERO else mm.relative
		var sens: float = BASE_MOUSE_SENSITIVITY * SettingsManager.mouse_sensitivity
		var y_sign: float = 1.0 if SettingsManager.invert_y else -1.0
		rotate_y(-rel.x * sens)
		_camera_pitch = clampf(_camera_pitch + rel.y * sens * y_sign, deg_to_rad(-86.0), deg_to_rad(86.0))
		sync_camera_pitch = _camera_pitch
		if viewmodel_root != null and viewmodel_root.has_method("add_look_sway"):
			viewmodel_root.add_look_sway(rel)

	if event.is_action_pressed("toggle_camera"):
		is_fps_mode = not is_fps_mode
		_apply_camera_mode_visibility()
		camera_mode_changed.emit(is_fps_mode)

	if event.is_action_pressed("weapon_1"):
		_select_weapon(0)
	elif event.is_action_pressed("weapon_2"):
		_select_weapon(1)
	elif event.is_action_pressed("weapon_3"):
		_select_weapon(2)


func _select_weapon(idx: int) -> void:
	if weapon_controller != null and weapon_controller.has_method("select_weapon"):
		weapon_controller.select_weapon(idx)
	else:
		active_weapon_idx = idx
		weapon_changed.emit(idx, "WEAPON %d" % (idx + 1))


func _apply_camera_mode_visibility() -> void:
	if not is_multiplayer_authority():
		visuals.visible = not is_dead
		viewmodel_root.visible = false
		return
	visuals.visible = (not is_fps_mode) and (not is_dead)
	viewmodel_root.visible = is_fps_mode and (not is_dead)


func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		_authority_physics(delta)
	_sync_tps_animations()


func _authority_physics(delta: float) -> void:
	if is_dead:
		anim_state = "Death"
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn_self()
		return

	_wall_detach_timer = maxf(0.0, _wall_detach_timer - delta)
	_iframe_timer = maxf(0.0, _iframe_timer - delta)
	_parry_cooldown_timer = maxf(0.0, _parry_cooldown_timer - delta)
	_stagger_timer = maxf(0.0, _stagger_timer - delta)
	_shield_flash_timer = maxf(0.0, _shield_flash_timer - delta)

	if _overcharge_timer > 0.0:
		_overcharge_timer = maxf(0.0, _overcharge_timer - delta)
		if _overcharge_timer <= 0.0:
			_overcharge_mult = 1.0
		overcharge_changed.emit(_overcharge_timer, _overcharge_max_duration)

	if _dash_charges < float(MAX_DASH_CHARGES):
		_dash_charges = minf(float(MAX_DASH_CHARGES), _dash_charges + delta / DASH_RECHARGE_TIME)
		dash_charges_changed.emit(_dash_charges, MAX_DASH_CHARGES)

	if is_paused_local:
		# Keep physics/gravity alive in multiplayer while local controls are paused
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.x = move_toward(velocity.x, 0.0, GROUND_DECEL * delta)
			velocity.z = move_toward(velocity.z, 0.0, GROUND_DECEL * delta)
		is_parrying = false
		is_blocking = false
		anim_state = "Idle" if is_on_floor() else "Fall"
		move_and_slide()
		_update_camera_rig(delta)
		_update_shield_visuals()
		return

	_update_parry_and_block(delta)
	_update_movement(delta)
	_update_combat_inputs()
	_update_camera_rig(delta)
	_update_shield_visuals()

	if viewmodel_root != null and viewmodel_root.has_method("update_procedural"):
		var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
		viewmodel_root.update_procedural(delta, horiz_spd, is_on_floor(), _is_sliding, _wall_side, is_parrying, is_blocking)

	if global_position.y < -25.0:
		take_damage(999, Vector3.ZERO, 0, "VOID")


func _sync_tps_animations() -> void:
	if visuals == null:
		return

	if not is_multiplayer_authority():
		visuals.visible = true
		if _last_seen_dead and not is_dead:
			if visuals.has_method("reset_after_respawn"):
				visuals.reset_after_respawn()
		_last_seen_dead = is_dead
		_update_shield_visuals()

	if _last_seen_weapon_idx != active_weapon_idx:
		_last_seen_weapon_idx = active_weapon_idx
		if visuals.has_method("set_active_weapon"):
			visuals.set_active_weapon(active_weapon_idx)

	if _last_seen_action_seq != action_seq:
		_last_seen_action_seq = action_seq
		if not action_anim.is_empty() and visuals.has_method("play_action"):
			visuals.play_action(action_anim)

	if visuals.has_method("play_locomotion"):
		visuals.play_locomotion(anim_state)


func trigger_action_anim(action_name: String) -> void:
	if not is_multiplayer_authority():
		return
	action_anim = action_name
	action_seq += 1


func get_fire_rate_multiplier() -> float:
	return _overcharge_mult if _overcharge_timer > 0.0 else 1.0


func _get_speed_multiplier() -> float:
	return _overcharge_mult if _overcharge_timer > 0.0 else 1.0


func _update_parry_and_block(delta: float) -> void:
	var prev_parry: bool = is_parrying
	var prev_block: bool = is_blocking

	if Input.is_action_just_pressed("parry") and _parry_cooldown_timer <= 0.0 and _stagger_timer <= 0.0:
		_parry_window_timer = PARRY_WINDOW
		_parry_cooldown_timer = PARRY_COOLDOWN
		_shield_flash_timer = PARRY_WINDOW
		is_parrying = true
		is_blocking = true
		trigger_action_anim("Parry")
	elif Input.is_action_pressed("parry") and _stagger_timer <= 0.0:
		if _parry_window_timer > 0.0:
			_parry_window_timer = maxf(0.0, _parry_window_timer - delta)
			is_parrying = _parry_window_timer > 0.0
		else:
			is_parrying = false
		is_blocking = true
	else:
		_parry_window_timer = 0.0
		is_parrying = false
		is_blocking = false

	if prev_parry != is_parrying or prev_block != is_blocking:
		block_state_changed.emit(is_parrying, is_blocking)


func _update_movement(delta: float) -> void:
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish_dir: Vector3 = (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	if Input.is_action_just_pressed("dash") and _dash_charges >= 1.0 and _dash_timer <= 0.0:
		_start_dash(wish_dir)

	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity = _dash_dir * (DASH_SPEED * _get_speed_multiplier())
		if _dash_timer <= 0.0:
			velocity = _dash_dir * (DASH_EXIT_SPEED * _get_speed_multiplier())
		anim_state = "Dash"
		move_and_slide()
		return

	var on_floor: bool = is_on_floor()
	if on_floor:
		_double_jump_available = true
		_is_wall_running = false
		_wall_side = 0

	var want_slide: bool = Input.is_action_pressed("slide") and _stagger_timer <= 0.0
	if want_slide and on_floor:
		if not _is_sliding:
			_start_slide(wish_dir)
		_update_slide_physics(delta, wish_dir)
	else:
		if _is_sliding:
			_stop_slide()

	if not on_floor and not _is_sliding and _wall_detach_timer <= 0.0:
		_check_wall_run(input_vec)
	else:
		_is_wall_running = false
		_wall_side = 0

	if not on_floor:
		if _is_wall_running:
			velocity.y -= GRAVITY * WALL_RUN_GRAVITY_SCALE * delta
			velocity.y = maxf(velocity.y, WALL_RUN_MAX_FALL)
			var forward: Vector3 = -transform.basis.z
			var wall_tangent: Vector3 = forward - _wall_normal * forward.dot(_wall_normal)
			wall_tangent.y = 0.0
			if wall_tangent.length_squared() > 0.01:
				wall_tangent = wall_tangent.normalized()
				var current_spd: float = maxf(Vector2(velocity.x, velocity.z).length(), WALL_RUN_MIN_SPEED * _get_speed_multiplier())
				velocity.x = wall_tangent.x * current_spd
				velocity.z = wall_tangent.z * current_spd
		else:
			velocity.y -= GRAVITY * delta

	if Input.is_action_just_pressed("jump") and _stagger_timer <= 0.0:
		if _is_wall_running:
			var forward_boost: Vector3 = -transform.basis.z * 7.0
			velocity = _wall_normal * WALL_JUMP_OUT + forward_boost
			velocity.y = WALL_JUMP_UP
			_is_wall_running = false
			_wall_side = 0
			_wall_detach_timer = 0.22
			_double_jump_available = true
			anim_state = "Jump"
		elif on_floor:
			if _is_sliding:
				_stop_slide()
			velocity.y = JUMP_VELOCITY
			anim_state = "Jump"
		elif _double_jump_available:
			_double_jump_available = false
			velocity.y = DOUBLE_JUMP_VELOCITY
			if wish_dir.length_squared() > 0.01:
				var horiz_spd: float = maxf(Vector2(velocity.x, velocity.z).length(), WALK_SPEED * _get_speed_multiplier())
				velocity.x = lerpf(velocity.x, wish_dir.x * horiz_spd, 0.65)
				velocity.z = lerpf(velocity.z, wish_dir.z * horiz_spd, 0.65)
			anim_state = "Jump"

	if not _is_sliding and not _is_wall_running:
		var speed_mult: float = 0.55 if is_blocking else (0.35 if _stagger_timer > 0.0 else 1.0)
		var target_speed: float = WALK_SPEED * speed_mult * _get_speed_multiplier()
		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		if on_floor:
			if wish_dir.length_squared() > 0.01:
				horiz = horiz.move_toward(wish_dir * target_speed, GROUND_ACCEL * delta)
				anim_state = "Run"
			else:
				horiz = horiz.move_toward(Vector3.ZERO, GROUND_DECEL * delta)
				anim_state = "Idle"
		else:
			if wish_dir.length_squared() > 0.01:
				var desired_spd: float = maxf(horiz.length(), target_speed)
				horiz = horiz.move_toward(wish_dir * desired_spd, AIR_ACCEL * delta)
			anim_state = "Jump" if velocity.y > 0.5 else "Fall"
		velocity.x = horiz.x
		velocity.z = horiz.z

	if _is_sliding:
		anim_state = "Slide"
	elif _is_wall_running:
		anim_state = "Run"
	elif is_blocking and on_floor and Vector2(velocity.x, velocity.z).length() < 1.0:
		anim_state = "Parry"

	move_and_slide()


func _start_dash(wish_dir: Vector3) -> void:
	_dash_charges = maxf(0.0, _dash_charges - 1.0)
	dash_charges_changed.emit(_dash_charges, MAX_DASH_CHARGES)
	_dash_timer = DASH_DURATION
	_iframe_timer = DASH_IFRAME_DURATION
	_is_sliding = false
	_is_wall_running = false
	_set_capsule_height(STAND_COL_HEIGHT)

	if wish_dir.length_squared() > 0.01:
		_dash_dir = wish_dir
	else:
		_dash_dir = -transform.basis.z
	_dash_dir.y = 0.0
	_dash_dir = _dash_dir.normalized()

	if melee_controller != null and melee_controller.has_method("cancel_recovery"):
		melee_controller.cancel_recovery()

	add_camera_shake(0.14)


func _start_slide(wish_dir: Vector3) -> void:
	_is_sliding = true
	_set_capsule_height(SLIDE_COL_HEIGHT)
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	if wish_dir.length_squared() > 0.01:
		_slide_dir = wish_dir
	elif horiz.length() > 1.0:
		_slide_dir = horiz.normalized()
	else:
		_slide_dir = -transform.basis.z

	var current_spd: float = horiz.length()
	var launch_spd: float = maxf(current_spd + 3.5, SLIDE_BOOST_SPEED * _get_speed_multiplier())
	velocity.x = _slide_dir.x * launch_spd
	velocity.z = _slide_dir.z * launch_spd


func _update_slide_physics(delta: float, wish_dir: Vector3) -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var spd: float = horiz.length()
	if spd > 0.2:
		_slide_dir = horiz.normalized()

	if wish_dir.length_squared() > 0.01:
		_slide_dir = _slide_dir.lerp(wish_dir, delta * 2.2).normalized()

	var floor_norm: Vector3 = get_floor_normal()
	var slope_down: Vector3 = Vector3(floor_norm.x, 0.0, floor_norm.z)
	if slope_down.length_squared() > 0.005:
		var slope_align: float = _slide_dir.dot(slope_down.normalized())
		spd += slope_align * SLIDE_SLOPE_ACCEL * delta
	else:
		spd = maxf(SLIDE_MIN_SPEED, spd - SLIDE_FRICTION * delta)

	velocity.x = _slide_dir.x * spd
	velocity.z = _slide_dir.z * spd


func _stop_slide() -> void:
	_is_sliding = false
	_set_capsule_height(STAND_COL_HEIGHT)


func _set_capsule_height(h: float) -> void:
	var cap: CapsuleShape3D = collision_shape.shape as CapsuleShape3D
	if cap != null:
		cap.height = h
	collision_shape.position.y = h * 0.5


func _check_wall_run(input_vec: Vector2) -> void:
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var moving_forward: bool = input_vec.y < -0.1 or horiz_speed > 5.0
	if not moving_forward:
		_is_wall_running = false
		_wall_side = 0
		return

	wall_ray_left.force_raycast_update()
	wall_ray_right.force_raycast_update()

	if wall_ray_right.is_colliding():
		var n: Vector3 = wall_ray_right.get_collision_normal()
		if absf(n.y) < 0.25:
			_is_wall_running = true
			_wall_normal = n
			_wall_side = 1
			_double_jump_available = true
			return

	if wall_ray_left.is_colliding():
		var n: Vector3 = wall_ray_left.get_collision_normal()
		if absf(n.y) < 0.25:
			_is_wall_running = true
			_wall_normal = n
			_wall_side = -1
			_double_jump_available = true
			return

	_is_wall_running = false
	_wall_side = 0


func _update_combat_inputs() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or _stagger_timer > 0.0:
		return

	if Input.is_action_just_pressed("melee"):
		if melee_controller != null and melee_controller.has_method("try_melee"):
			melee_controller.try_melee()

	if weapon_controller != null and weapon_controller.has_method("handle_fire_input"):
		var pressed: bool = Input.is_action_pressed("shoot")
		var just_pressed: bool = Input.is_action_just_pressed("shoot")
		if pressed or just_pressed:
			if melee_controller != null and melee_controller.has_method("try_shoot_cancel"):
				melee_controller.try_shoot_cancel()
		weapon_controller.handle_fire_input(pressed, just_pressed)


func _update_camera_rig(delta: float) -> void:
	var base_cam_y: float = SLIDE_CAM_Y if _is_sliding else STAND_CAM_Y
	var target_pivot_pos: Vector3 = Vector3(0.0, base_cam_y, 0.0)
	if not is_fps_mode:
		target_pivot_pos += TPS_SHOULDER_OFFSET
	camera_pivot.position = camera_pivot.position.lerp(target_pivot_pos, clampf(delta * 14.0, 0.0, 1.0))

	var target_spring: float = 0.0 if is_fps_mode else TPS_SPRING_LENGTH
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_spring, clampf(delta * 14.0, 0.0, 1.0))

	var target_roll: float = 0.0
	if _is_wall_running:
		target_roll = deg_to_rad(WALL_TILT_DEG * float(_wall_side))
	elif _is_sliding:
		var strafe: float = Input.get_axis("move_left", "move_right")
		target_roll = deg_to_rad(-4.0 * strafe)
	_current_roll = lerpf(_current_roll, target_roll, clampf(delta * 12.0, 0.0, 1.0))

	var shake_offset := Vector3.ZERO
	if _shake_intensity > 0.001:
		shake_offset = Vector3(
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity, _shake_intensity),
			0.0
		)
		_shake_intensity = maxf(0.0, _shake_intensity - _shake_decay * delta)

	camera_pivot.rotation = Vector3(_camera_pitch, 0.0, _current_roll)
	camera.position = shake_offset

	var base_fov: float = SettingsManager.fov
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var spd_ratio: float = clampf((horiz_spd - WALK_SPEED) / 14.0, 0.0, 1.0)
	var target_fov: float = clampf(base_fov + spd_ratio * 12.0 + (4.0 if _dash_timer > 0.0 else 0.0), 65.0, 130.0)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 10.0, 0.0, 1.0))


func _update_shield_visuals() -> void:
	if parry_shield_mesh != null:
		parry_shield_mesh.visible = (is_parrying or is_blocking) and not is_dead
		var mat: StandardMaterial3D = parry_shield_mesh.material_override as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			parry_shield_mesh.material_override = mat
		if is_parrying:
			mat.albedo_color = Color(0.1, 1.0, 1.0, 0.52)
		else:
			mat.albedo_color = Color(1.0, 0.62, 0.1, 0.25)

	if fp_parry_flash != null and is_multiplayer_authority():
		fp_parry_flash.visible = is_fps_mode and (is_parrying or is_blocking or _shield_flash_timer > 0.0) and not is_dead
		var fmat: StandardMaterial3D = fp_parry_flash.material_override as StandardMaterial3D
		if fmat == null:
			fmat = StandardMaterial3D.new()
			fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fp_parry_flash.material_override = fmat
		if is_parrying:
			fmat.albedo_color = Color(0.1, 1.0, 1.0, 0.38)
		else:
			fmat.albedo_color = Color(1.0, 0.55, 0.1, 0.18)


# --- Gadget Receivers (Jump Pad, Heal, Overcharge, Teleporter) ---

func apply_jump_pad(launch_vel: Vector3, preserve_horizontal: bool = true) -> void:
	if not is_multiplayer_authority():
		return
	if preserve_horizontal:
		velocity.y = launch_vel.y
		velocity.x += launch_vel.x
		velocity.z += launch_vel.z
	else:
		velocity = launch_vel
	_double_jump_available = true
	_is_sliding = false
	_set_capsule_height(STAND_COL_HEIGHT)
	add_camera_shake(0.12)


@rpc("authority", "call_local", "reliable")
func rpc_apply_heal(amount: int) -> void:
	if is_multiplayer_authority():
		apply_heal(amount)


func apply_heal(amount: int) -> void:
	if is_dead:
		return
	health = mini(MAX_HEALTH, health + amount)
	health_changed.emit(health, MAX_HEALTH)


@rpc("authority", "call_local", "reliable")
func rpc_apply_overcharge(duration: float, mult: float) -> void:
	if is_multiplayer_authority():
		apply_overcharge(duration, mult)


func apply_overcharge(duration: float, mult: float) -> void:
	if is_dead:
		return
	_dash_charges = float(MAX_DASH_CHARGES)
	dash_charges_changed.emit(_dash_charges, MAX_DASH_CHARGES)
	_overcharge_max_duration = duration
	_overcharge_timer = duration
	_overcharge_mult = mult
	overcharge_changed.emit(_overcharge_timer, _overcharge_max_duration)
	add_camera_shake(0.16)


func teleport_to(dest_pos: Vector3, dest_yaw: float, new_vel: Vector3) -> void:
	if not is_multiplayer_authority():
		return
	global_position = dest_pos
	rotation.y = dest_yaw
	velocity = new_vel
	_double_jump_available = true
	add_camera_shake(0.18)


# --- Public Helpers ---

func get_aim_ray_origin() -> Vector3:
	return camera.global_position


func get_aim_ray_direction() -> Vector3:
	return -camera.global_transform.basis.z.normalized()


func get_aim_target_point(max_dist: float = 180.0) -> Dictionary:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = camera.global_position
	var end: Vector3 = origin + get_aim_ray_direction() * max_dist
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [get_rid()]
	query.collision_mask = 7
	var hit: Dictionary = space_state.intersect_ray(query)
	if not hit.is_empty():
		return hit
	return { "position": end, "normal": -get_aim_ray_direction(), "collider": null }


func add_camera_shake(amount: float) -> void:
	if is_multiplayer_authority():
		var scaled: float = amount * SettingsManager.screen_shake
		if scaled > 0.001:
			_shake_intensity = maxf(_shake_intensity, scaled)


func add_recoil(pitch_kick: float, spread_kick: float = 1.0) -> void:
	if not is_multiplayer_authority():
		return
	_camera_pitch = clampf(_camera_pitch + pitch_kick, deg_to_rad(-86.0), deg_to_rad(86.0))
	sync_camera_pitch = _camera_pitch
	recoil_kick.emit(spread_kick)


func trigger_hitstop(duration_sec: float = 0.05) -> void:
	if _hitstop_active or not SettingsManager.hitstop_enabled:
		return
	_hitstop_active = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration_sec, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_active = false


func is_invincible() -> bool:
	return _iframe_timer > 0.0


func get_peer_id() -> int:
	return _peer_id


func notify_hit_confirmed(is_kill: bool) -> void:
	if is_multiplayer_authority():
		hitmarker_triggered.emit(is_kill)


# --- Damage, Parry Reflection, Death & Respawn RPCs ---

@rpc("any_peer", "call_local", "reliable")
func request_damage(amount: int, knockback: Vector3, attacker_id: int, weapon_name: String = "WEAPON", is_projectile: bool = false, attack_origin: Vector3 = Vector3.ZERO) -> void:
	if not is_multiplayer_authority():
		return
	take_damage(amount, knockback, attacker_id, weapon_name, is_projectile, attack_origin)


func take_damage(amount: int, knockback: Vector3, attacker_id: int, weapon_name: String = "WEAPON", is_projectile: bool = false, attack_origin: Vector3 = Vector3.ZERO) -> void:
	if is_dead:
		return
	if _iframe_timer > 0.0:
		return

	if is_parrying:
		_on_perfect_parry(attacker_id, amount, is_projectile, attack_origin)
		return

	var final_damage: int = amount
	var final_kb: Vector3 = knockback
	if is_blocking:
		final_damage = maxi(1, int(round(float(amount) * 0.5)))
		final_kb *= 0.45

	health = maxi(0, health - final_damage)
	velocity += final_kb
	add_camera_shake(clampf(float(final_damage) * 0.008, 0.08, 0.35))
	health_changed.emit(health, MAX_HEALTH)
	damage_taken_local.emit(final_damage)

	var killed: bool = health <= 0
	if attacker_id > 0 and attacker_id != _peer_id:
		_notify_attacker_hit(attacker_id, killed)

	if killed:
		_die(attacker_id, weapon_name)


func _on_perfect_parry(attacker_id: int, incoming_damage: int, is_projectile: bool, attack_origin: Vector3) -> void:
	_dash_charges = minf(float(MAX_DASH_CHARGES), _dash_charges + 1.0)
	dash_charges_changed.emit(_dash_charges, MAX_DASH_CHARGES)
	_parry_window_timer = 0.0
	is_parrying = false
	_shield_flash_timer = 0.25
	add_camera_shake(0.28)
	parry_landed.emit()
	trigger_action_anim("Parry")
	if viewmodel_root != null and viewmodel_root.has_method("play_parry_deflect"):
		viewmodel_root.play_parry_deflect()
	trigger_hitstop(0.05)

	var vfx_script = load("res://scripts/vfx.gd")
	if vfx_script != null:
		vfx_script.spawn_parry_ring(get_tree().current_scene, global_position + Vector3(0.0, 1.2, 0.0))

	var players_node: Node = get_tree().current_scene.get_node_or_null("Players")
	if players_node == null:
		return
	var attacker_node: Node = null
	if attacker_id > 0:
		attacker_node = players_node.get_node_or_null(str(attacker_id))
	elif attacker_id == -1:
		attacker_node = players_node.get_node_or_null("PracticeDummy")

	if attacker_node != null:
		var away: Vector3 = (attacker_node.global_position - global_position)
		away.y = 0.35
		away = away.normalized() if away.length_squared() > 0.001 else -transform.basis.z
		if is_projectile:
			if vfx_script != null:
				var start_pos: Vector3 = global_position + Vector3(0.0, 1.3, 0.0)
				var end_pos: Vector3 = attack_origin if attack_origin != Vector3.ZERO else (attacker_node.global_position + Vector3(0.0, 1.1, 0.0))
				vfx_script.spawn_tracer(get_tree().current_scene, start_pos, end_pos, Color(0.1, 1.0, 1.0))
			if attacker_node.has_method("request_damage"):
				attacker_node.request_damage.rpc(maxi(35, incoming_damage * 2), away * 14.0, _peer_id, "PARRY REFLECT", false, global_position)
			elif attacker_node.has_method("take_damage"):
				attacker_node.take_damage(maxi(35, incoming_damage * 2), away * 14.0, _peer_id, "PARRY REFLECT")
		else:
			if attacker_node.has_method("apply_parry_stagger"):
				attacker_node.apply_parry_stagger.rpc(away * 15.0)


@rpc("any_peer", "call_local", "reliable")
func apply_parry_stagger(push_vel: Vector3) -> void:
	if not is_multiplayer_authority():
		return
	_stagger_timer = 0.65
	velocity = push_vel
	add_camera_shake(0.32)
	trigger_hitstop(0.05)


func _notify_attacker_hit(attacker_id: int, is_kill: bool) -> void:
	var players_node: Node = get_tree().current_scene.get_node_or_null("Players")
	if players_node == null:
		return
	var attacker_node: Node = players_node.get_node_or_null(str(attacker_id))
	if attacker_node != null and attacker_node.has_method("rpc_hit_confirmed"):
		attacker_node.rpc_hit_confirmed.rpc_id(attacker_id, is_kill)


@rpc("any_peer", "call_local", "reliable")
func rpc_hit_confirmed(is_kill: bool) -> void:
	notify_hit_confirmed(is_kill)


func _die(attacker_id: int, weapon_name: String) -> void:
	is_dead = true
	anim_state = "Death"
	trigger_action_anim("Death")
	_respawn_timer = RESPAWN_DELAY
	_overcharge_timer = 0.0
	_overcharge_mult = 1.0
	overcharge_changed.emit(0.0, _overcharge_max_duration)
	velocity = Vector3.ZERO
	_is_sliding = false
	_is_wall_running = false
	_set_capsule_height(STAND_COL_HEIGHT)
	viewmodel_root.visible = false
	collision_shape.disabled = true

	_spawn_death_vfx_rpc.rpc(global_position + Vector3(0.0, 1.0, 0.0), NetworkManager.get_player_accent(_peer_id))
	_report_death_to_server_rpc.rpc_id(1, attacker_id, _peer_id, weapon_name)


@rpc("any_peer", "call_local", "reliable")
func _spawn_death_vfx_rpc(pos: Vector3, accent: Color) -> void:
	var vfx_script = load("res://scripts/vfx.gd")
	if vfx_script != null:
		vfx_script.spawn_explosion(get_tree().current_scene, pos, accent)


@rpc("any_peer", "call_local", "reliable")
func _report_death_to_server_rpc(killer_id: int, victim_id: int, weapon_name: String) -> void:
	if multiplayer.is_server():
		NetworkManager.record_kill(killer_id, victim_id, weapon_name)


func _respawn_self() -> void:
	var main_node: Node = get_tree().current_scene
	var xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))
	if main_node != null and main_node.has_method("get_random_spawn_transform"):
		xform = main_node.get_random_spawn_transform()

	global_transform = xform
	velocity = Vector3.ZERO
	health = MAX_HEALTH
	is_dead = false
	anim_state = "Idle"
	_dash_charges = float(MAX_DASH_CHARGES)
	_iframe_timer = 0.5
	collision_shape.disabled = false
	if visuals != null and visuals.has_method("reset_after_respawn"):
		visuals.reset_after_respawn()
	_apply_camera_mode_visibility()
	health_changed.emit(health, MAX_HEALTH)
	dash_charges_changed.emit(_dash_charges, MAX_DASH_CHARGES)


@rpc("authority", "call_local", "reliable")
func set_spawn_transform(xform: Transform3D) -> void:
	global_transform = xform
	velocity = Vector3.ZERO
