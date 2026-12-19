extends Node
## 3-Hit Melee Combo controller (Melee_1 -> Melee_2 -> Melee_3 Heavy Finisher).
## Drives FPS katana slash tweens, synced TPS Melee_1/2/3 clips, glowing slash arcs, and dash/shoot cancel.

const VFX = preload("res://scripts/vfx.gd")

const COMBO_STEPS: Array[Dictionary] = [
	{
		"name": "SLASH 1",
		"anim": "Melee_1",
		"damage": 22,
		"cooldown": 0.24,
		"knockback": 5.5,
		"up_boost": 2.2,
		"lunge": 6.5,
		"shake": 0.09,
		"hitstop": 0.0,
		"color": Color(0.15, 0.95, 1.0, 0.9),
	},
	{
		"name": "SLASH 2",
		"anim": "Melee_2",
		"damage": 28,
		"cooldown": 0.26,
		"knockback": 8.0,
		"up_boost": 3.0,
		"lunge": 7.5,
		"shake": 0.13,
		"hitstop": 0.0,
		"color": Color(1.0, 0.55, 0.1, 0.92),
	},
	{
		"name": "HEAVY FINISHER",
		"anim": "Melee_3",
		"damage": 48,
		"cooldown": 0.48,
		"knockback": 20.0,
		"up_boost": 7.5,
		"lunge": 10.5,
		"shake": 0.28,
		"hitstop": 0.04,
		"color": Color(1.0, 0.16, 0.12, 0.95),
	},
]

const COMBO_RESET_TIME: float = 0.85

var _player: CharacterBody3D = null
var _hitbox: Area3D = null
var _viewmodel: Node3D = null

var _combo_step: int = 0
var _recovery_timer: float = 0.0
var _combo_reset_timer: float = 0.0
var _can_cancel_after_hit: bool = false


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	if _player == null:
		return
	_hitbox = _player.get_node_or_null("MeleeHitbox") as Area3D
	_viewmodel = _player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D/ViewmodelRoot") as Node3D


func _process(delta: float) -> void:
	if _recovery_timer > 0.0:
		_recovery_timer = maxf(0.0, _recovery_timer - delta)
		if _recovery_timer <= 0.0:
			_can_cancel_after_hit = false

	if _combo_reset_timer > 0.0:
		_combo_reset_timer = maxf(0.0, _combo_reset_timer - delta)
		if _combo_reset_timer <= 0.0:
			_combo_step = 0


func try_melee() -> void:
	if _player == null or _player.is_dead or _recovery_timer > 0.0:
		return

	var step_idx: int = _combo_step
	var spec: Dictionary = COMBO_STEPS[step_idx]
	_recovery_timer = float(spec["cooldown"])
	_combo_reset_timer = COMBO_RESET_TIME
	_combo_step = (step_idx + 1) % COMBO_STEPS.size()
	_can_cancel_after_hit = false

	var forward: Vector3 = -_player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.001:
		forward = forward.normalized()
		var lunge: float = float(spec["lunge"])
		_player.velocity.x = lerpf(_player.velocity.x, forward.x * lunge, 0.55)
		_player.velocity.z = lerpf(_player.velocity.z, forward.z * lunge, 0.55)

	# Trigger FPS viewmodel slash & synced TPS character animation
	if _viewmodel != null and _viewmodel.has_method("play_melee_slash"):
		_viewmodel.play_melee_slash(step_idx)
	if _player.has_method("trigger_action_anim"):
		_player.trigger_action_anim(str(spec["anim"]))

	var slash_origin: Vector3 = _player.global_position + Vector3(0.0, 1.22, 0.0)
	_rpc_spawn_slash_vfx.rpc(slash_origin, _player.global_transform.basis, step_idx, spec["color"])
	_player.add_camera_shake(float(spec["shake"]))

	var landed_hit: bool = _evaluate_hitbox(spec, forward)
	if landed_hit:
		_can_cancel_after_hit = true
		var hs: float = float(spec["hitstop"])
		if hs > 0.0:
			_player.trigger_hitstop(hs)


func _evaluate_hitbox(spec: Dictionary, forward: Vector3) -> bool:
	if _hitbox == null:
		return false
	var bodies: Array[Node3D] = _hitbox.get_overlapping_bodies()
	var hit_any: bool = false
	var attacker_id: int = _player.get_peer_id()
	var dmg: int = int(spec["damage"])
	var kb_vec: Vector3 = forward * float(spec["knockback"]) + Vector3(0.0, float(spec["up_boost"]), 0.0)
	var atk_name: String = str(spec["name"])

	for body in bodies:
		if body == _player:
			continue
		if body.has_method("request_damage"):
			body.request_damage.rpc(dmg, kb_vec, attacker_id, atk_name, false, _player.global_position)
			hit_any = true
		elif body.has_method("take_damage"):
			body.take_damage(dmg, kb_vec, attacker_id, atk_name, false, _player.global_position)
			hit_any = true
		if hit_any:
			_rpc_spawn_hit_sparks.rpc(body.global_position + Vector3(0.0, 1.1, 0.0), -forward, spec["color"])

	return hit_any


func cancel_recovery() -> void:
	_recovery_timer = 0.0
	_can_cancel_after_hit = false


func try_shoot_cancel() -> void:
	if _can_cancel_after_hit:
		_recovery_timer = 0.0
		_can_cancel_after_hit = false


@rpc("any_peer", "call_local", "reliable")
func _rpc_spawn_slash_vfx(origin: Vector3, basis_dir: Basis, step_idx: int, color: Color) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		VFX.spawn_slash_arc(scene_root, origin, basis_dir, step_idx, color)


@rpc("any_peer", "call_local", "unreliable")
func _rpc_spawn_hit_sparks(pos: Vector3, normal: Vector3, color: Color) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		VFX.spawn_impact_sparks(scene_root, pos, normal, color, 8)
