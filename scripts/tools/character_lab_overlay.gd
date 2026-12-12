extends Control

## Debug data comes from the skinned rig, live Jolt collider and IK solver.
## No extra geometry or draw calls in the district.
var actor: CharacterBody3D
var rig: Skeleton3D
var collider: CollisionShape3D
var camera: Camera3D
var stats: Dictionary
var debug := false
var reference: Texture2D
var wipe := 0.5

const BONE := Color("#9de5ff")
const CAPSULE := Color("#e6be79")
const INK := Color("#101f28")


func track(body: CharacterBody3D, view: Camera3D) -> void:
	actor = body
	camera = view
	collider = actor.get_node("CollisionShape3D")
	rig = actor.get_node_or_null("CharacterVisual/HeroSkeleton")
	if not rig:
		rig = actor.get_node("CharacterVisual/HumanoidSkeleton")
	stats = {}
	queue_redraw()


func _line(a: Vector3, b: Vector3, color: Color, width := 1.4) -> void:
	if not camera.is_position_behind(a) and not camera.is_position_behind(b):
		draw_line(camera.unproject_position(a), camera.unproject_position(b), color, width, true)


func _mark(world: Vector3, color: Color, radius := 4.0) -> void:
	if world.is_finite() and not camera.is_position_behind(world):
		var point := camera.unproject_position(world)
		draw_circle(point, radius + 1.5, INK)
		draw_circle(point, radius, color)


func _draw() -> void:
	if reference:
		draw_texture_rect_region(reference, Rect2(0, 0, size.x * wipe, size.y),
				Rect2(0, 0, reference.get_width() * wipe, reference.get_height()))
		draw_line(Vector2(size.x * wipe, 0), Vector2(size.x * wipe, size.y), CAPSULE, 2.0)
	if not debug or not is_instance_valid(rig):
		return
	var shape := collider.shape as CapsuleShape3D
	var radius := shape.radius
	var half := shape.height * 0.5 - radius
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for side in [-1.0, 1.0]:
			var offset := axis * radius * float(side)
			_line(collider.to_global(offset + Vector3.UP * half), collider.to_global(offset - Vector3.UP * half), CAPSULE)
			var previous := Vector3.ZERO
			for step in 17:
				var angle := PI * step / 16.0
				var y := (half + radius * sin(angle)) * float(side)
				var point := collider.to_global(axis * radius * cos(angle) + Vector3.UP * y)
				if step > 0:
					_line(previous, point, CAPSULE)
				previous = point
	for joint in rig.get_bone_count():
		var parent := rig.get_bone_parent(joint)
		if parent < 0:
			continue
		var a := rig.to_global(rig.get_bone_global_pose(parent).origin)
		var b := rig.to_global(rig.get_bone_global_pose(joint).origin)
		_line(a, b, BONE, 2.0)
		_mark(b, BONE, 2.3)
	if stats.is_empty():
		return
	var center: Vector3 = stats.center
	var tip: Vector3 = center + stats.velocity * 0.25
	_line(center, tip, Color.ORANGE_RED, 3.0)
	_mark(tip, Color.ORANGE_RED)
	_mark(center, Color.GOLD, 6.5)
	for foot: Vector3 in stats.contacts:
		_mark(foot, Color.SPRING_GREEN, 5.0)
	for ankle: Vector3 in stats.targets:
		_mark(ankle, Color.HOT_PINK, 4.0)
