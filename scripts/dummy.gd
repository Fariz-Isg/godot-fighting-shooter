extends CharacterBody3D
## Solo Practice Combat Droid using the imported 3D character model.
## Reacts to knockback, flashes on hit, explodes & respawns after 2s, and fires parriable plasma orbs.

const VFX = preload("res://scripts/vfx.gd")

const MAX_HEALTH: int = 100
const GRAVITY: float = 25.0
const RESPAWN_DELAY: float = 2.0
const ATTACK_INTERVAL: float = 3.6
const TELEGRAPH_TIME: float = 0.55
const ORB_SPEED: float = 15.5
const ORB_DAMAGE: int = 24

@onready var visual_model: Node3D = $VisualModel
@onready var core_mesh: MeshInstance3D = $CoreMesh
@onready var hp_bar_mesh: MeshInstance3D = $HPBarPivot/HPBarFill
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var health: int = MAX_HEALTH
var is_dead: bool = false
var _spawn_pos: Vector3 = Vector3(0.0, 0.2, -7.8)
var _respawn_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _attack_timer: float = 2.4
var _telegraph_timer: float = 0.0
var _stagger_timer: float = 0.0

var _mesh_instances: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D = null
var _core_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("dummies")
	_spawn_pos = global_position

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.22, 0.12, 1.0)

	_core_mat = StandardMaterial3D.new()
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_core_mat.albedo_color = Color(1.0, 0.5, 0.08, 1.0)
	core_mesh.material_override = _core_mat

	_collect_meshes(visual_model)
	var ap: AnimationPlayer = _find_anim_player(visual_model)
	if ap != null and ap.has_animation("idle"):
		var a: Animation = ap.get_animation("idle")
		a.loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	_update_hp_bar()


func _collect_meshes(n: Node) -> void:
	if n == null:
		return
	if n is MeshInstance3D:
		_mesh_instances.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c)


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n == null:
		return null
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null


func _set_hit_flash(active: bool) -> void:
	for m in _mesh_instances:
		m.material_override = _flash_mat if active else null


func _physics_process(delta: float) -> void:
	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_set_hit_flash(false)

	_stagger_timer = maxf(0.0, _stagger_timer - delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
	move_and_slide()

	if global_position.y < -25.0:
		_die(1, "RING OUT")
		return

	var target: Node3D = _find_player_target()
	if target != null and _stagger_timer <= 0.0:
		var look_pos: Vector3 = Vector3(target.global_position.x, global_position.y, target.global_position.z)
		if look_pos.distance_squared_to(global_position) > 0.1:
			look_at(look_pos, Vector3.UP)

		if _telegraph_timer > 0.0:
			_telegraph_timer -= delta
			_core_mat.albedo_color = Color(1.0, 0.92, 0.2) if int(_telegraph_timer * 24.0) % 2 == 0 else Color(1.0, 0.15, 0.1)
			if _telegraph_timer <= 0.0:
				_core_mat.albedo_color = Color(1.0, 0.5, 0.08)
				_fire_parriable_orb(target)
		else:
			_attack_timer -= delta
			if _attack_timer <= 0.0 and global_position.distance_to(target.global_position) < 26.0:
				_telegraph_timer = TELEGRAPH_TIME
				_attack_timer = ATTACK_INTERVAL


func _find_player_target() -> Node3D:
	for p in get_tree().get_nodes_in_group("players"):
		if p is Node3D and not bool(p.get("is_dead")):
			return p as Node3D
	return null


func _fire_parriable_orb(target: Node3D) -> void:
	var start_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var aim_pos: Vector3 = target.global_position + Vector3(0.0, 1.15, 0.0)
	var dir: Vector3 = (aim_pos - start_pos).normalized()

	var orb := Area3D.new()
	orb.collision_layer = 0
	orb.collision_mask = 3
	var shape_node := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = 0.42
	shape_node.shape = sphere_shape
	orb.add_child(shape_node)

	var mesh_node := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.28
	sphere_mesh.height = 0.56
	sphere_mesh.radial_segments = 8
	sphere_mesh.rings = 4
	mesh_node.mesh = sphere_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.15, 1.0)
	mesh_node.material_override = mat
	orb.add_child(mesh_node)

	var script := GDScript.new()
	script.source_code = """extends Area3D
var vel: Vector3 = Vector3.ZERO
var dmg: int = 24
var shooter_pos: Vector3 = Vector3.ZERO
var life: float = 3.0
func _ready() -> void:
	body_entered.connect(_on_body_entered)
func _physics_process(delta: float) -> void:
	global_position += vel * delta
	life -= delta
	if life <= 0.0:
		queue_free()
func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("dummies"):
		return
	if body.has_method("take_damage"):
		body.take_damage(dmg, vel.normalized() * 8.0, -1, "DUMMY ORB", true, shooter_pos)
	queue_free()
"""
	script.reload()
	orb.set_script(script)
	orb.set("vel", dir * ORB_SPEED)
	orb.set("dmg", ORB_DAMAGE)
	orb.set("shooter_pos", start_pos)
	get_tree().current_scene.add_child(orb)
	orb.global_position = start_pos


@rpc("any_peer", "call_local", "reliable")
func request_damage(amount: int, knockback: Vector3, attacker_id: int, weapon_name: String = "WEAPON", _is_projectile: bool = false, _attack_origin: Vector3 = Vector3.ZERO) -> void:
	take_damage(amount, knockback, attacker_id, weapon_name)


func take_damage(amount: int, knockback: Vector3, attacker_id: int, weapon_name: String = "WEAPON", _is_projectile: bool = false, _attack_origin: Vector3 = Vector3.ZERO) -> void:
	if is_dead:
		return
	health = maxi(0, health - amount)
	velocity += knockback
	_hit_flash_timer = 0.12
	_set_hit_flash(true)
	_update_hp_bar()

	var killed: bool = health <= 0
	var players_node: Node = get_tree().current_scene.get_node_or_null("Players")
	if players_node != null and attacker_id > 0:
		var attacker: Node = players_node.get_node_or_null(str(attacker_id))
		if attacker != null and attacker.has_method("notify_hit_confirmed"):
			attacker.notify_hit_confirmed(killed)

	if killed:
		_die(attacker_id, weapon_name)


@rpc("any_peer", "call_local", "reliable")
func apply_parry_stagger(push_vel: Vector3) -> void:
	_stagger_timer = 1.0
	velocity = push_vel
	_hit_flash_timer = 0.25
	_set_hit_flash(true)


func _die(attacker_id: int, weapon_name: String) -> void:
	is_dead = true
	_respawn_timer = RESPAWN_DELAY
	visible = false
	collision_shape.disabled = true
	VFX.spawn_explosion(get_tree().current_scene, global_position + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.35, 0.1))
	NetworkManager.record_kill(attacker_id, -1, weapon_name)


func _respawn() -> void:
	is_dead = false
	health = MAX_HEALTH
	velocity = Vector3.ZERO
	global_position = _spawn_pos
	visible = true
	collision_shape.disabled = false
	_attack_timer = 2.4
	_telegraph_timer = 0.0
	_core_mat.albedo_color = Color(1.0, 0.5, 0.08)
	_set_hit_flash(false)
	_update_hp_bar()


func _update_hp_bar() -> void:
	if hp_bar_mesh == null:
		return
	var ratio: float = clampf(float(health) / float(MAX_HEALTH), 0.001, 1.0)
	hp_bar_mesh.scale.x = ratio
