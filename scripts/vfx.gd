extends RefCounted
## Procedural retro low-poly 3D VFX helpers (WebGL 2.0 / Compatibility friendly).
## Creates short-lived glowing bullet tracers, impact sparks, slash arcs, parry rings, and death explosions.


static func _unshaded_mat(color: Color, transparent: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func spawn_tracer(parent: Node, start_pos: Vector3, end_pos: Vector3, color: Color = Color(1.0, 0.72, 0.12), thickness: float = 0.045, duration: float = 0.09) -> void:
	if parent == null:
		return
	var diff: Vector3 = end_pos - start_pos
	var dist: float = diff.length()
	if dist < 0.05:
		return

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(thickness, thickness, dist)
	mesh_inst.mesh = box
	mesh_inst.material_override = _unshaded_mat(color, true)
	parent.add_child(mesh_inst)

	var mid: Vector3 = (start_pos + end_pos) * 0.5
	mesh_inst.global_position = mid
	var up_ref: Vector3 = Vector3.UP if absf(diff.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mesh_inst.look_at(end_pos, up_ref)

	var tween: Tween = mesh_inst.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mesh_inst, "scale", Vector3(0.05, 0.05, 1.0), duration)
	tween.tween_property(mesh_inst.material_override, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(mesh_inst.queue_free)


static func spawn_impact_sparks(parent: Node, pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.55, 0.1), count: int = 6) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	var n: Vector3 = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var mat := _unshaded_mat(color, false)

	for i in range(count):
		var spark := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.07, 0.22)
		spark.mesh = box
		spark.material_override = mat
		root.add_child(spark)

		var rand_dir: Vector3 = (n + Vector3(randf_range(-0.9, 0.9), randf_range(-0.6, 0.9), randf_range(-0.9, 0.9))).normalized()
		var target_pos: Vector3 = rand_dir * randf_range(0.6, 1.6)
		var up_ref: Vector3 = Vector3.UP if absf(rand_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		spark.look_at(pos + rand_dir, up_ref)

		var tw: Tween = spark.create_tween()
		tw.set_parallel(true)
		tw.tween_property(spark, "position", target_pos, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(spark, "scale", Vector3.ZERO, 0.16)

	var cleanup: Tween = root.create_tween()
	cleanup.tween_interval(0.18)
	cleanup.tween_callback(root.queue_free)


static func spawn_slash_arc(parent: Node, origin: Vector3, basis_dir: Basis, step_idx: int, color: Color) -> void:
	if parent == null:
		return
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.global_transform = Transform3D(basis_dir, origin)

	var arc := MeshInstance3D.new()
	var box := BoxMesh.new()
	var is_heavy: bool = step_idx == 2
	box.size = Vector3(2.9 if is_heavy else 2.0, 0.14 if is_heavy else 0.09, 0.55 if is_heavy else 0.35)
	arc.mesh = box
	arc.material_override = _unshaded_mat(color, true)
	arc.position = Vector3(0.0, 0.0, -1.35)
	pivot.add_child(arc)

	# Angle the slash per combo step
	var tilt_z: float = deg_to_rad(28.0) if step_idx == 0 else (deg_to_rad(-28.0) if step_idx == 1 else 0.0)
	pivot.rotate_object_local(Vector3.FORWARD, tilt_z)

	var start_yaw: float = deg_to_rad(-55.0) if step_idx != 1 else deg_to_rad(55.0)
	var end_yaw: float = -start_yaw
	pivot.rotate_object_local(Vector3.UP, start_yaw)

	var dur: float = 0.18 if is_heavy else 0.12
	var tw: Tween = pivot.create_tween()
	tw.set_parallel(true)
	tw.tween_property(pivot, "rotation", pivot.rotation + Vector3(0.0, end_yaw - start_yaw, 0.0), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(arc, "scale", Vector3(1.45, 0.25, 1.35), dur)
	tw.tween_property(arc.material_override, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(pivot.queue_free)


static func spawn_parry_ring(parent: Node, pos: Vector3) -> void:
	if parent == null:
		return
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.65
	cyl.bottom_radius = 0.65
	cyl.height = 0.14
	cyl.radial_segments = 8
	ring.mesh = cyl
	ring.material_override = _unshaded_mat(Color(0.15, 1.0, 1.0, 0.92), true)
	parent.add_child(ring)
	ring.global_position = pos

	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(4.2, 0.2, 4.2), 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(ring.queue_free)


static func spawn_explosion(parent: Node, pos: Vector3, accent: Color = Color(1.0, 0.3, 0.1)) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	# Bright flash core
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.65
	sphere.height = 1.3
	sphere.radial_segments = 8
	sphere.rings = 4
	core.mesh = sphere
	core.material_override = _unshaded_mat(Color(1.0, 0.92, 0.65, 0.95), true)
	root.add_child(core)

	var core_tw: Tween = core.create_tween()
	core_tw.set_parallel(true)
	core_tw.tween_property(core, "scale", Vector3(3.2, 3.2, 3.2), 0.22).set_ease(Tween.EASE_OUT)
	core_tw.tween_property(core.material_override, "albedo_color:a", 0.0, 0.22)

	# Flying low-poly retro cubes
	var mat_a := _unshaded_mat(accent, false)
	var mat_b := _unshaded_mat(Color(1.0, 0.45, 0.08), false)
	for i in range(14):
		var shard := MeshInstance3D.new()
		var cube := BoxMesh.new()
		var s: float = randf_range(0.14, 0.34)
		cube.size = Vector3(s, s, s)
		shard.mesh = cube
		shard.material_override = mat_a if (i % 2 == 0) else mat_b
		root.add_child(shard)

		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.15, 1.2), randf_range(-1.0, 1.0)).normalized()
		var end_p: Vector3 = dir * randf_range(2.2, 5.2)
		var tw: Tween = shard.create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "position", end_p, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(shard, "rotation", Vector3(randf() * 8.0, randf() * 8.0, randf() * 8.0), 0.45)
		tw.tween_property(shard, "scale", Vector3.ZERO, 0.45)

	var cleanup: Tween = root.create_tween()
	cleanup.tween_interval(0.5)
	cleanup.tween_callback(root.queue_free)
