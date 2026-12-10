extends SceneTree

## Converts the MakeHuman export from sam.zip in an isolated Godot project.
## Run with the extracted FBX imported and supply an absolute output directory.

var output := ""
var arm_frames: Array[Basis] = []
var elbows: Array[Vector3] = []
var arm_lengths: Array[float] = []
var head_normals := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		push_error("Supply the destination directory after --.")
		quit(2)
		return
	output = arguments[0].trim_suffix("/")
	var directory := DirAccess.make_dir_recursive_absolute(output)
	if directory != OK:
		push_error("Could not create " + output)
		quit(2)
		return
	output += "/"
	var source_scene := load("res://sam/sam.fbx") as PackedScene
	if source_scene == null:
		push_error("Import sam/sam.fbx in the asset preparation project first.")
		quit(2)
		return
	var model := source_scene.instantiate()
	root.add_child(model)
	var rig := model.find_child("Skeleton3D", true, false) as Skeleton3D
	for side in ["l", "r"]:
		var elbow := rig.get_bone_global_rest(rig.find_bone("lowerarm_" + side)).origin
		var wrist := rig.get_bone_global_rest(rig.find_bone("hand_" + side)).origin
		var index := rig.get_bone_global_rest(rig.find_bone("index_01_" + side)).origin
		var pinky := rig.get_bone_global_rest(rig.find_bone("pinky_01_" + side)).origin
		var down := (wrist - elbow).normalized()
		var lateral := (index - pinky).slide(down).normalized()
		# Thumb points forward, approximately as it does on the legacy wrist sockets.
		var forward := lateral
		var up := -down
		var back := -forward
		var right := up.cross(back)
		arm_frames.append(Basis(right, up, back).transposed())
		elbows.append(elbow)
		arm_lengths.append(elbow.distance_to(wrist))
	var source := model.find_child("male_muscle_13290Mesh", true, false) as MeshInstance3D
	var head := _make_mesh(source.mesh, "head_core", 0).surface_get_arrays(0)
	var positions: PackedVector3Array = head[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = head[Mesh.ARRAY_NORMAL]
	for index in positions.size():
		head_normals[positions[index].snapped(Vector3.ONE * 0.000005)] = normals[index]
	var parts := {
		"face": ["male_muscle_13290Mesh", "face"],
		"neck": ["male_muscle_13290Mesh", "neck"],
		"hair": ["short02Mesh", "portrait"],
		"eyes": ["high-polyMesh", "portrait"],
		"eyebrows": ["eyebrow012Mesh", "portrait"],
		"left_arm": ["male_muscle_13290Mesh", "arm"],
		"right_arm": ["male_muscle_13290Mesh", "arm"],
		"trousers": ["male_casualsuit06Mesh", "trousers"],
	}
	for key: String in parts:
		var part := model.find_child(parts[key][0], true, false) as MeshInstance3D
		var mesh := _make_mesh(part.mesh, parts[key][1], int(key == "right_arm"))
		print(key, " ", mesh.get_aabb(), " ", mesh.surface_get_array_index_len(0) / 3)
		if ResourceSaver.save(mesh, output + key + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
	var textures := {
		"skin": ["middleage_lightskinned_male_diffuse", 1536],
		"hair": ["short02_diffuse", 1024],
		"eyes": ["blue_eye", 512],
		"eyebrows": ["eyebrow012", 512],
	}
	for key: String in textures:
		var image := Image.load_from_file(ProjectSettings.globalize_path("res://sam/textures/" + textures[key][0] + ".png"))
		image.resize(textures[key][1], textures[key][1], Image.INTERPOLATE_LANCZOS)
		if image.save_png(output + key + "_albedo.png") != OK:
			quit(1)
			return
	quit()

func _make_mesh(mesh: Mesh, region: String, arm: int) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var unique := {}
	var trouser_vertices := _trouser_vertices(positions, indices) if region == "trousers" else {}
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for triangle in range(0, indices.size(), 3):
		var center := (positions[indices[triangle]] + positions[indices[triangle + 1]] + positions[indices[triangle + 2]]) / 3.0
		if region == "trousers" and not trouser_vertices.has(positions[indices[triangle]].snapped(Vector3.ONE * 0.0001)):
			continue
		if region == "face" and center.y < 16.46:
			continue
		if region == "neck" and center.y >= 16.46:
			continue
		if region in ["neck", "head_core"] and center.y < 16.46 \
				and (center.y < 15.05 or absf(center.x - 0.007) > 1.35):
			continue
		if region == "arm":
			var local := arm_frames[arm] * (center - elbows[arm])
			if signf(center.x) != (1.0 if arm == 0 else -1.0) or local.y > 0.17 or local.y < -5.20 or absf(center.x) < 3.18:
				continue
		for corner in 3:
			var index := indices[triangle + corner]
			if not unique.has(index):
				var point := positions[index]
				if region == "arm":
					point = arm_frames[arm] * (point - elbows[arm])
					point *= Vector3(0.094, 0.222 / arm_lengths[arm], 0.094)
					# Curl the distal fingers toward the palm and align the grip origin.
					var fingers := 1.0 - smoothstep(-0.355, -0.273, point.y)
					var outside := -1.0 if arm == 0 else 1.0
					point.y += fingers * 0.036
					point.x += outside * fingers * 0.007
					point.z += (1.0 - smoothstep(-0.281, -0.216, point.y)) * 0.019
					var under_cuff := smoothstep(-0.080, 0.012, point.y)
					point.x *= 1.0 - under_cuff * 0.20
					point.z *= 1.0 - under_cuff * 0.18
				elif region == "trousers":
					point = _trouser_point(point)
				else:
					point = Vector3(-(point.x - 0.007) * 0.100, (point.y - 15.55) * 0.096, -(point.z - 0.14) * 0.097)
					var base_neck := 1.0 - smoothstep(0.037, 0.090, point.y)
					var neck_width := 1.0 - 0.16 * (1.0 - smoothstep(0.081, 0.123, point.y))
					point.x *= neck_width * (1.0 - base_neck * 0.46)
					point.z = lerpf(point.z, point.z * 0.78 - 0.004, base_neck)
					point.y -= base_neck * 0.021
				tool.set_uv(uv[index])
				tool.add_vertex(point)
				unique[index] = unique.size()
			tool.add_index(unique[index])
	var base := tool.commit().surface_get_arrays(0)
	base[Mesh.ARRAY_NORMAL] = _smooth_normals(base)
	if region in ["face", "neck"]:
		var updated: PackedVector3Array = base[Mesh.ARRAY_NORMAL]
		var vertices: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
		for index in vertices.size():
			updated[index] = head_normals.get(vertices[index].snapped(Vector3.ONE * 0.000005), updated[index])
		base[Mesh.ARRAY_NORMAL] = updated
	if region != "face":
		if region == "trousers":
			_bind_trousers(base)
		elif region == "arm":
			_bind_hand(base)
		var mesh_out := ArrayMesh.new()
		mesh_out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base)
		return mesh_out
	var closed := PackedVector3Array(base[Mesh.ARRAY_VERTEX])
	for i in closed.size():
		var vertex := closed[i]
		var eye_x := absf(vertex.x)
		var lid := smoothstep(0.017, 0.025, eye_x) * (1.0 - smoothstep(0.045, 0.055, eye_x))
		lid *= smoothstep(0.174, 0.181, vertex.y) * (1.0 - smoothstep(0.194, 0.200, vertex.y))
		lid *= 1.0 - smoothstep(-0.115, -0.092, vertex.z)
		var crease := 0.183 + 0.12 * (eye_x - 0.031)
		closed[i].y = lerpf(vertex.y, crease, lid)
		closed[i].z -= lid * 0.002
	var morph: Array = []
	morph.resize(Mesh.ARRAY_MAX)
	morph[Mesh.ARRAY_VERTEX] = closed
	morph[Mesh.ARRAY_NORMAL] = base[Mesh.ARRAY_NORMAL]
	var face := ArrayMesh.new()
	face.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	face.add_blend_shape("Blink")
	face.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, [morph])
	return face

func _smooth_normals(arrays: Array) -> PackedVector3Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var smooth := {}
	var keys := PackedVector3Array()
	for vertex in points:
		keys.append(vertex.snapped(Vector3.ONE * 0.000005))
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var face := (points[c] - points[a]).cross(points[b] - points[a])
		for index in [a, b, c]:
			var key := keys[index]
			smooth[key] = (smooth.get(key, Vector3.ZERO) as Vector3) + face
	var normals := PackedVector3Array()
	for i in points.size():
		var normal: Vector3 = smooth.get(keys[i], Vector3.ZERO)
		normals.append(normal.normalized() if not normal.is_zero_approx() else Vector3.UP)
	return normals

func _trouser_point(point: Vector3) -> Vector3:
	var h := point.y
	var y := 0.108 + (h - 0.687338) * 0.0802 if h < 5.688222 else 0.509 + (h - 5.688222) * 0.100
	var spread := lerpf(0.059, 0.017, smoothstep(1.0, 7.5, h))
	var x := -point.x * 0.089 + signf(point.x) * spread * smoothstep(0.0, 1.25, absf(point.x))
	var z := -point.z * lerpf(0.091, 0.083, smoothstep(0.944, 1.06, y)) + 0.017
	# Press the wool into a crease above the knee while retaining the original knee fold.
	z -= 0.006 * (1.0 - smoothstep(0.003, 0.069, absf(absf(x) - 0.106))) * smoothstep(0.105, 0.19, y) * (1.0 - smoothstep(0.69, 0.90, y)) * float(z < 0.0)
	return Vector3(x, y, z)

func _trouser_vertices(points: PackedVector3Array, indices: PackedInt32Array) -> Dictionary:
	var neighbors := {}
	var seed := Vector3.ZERO
	for i in range(0, indices.size(), 3):
		for edge in 3:
			var a := points[indices[i + edge]].snapped(Vector3.ONE * 0.0001)
			var b := points[indices[i + (edge + 1) % 3]].snapped(Vector3.ONE * 0.0001)
			if not neighbors.has(a):
				neighbors[a] = []
			if not neighbors.has(b):
				neighbors[b] = []
			neighbors[a].append(b)
			neighbors[b].append(a)
			if a.y < 1.0:
				seed = a
	var pending := [seed]
	var visited := {}
	while not pending.is_empty():
		var next: Vector3 = pending.pop_back()
		if visited.has(next):
			continue
		visited[next] = true
		pending.append_array(neighbors[next])
	return visited

func _bind_trousers(arrays: Array) -> void:
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var hip := smoothstep(0.82, 1.035, point.y)
		var right := smoothstep(-0.027, 0.027, point.x)
		var shin := (1.0 - smoothstep(0.43, 0.59, point.y)) * (1.0 - hip)
		var thigh := 1.0 - hip - shin
		bones.append_array(PackedInt32Array([0, 1, 2, 4 if point.x > 0 else 3]))
		weights.append_array(PackedFloat32Array([hip, thigh * (1.0 - right), thigh * right, shin]))
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights

func _bind_hand(arrays: Array) -> void:
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var forearm := smoothstep(-0.249, -0.204, point.y)
		var fingers := (1.0 - forearm) * (1.0 - smoothstep(-0.324, -0.284, point.y))
		bones.append_array(PackedInt32Array([0, 1, 2, 0]))
		weights.append_array(PackedFloat32Array([forearm, 1.0 - forearm - fingers, fingers, 0.0]))
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
