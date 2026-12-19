extends Node
## Modular 3-weapon hitscan controller: Pistol (1), Rifle (2), Shotgun (3).
## Drives FPS viewmodel swap/recoil animations, TPS Shoot animation sync, and glowing tracers via @rpc.

const VFX = preload("res://scripts/vfx.gd")

const WEAPONS: Array[Dictionary] = [
	{
		"name": "PISTOL",
		"damage": 28,
		"pellets": 1,
		"spread": 0.004,
		"cooldown": 0.22,
		"auto": false,
		"recoil_pitch": 0.028,
		"recoil_spread": 0.9,
		"shake": 0.06,
		"knockback": 4.5,
		"self_kick": 0.0,
		"tracer_color": Color(0.1, 0.95, 1.0),
		"tracer_width": 0.045,
	},
	{
		"name": "RIFLE",
		"damage": 14,
		"pellets": 1,
		"spread": 0.018,
		"cooldown": 0.095,
		"auto": true,
		"recoil_pitch": 0.018,
		"recoil_spread": 0.65,
		"shake": 0.045,
		"knockback": 3.0,
		"self_kick": 0.0,
		"tracer_color": Color(1.0, 0.65, 0.1),
		"tracer_width": 0.04,
	},
	{
		"name": "SHOTGUN",
		"damage": 12,
		"pellets": 8,
		"spread": 0.075,
		"cooldown": 0.68,
		"auto": false,
		"recoil_pitch": 0.085,
		"recoil_spread": 2.4,
		"shake": 0.24,
		"knockback": 15.0,
		"self_kick": 5.5,
		"tracer_color": Color(1.0, 0.24, 0.12),
		"tracer_width": 0.055,
	},
]

var _player: CharacterBody3D = null
var _viewmodel: Node3D = null
var _muzzle_point: Marker3D = null

var current_weapon_idx: int = 0
var _cooldown_timer: float = 0.0


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	if _player == null:
		return
	_viewmodel = _player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D/ViewmodelRoot") as Node3D
	_muzzle_point = _player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D/ViewmodelRoot/GunRig/MuzzlePoint") as Marker3D
	select_weapon(0, false)


func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)


func select_weapon(idx: int, animate: bool = true) -> void:
	current_weapon_idx = clampi(idx, 0, WEAPONS.size() - 1)
	if _player != null:
		_player.active_weapon_idx = current_weapon_idx
		_player.weapon_changed.emit(current_weapon_idx, str(WEAPONS[current_weapon_idx]["name"]))
	if _viewmodel != null and _viewmodel.has_method("set_weapon_visual"):
		_viewmodel.set_weapon_visual(current_weapon_idx, animate)


func handle_fire_input(pressed: bool, just_pressed: bool) -> void:
	if _player == null or _player.is_dead or _cooldown_timer > 0.0:
		return
	var spec: Dictionary = WEAPONS[current_weapon_idx]
	var should_fire: bool = pressed if bool(spec["auto"]) else just_pressed
	if not should_fire:
		return
	_fire_weapon(spec)


func _fire_weapon(spec: Dictionary) -> void:
	var rate_mult: float = _player.get_fire_rate_multiplier() if _player.has_method("get_fire_rate_multiplier") else 1.0
	_cooldown_timer = float(spec["cooldown"]) / maxf(0.1, rate_mult)

	var aim_hit: Dictionary = _player.get_aim_target_point(180.0)
	var aim_point: Vector3 = aim_hit["position"]
	var cam_origin: Vector3 = _player.get_aim_ray_origin()
	var muzzle_origin: Vector3 = _get_visual_muzzle_pos()
	var base_dir: Vector3 = (aim_point - cam_origin).normalized()

	var space_state: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var pellets: int = int(spec["pellets"])
	var spread: float = float(spec["spread"])
	var dmg: int = int(spec["damage"])
	var kb_force: float = float(spec["knockback"])
	var weapon_name: String = str(spec["name"])
	var tracer_color: Color = spec["tracer_color"]
	var tracer_width: float = float(spec["tracer_width"])

	var target_damage: Dictionary = {}
	var target_kb: Dictionary = {}
	var tracer_starts: Array[Vector3] = []
	var tracer_ends: Array[Vector3] = []
	var impact_points: Array[Vector3] = []
	var impact_normals: Array[Vector3] = []

	for i in range(pellets):
		var dir: Vector3 = _apply_spread(base_dir, spread)
		var end_pos: Vector3 = cam_origin + dir * 160.0
		var query := PhysicsRayQueryParameters3D.create(cam_origin, end_pos)
		query.exclude = [_player.get_rid()]
		query.collision_mask = 7
		var hit: Dictionary = space_state.intersect_ray(query)

		var hit_pos: Vector3 = end_pos
		if not hit.is_empty():
			hit_pos = hit["position"]
			impact_points.append(hit_pos)
			impact_normals.append(hit["normal"])
			var collider: Object = hit["collider"]
			if collider != null and (collider.has_method("request_damage") or collider.has_method("take_damage")):
				target_damage[collider] = int(target_damage.get(collider, 0)) + dmg
				target_kb[collider] = target_kb.get(collider, Vector3.ZERO) + dir * (kb_force / float(pellets))

		tracer_starts.append(muzzle_origin)
		tracer_ends.append(hit_pos)

	var attacker_id: int = _player.get_peer_id()
	for target in target_damage.keys():
		var total_dmg: int = int(target_damage[target])
		var total_kb: Vector3 = target_kb[target]
		if target.has_method("request_damage"):
			target.request_damage.rpc(total_dmg, total_kb, attacker_id, weapon_name, true, muzzle_origin)
		elif target.has_method("take_damage"):
			target.take_damage(total_dmg, total_kb, attacker_id, weapon_name, true, muzzle_origin)

	_rpc_spawn_shot_vfx.rpc(tracer_starts, tracer_ends, impact_points, impact_normals, tracer_color, tracer_width)

	# Trigger FPS viewmodel recoil + TPS Shoot animation
	_player.add_recoil(float(spec["recoil_pitch"]), float(spec["recoil_spread"]))
	_player.add_camera_shake(float(spec["shake"]))
	if _viewmodel != null and _viewmodel.has_method("play_shoot"):
		_viewmodel.play_shoot(pellets > 1)
	if _player.has_method("trigger_action_anim"):
		_player.trigger_action_anim("Shoot")

	var self_kick: float = float(spec["self_kick"])
	if self_kick > 0.0 and not _player.is_on_floor():
		_player.velocity -= base_dir * self_kick


func _get_visual_muzzle_pos() -> Vector3:
	if _player.is_fps_mode and _muzzle_point != null:
		return _muzzle_point.global_position
	return _player.global_position + Vector3(0.0, 1.28, 0.0) + _player.global_transform.basis.x * 0.42 - _player.global_transform.basis.z * 0.65


func _apply_spread(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0001:
		return dir
	var offset := Vector3(
		randf_range(-spread, spread),
		randf_range(-spread, spread),
		randf_range(-spread, spread)
	)
	return (dir + offset).normalized()


@rpc("any_peer", "call_local", "unreliable")
func _rpc_spawn_shot_vfx(starts: Array, ends: Array, impact_pts: Array, impact_norms: Array, color: Color, width: float) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	for i in range(mini(starts.size(), ends.size())):
		VFX.spawn_tracer(scene_root, starts[i], ends[i], color, width, 0.085)
	var spark_count: int = 3 if impact_pts.size() > 2 else 6
	for j in range(mini(impact_pts.size(), impact_norms.size())):
		VFX.spawn_impact_sparks(scene_root, impact_pts[j], impact_norms[j], color, spark_count)
