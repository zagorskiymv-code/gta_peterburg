extends MultiMeshInstance3D

## Cosmetic only; the riding controller supplies the same saddle frame as
## the rider. Read the live markers, not the skeleton's deferred pose.
const G = preload("res://scripts/world/district_geometry.gd")
const Anatomy = preload("res://scripts/vehicles/horse_anatomy.gd")
const PER_SIDE := 10

var _head: Node3D
var _grips: Array[Marker3D] = []
var _ankles: Array[Node3D] = []
var _noseband: MeshInstance3D


func fit(head: Node3D, rider: Node3D) -> void:
	_head = head
	name = "RiderTack"
	var leather := G.solid_material(Color("#442d22"))
	_noseband = G.mesh_part(self, "Noseband", Vector3.ZERO, Anatomy.noseband(), leather)
	var finish := G.solid_material(Color.WHITE)
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.64
	material_override = finish
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = BoxMesh.new()
	multimesh.instance_count = PER_SIDE * 2
	multimesh.custom_aabb = AABB(Vector3(-1, 0.35, -1.9), Vector3(2, 2.4, 2.7))
	for i in 2:
		_grips.append(rider.rein_grip(i))
		_ankles.append(rider.ankles[i])
		for j in PER_SIDE:
			var color := Color("#af8751") if j == 1 or j >= 5 else leather.albedo_color
			multimesh.set_instance_color(i * PER_SIDE + j, color.srgb_to_linear())


func sync(seat: Transform3D) -> void:
	var inverse := global_transform.affine_inverse()
	var skull := inverse * _head.global_transform
	_noseband.transform = skull
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var k := i * PER_SIDE
		var bit := skull * Vector3(side * 0.133, -0.281, -0.335)
		var hand := inverse * _grips[i].global_position
		var bend := bit.lerp(hand, 0.54) + Vector3(side * 0.104, -0.041, 0)
		_strip(k, skull * Vector3(side * 0.144, 0.059, -0.070), bit, 0.019)
		_strip(k + 1, bit - skull.basis.x * 0.022, bit + skull.basis.x * 0.022, 0.035)
		_strip(k + 2, bit, bend, 0.012)
		_strip(k + 3, bend, hand, 0.012)
		# Suspend the tread just below the ball of the foot. Both shoulders
		# of the iron flare out so that the leather boot fits between them.
		var ankle := inverse * _ankles[i].global_transform
		var eye := ankle * Vector3(0, 0.046, -0.087)
		var a := ankle * Vector3(-0.072, -0.113, -0.087)
		var b := ankle * Vector3(0.072, -0.113, -0.087)
		var c := ankle * Vector3(-0.070, 0.004, -0.087)
		var d := ankle * Vector3(0.070, 0.004, -0.087)
		_strip(k + 4, seat * Vector3(side * 0.211, -0.098, -0.019), eye, 0.023)
		_strip(k + 5, a, b, 0.021)
		_strip(k + 6, a, c, 0.012)
		_strip(k + 7, b, d, 0.012)
		_strip(k + 8, c, eye, 0.012)
		_strip(k + 9, d, eye, 0.012)


func _strip(index: int, a: Vector3, b: Vector3, width: float) -> void:
	var axis := b - a
	var up := Vector3.RIGHT if absf(axis.normalized().y) > 0.90 else Vector3.UP
	var basis := Basis.looking_at(axis, up).scaled_local(Vector3(width, width, axis.length() + 0.003))
	multimesh.set_instance_transform(index, Transform3D(basis, (a + b) * 0.5))
