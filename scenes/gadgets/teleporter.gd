extends Area3D
## Linked Portal Arch Teleporter.
## Warps players to target_portal preserving forward speed, with a 1.5s personal cooldown to prevent loops.

const VFX = preload("res://scripts/vfx.gd")
const SFX = preload("res://scripts/sfx.gd")

@export var target_portal: NodePath
@export var personal_cooldown: float = 1.5
@export var portal_color: Color = Color(0.1, 0.92, 1.0, 0.85)

@onready var core_ring: MeshInstance3D = $PortalCore
@onready var arch_glow: MeshInstance3D = $ArchGlow

# peer_id (int) -> remaining cooldown seconds
var _cooldowns: Dictionary = {}


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(portal_color.r, portal_color.g, portal_color.b, 0.52)
	if core_ring != null:
		core_ring.material_override = mat

	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.albedo_color = Color(portal_color.r, portal_color.g, portal_color.b, 1.0)
	if arch_glow != null:
		arch_glow.material_override = gmat


func _process(delta: float) -> void:
	if core_ring != null:
		core_ring.rotation.z += delta * 2.4

	if not _cooldowns.is_empty():
		var expired: Array = []
		for pid in _cooldowns.keys():
			_cooldowns[pid] = float(_cooldowns[pid]) - delta
			if float(_cooldowns[pid]) <= 0.0:
				expired.append(pid)
		for pid in expired:
			_cooldowns.erase(pid)


func set_peer_cooldown(peer_id: int, duration: float) -> void:
	_cooldowns[peer_id] = maxf(float(_cooldowns.get(peer_id, 0.0)), duration)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("players") or bool(body.get("is_dead")):
		return
	if body.has_method("is_multiplayer_authority") and not body.is_multiplayer_authority():
		return

	var peer_id: int = body.get_peer_id() if body.has_method("get_peer_id") else 1
	if float(_cooldowns.get(peer_id, 0.0)) > 0.0:
		return

	var dest: Node3D = get_node_or_null(target_portal) as Node3D
	if dest == null:
		return

	# Apply 1.5s personal cooldown on BOTH portals so the player never ping-pongs
	set_peer_cooldown(peer_id, personal_cooldown)
	if dest.has_method("set_peer_cooldown"):
		dest.set_peer_cooldown(peer_id, personal_cooldown)

	# Preserve horizontal speed along the destination portal's forward direction (-Z)
	var dest_forward: Vector3 = -dest.global_transform.basis.z
	dest_forward.y = 0.0
	dest_forward = dest_forward.normalized() if dest_forward.length_squared() > 0.001 else Vector3.FORWARD

	var exit_pos: Vector3 = dest.global_position + dest_forward * 1.45 + Vector3(0.0, 0.25, 0.0)
	var horiz_speed: float = maxf(Vector2(body.velocity.x, body.velocity.z).length(), 9.0)
	var exit_vel := Vector3(dest_forward.x * horiz_speed, maxf(body.velocity.y, 1.5), dest_forward.z * horiz_speed)
	var dest_yaw: float = atan2(-dest_forward.x, -dest_forward.z)

	if body.has_method("teleport_to"):
		body.teleport_to(exit_pos, dest_yaw, exit_vel)
	else:
		body.global_position = exit_pos
		body.velocity = exit_vel

	if multiplayer.multiplayer_peer != null:
		_rpc_warp_fx.rpc(global_position + Vector3(0.0, 1.3, 0.0), exit_pos + Vector3(0.0, 1.1, 0.0))
	else:
		_rpc_warp_fx(global_position + Vector3(0.0, 1.3, 0.0), exit_pos + Vector3(0.0, 1.1, 0.0))


@rpc("any_peer", "call_local", "unreliable")
func _rpc_warp_fx(from_pos: Vector3, to_pos: Vector3) -> void:
	var root: Node = get_tree().current_scene
	VFX.spawn_parry_ring(root, from_pos)
	VFX.spawn_parry_ring(root, to_pos)
	SFX.play(root, "teleport", to_pos, true, -3.0)
