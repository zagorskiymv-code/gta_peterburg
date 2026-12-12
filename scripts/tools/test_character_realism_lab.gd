extends SceneTree

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_character_realism_lab.gd
## The same fixture also exercises the two lab scripts copied to the previous checkout.
const Lab := preload("res://scripts/tools/character_realism_lab.gd")
var errors := 0
var lab: Lab


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, reason: String) -> void:
	if not ok:
		errors += 1
		push_error(reason)


func _choose(picker: OptionButton, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)


func _frames(ticks: int) -> void:
	for tick in ticks:
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://scenes/tools/character_realism_lab.tscn")
	await scene_changed
	lab = current_scene
	lab.overlay.debug = true
	for role in lab._role.item_count:
		_choose(lab._role, role)
		await _frames(5)
		_expect(lab.actor.is_on_floor() and lab.overlay.rig.get_bone_count() >= 23, "Grounded skinned role %d" % role)
		_expect(lab.camera == root.get_camera_3d() and lab.overlay.collider.shape is CapsuleShape3D,
				"Role %d live capsule and camera" % role)
		if role > 0 and role < 14:
			_expect(int(lab.actor.get("outfit")) == role, "Live lineup costume by index")
		if lab.visual.has_method("locomotion_snapshot"):
			_expect(lab.overlay.stats.has_all(["state","phase","contacts","targets","center","velocity"]),
					"Live IK and COM diagnostics")
	_choose(lab._role, 7)
	lab._identity.value = 72
	_expect(lab.actor.get("variation_seed") == 72, "Selected seed reached the citizen")
	if not lab._next_face.disabled:
		var face: int = lab.visual.get("appearance").face_id
		lab._next_shape(true)
		_expect(lab.visual.get("appearance").face_id != face, "Change the production face via seed")
		var build: int = lab.visual.get("appearance").build_id
		lab._next_shape(false)
		_expect(lab.visual.get("appearance").build_id != build, "Change the production body via seed")
		var identity: int = lab.visual.get("appearance").seed_value
		lab._spawn()
		_expect(lab.visual.get("appearance").seed_value == identity, "Restart preserves chosen seed")
	if lab.actor.has_method("set_preview_lod"):
		for tier in 4:
			_choose(lab._level, tier)
			await _frames(2)
			_expect(lab.visual.get("character_lod") == tier, "Live LOD %d" % tier)
		_choose(lab._level, 0)
		for gait in 9:
			_choose(lab._gait, gait + 1)
			_expect(lab.actor.get("gait_profile").kind == gait, "Gait %d" % gait)
	for mode in lab._light.item_count:
		_choose(lab._light, mode)
		_expect(lab.get_node("Gas").visible == (mode in [1, 3]), "Local lighting %d" % mode)
	for view in lab._view.item_count:
		_choose(lab._view, view)
		_expect(lab.camera.transform.is_finite(), "Camera %d" % view)
	for action in lab._move.item_count:
		_choose(lab._move, action)
		await _frames(154)
		_expect(lab.actor.position.is_finite() and lab.actor.position.y >= -0.02, "Motion %d supported" % action)
		if action == 4:
			_expect(-lab.visual.global_basis.z.normalized().dot(Vector3.RIGHT) > 0.94, "Turn 90")
		if action == 5:
			_expect(-lab.visual.global_basis.z.normalized().dot(Vector3.BACK) > 0.85, "Turn 180")
		if action == 3:
			_expect(lab.actor.velocity.length() < 0.01, "Braking interval reached")
	_choose(lab._role, 0)
	_choose(lab._move, 1)
	for support in 4:
		_choose(lab._surface, support)
		await _frames(314)
		_expect(lab.actor.position.z < -5.2 and lab.actor.is_on_floor(),
				"Jolt traverse support %d: %s" % [support, lab.actor.position])
		if support in [1, 2]:
			_expect(absf(lab.actor.position.y - 1.12) < 0.02, "Upper landing %d" % support)
	# Godot's dummy mixer runs in wall time even with --fixed-fps. Drain any
	# final contact sample before closing the audio context.
	lab._paused = true
	var end := Time.get_ticks_msec() + 750
	while Time.get_ticks_msec() < end:
		await process_frame
	print("CHARACTER REALISM LAB: %d roles, %d moves, %d surfaces, %d failures" %
			[lab._role.item_count, lab._move.item_count, lab._surface.item_count, errors])
	quit(int(errors != 0))
