extends SceneTree

## Scene-level companion to test_human_anatomy.gd. Do not spawn a synthetic
## population or pin randomize(): two ordinary city loads must cast the same people.
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var previous := {}
	for load_index in 2:
		change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
		await scene_changed
		# Finish deferred actor and bicycle placement before unloading this scene.
		for frame in 6:
			await physics_frame
		var roster := {}
		var faces := {}
		var bodies := {}
		var looks := {}
		var shells := {}
		var materials := {}
		var students := 0
		var all_vertices := 0
		var stored_vertices := 0
		var actors := get_nodes_in_group(&"street_citizens")
		for npc: Citizen in actors:
			var character := npc.visual.appearance
			if npc.visual.upper_body.has_node("UniversityCollar"):
				_check(character.age == 22 and npc.visual._portrait_root.has_node("ColoredCapBand")
						and npc.visual.body.has_node("CoatSkirts"), "University outfit incomplete")
				students += 1
				if load_index == 0:
					print("STUDENT: ", npc.name, " seed=", character.seed_value)
			var appearance := [character.face_id, character.build_id, character.skin,
					character.hair, character.iris, character.age]
			var key := current_scene.get_path_to(npc)
			faces[character.face_id] = true
			bodies[character.build_id] = true
			looks[appearance] = true
			var garment := npc.visual.get_node("HumanoidSkeleton/TailoredCostume") as MeshInstance3D
			var vertices := 0
			for slot in garment.mesh.get_surface_count():
				vertices += garment.mesh.surface_get_array_len(slot)
				var material := garment.get_active_material(slot)
				_check(material != null, "Missing live surface %s %d" % [key, slot])
				materials[material] = true
			all_vertices += vertices
			if not shells.has(garment.mesh):
				stored_vertices += vertices
				shells[garment.mesh] = true
			roster[key] = [appearance, character.seed_value, character.height_scale,
					npc.outfit, npc.gait_profile.kind, npc.gait_profile.phase_offset,
					npc.visual.scale, npc.coat_color]
			if load_index:
				_check(previous.get(key, []) == roster[key], "Unstable casting at %s" % key)
		_check(students > 0, "No young clerks in academic dress")
		_check(actors.size() == 96 and roster.size() == actors.size(), "AP4 street roster changed")
		_check(faces.size() == 32 and bodies.size() == 8, "Not all sculpts and builds reach the district")
		_check(looks.size() == actors.size(), "Duplicate street identity (before clothes)")
		_check(shells.size() < actors.size(), "No shared outfits in the actual district")
		print("DISTRICT LOAD %d: residents=%d faces=%d builds=%d looks=%d shells=%d materials=%d" %
				[load_index + 1, actors.size(), faces.size(), bodies.size(), looks.size(), shells.size(), materials.size()])
		print("COSTUME VERTICES: unique meshes=%d per-actor sum=%d" % [stored_vertices, all_vertices])
		previous = roster
	print("HUMAN ROSTER: %d failures" % failures)
	quit(int(failures > 0))
