extends SceneTree
## Report potentially conflicting surface owners in the ordinary district.
## This is a discovery tool, not a pass/fail gate: review residuals as intentional
## crossings/terraces or true conflicts before changing any geometry.
## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/audit_road_overlays.gd

const PAVING := preload("res://materials/cobblestone.gdshader")
const ROAD_NAMES := ["lane", "road", "street", "approach", "drive", "junction", "link", "bend", "main", "carriageway"]
const PEDESTRIAN_NAMES := ["walk", "footway", "flagstone", "curb", "quaycollision", "lawn", "garden", "ramp"]

func _initialize() -> void:
	call_deferred("_probe")

func _probe() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene")) != OK:
		quit(2)
		return
	await scene_changed
	await physics_frame
	var space := (current_scene as Node3D).get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	# StreetProfiles replaces the old shader on 23 of the original road strips.
	# Use the built survey rather than guessing from a shader or treating every
	# surface named e.g. CrossStreetFlagstones as the underlying carriageway.
	var survey: Dictionary = current_scene.get_meta(&"ap4_street_survey", {})
	var surfaces: Dictionary = survey.get("surfaces", {})
	var roads := 0
	var probes := 0
	var pairs := 0
	for mesh: MeshInstance3D in current_scene.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh is BoxMesh or "BackgroundCity" in str(mesh.get_path()):
			continue
		if not _has_word(str(mesh.name), ROAD_NAMES):
			continue
		var profile: StringName = surfaces.get(str(current_scene.get_path_to(mesh)), &"")
		if profile == &"walk":
			continue
		var material := mesh.material_override as ShaderMaterial
		if profile == &"" and (not material or material.shader != PAVING):
			continue
		# Current authored rectangular roads are axis-aligned. Use local coordinates
		# so a future rotation of a road won't put the probe outside its footprint.
		var bounds := mesh.get_aabb()
		var tr := mesh.global_transform
		var width_x := tr.basis.x.length() * bounds.size.x
		var width_z := tr.basis.z.length() * bounds.size.z
		if (tr * bounds).end.y > 0.8 or minf(width_x, width_z) < 1.5:
			continue
		roads += 1
		var along_x := width_x > width_z
		var length := maxf(width_x, width_z)
		var contacts := {}
		for i in maxi(1, ceili(length / 0.5)):
			var along := minf(0.5 * i + 0.25, (0.5 * i + length) * 0.5) / length - 0.5
			for lateral: float in [-0.26, 0.0, 0.26]:
				var local := bounds.get_center()
				local.x += (along if along_x else lateral) * bounds.size.x
				local.z += (lateral if along_x else along) * bounds.size.z
				local.y = bounds.end.y
				var sample := tr * local
				query.from = sample + Vector3.UP * 0.5
				query.to = sample - Vector3.UP * 0.1
				probes += 1
				var hit := space.intersect_ray(query)
				if hit.is_empty():
					continue
				var collider_name := str(hit.collider.name).rstrip("0123456789")
				if not _has_word(collider_name, PEDESTRIAN_NAMES):
					continue
				# A GardenLane is another road, not a lawn; same-family matches
				# are not evidence of a conflicting owner.
				if collider_name.trim_suffix("Collision") == str(mesh.name).rstrip("0123456789") or collider_name == "GardenLaneCollision":
					continue
				if not contacts.has(collider_name):
					contacts[collider_name] = {"samples": 0, "first": [sample.x, sample.z]}
				contacts[collider_name].samples += 1
				contacts[collider_name].last = [sample.x, sample.z]
		for owner_name in contacts:
			pairs += 1
			print("ROAD OVERLAY ", mesh.get_path(), " / ", owner_name, ": ", JSON.stringify(contacts[owner_name]))
	print("ROAD OVERLAY DISCOVERY: %d strips, %d samples, %d candidate pairs" % [roads, probes, pairs])
	quit(0)

func _has_word(label: String, words: Array) -> bool:
	var lower := label.to_lower()
	for word: String in words:
		if word in lower:
			return true
	return false
