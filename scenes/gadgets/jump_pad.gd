extends Area3D
## Modular Jump Pad gadget with animated upward chevron particles and burst SFX/VFX.

const VFX = preload("res://scripts/vfx.gd")
const SFX = preload("res://scripts/sfx.gd")

@export var launch_velocity: Vector3 = Vector3(0.0, 21.0, 0.0)
@export var preserve_horizontal: bool = true
@export var accent_color: Color = Color(0.08, 0.95, 1.0, 1.0)

@onready var pad_mesh: MeshInstance3D = $PadMesh
@onready var chevron_1: MeshInstance3D = $Chevrons/Ring1
@onready var chevron_2: MeshInstance3D = $Chevrons/Ring2
@onready var chevron_3: MeshInstance3D = $Chevrons/Ring3

var _pulse_timer: float = 0.0
var _anim_t: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_apply_accent()


func _apply_accent() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = accent_color
	if pad_mesh != null:
		pad_mesh.material_override = mat

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.65)
	for r in [chevron_1, chevron_2, chevron_3]:
		if r != null:
			r.material_override = ring_mat


func _process(delta: float) -> void:
	_anim_t += delta * 1.45
	var rings: Array[MeshInstance3D] = [chevron_1, chevron_2, chevron_3]
	for i in range(rings.size()):
		var r: MeshInstance3D = rings[i]
		if r == null:
			continue
		var phase: float = fmod(_anim_t + float(i) * 0.333, 1.0)
		r.position.y = 0.25 + phase * 1.75
		var sc: float = lerpf(1.05, 0.45, phase)
		r.scale = Vector3(sc, 1.0, sc)

	if _pulse_timer > 0.0:
		_pulse_timer = maxf(0.0, _pulse_timer - delta)
		if pad_mesh != null:
			var s: float = 1.0 + _pulse_timer * 0.55
			pad_mesh.scale = Vector3(s, 1.0, s)


func _on_body_entered(body: Node3D) -> void:
	if not (body is CharacterBody3D):
		return
	if body.has_method("apply_jump_pad"):
		body.apply_jump_pad(launch_velocity, preserve_horizontal)
	else:
		if preserve_horizontal:
			body.velocity.y = launch_velocity.y
			body.velocity.x += launch_velocity.x
			body.velocity.z += launch_velocity.z
		else:
			body.velocity = launch_velocity

	if multiplayer.multiplayer_peer != null:
		_rpc_burst.rpc()
	else:
		_rpc_burst()


@rpc("any_peer", "call_local", "unreliable")
func _rpc_burst() -> void:
	_pulse_timer = 0.35
	VFX.spawn_impact_sparks(get_tree().current_scene, global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP, accent_color, 8)
	SFX.play(get_tree().current_scene, "jump_pad", global_position, true, -4.0)
