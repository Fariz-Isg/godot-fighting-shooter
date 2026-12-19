extends StaticBody3D
## Server-authoritative Explosive Energy Barrel (30 HP -> 6m AoE 50 DMG + heavy knockback, 20s respawn).

const VFX = preload("res://scripts/vfx.gd")
const SFX = preload("res://scripts/sfx.gd")

@export var max_hp: int = 30
@export var explosion_radius: float = 6.0
@export var explosion_damage: int = 50
@export var explosion_knockback: float = 20.0
@export var respawn_time: float = 20.0

@onready var barrel_visual: Node3D = $BarrelVisual
@onready var body_mesh: MeshInstance3D = $BarrelVisual/BodyMesh
@onready var cooldown_ring: MeshInstance3D = $CooldownRing
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var _hp: int = 30
var _alive: bool = true
var _respawn_timer: float = 0.0
var _flash_timer: float = 0.0
var _base_mat: Material = null
var _flash_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("explosive_barrels")
	_hp = max_hp
	if body_mesh != null:
		_base_mat = body_mesh.get_surface_override_material(0)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.92, 0.45, 1.0)
	_apply_visual_state(true)


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and body_mesh != null:
			body_mesh.set_surface_override_material(0, _base_mat)

	if not _alive:
		if cooldown_ring != null:
			cooldown_ring.rotation.y += delta * 1.4
		if _is_authority_host():
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_rpc_respawn.rpc()


func _is_authority_host() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()


@rpc("any_peer", "call_local", "reliable")
func request_damage(amount: int, _knockback: Vector3, attacker_id: int, _weapon_name: String = "WEAPON", _is_projectile: bool = false, _attack_origin: Vector3 = Vector3.ZERO) -> void:
	if _is_authority_host():
		_server_apply_damage(amount, attacker_id)
	else:
		_rpc_forward_damage.rpc_id(1, amount, attacker_id)


func take_damage(amount: int, _knockback: Vector3, attacker_id: int, _weapon_name: String = "WEAPON", _is_projectile: bool = false, _attack_origin: Vector3 = Vector3.ZERO) -> void:
	if _is_authority_host():
		_server_apply_damage(amount, attacker_id)
	else:
		_rpc_forward_damage.rpc_id(1, amount, attacker_id)


@rpc("any_peer", "reliable")
func _rpc_forward_damage(amount: int, attacker_id: int) -> void:
	if _is_authority_host():
		_server_apply_damage(amount, attacker_id)


func _server_apply_damage(amount: int, attacker_id: int) -> void:
	if not _alive:
		return
	_hp = maxi(0, _hp - amount)
	if _hp <= 0:
		_alive = false
		_respawn_timer = respawn_time
		_rpc_detonate.rpc()
		_deal_aoe_damage(attacker_id)
	else:
		_rpc_hit_flash.rpc()


func _deal_aoe_damage(attacker_id: int) -> void:
	var origin: Vector3 = global_position + Vector3(0.0, 0.7, 0.0)

	# Damage nearby players & practice dummies
	var targets: Array = []
	targets.append_array(get_tree().get_nodes_in_group("players"))
	targets.append_array(get_tree().get_nodes_in_group("dummies"))

	for t in targets:
		if not (t is Node3D):
			continue
		var target_pos: Vector3 = t.global_position + Vector3(0.0, 0.9, 0.0)
		var dist: float = origin.distance_to(target_pos)
		if dist > explosion_radius:
			continue
		var falloff: float = clampf(1.15 - (dist / explosion_radius) * 0.55, 0.45, 1.0)
		var dmg: int = int(round(float(explosion_damage) * falloff))
		var dir: Vector3 = (target_pos - origin)
		dir.y = maxf(dir.y, 0.45)
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
		var kb: Vector3 = dir * explosion_knockback * falloff
		if t.has_method("request_damage"):
			t.request_damage.rpc(dmg, kb, attacker_id, "BARREL BLAST", false, origin)
		elif t.has_method("take_damage"):
			t.take_damage(dmg, kb, attacker_id, "BARREL BLAST", false, origin)

	# Chain-detonate nearby explosive barrels!
	for b in get_tree().get_nodes_in_group("explosive_barrels"):
		if b == self or not (b is Node3D):
			continue
		if origin.distance_to(b.global_position) <= explosion_radius:
			if b.has_method("_server_apply_damage"):
				b.call_deferred("_server_apply_damage", 40, attacker_id)


@rpc("authority", "call_local", "unreliable")
func _rpc_hit_flash() -> void:
	_flash_timer = 0.09
	if body_mesh != null:
		body_mesh.set_surface_override_material(0, _flash_mat)


@rpc("authority", "call_local", "reliable")
func _rpc_detonate() -> void:
	_alive = false
	_respawn_timer = respawn_time
	_apply_visual_state(false)
	var blast_pos: Vector3 = global_position + Vector3(0.0, 0.85, 0.0)
	var scene_root: Node = get_tree().current_scene
	VFX.spawn_explosion(scene_root, blast_pos, Color(1.0, 0.25, 0.08))
	VFX.spawn_parry_ring(scene_root, blast_pos)
	SFX.play(scene_root, "explosion", blast_pos, true, -1.0)


@rpc("authority", "call_local", "reliable")
func _rpc_respawn() -> void:
	_alive = true
	_hp = max_hp
	_apply_visual_state(true)
	if body_mesh != null:
		body_mesh.set_surface_override_material(0, _base_mat)


func _apply_visual_state(is_alive: bool) -> void:
	if barrel_visual != null:
		barrel_visual.visible = is_alive
	if cooldown_ring != null:
		cooldown_ring.visible = not is_alive
	if collision_shape != null:
		collision_shape.set_deferred("disabled", not is_alive)
