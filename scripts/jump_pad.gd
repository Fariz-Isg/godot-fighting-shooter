extends Area3D
## Industrial vertical launch pad that vaults players onto elevated catwalks.

@export var launch_velocity: Vector3 = Vector3(0.0, 21.0, 0.0)
@export var preserve_horizontal: bool = true

var _pad_mesh: MeshInstance3D = null
var _pulse_timer: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_pad_mesh = get_node_or_null("PadMesh") as MeshInstance3D


func _process(delta: float) -> void:
	if _pulse_timer > 0.0:
		_pulse_timer = maxf(0.0, _pulse_timer - delta)
		if _pad_mesh != null:
			var s: float = 1.0 + _pulse_timer * 0.45
			_pad_mesh.scale = Vector3(s, 1.0, s)


func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		if body.has_method("apply_jump_pad"):
			body.apply_jump_pad(launch_velocity, preserve_horizontal)
		else:
			if preserve_horizontal:
				body.velocity.y = launch_velocity.y
				body.velocity.x += launch_velocity.x
				body.velocity.z += launch_velocity.z
			else:
				body.velocity = launch_velocity
		_pulse_timer = 0.35
