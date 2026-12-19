extends Node3D
## Arena controller shared across all playable maps.
## Exposes symmetrical SpawnPoints and optional DummySpawn marker.

@onready var spawn_points_root: Node3D = $SpawnPoints
@onready var dummy_spawn: Marker3D = get_node_or_null("DummySpawn") as Marker3D


func get_spawn_transforms() -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if spawn_points_root == null:
		return result
	for child in spawn_points_root.get_children():
		if child is Marker3D:
			result.append(child.global_transform)
	return result


func get_spawn_transform_for_index(index: int) -> Transform3D:
	var transforms: Array[Transform3D] = get_spawn_transforms()
	if transforms.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))
	return transforms[abs(index) % transforms.size()]


func get_random_spawn_transform() -> Transform3D:
	var transforms: Array[Transform3D] = get_spawn_transforms()
	if transforms.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))
	return transforms[randi() % transforms.size()]


func get_dummy_spawn_position() -> Vector3:
	if dummy_spawn != null:
		return dummy_spawn.global_position
	return Vector3(0.0, 0.4, -7.8)
