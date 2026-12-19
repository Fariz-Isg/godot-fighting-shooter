extends Area3D
## Environmental hazard zone.
## Supports both instant kill abysses (damage=999) and bouncy lava hazards (damage=35 + upward bounce).

const VFX = preload("res://scripts/vfx.gd")
const SFX = preload("res://scripts/sfx.gd")

@export var hazard_name: String = "LAVA"
@export var damage: int = 35
@export var bounce_velocity: Vector3 = Vector3(0.0, 18.0, 0.0)
@export var hit_cooldown: float = 0.6

var _cooldowns: Dictionary = {}


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _cooldowns.is_empty():
		return
	var expired: Array = []
	for key in _cooldowns.keys():
		_cooldowns[key] = float(_cooldowns[key]) - delta
		if float(_cooldowns[key]) <= 0.0:
			expired.append(key)
	for key in expired:
		_cooldowns.erase(key)


func _on_body_entered(body: Node3D) -> void:
	if not (body is CharacterBody3D):
		return
	var id_key: int = body.get_instance_id()
	if float(_cooldowns.get(id_key, 0.0)) > 0.0:
		return
	_cooldowns[id_key] = hit_cooldown

	if body.has_method("apply_jump_pad") and bounce_velocity.length_squared() > 0.1 and damage < 500:
		body.apply_jump_pad(bounce_velocity, true)

	if body.has_method("request_damage"):
		body.request_damage.rpc(damage, Vector3.ZERO if damage < 500 else bounce_velocity, 0, hazard_name)
	elif body.has_method("take_damage"):
		body.take_damage(damage, Vector3.ZERO if damage < 500 else bounce_velocity, 0, hazard_name)

	VFX.spawn_impact_sparks(get_tree().current_scene, body.global_position + Vector3(0.0, 0.5, 0.0), Vector3.UP, Color(1.0, 0.42, 0.08), 10)
	SFX.play(get_tree().current_scene, "lava", body.global_position, true, -3.0)
