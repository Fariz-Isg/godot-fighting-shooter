extends Node3D
## Automatically generates static trimesh collision on every imported GLB MeshInstance3D child.
## Optionally overrides materials with a themed retro pixel-art material.

@export var override_material: Material = null


func _ready() -> void:
	_setup_recursive(self)


func _setup_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if override_material != null:
			mi.material_override = override_material
		if mi.mesh != null and mi.get_node_or_null("_AutoStaticBody") == null:
			var sb := StaticBody3D.new()
			sb.name = "_AutoStaticBody"
			sb.collision_layer = 1
			sb.collision_mask = 0
			var shape: Shape3D = mi.mesh.create_trimesh_shape()
			if shape != null:
				var col := CollisionShape3D.new()
				col.shape = shape
				sb.add_child(col)
				mi.add_child(sb)
	for c in node.get_children():
		_setup_recursive(c)
