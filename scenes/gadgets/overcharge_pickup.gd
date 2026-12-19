extends Area3D
## Server-authoritative Dash / Overcharge Orb.
## Refills all 3 Dash charges + grants 5s 1.25x Speed & Fire Rate boost. Respawns after 20s.

const VFX = preload("res://scripts/vfx.gd")
const SFX = preload("res://scripts/sfx.gd")

@export var boost_duration: float = 5.0
@export var boost_multiplier: float = 1.25
@export var respawn_time: float = 20.0

@onready var orb_pivot: Node3D = $OrbPivot
@onready var outer_ring: MeshInstance3D = $OrbPivot/OuterRing
@onready var cooldown_ring: MeshInstance3D = $CooldownRing

var _available: bool = true
var _respawn_timer: float = 0.0
var _t: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_apply_visual_state(true)


func _process(delta: float) -> void:
	_t += delta
	if _available and orb_pivot != null:
		orb_pivot.rotation.y += delta * 2.6
		orb_pivot.position.y = 1.05 + sin(_t * 3.6) * 0.16
		if outer_ring != null:
			outer_ring.rotation.x += delta * 3.2
			outer_ring.rotation.z += delta * 2.1
	elif not _available:
		if cooldown_ring != null:
			cooldown_ring.rotation.y -= delta * 1.6
		if _is_authority_host():
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_rpc_set_state.rpc(true, 0.0)


func _is_authority_host() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()


func _on_body_entered(body: Node3D) -> void:
	if not _available or not body.is_in_group("players"):
		return
	if bool(body.get("is_dead")):
		return
	if body.has_method("is_multiplayer_authority") and not body.is_multiplayer_authority():
		return

	var peer_id: int = body.get_peer_id() if body.has_method("get_peer_id") else 1
	if _is_authority_host():
		_server_claim(peer_id)
	else:
		_rpc_request_claim.rpc_id(1, peer_id)


@rpc("any_peer", "reliable")
func _rpc_request_claim(peer_id: int) -> void:
	if not _is_authority_host():
		return
	_server_claim(peer_id)


func _server_claim(peer_id: int) -> void:
	if not _available:
		return
	var player: Node = _find_player(peer_id)
	if player == null or bool(player.get("is_dead")):
		return

	_available = false
	_respawn_timer = respawn_time
	if player.has_method("rpc_apply_overcharge"):
		player.rpc_apply_overcharge.rpc(boost_duration, boost_multiplier)
	elif player.has_method("apply_overcharge"):
		player.apply_overcharge(boost_duration, boost_multiplier)
	_rpc_set_state.rpc(false, respawn_time)


@rpc("authority", "call_local", "reliable")
func _rpc_set_state(is_avail: bool, timer_val: float) -> void:
	var was_avail: bool = _available
	_available = is_avail
	_respawn_timer = timer_val
	_apply_visual_state(is_avail)
	if was_avail and not is_avail:
		VFX.spawn_parry_ring(get_tree().current_scene, global_position + Vector3(0.0, 1.0, 0.0))
		VFX.spawn_impact_sparks(get_tree().current_scene, global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP, Color(1.0, 0.92, 0.15), 12)
		SFX.play(get_tree().current_scene, "overcharge", global_position, true, -2.5)


func _apply_visual_state(is_avail: bool) -> void:
	if orb_pivot != null:
		orb_pivot.visible = is_avail
	if cooldown_ring != null:
		cooldown_ring.visible = not is_avail


func _find_player(peer_id: int) -> Node:
	var players_node: Node = get_tree().current_scene.get_node_or_null("Players")
	if players_node == null:
		return null
	return players_node.get_node_or_null(str(peer_id))
