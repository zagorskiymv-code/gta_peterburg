extends RefCounted
## Bridge-only kinematic running gear. Walls/ceilings still see the original upper hull;
## four tyres, not its long flat bumper-to-bumper bottom, support the chassis on the deck.
const Model = preload("res://scripts/vehicles/victoria_model.gd")
const Suspension = preload("res://scripts/vehicles/vehicle_suspension.gd")
const BELLY := 0.26

var active := false
var grade := Basis.IDENTITY
var _hull: CollisionShape3D
var _original: Shape3D
var _original_pose: Transform3D
var _raised: Shape3D
var _raised_pose: Transform3D
var _wheels: Array[CollisionShape3D] = []
var _hubs := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])

func configure(hull: CollisionShape3D) -> void:
	_hull = hull
	_original = hull.shape
	_original_pose = hull.transform

func reset(model: Model) -> void:
	if not active: return
	active = false
	grade = Basis.IDENTITY
	model.basis = Basis.IDENTITY
	_hull.shape = _original
	_hull.transform = _original_pose
	for w in _wheels: w.disabled = true
	for i in 4:
		model._pivots[i].position = _rest(model, i)

func _create_shapes(car: CharacterBody3D, model: Model) -> void:
	_raised_pose = _original_pose
	if _original is BoxShape3D:
		var b := BoxShape3D.new()
		b.size = (_original as BoxShape3D).size - Vector3.UP * BELLY
		_raised_pose.origin.y += BELLY * 0.5
		_raised = b
	elif _original is ConvexPolygonShape3D:
		var c := ConvexPolygonShape3D.new()
		var p := (_original as ConvexPolygonShape3D).points.duplicate()
		for i in p.size(): p[i].y = maxf(p[i].y, BELLY - _original_pose.origin.y)
		c.points = p
		_raised = c
	else:
		return
	for i in 4:
		var wheel := CollisionShape3D.new()
		var tyre := CylinderShape3D.new()
		tyre.radius = model._radii[i]
		tyre.height = 0.075 if not model.racing else 0.10
		wheel.name = "BridgeTyre%d" % i
		wheel.shape = tyre
		wheel.disabled = true
		car.add_child(wheel)
		_wheels.append(wheel)

func _rest(model: Model, i: int) -> Vector3:
	return Vector3(Model.TRACK * (-1 if i % 2 == 0 else 1), model._radii[i],
			model.front_axle() if i < 2 else model.rear_axle())

func update(car: CharacterBody3D, model: Model, road: Suspension) -> void:
	if not road.has_bridge_support or road.floor_hits != 4:
		# Don't replace the individual contact patches by a long flat floor at
		# a deck edge or during takeoff. Unsupported tyres continue to fall
		# under gravity; switch back only when ordinary ground is reacquired.
		if not active or (not road.has_bridge_support and road.floor_hits >= 3):
			reset(model)
		return
	if _wheels.is_empty(): _create_shapes(car, model)
	if _wheels.is_empty(): return
	# Least-squares longitudinal / crossfall at the four real tyre footprints.
	# Ray heights sample a rectangle in the yaw frame, NOT the ends of the bumper.
	var p := road.points
	var dz := (p[2].y + p[3].y - p[0].y - p[1].y) / (2.0 * model.wheelbase())
	var dx := (p[1].y + p[3].y - p[0].y - p[2].y) / (4.0 * Model.TRACK)
	var up := Vector3(-dx, 1, -dz).normalized()
	if up.y < cos(car.floor_max_angle):
		reset(model)
		return
	grade = Basis.looking_at(Vector3(0, -dz, -1), up)
	var mean_offset := 0.0
	for i in 4:
		var hub := grade * _rest(model, i)
		var n := road.normals[i]
		var radial := model._radii[i] * sqrt(maxf(0.0, 1.0 - pow(n.dot(car.global_basis * grade.x), 2)))
		var lift := (radial - n.dot(car.to_global(hub) - p[i])) / n.y
		_hubs[i] = hub + Vector3.UP * lift
		mean_offset += lift * 0.25
	if not active: _hull.shape = _raised
	active = true
	model.basis = grade
	_hull.transform = Transform3D(grade, Vector3.ZERO) * _raised_pose
	for i in 4:
		# Remove common displacement: only engine gravity, collision & floor snapping
		# can move the car vertically. Never glue airborne cars onto a distant deck.
		_hubs[i].y -= mean_offset
		var pivot := model._pivots[i]
		var wheel_basis := grade * Basis(Vector3.UP, pivot.rotation.y) * Basis(Vector3.BACK, PI * 0.5)
		_wheels[i].transform = Transform3D(wheel_basis, _hubs[i])
		if _wheels[i].disabled: _wheels[i].disabled = false
		# Body bob is relative to the deck; never apply grade twice.
		road.offsets[i] = (grade.inverse() * _hubs[i]).y - model._radii[i]

func pose_wheels(model: Model) -> void:
	if active:
		var inv := grade.transposed()
		for i in 4: model._pivots[i].position = inv * _hubs[i]
