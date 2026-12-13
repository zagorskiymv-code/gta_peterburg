extends SceneTree

## Inspect the actual NPC patterns after body grading and skeleton assembly.
## godot --headless --fixed-fps 60 --script res://scripts/tools/test_garment_fit.gd
const Actor := preload("res://scenes/npc/citizen_npc.tscn")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
var failures := 0
var checks := 0
var samples := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(reason)


# Ray along the depth axis in UpperBody space, from the outside of the shirt.
func _depth(faces: PackedVector3Array, p: Vector3) -> float:
	var start := Vector3(p.x, p.y, .4 * signf(p.z))
	var end := Vector3(p.x, p.y, 0.)
	var outermost := -INF
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(start, end, faces[i], faces[i+1], faces[i+2])
		if hit != null:
			outermost = maxf(outermost, absf(hit.z))
	return outermost


func _layers(upper: Node3D, part: MeshInstance3D, outer: bool) -> void:
	var coat: MeshInstance3D = upper.get_node("CoatTorso")
	var faces: PackedVector3Array = coat.transform * coat.mesh.get_faces()
	var points: PackedVector3Array = part.transform * part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var count := 0
	var worst := 0.
	for p in points:
		if p.y < .098 or p.y > (.49 if outer else .34):
			continue
		var z := _depth(faces, p)
		if is_finite(z):
			var projection := absf(p.z) - z
			worst = maxf(worst, -projection if outer else projection)
			count += 1
	samples += count
	_check(count >= 8 and worst < .001, "%s wrong side of shell by %.2f mm (%d rays)"
			% [part.name, worst * 1000., count])
	_check(not part.visible, "%s was not folded into the skinned material batch" % part.name)


func _lined(panels: MeshInstance3D) -> void:
	var arrays := panels.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var outside := 0
	var inside := 0
	for i in points.size():
		var p := points[i]
		if p.z > .3 and p.z < .94 and p.y > .1:
			if normals[i].y > .2:
				outside += 1
			elif normals[i].y < -.2:
				inside += 1
	_check(outside >= 8 and inside >= 8, "Back panel missing an outer or inner face at the front vent")


# The side seam can look sound in bind pose and collapse through the
# trouser leg on the coach box. Trace the posed material batch from each
# side, using the same driver pose and bind weights as the renderer.
func _driver(visual: Node3D) -> void:
	visual.pose_seated()
	var rig := visual.get_node("HumanoidSkeleton") as Skeleton3D
	var mesh: Mesh = rig.get_node("TailoredCostume").mesh
	var transforms: Array[Transform3D] = []
	for i in rig.get_bone_count():
		transforms.append(rig.get_bone_global_pose(i) * rig.get_bone_global_rest(i).affine_inverse())
	var hip := rig.get_bone_global_pose(rig.find_bone("Hips")).origin
	var drape := rig.find_bone("LeftDrape")
	var legs := [rig.find_bone("LeftUpperLeg"), rig.find_bone("RightUpperLeg")]
	var hem := PackedVector3Array()
	var trousers := PackedVector3Array()
	for slot in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(slot)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for index in indices:
			var joint := index * 4
			if bones[joint + 1] != drape and bones[joint] not in legs:
				continue
			var p := -hip
			for k in range(joint, joint + 4):
				p += (transforms[bones[k]] * points[index]) * weights[k]
			# Swap X and Z to reuse the depth rays from the side.
			if bones[joint + 1] == drape:
				hem.append(Vector3(p.z, p.y, p.x))
			else:
				trousers.append(Vector3(p.z, p.y, p.x))
	for side in [-1., 1.]:
		for y in [.01, .03, .05]:
			for z in [-.10, -.08, -.06]:
				var ray := Vector3(z, y, side)
				var outer := _depth(hem, ray)
				var inner := _depth(trousers, ray)
				_check(is_finite(inner) and is_finite(outer) and outer > inner, "Driver hip exposed at %s" % ray)
				samples += 1


func _run() -> void:
	var sleeves := {}
	for outfit in Wardrobe.PRESETS:
		var actor := Actor.instantiate()
		actor.name = "Fit%d" % outfit
		actor.outfit = outfit
		actor.variation_seed = 31 + outfit
		root.add_child(actor)
		actor.set_physics_process(false)
		var visual: Node3D = actor.visual
		var upper: Node3D = visual.upper_body
		var sleeve: MeshInstance3D = visual.arms[0].get_node("UpperSleeve")
		sleeves[sleeve.mesh] = true
		var weights: PackedFloat32Array = sleeve.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
		var flexible := 0
		for i in range(0, weights.size(), 4):
			if weights[i] > .05 and weights[i + 1] > .05:
				flexible += 1
		_check(flexible >= 24 and not sleeve.visible, "Sleeve loses elbow blend: %d" % outfit)
		if outfit in [Wardrobe.Outfit.FROCK_COAT, Wardrobe.Outfit.MERCHANT, Wardrobe.Outfit.ELDER]:
			_layers(upper, upper.get_node("Waistcoat"), false)
		if outfit == Wardrobe.Outfit.WORKER:
			for brace in ["WorkSuspenderLeft", "WorkSuspenderRight"]:
				_layers(upper, upper.get_node(brace), true)
			var seat: MeshInstance3D = upper.get_node("CoatHem")
			_check(seat.material_override == visual.legs[0].get_node("Thigh").material_override
					and seat.mesh.get_aabb().position.y > -.13, "Worker wears coat tails under the shirt")
		if outfit == Wardrobe.Outfit.COACHMAN:
			_driver(visual)
		if visual.body.has_node("CoatSkirts"):
			_lined(visual.body.get_node("CoatSkirts"))
		actor.free()
	_check(sleeves.size() >= 5, "Outfits fell back to a single sleeve shape")
	print("GARMENT FIT: %d cuts, %d sleeve shapes, %d shell samples, %d checks, %d failures"
			% [Wardrobe.PRESETS.size(), sleeves.size(), samples, checks, failures])
	quit(int(failures != 0))
