extends Area3D
## Server-authoritative Medkit / Heal Pickup (+40 HP, 15s synced respawn).

const VFX = preload("res://scripts/vfx.gd")
const SFX = preload("res://scripts/sfx.gd")

@export var heal_amount: int = 40
@export var respawn_time: float = 15.0

@onready var cross_pivot: Node3D = $CrossPivot
@onready var cooldown_ring: MeshInstance3D = $CooldownRing

var _available: bool = true
var _respawn_timer: float = 0.0
var _bob_time: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_apply_visual_state(true)


func _process(delta: float) -> void:
	_bob_time += delta
	if _available and cross_pivot != null:
		cross_pivot.rotation.y += delta * 2.2
		cross_pivot.position.y = 0.95 + sin(_bob_time * 3.0) * 0.14
	elif not _available:
		if cooldown_ring != null:
			cooldown_ring.rotation.y -= delta * 1.4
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
	var hp: int = int(body.get("health"))
	if hp >= 100:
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
	if player == null or bool(player.get("is_dead")) or int(player.get("health")) >= 100:
		return

	_available = false
	_respawn_timer = respawn_time
	if player.has_method("rpc_apply_heal"):
		player.rpc_apply_heal.rpc(heal_amount)
	elif player.has_method("apply_heal"):
		player.apply_heal(heal_amount)
	_rpc_set_state.rpc(false, respawn_time)


@rpc("authority", "call_local", "reliable")
func _rpc_set_state(is_avail: bool, timer_val: float) -> void:
	var was_avail: bool = _available
	_available = is_avail
	_respawn_timer = timer_val
	_apply_visual_state(is_avail)
	if was_avail and not is_avail:
		VFX.spawn_impact_sparks(get_tree().current_scene, global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP, Color(0.15, 1.0, 0.42), 10)
		SFX.play(get_tree().current_scene, "heal", global_position, true, -3.0)


func _apply_visual_state(is_avail: bool) -> void:
	if cross_pivot != null:
		cross_pivot.visible = is_avail
	if cooldown_ring != null:
		cooldown_ring.visible = not is_avail


func _find_player(peer_id: int) -> Node:
	var players_node: Node = get_tree().current_scene.get_node_or_null("Players")
	if players_node == null:
		return null
	return players_node.get_node_or_null(str(peer_id))
