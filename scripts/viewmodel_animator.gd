extends Node3D
## Procedural + Tween FPS Viewmodel Animation System.
## Handles mouse-look weapon sway, walk bobbing, wall-run/slide tilt, weapon equip drop-and-raise,
## recoil kick + muzzle flash, 3-hit sword slash arcs, and parry guard raise.

const PISTOL_GLB: PackedScene = preload("res://assets/models/blaster.glb")
const RIFLE_GLB: PackedScene = preload("res://assets/models/blaster-repeater.glb")
const ARMOR_TEX: Texture2D = preload("res://assets/textures/cyber_armor.png")

@onready var gun_rig: Node3D = $GunRig
@onready var sword_rig: Node3D = $SwordRig
@onready var muzzle_point: Marker3D = $GunRig/MuzzlePoint
@onready var muzzle_flash: MeshInstance3D = $GunRig/MuzzleFlash

var _weapon_models: Array[Node3D] = []

var _gun_base_pos: Vector3 = Vector3(0.32, -0.25, -0.52)
var _gun_base_rot: Vector3 = Vector3.ZERO
var _sword_base_pos: Vector3 = Vector3(-0.36, -0.34, -0.56)
var _sword_base_rot: Vector3 = Vector3(0.08, 0.14, -0.34)

# Procedural sway / bob / tilt state
var _sway_offset: Vector2 = Vector2.ZERO
var _bob_time: float = 0.0
var _bob_amount: float = 0.0
var _tilt_roll: float = 0.0

# Action animation offsets driven by Tweens
var _gun_action_pos: Vector3 = Vector3.ZERO
var _gun_action_rot: Vector3 = Vector3.ZERO
var _sword_action_pos: Vector3 = Vector3.ZERO
var _sword_action_rot: Vector3 = Vector3.ZERO

var _parry_guard_blend: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _gun_tween: Tween = null
var _sword_tween: Tween = null


func _ready() -> void:
	_build_fps_weapon_models()
	_build_fps_katana()
	if muzzle_flash != null:
		muzzle_flash.visible = false
	set_weapon_visual(0, false)


func _build_fps_weapon_models() -> void:
	if gun_rig == null:
		return
	var holder := gun_rig.get_node_or_null("Models") as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = "Models"
		gun_rig.add_child(holder)

	# 0: Pistol (Kenney blaster.glb, rotated 180° to point along -Z forward)
	var pistol: Node3D = PISTOL_GLB.instantiate() as Node3D
	pistol.name = "FP_Pistol"
	pistol.scale = Vector3(0.24, 0.24, 0.24)
	pistol.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	pistol.position = Vector3(0.0, -0.07, 0.02)
	holder.add_child(pistol)
	_weapon_models.append(pistol)

	# 1: Rifle (Kenney blaster-repeater.glb)
	var rifle: Node3D = RIFLE_GLB.instantiate() as Node3D
	rifle.name = "FP_Rifle"
	rifle.scale = Vector3(0.3, 0.3, 0.3)
	rifle.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	rifle.position = Vector3(0.0, -0.08, -0.04)
	rifle.visible = false
	holder.add_child(rifle)
	_weapon_models.append(rifle)

	# 2: Heavy Cyber Shotgun (widened blaster-repeater + glowing twin thermal barrels)
	var sg := Node3D.new()
	sg.name = "FP_Shotgun"
	sg.visible = false
	var sg_body: Node3D = RIFLE_GLB.instantiate() as Node3D
	sg_body.scale = Vector3(0.4, 0.34, 0.26)
	sg_body.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	sg_body.position = Vector3(0.0, -0.09, 0.0)
	sg.add_child(sg_body)

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color(1.0, 0.28, 0.1)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.026
	cyl.bottom_radius = 0.026
	cyl.height = 0.44
	cyl.radial_segments = 6
	for bx in [-0.042, 0.042]:
		var b := MeshInstance3D.new()
		b.mesh = cyl
		b.material_override = glow_mat
		b.position = Vector3(bx, 0.04, -0.22)
		b.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		sg.add_child(b)
	holder.add_child(sg)
	_weapon_models.append(sg)


func _build_fps_katana() -> void:
	if sword_rig == null:
		return
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_texture = ARMOR_TEX
	dark_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	dark_mat.roughness = 0.4
	dark_mat.metallic = 0.72

	var edge_mat := StandardMaterial3D.new()
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_mat.albedo_color = Color(1.0, 0.35, 0.08)

	var hilt := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.045, 0.24, 0.045)
	hilt.mesh = hbox
	hilt.material_override = dark_mat
	hilt.position = Vector3(0.0, -0.18, 0.0)
	sword_rig.add_child(hilt)

	var guard := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(0.14, 0.032, 0.09)
	guard.mesh = gbox
	guard.material_override = dark_mat
	guard.position = Vector3(0.0, -0.05, 0.0)
	sword_rig.add_child(guard)

	var spine := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.026, 0.74, 0.048)
	spine.mesh = sbox
	spine.material_override = dark_mat
	spine.position = Vector3(0.0, 0.33, 0.015)
	sword_rig.add_child(spine)

	var edge := MeshInstance3D.new()
	var ebox := BoxMesh.new()
	ebox.size = Vector3(0.014, 0.78, 0.042)
	edge.mesh = ebox
	edge.material_override = edge_mat
	edge.position = Vector3(0.0, 0.35, -0.022)
	sword_rig.add_child(edge)


func add_look_sway(mouse_rel: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - mouse_rel.x * 0.0014, -0.055, 0.055)
	_sway_offset.y = clampf(_sway_offset.y + mouse_rel.y * 0.0014, -0.045, 0.045)


func update_procedural(delta: float, horiz_speed: float, on_floor: bool, is_sliding: bool, wall_side: int, is_parrying: bool, is_blocking: bool) -> void:
	# Smooth mouse sway recovery
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))

	# Walk bobbing
	var target_bob: float = 0.0
	if on_floor and not is_sliding and horiz_speed > 1.5:
		target_bob = clampf(horiz_speed / 12.0, 0.0, 1.2)
		_bob_time += delta * clampf(horiz_speed * 0.95, 7.0, 14.0)
	_bob_amount = lerpf(_bob_amount, target_bob, clampf(delta * 10.0, 0.0, 1.0))

	var bob_pos := Vector3(
		cos(_bob_time * 0.5) * 0.018 * _bob_amount,
		absf(sin(_bob_time)) * 0.022 * _bob_amount,
		0.0
	)

	# Movement tilt (wall-run & slide)
	var target_roll: float = 0.0
	if wall_side != 0:
		target_roll = deg_to_rad(14.0 * float(wall_side))
	elif is_sliding:
		target_roll = deg_to_rad(-10.0)
	_tilt_roll = lerpf(_tilt_roll, target_roll, clampf(delta * 11.0, 0.0, 1.0))

	# Parry guard blend
	var target_guard: float = 1.0 if (is_parrying or is_blocking) else 0.0
	_parry_guard_blend = lerpf(_parry_guard_blend, target_guard, clampf(delta * 18.0, 0.0, 1.0))

	var guard_pos := Vector3(0.32, 0.16, 0.04) * _parry_guard_blend
	var guard_rot := Vector3(0.15, 0.25, -1.18) * _parry_guard_blend

	# Muzzle flash fade
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		if _muzzle_flash_timer <= 0.0 and muzzle_flash != null:
			muzzle_flash.visible = false

	# Apply combined transforms to GunRig & SwordRig
	if gun_rig != null:
		var sway_vec := Vector3(_sway_offset.x, _sway_offset.y, 0.0)
		gun_rig.position = _gun_base_pos + sway_vec + bob_pos + _gun_action_pos
		gun_rig.rotation = _gun_base_rot + _gun_action_rot + Vector3(_sway_offset.y * 1.4, _sway_offset.x * 1.8, _tilt_roll)

	if sword_rig != null:
		var sway_vec := Vector3(_sway_offset.x * 0.85, _sway_offset.y * 0.85, 0.0)
		sword_rig.position = _sword_base_pos + sway_vec - bob_pos * 0.65 + guard_pos + _sword_action_pos
		sword_rig.rotation = _sword_base_rot + guard_rot + _sword_action_rot + Vector3(0.0, 0.0, _tilt_roll * 0.8)


func set_weapon_visual(idx: int, animate_swap: bool = true) -> void:
	for i in range(_weapon_models.size()):
		_weapon_models[i].visible = (i == idx)
	if animate_swap:
		play_equip()


func play_equip() -> void:
	if _gun_tween != null and _gun_tween.is_valid():
		_gun_tween.kill()
	_gun_action_pos = Vector3(0.0, -0.32, 0.12)
	_gun_action_rot = Vector3(-0.55, 0.18, 0.2)
	_gun_tween = create_tween()
	_gun_tween.set_parallel(true)
	_gun_tween.tween_property(self, "_gun_action_pos", Vector3.ZERO, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_gun_tween.tween_property(self, "_gun_action_rot", Vector3.ZERO, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func play_shoot(is_heavy: bool = false) -> void:
	if _gun_tween != null and _gun_tween.is_valid():
		_gun_tween.kill()
	var kick_z: float = 0.17 if is_heavy else 0.08
	var kick_rot: float = 0.34 if is_heavy else 0.13
	var recover_dur: float = 0.24 if is_heavy else 0.12

	_gun_action_pos = Vector3(0.0, 0.03 if is_heavy else 0.015, kick_z)
	_gun_action_rot = Vector3(kick_rot, 0.0, randf_range(-0.06, 0.06))
	_gun_tween = create_tween()
	_gun_tween.set_parallel(true)
	_gun_tween.tween_property(self, "_gun_action_pos", Vector3.ZERO, recover_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_gun_tween.tween_property(self, "_gun_action_rot", Vector3.ZERO, recover_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

	if muzzle_flash != null:
		muzzle_flash.visible = true
		muzzle_flash.rotation.z = randf() * TAU
		var s: float = 1.45 if is_heavy else 0.85
		muzzle_flash.scale = Vector3(s, s, s)
		_muzzle_flash_timer = 0.045


func play_melee_slash(step_idx: int) -> void:
	if _sword_tween != null and _sword_tween.is_valid():
		_sword_tween.kill()
	_sword_tween = create_tween()

	match step_idx:
		0:
			# Left-to-right diagonal slash
			_sword_action_pos = Vector3(-0.14, 0.22, -0.08)
			_sword_action_rot = Vector3(-0.2, 0.65, 0.55)
			_sword_tween.set_parallel(true)
			_sword_tween.tween_property(self, "_sword_action_pos", Vector3(0.72, -0.02, -0.26), 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			_sword_tween.tween_property(self, "_sword_action_rot", Vector3(-0.85, -1.35, -1.15), 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			_sword_tween.chain().set_parallel(true)
			_sword_tween.tween_property(self, "_sword_action_pos", Vector3.ZERO, 0.16).set_ease(Tween.EASE_OUT)
			_sword_tween.tween_property(self, "_sword_action_rot", Vector3.ZERO, 0.16).set_ease(Tween.EASE_OUT)
		1:
			# Right-to-left reverse slash
			_sword_action_pos = Vector3(0.74, 0.14, -0.14)
			_sword_action_rot = Vector3(-0.55, -1.3, -1.1)
			_sword_tween.set_parallel(true)
			_sword_tween.tween_property(self, "_sword_action_pos", Vector3(-0.12, 0.18, -0.28), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			_sword_tween.tween_property(self, "_sword_action_rot", Vector3(-0.95, 1.15, 0.95), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			_sword_tween.chain().set_parallel(true)
			_sword_tween.tween_property(self, "_sword_action_pos", Vector3.ZERO, 0.17).set_ease(Tween.EASE_OUT)
			_sword_tween.tween_property(self, "_sword_action_rot", Vector3.ZERO, 0.17).set_ease(Tween.EASE_OUT)
		_:
			# Heavy overhead cleave
			_sword_action_pos = Vector3(0.36, 0.48, 0.08)
			_sword_action_rot = Vector3(0.75, -0.1, 0.34)
			_sword_tween.set_parallel(true)
			_sword_tween.tween_property(self, "_sword_action_pos", Vector3(0.36, -0.22, -0.44), 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
			_sword_tween.tween_property(self, "_sword_action_rot", Vector3(-1.85, -0.15, 0.34), 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
			_sword_tween.chain().set_parallel(true)
			_sword_tween.tween_property(self, "_sword_action_pos", Vector3.ZERO, 0.24).set_ease(Tween.EASE_OUT)
			_sword_tween.tween_property(self, "_sword_action_rot", Vector3.ZERO, 0.24).set_ease(Tween.EASE_OUT)


func play_parry_deflect() -> void:
	if _sword_tween != null and _sword_tween.is_valid():
		_sword_tween.kill()
	_sword_action_pos = Vector3(0.08, 0.08, -0.26)
	_sword_action_rot = Vector3(-0.35, -0.45, -0.4)
	_sword_tween = create_tween()
	_sword_tween.set_parallel(true)
	_sword_tween.tween_property(self, "_sword_action_pos", Vector3.ZERO, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_sword_tween.tween_property(self, "_sword_action_rot", Vector3.ZERO, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
