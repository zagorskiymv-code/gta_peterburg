extends RefCounted

const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const Profile = preload("res://scripts/vehicles/vehicle_physics_profile.gd")

var contacts := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var offsets := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var surfaces: Array[Vector4] = [Vector4.ONE, Vector4.ONE, Vector4.ONE, Vector4.ONE]
var kinds := PackedInt32Array([0, 0, 0, 0])
var points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var floor_hits := 0
var has_bridge_support := false
var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
var normal := Vector3.UP
var bridge_deck: Node3D
var vibration := 0.0
var local_wetness := 0.0
var attitude := Vector3.ZERO
var _rate := Vector3.ZERO
var _phase := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func configure(exclusion: RID) -> void:
	_ray.collision_mask = 1
	_ray.exclude = [exclusion]


func sample(body: CharacterBody3D, spec: Profile, front: float, rear: float, wetness: float, delta: float, running_grade := Basis.IDENTITY) -> void:
	var space := body.get_world_3d().direct_space_state
	var combined := Vector3.ZERO
	bridge_deck = null
	has_bridge_support = false
	floor_hits = 0
	var roughness := 0.0
	var wet_sum := 0.0
	var blend := 1.0 - exp(-delta * 12.0)
	var floor_normal := body.get_floor_normal() if body.is_on_floor() else Vector3.UP
	var incline := floor_normal.slide(Vector3.UP).length()
	# The upright collision hull rides on its high edge on a slope. Account for the
	# missing chassis pitch when probing the two downhill wheels.
	var reach := 0.35 + minf(incline * (spec.wheelbase + 0.65), 0.52)
	var pose := body.global_transform
	var axis := running_grade.y
	var vertical := maxf(axis.y, 0.5)
	var previous_collider: Node3D
	var road := Surface.Kind.COBBLE
	var wheel_wetness := 0.0
	var properties := Vector4.ONE
	for index in 4:
		var x := spec.track_width * (0.5 if index % 2 else -0.5)
		var axle := front if index < 2 else rear
		var base := pose * Vector3(x, 0, axle)
		var probe := base
		# Once the chassis is wheel-supported, cast around its actual local deck plane.
		# The yaw reference stays upright even at a hinge or on a banked road.
		probe.y -= (axis.x * x + axis.z * axle) / vertical
		_ray.from = probe + Vector3.UP * 0.45
		_ray.to = probe - Vector3.UP * reach
		var hit := space.intersect_ray(_ray)
		var contact: bool = not hit.is_empty() and hit.normal.y > 0.65
		if contact and probe.y - float(hit.position.y) > 0.36:
			contact = floor_normal.dot(hit.normal) > 0.92
		var height := -0.14
		if contact:
			floor_hits += 1
			normals[index] = hit.normal
			points[index] = hit.position
			height = clampf(hit.position.y - base.y, -0.18, 0.22)
			combined += hit.normal
			var collider := hit.collider as Node3D
			# The four contacts are still fresh; only the metadata on a
			# repeated collider is shared, and only within this sample.
			if collider != previous_collider:
				previous_collider = collider
				if collider.is_in_group(&"wheel_supported_bridge"):
					has_bridge_support = true
				if collider.has_meta(&"bridge_crest_x"):
					bridge_deck = collider
				road = Surface.identify(collider)
				wheel_wetness = maxf(wetness, float(collider.get_meta(&"surface_wetness"))
						if collider.has_meta(&"surface_wetness") else 0.0)
				properties = Surface.sample(road, wheel_wetness)
			kinds[index] = road
			wet_sum += wheel_wetness
			surfaces[index] = surfaces[index].lerp(properties, blend)
			roughness += surfaces[index].w
		contacts[index] = move_toward(contacts[index], float(contact), delta * 14.0) if contact else 0.0
		offsets[index] = lerpf(offsets[index], height, blend)
	normal = combined.normalized() if not combined.is_zero_approx() else Vector3.UP
	vibration = lerpf(vibration, roughness * 0.25, blend)
	local_wetness = lerpf(local_wetness, wet_sum * 0.25, blend)


func update_body(spec: Profile, acceleration: Vector2, speed: float, delta: float) -> void:
	_phase = fposmod(_phase + speed * 14.0 * delta, TAU)
	var pitch := (offsets[0] + offsets[1] - offsets[2] - offsets[3]) / (2.0 * spec.wheelbase)
	var roll := (offsets[1] + offsets[3] - offsets[0] - offsets[2]) / (2.0 * spec.track_width)
	var bob := sin(_phase) * vibration * minf(speed * 0.004, 0.025)
	var target := Vector3(clampf(pitch + acceleration.x * 0.014, -0.15, 0.15),
			(offsets[0] + offsets[1] + offsets[2] + offsets[3]) * 0.20 + bob,
			clampf(roll + acceleration.y * 0.019, -0.17, 0.17))
	var frequency := spec.spring_frequency
	var steps := maxi(1, ceili(delta * 120.0))
	var dt := delta / steps
	for index in steps:
		_rate += ((target - attitude) * frequency * frequency - _rate * 2.0 * frequency * spec.suspension_damping) * dt
		attitude += _rate * dt


func reset() -> void:
	attitude = Vector3.ZERO
	_rate = Vector3.ZERO
	normal = Vector3.UP
	bridge_deck = null
	vibration = 0.0
	local_wetness = 0.0
	for index in 4:
		contacts[index] = 0.0
		offsets[index] = 0.0
		surfaces[index] = Vector4.ONE
