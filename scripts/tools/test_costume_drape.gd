extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_costume_drape.gd
const Actor := preload("res://scenes/npc/citizen_npc.tscn")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Drape = preload("res://scripts/player/cloth_drape.gd")
const Patterns = preload("res://scripts/player/tailor_patterns.gd")
const Materials = preload("res://scripts/player/character_materials.gd")

var _failures := 0
var _samples := 0
var _max_rotation := 0.
var _min_clearance := INF


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)


func _actor(outfit: int) -> Node3D:
	var actor := Actor.instantiate()
	actor.name = "Tailoring%d" % outfit
	actor.outfit = outfit
	actor.variation_seed = 31 + outfit
	root.add_child(actor)
	actor.set_physics_process(false)
	return actor


func _skin_check(visual: Node3D) -> void:
	var rig := visual.get_node("HumanoidSkeleton") as Skeleton3D
	var rendered := rig.get_node("TailoredCostume") as MeshInstance3D
	var left := rig.find_bone("LeftDrape")
	var right := rig.find_bone("RightDrape")
	_check(left >= 0 and right >= 0 and rendered.skin.get_bind_count() == rig.get_bone_count(),
			"Cloth must be part of the live skeleton and the original material batch")
	var panels := Vector2i.ZERO
	var cut_vertices := 0
	var swatch_depth := Vector2(INF, -INF)
	var invalid := 0
	for index in rendered.mesh.get_surface_count():
		var arrays := rendered.mesh.surface_get_arrays(index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cloth: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var seam: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for vertex in normals.size():
			if colors[vertex].a < .375:
				cut_vertices += 1
				swatch_depth.x = minf(swatch_depth.x, seam[vertex].x)
				swatch_depth.y = maxf(swatch_depth.y, seam[vertex].x)
				if not cloth[vertex].is_finite() or not seam[vertex].is_finite() \
						or absf(cloth[vertex].y - vertices[vertex].y) > .0001 or seam[vertex].y < -.0001:
					invalid += 1
			var total := 0.
			for j in 4:
				var k := 4 * vertex + j
				total += weights[k]
				if bones[k] == left and weights[k] > .01:
					panels.x += 1
				elif bones[k] == right and weights[k] > .01:
					panels.y += 1
			if not normals[vertex].is_finite() or absf(total - 1.) > .001:
				invalid += 1
	_check(panels.x > 4 and panels.y > 4 and invalid == 0, "Both panels must have finite, weighted geometry")
	_check(cut_vertices > 300 and swatch_depth.x < -.06 and swatch_depth.y > .06,
			"Real front and back panels must retain unrolled cloth, side seams and physical hem heights")


# Reconstruct the actual skinned hem in rig space, not a decorative test copy.
func _hem(visual: Node3D) -> Array:
	var rig := visual.get_node("HumanoidSkeleton") as Skeleton3D
	var rendered := rig.get_node("TailoredCostume") as MeshInstance3D
	var left := rig.find_bone("LeftDrape")
	var right := rig.find_bone("RightDrape")
	var hem := []
	for index in rendered.mesh.get_surface_count():
		var arrays := rendered.mesh.surface_get_arrays(index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			var k := 4 * i
			if vertices[i].y < .29 and bones[k+1] == left and bones[k+2] == right:
				hem.append([vertices[i], weights[k], weights[k+1], weights[k+2]])
	_check(hem.size() >= 30, "A real gored hem must survive skinning")
	return hem


func _hem_clearance(visual: Node3D, hem: Array) -> void:
	var rig := visual.get_node("HumanoidSkeleton") as Skeleton3D
	var transforms: Array[Transform3D] = []
	for label in ["Hips", "LeftDrape", "RightDrape"]:
		var i := rig.find_bone(label)
		transforms.append(rig.get_bone_global_pose(i) * rig.get_bone_global_rest(i).affine_inverse())
	for segment: Array in hem:
		var p: Vector3 = segment[0]
		var draped: Vector3 = (transforms[0] * p) * segment[1] + (transforms[1] * p) * segment[2] \
				+ (transforms[2] * p) * segment[3]
		_min_clearance = minf(_min_clearance, draped.y)


func _headwear(rig: Skeleton3D, outfit: int) -> void:
	var head := rig.get_node("Portrait")
	var brim := head.get_node("BowlerBrim") as MeshInstance3D
	if outfit in [Wardrobe.Outfit.WORKER, Wardrobe.Outfit.VENDOR, Wardrobe.Outfit.PATROLMAN]:
		var cap := head.get_node("CapCrown") as MeshInstance3D
		var peak := brim.transform * brim.mesh.get_aabb()
		var crown := cap.transform * cap.mesh.get_aabb()
		var mounting := crown
		if outfit == Wardrobe.Outfit.PATROLMAN:
			var band := head.get_node("ColoredCapBand") as MeshInstance3D
			mounting = band.transform * band.mesh.get_aabb()
			_check(mounting.intersects(crown), "The service band must seat under the crown")
		_check(brim.visible and brim.mesh == Patterns.cap_peak() and peak.intersects(mounting)
				and peak.position.z < crown.position.z, "A curved peak must project past the cap")
	elif outfit == Wardrobe.Outfit.SENTRY:
		_check(not brim.visible and head.has_node("ColoredCapBand"), "A lower-rank sentry has no peak")
	elif outfit in [Wardrobe.Outfit.LADY_IN_DRESS, Wardrobe.Outfit.LADY_IN_CAPE, Wardrobe.Outfit.TOWNSWOMAN]:
		var crown := head.get_node("BowlerCrown") as MeshInstance3D
		var inner := INF
		for point: Vector3 in brim.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at := brim.transform * point
			inner = minf(inner, Vector2(at.x, at.z).length())
		_check(inner < (crown.transform * crown.mesh.get_aabb()).size.x * .5,
				"Scaling a brim must not open a ring of daylight around the crown")


func _test_garment(outfit: int) -> void:
	var actor := _actor(outfit)
	var visual: Node3D = actor.visual
	_skin_check(visual)
	var rig := visual.get_node("HumanoidSkeleton") as Skeleton3D
	_headwear(rig, outfit)
	var costume := rig.get_node("TailoredCostume") as MeshInstance3D
	if outfit == Wardrobe.Outfit.FROCK_COAT:
		var stripes := false
		for surface in costume.mesh.get_surface_count():
			var mat := costume.get_surface_override_material(surface) as ShaderMaterial
			if mat == null or mat.shader != Materials.SURFACE \
					or mat.get_shader_parameter(&"finish") != Materials.Finish.STRIPED_WOOL:
				continue
			var circumference := Vector2(INF, -INF)
			for uv: Vector2 in costume.mesh.surface_get_arrays(surface)[Mesh.ARRAY_TEX_UV]:
				circumference.x = minf(circumference.x, uv.x)
				circumference.y = maxf(circumference.y, uv.x)
			stripes = circumference.is_equal_approx(Vector2(0., 1.)) \
					and mat.get_shader_parameter(&"wool_normal") == Materials.WOOL_NORMAL
		_check(stripes, "Formal trouser stripes need the full authored leg circumference")
	var cloth: Drape = visual._cloth
	var drape := rig.find_bone("LeftDrape")
	var hem := _hem(visual) if visual.body.has_node("GoredSkirt") else []
	for hz in [30, 60, 120]:
		visual.leave_seat()
		var delta: float = 1. / hz
		var driven := false
		var braking := false
		for frame in range(hz * 2):
			var t := frame * delta
			var speed := 1.38 * smoothstep(.0, .31, t) * (1. - smoothstep(1., 1.14, t))
			actor.rotation.y = smoothstep(.35,.89,t) * 1.54
			visual.animate(delta, -actor.basis.z * speed * delta, Vector3.ZERO, true, Vector3.UP, 0., false, actor.stride_scale)
			var angle := rig.get_bone_pose_rotation(drape).get_angle()
			_max_rotation = maxf(angle, _max_rotation)
			driven = driven or angle > .014
			braking = braking or (t > 1. && cloth.correction.x > .001)
			if not hem.is_empty() and frame % 3 == 0:
				_hem_clearance(visual, hem)
			_samples += 1
		_check(driven and braking and cloth.correction.length() < .002, "Real stride, braking and settling at %d Hz, outfit %d" % [hz, outfit])
	visual.character_lod = 2
	visual.animate(.08, Vector3.FORWARD*.09, Vector3.ZERO, true, Vector3.UP, .0, false)
	_check(rig.get_bone_pose_rotation(drape).is_equal_approx(Quaternion.IDENTITY), "Far LOD retains only primary leg weights")
	visual.character_lod = 0
	visual.animate(.06, Vector3.FORWARD*.09, Vector3.ZERO, true, Vector3.UP, .0, false)
	visual.pose_seated()
	_check(rig.get_bone_pose_rotation(drape).is_equal_approx(Quaternion.IDENTITY), "Seat entry clears walking inertia")
	actor.free()


func _run() -> void:
	for outfit in Wardrobe.PRESETS:
		_test_garment(outfit)
	var tint := Color("#a97558")
	var silk := Materials.get_material(tint, Materials.Finish.SILK) as ShaderMaterial
	var felt := Materials.get_material(tint, Materials.Finish.FELT) as ShaderMaterial
	_check(silk == Materials.get_material(tint, Materials.Finish.SILK) and silk.shader == felt.shader
			and silk.get_shader_parameter(&"base_roughness") < felt.get_shader_parameter(&"base_roughness"),
			"Silk and felt share the shader but not their finish")
	_check(Materials.anatomical_skin(tint, 58) == Materials.anatomical_skin(tint, 58)
			and Materials.anatomical_skin(tint, 58) != Materials.anatomical_skin(tint, 22), "Shared, age-banded skin")
	_check(Materials.anatomical_eyes(tint) != Materials.anatomical_hair(tint), "Eye and hair preserve their own UV atlases")
	_check(Patterns.fitted(Patterns.Cut.TUNIC) == Patterns.fitted(Patterns.Cut.TUNIC), "Identical patterns share one mesh")
	_check(_min_clearance > .025 and is_finite(_min_clearance), "Walking hem clears the pavement")
	_check(_samples == Wardrobe.PRESETS.size() * 2 * (30 + 60 + 120), "All authored test poses sampled")
	_check(_max_rotation < .25, "Secondary joint stays within its travel stops")
	print("COSTUME DRAPE: %d outfits, %d samples, max %.4f rad, min walking hem %.4f m, %d failures"
			% [Wardrobe.PRESETS.size(), _samples, _max_rotation, _min_clearance, _failures])
	quit(int(_failures != 0))
