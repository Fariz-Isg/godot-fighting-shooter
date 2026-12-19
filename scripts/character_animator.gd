extends Node3D
## Drives TPS character.glb animations, builds missing combat clips into its AnimationPlayer,
## attaches Pistol/Rifle/Shotgun/Sword models to the character's right arm, and syncs playback.

const PISTOL_GLB: PackedScene = preload("res://assets/models/blaster.glb")
const RIFLE_GLB: PackedScene = preload("res://assets/models/blaster-repeater.glb")
const ARMOR_TEX: Texture2D = preload("res://assets/textures/cyber_armor.png")

@onready var model_instance: Node3D = $CharacterModel

var anim_player: AnimationPlayer = null
var _root_node: Node3D = null
var _torso_node: Node3D = null
var _arm_right: Node3D = null
var _arm_left: Node3D = null
var _leg_left: Node3D = null
var _leg_right: Node3D = null

var _tps_weapons_root: Node3D = null
var _tps_pistol: Node3D = null
var _tps_rifle: Node3D = null
var _tps_shotgun: Node3D = null
var _tps_sword: Node3D = null

var _current_locomotion: String = "Idle"
var _action_override_timer: float = 0.0
var _last_weapon_idx: int = 0
var _showing_sword_timer: float = 0.0

var _base_pos: Dictionary = {}
var _base_rot: Dictionary = {}


func _ready() -> void:
	if model_instance == null:
		return

	anim_player = _find_animation_player(model_instance)
	_root_node = _find_node_by_name(model_instance, "root") as Node3D
	_torso_node = _find_node_by_name(model_instance, "torso") as Node3D
	_arm_right = _find_node_by_name(model_instance, "arm-right") as Node3D
	_arm_left = _find_node_by_name(model_instance, "arm-left") as Node3D
	_leg_left = _find_node_by_name(model_instance, "leg-left") as Node3D
	_leg_right = _find_node_by_name(model_instance, "leg-right") as Node3D

	for n in [_root_node, _torso_node, _arm_right, _arm_left, _leg_left, _leg_right]:
		if n != null:
			_base_pos[n.name] = n.position
			_base_rot[n.name] = n.rotation

	_attach_cyber_wings_and_visor()
	_attach_tps_weapons()
	_build_animation_library()
	play_locomotion("Idle")


func _process(delta: float) -> void:
	if _action_override_timer > 0.0:
		_action_override_timer = maxf(0.0, _action_override_timer - delta)
		if _action_override_timer <= 0.0:
			play_locomotion(_current_locomotion, true)

	if _showing_sword_timer > 0.0:
		_showing_sword_timer = maxf(0.0, _showing_sword_timer - delta)
		if _showing_sword_timer <= 0.0:
			set_active_weapon(_last_weapon_idx)


func apply_accent(accent: Color) -> void:
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = accent

	if _torso_node != null:
		var visor := _torso_node.get_node_or_null("CyberVisor") as MeshInstance3D
		if visor != null:
			visor.material_override = glow_mat
		var wing_l := _torso_node.get_node_or_null("CyberWingL") as MeshInstance3D
		var wing_r := _torso_node.get_node_or_null("CyberWingR") as MeshInstance3D
		if wing_l != null:
			wing_l.material_override = glow_mat
		if wing_r != null:
			wing_r.material_override = glow_mat


func _attach_cyber_wings_and_visor() -> void:
	if _torso_node == null:
		return

	# Sleek glowing Ultrakill-style visor strip on the front (+Z of character.glb)
	var visor := MeshInstance3D.new()
	visor.name = "CyberVisor"
	var vbox := BoxMesh.new()
	vbox.size = Vector3(0.42, 0.11, 0.08)
	visor.mesh = vbox
	visor.position = Vector3(0.0, 0.42, 0.31)
	_torso_node.add_child(visor)

	# Angled back energy wings (-Z of character.glb)
	var wbox := BoxMesh.new()
	wbox.size = Vector3(0.06, 0.46, 0.16)

	var wl := MeshInstance3D.new()
	wl.name = "CyberWingL"
	wl.mesh = wbox
	wl.position = Vector3(0.24, 0.36, -0.32)
	wl.rotation_degrees = Vector3(-18.0, 0.0, -32.0)
	_torso_node.add_child(wl)

	var wr := MeshInstance3D.new()
	wr.name = "CyberWingR"
	wr.mesh = wbox
	wr.position = Vector3(-0.24, 0.36, -0.32)
	wr.rotation_degrees = Vector3(-18.0, 0.0, 32.0)
	_torso_node.add_child(wr)


func _attach_tps_weapons() -> void:
	var host: Node3D = _arm_right if _arm_right != null else model_instance
	if host == null:
		return

	_tps_weapons_root = Node3D.new()
	_tps_weapons_root.name = "RightHandSocket"
	# In character.glb, arm-right extends along -X and character faces +Z
	_tps_weapons_root.position = Vector3(-0.22, 0.02, 0.16)
	host.add_child(_tps_weapons_root)

	# 0: Pistol (Kenney blaster.glb)
	_tps_pistol = PISTOL_GLB.instantiate() as Node3D
	_tps_pistol.name = "TPS_Pistol"
	_tps_pistol.scale = Vector3(0.24, 0.24, 0.24)
	_tps_pistol.position = Vector3(0.0, -0.06, 0.08)
	_tps_weapons_root.add_child(_tps_pistol)

	# 1: Rifle (Kenney blaster-repeater.glb)
	_tps_rifle = RIFLE_GLB.instantiate() as Node3D
	_tps_rifle.name = "TPS_Rifle"
	_tps_rifle.scale = Vector3(0.28, 0.28, 0.28)
	_tps_rifle.position = Vector3(0.0, -0.06, 0.1)
	_tps_rifle.visible = false
	_tps_weapons_root.add_child(_tps_rifle)

	# 2: Shotgun (widened blaster-repeater + twin glowing thermal barrels)
	_tps_shotgun = Node3D.new()
	_tps_shotgun.name = "TPS_Shotgun"
	_tps_shotgun.visible = false
	var sg_base: Node3D = RIFLE_GLB.instantiate() as Node3D
	sg_base.scale = Vector3(0.36, 0.31, 0.24)
	sg_base.position = Vector3(0.0, -0.07, 0.05)
	_tps_shotgun.add_child(sg_base)

	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	barrel_mat.albedo_color = Color(1.0, 0.3, 0.12)
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = 0.028
	bmesh.bottom_radius = 0.028
	bmesh.height = 0.42
	bmesh.radial_segments = 6
	for bx in [-0.045, 0.045]:
		var b := MeshInstance3D.new()
		b.mesh = bmesh
		b.material_override = barrel_mat
		b.position = Vector3(bx, 0.06, 0.24)
		b.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_tps_shotgun.add_child(b)
	_tps_weapons_root.add_child(_tps_shotgun)

	# 3: Stylized Energy Katana (for Melee_1/2/3 & Parry)
	_tps_sword = _create_katana_mesh()
	_tps_sword.name = "TPS_Sword"
	_tps_sword.position = Vector3(0.0, 0.02, 0.08)
	_tps_sword.rotation_degrees = Vector3(68.0, 0.0, 0.0)
	_tps_sword.visible = false
	_tps_weapons_root.add_child(_tps_sword)


func _create_katana_mesh() -> Node3D:
	var root := Node3D.new()

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_texture = ARMOR_TEX
	dark_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	dark_mat.roughness = 0.45
	dark_mat.metallic = 0.7

	var edge_mat := StandardMaterial3D.new()
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_mat.albedo_color = Color(1.0, 0.34, 0.1)

	var hilt := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.045, 0.22, 0.045)
	hilt.mesh = hbox
	hilt.material_override = dark_mat
	hilt.position = Vector3(0.0, -0.1, 0.0)
	root.add_child(hilt)

	var guard := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(0.14, 0.03, 0.09)
	guard.mesh = gbox
	guard.material_override = dark_mat
	guard.position = Vector3(0.0, 0.02, 0.0)
	root.add_child(guard)

	var spine := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.024, 0.68, 0.045)
	spine.mesh = sbox
	spine.material_override = dark_mat
	spine.position = Vector3(0.0, 0.37, -0.015)
	root.add_child(spine)

	var edge := MeshInstance3D.new()
	var ebox := BoxMesh.new()
	ebox.size = Vector3(0.014, 0.72, 0.04)
	edge.mesh = ebox
	edge.material_override = edge_mat
	edge.position = Vector3(0.0, 0.39, 0.022)
	root.add_child(edge)

	return root


func set_active_weapon(idx: int) -> void:
	_last_weapon_idx = idx
	if _showing_sword_timer > 0.0:
		return
	if _tps_pistol != null:
		_tps_pistol.visible = (idx == 0)
	if _tps_rifle != null:
		_tps_rifle.visible = (idx == 1)
	if _tps_shotgun != null:
		_tps_shotgun.visible = (idx == 2)
	if _tps_sword != null:
		_tps_sword.visible = false


func _show_tps_sword(duration: float) -> void:
	_showing_sword_timer = maxf(_showing_sword_timer, duration)
	if _tps_pistol != null:
		_tps_pistol.visible = false
	if _tps_rifle != null:
		_tps_rifle.visible = false
	if _tps_shotgun != null:
		_tps_shotgun.visible = false
	if _tps_sword != null:
		_tps_sword.visible = true


func play_locomotion(state_name: String, force: bool = false) -> void:
	_current_locomotion = state_name
	if anim_player == null:
		return
	if state_name == "Death":
		_action_override_timer = 99.0
		anim_player.play("Death", 0.08)
		return
	if _action_override_timer > 0.0 and not force:
		return

	if anim_player.has_animation(state_name):
		if anim_player.current_animation != state_name or force:
			var speed: float = 1.85 if state_name == "Run" else 1.0
			anim_player.play(state_name, 0.1, speed)


func play_action(action_name: String) -> void:
	if anim_player == null or not anim_player.has_animation(action_name):
		return
	match action_name:
		"Shoot":
			_action_override_timer = 0.16
			anim_player.play("Shoot", 0.04, 1.4)
		"Melee_1":
			_action_override_timer = 0.24
			_show_tps_sword(0.32)
			anim_player.play("Melee_1", 0.04, 1.35)
		"Melee_2":
			_action_override_timer = 0.26
			_show_tps_sword(0.34)
			anim_player.play("Melee_2", 0.04, 1.35)
		"Melee_3":
			_action_override_timer = 0.44
			_show_tps_sword(0.52)
			anim_player.play("Melee_3", 0.05, 1.2)
		"Parry":
			_action_override_timer = 0.28
			_show_tps_sword(0.35)
			anim_player.play("Parry", 0.04, 1.2)
		"Death":
			_action_override_timer = 99.0
			anim_player.play("Death", 0.05)


func reset_after_respawn() -> void:
	_action_override_timer = 0.0
	_showing_sword_timer = 0.0
	set_active_weapon(_last_weapon_idx)
	play_locomotion("Idle", true)


func _build_animation_library() -> void:
	if anim_player == null:
		return
	var lib: AnimationLibrary = anim_player.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		anim_player.add_animation_library("", lib)

	# Wire GLB built-in clips with clean canonical names + LOOP_LINEAR on Idle & Run
	if anim_player.has_animation("idle"):
		var a_idle: Animation = anim_player.get_animation("idle").duplicate() as Animation
		a_idle.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation("Idle", a_idle)
	if anim_player.has_animation("walk"):
		var a_run: Animation = anim_player.get_animation("walk").duplicate() as Animation
		a_run.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation("Run", a_run)
	if anim_player.has_animation("jump"):
		var a_jump: Animation = anim_player.get_animation("jump").duplicate() as Animation
		a_jump.loop_mode = Animation.LOOP_NONE
		lib.add_animation("Jump", a_jump)

	# Procedural keyframed combat & parkour clips targeting the GLB's articulated limbs
	lib.add_animation("Fall", _make_pose_anim(0.3, true, {
		"torso": Vector3(0.18, 0.0, 0.0),
		"arm-left": Vector3(-0.6, 0.0, 0.55),
		"arm-right": Vector3(-0.4, 0.0, -0.45),
		"leg-left": Vector3(0.45, 0.0, 0.0),
		"leg-right": Vector3(-0.35, 0.0, 0.0),
	}))

	lib.add_animation("Slide", _make_pose_anim(0.25, true, {
		"torso": Vector3(-0.62, 0.0, 0.0),
		"arm-left": Vector3(-0.55, 0.0, 0.4),
		"arm-right": Vector3(0.35, 0.0, -0.25),
		"leg-left": Vector3(-0.95, 0.0, 0.0),
		"leg-right": Vector3(-0.55, 0.0, 0.0),
	}, Vector3(0.0, -0.14, 0.0)))

	lib.add_animation("Dash", _make_pose_anim(0.2, true, {
		"torso": Vector3(0.52, 0.0, 0.0),
		"arm-left": Vector3(0.75, 0.0, 0.3),
		"arm-right": Vector3(0.55, 0.0, -0.25),
		"leg-left": Vector3(0.65, 0.0, 0.0),
		"leg-right": Vector3(0.45, 0.0, 0.0),
	}))

	lib.add_animation("Shoot", _make_sequence_anim(0.16, [
		[0.0, { "torso": Vector3(0.0, -0.18, 0.0), "arm-right": Vector3(-1.35, 0.0, 0.0) }],
		[0.05, { "torso": Vector3(-0.12, -0.24, 0.0), "arm-right": Vector3(-1.82, 0.0, 0.0) }],
		[0.16, { "torso": Vector3(0.0, -0.1, 0.0), "arm-right": Vector3(-1.2, 0.0, 0.0) }],
	]))

	lib.add_animation("Melee_1", _make_sequence_anim(0.24, [
		[0.0, { "torso": Vector3(0.1, -0.75, 0.0), "arm-right": Vector3(-1.1, 0.6, -0.7) }],
		[0.1, { "torso": Vector3(0.15, 0.85, 0.0), "arm-right": Vector3(-1.35, -0.8, 0.55) }],
		[0.24, { "torso": Vector3(0.0, 0.15, 0.0), "arm-right": Vector3(-0.4, 0.0, 0.0) }],
	]))

	lib.add_animation("Melee_2", _make_sequence_anim(0.26, [
		[0.0, { "torso": Vector3(0.12, 0.85, 0.0), "arm-right": Vector3(-1.3, -0.85, 0.5) }],
		[0.11, { "torso": Vector3(0.15, -0.88, 0.0), "arm-right": Vector3(-1.15, 0.85, -0.65) }],
		[0.26, { "torso": Vector3(0.0, -0.1, 0.0), "arm-right": Vector3(-0.35, 0.0, 0.0) }],
	]))

	lib.add_animation("Melee_3", _make_sequence_anim(0.42, [
		[0.0, { "torso": Vector3(-0.38, 0.0, 0.0), "arm-right": Vector3(-2.65, 0.0, -0.2), "arm-left": Vector3(-2.1, 0.0, 0.3) }],
		[0.16, { "torso": Vector3(0.52, 0.35, 0.0), "arm-right": Vector3(-0.15, -0.4, 0.25), "arm-left": Vector3(0.55, 0.0, 0.4) }],
		[0.42, { "torso": Vector3(0.0, 0.0, 0.0), "arm-right": Vector3(-0.2, 0.0, 0.0), "arm-left": Vector3(0.0, 0.0, 0.0) }],
	]))

	lib.add_animation("Parry", _make_sequence_anim(0.28, [
		[0.0, { "torso": Vector3(-0.12, 0.28, 0.0), "arm-right": Vector3(-1.55, 0.72, 0.45), "arm-left": Vector3(-1.35, -0.55, -0.35) }],
		[0.28, { "torso": Vector3(-0.08, 0.2, 0.0), "arm-right": Vector3(-1.45, 0.65, 0.38), "arm-left": Vector3(-1.25, -0.5, -0.3) }],
	]))

	lib.add_animation("Death", _make_sequence_anim(0.45, [
		[0.0, { "torso": Vector3(0.0, 0.0, 0.0), "arm-right": Vector3(0.0, 0.0, 0.0), "arm-left": Vector3(0.0, 0.0, 0.0) }],
		[0.2, { "torso": Vector3(-0.85, 0.9, 0.4), "arm-right": Vector3(-1.4, 0.0, -0.9), "arm-left": Vector3(-1.2, 0.0, 0.9) }],
		[0.45, { "torso": Vector3(-1.5, 1.4, 0.6), "arm-right": Vector3(-0.3, 0.0, -1.3), "arm-left": Vector3(-0.3, 0.0, 1.3) }],
	]))


func _node_path_for(limb_name: String) -> String:
	var n: Node = _find_node_by_name(model_instance, limb_name)
	if n == null or anim_player == null:
		return ""
	var anim_root: Node = anim_player.get_node(anim_player.root_node)
	if anim_root == null:
		return ""
	return str(anim_root.get_path_to(n))


func _make_pose_anim(length: float, loop: bool, rots: Dictionary, root_pos_offset: Vector3 = Vector3.ZERO) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for limb in rots.keys():
		var p: String = _node_path_for(limb)
		if p.is_empty():
			continue
		var tr: int = anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(tr, NodePath(p + ":rotation"))
		var target_rot: Vector3 = _base_rot.get(limb, Vector3.ZERO) + rots[limb]
		anim.track_insert_key(tr, 0.0, target_rot)
		anim.track_insert_key(tr, length, target_rot)
	if root_pos_offset != Vector3.ZERO:
		var rp: String = _node_path_for("root")
		if not rp.is_empty():
			var ptr: int = anim.add_track(Animation.TYPE_VALUE)
			anim.track_set_path(ptr, NodePath(rp + ":position"))
			var base_p: Vector3 = _base_pos.get("root", Vector3.ZERO)
			anim.track_insert_key(ptr, 0.0, base_p + root_pos_offset)
			anim.track_insert_key(ptr, length, base_p + root_pos_offset)
	return anim


func _make_sequence_anim(length: float, keyframes: Array) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_NONE
	var tracks: Dictionary = {}
	for kf in keyframes:
		var t: float = float(kf[0])
		var map: Dictionary = kf[1]
		for limb in map.keys():
			if not tracks.has(limb):
				var p: String = _node_path_for(limb)
				if p.is_empty():
					continue
				var tr: int = anim.add_track(Animation.TYPE_VALUE)
				anim.track_set_path(tr, NodePath(p + ":rotation"))
				tracks[limb] = tr
			var tr_idx: int = int(tracks[limb])
			anim.track_insert_key(tr_idx, t, _base_rot.get(limb, Vector3.ZERO) + map[limb])
	return anim


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _find_node_by_name(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for c in node.get_children():
		var found := _find_node_by_name(c, target_name)
		if found != null:
			return found
	return null
