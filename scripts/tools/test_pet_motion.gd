extends SceneTree

const Animal := preload("res://scripts/npc/district_animal.gd")
const Gait := preload("res://scripts/npc/pet_gait.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for cat in [true, false]:
		var animal := Animal.new()
		animal.configure(Vector3.ZERO, cat, Color.SADDLE_BROWN, Color.TAN, 4, 17)
		root.add_child(animal)
		animal.set_physics_process(false)
		var rig := animal._rig
		for label in ["Neck", "LeftEar", "RightEar", "LeftForeCarpus", "RightHindHock"]:
			_check(rig.find_bone(label) >= 0, label)
		var stride := Gait.CAT_STRIDE if cat else Gait.DOG_STRIDE
		animal._activity = Animal.Activity.WALK
		animal._animate(0.6, stride, 0)
		var worst := 0.0
		var highest := 0.0
		for frame in 64:
			animal._animate(1.0 / 120, stride / 64, 0)
			for i in 4:
				var joint := rig.find_bone(rig.LEG_LABELS[i] + "Paw")
				var paw := rig.get_bone_global_pose(joint).origin
				var step := Gait.foot_at(cat, i, animal._phase)
				highest = maxf(highest, paw.y)
				if step.y == 0:
					worst = maxf(worst, absf(paw.y - 0.057))
		print("Cat=", cat, " bones=", rig.get_bone_count(), " stance error=", worst, " peak=", highest)
		_check(worst < 0.012 and highest > 0.11, "Ground contact and lift")
		for pose in [Animal.Activity.SIT, Animal.Activity.WALK, Animal.Activity.LIE]:
			animal._activity = pose
			for i in 40:
				animal._animate(1.0 / 60, 0, 0)
			for bone in rig.get_bone_count():
				_check(rig.get_bone_global_pose(bone).is_finite(), rig.get_bone_name(bone))
		animal.free()
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)
