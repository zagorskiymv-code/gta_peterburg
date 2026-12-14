extends CharacterBody3D

const Motion := preload("res://scripts/world/landmarks/atlas_motion.gd")
const Audio := preload("res://scripts/audio/audio_manager.gd")
const Player := preload("res://scripts/player/player_controller.gd")

# Reuse the game's swept hand and shot queries without treating granite as flesh.
class Stone extends "res://scripts/combat/health_component.gd":
	signal struck(player: CharacterBody3D)

	func apply_damage(amount: int, _reason: StringName = &"damage", source: Node = null,
			_direction: Vector3 = Vector3.ZERO) -> bool:
		if amount > 0 and source is Player and not source.is_dead:
			struck.emit(source)
		return false

var home: Transform3D
var rig: Motion
var delay: float
var speed: float
var phase: float
var run := 0.0
var swing := -1.0
var cooldown := 0.0
var hand := 1.0
var landed := false
var connected := false
var _targets: Array[CollisionShape3D] = []
var _leap_side := 0.0
var _body: CollisionShape3D

func setup(placement: Transform3D, index: int, wake: Callable) -> void:
	home = placement.orthonormalized()
	transform = home
	delay = (index * 3 % 7) * 0.028
	speed = 3.7 + 0.15 * (index % 5)
	phase = index * 2.4
	hand = -1.0 if index % 2 else 1.0
	collision_layer = 4
	collision_mask = 0
	floor_snap_length = 0.32
	var health := Stone.new()
	health.name = "Health"
	health.struck.connect(wake)
	add_child(health)
	# Separate legs, torso and arms leave the openings around the head clear.
	for s in [-1, 1]:
		_target(Vector3(s * 0.18, 0.72, 0.04), Vector3(0.32, 1.44, 0.46))
		_target(Vector3(s * 0.51, 2.77, 0.05), Vector3(0.31, 0.56, 0.3))
		_target(Vector3(s * 0.34, 3.16, 0.05), Vector3(0.45, 0.31, 0.25))
	_target(Vector3(0, 2.0, 0), Vector3(0.66, 1.24, 0.49))
	_target(Vector3(0, 2.82, 0.2), Vector3(0.37, 0.56, 0.49))
	_body = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.44
	capsule.height = 2.94
	_body.shape = capsule
	_body.position.y = 1.47
	_body.disabled = true
	add_child(_body)


func _target(center: Vector3, size: Vector3) -> void:
	var part := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	part.shape = box
	part.position = center
	_targets.append(part)
	add_child(part)


func awaken(material: Material) -> void:
	for part in _targets:
		part.disabled = true
	if not rig:
		rig = Motion.new()
		rig.scale.x = 0.925
		add_child(rig)
		rig.setup(material)
	rig.show()
	cooldown = delay * 4.0
	phase = get_index() * 2.4


func sleep() -> void:
	rig.hide()
	transform = home
	velocity = Vector3.ZERO
	_body.disabled = true
	collision_mask = 0
	for part in _targets:
		part.disabled = false
	run = 0.0
	swing = -1.0
	landed = false


func advance(time: float, dt: float, target: Player, others: Array, can_hit: bool) -> bool:
	var t := time - delay
	var lift := smoothstep(0.0, 0.34, t)
	var release := smoothstep(0.24, 0.91, t)
	var spring := smoothstep(0.28, 0.5, t) * (1.0 - smoothstep(0.5, 0.68, t))
	if t < 1.15:
		var leap := clampf((t - 0.50) / 0.65, 0, 1)
		# A player close enough to punch the statue may stand in its jump arc.
		if leap == 0.0:
			var local := home.inverse() * get_parent_node_3d().to_local(target.global_position)
			_leap_side = 0.0
			if local.z > 0.0 and local.z < 2.7 and absf(local.x) < 0.7:
				_leap_side = -0.85 if local.x > 0 else 0.85
		position = home * Vector3(_leap_side * sin(PI * leap), 0, 1.95 * leap)
		position.y += leap * (0.82 - 1.94 * leap)
		rig.animate(lift, release, spring, phase, 0.18 * sin(PI * leap), hand, 0, 0, 0)
		return false
	if not landed:
		landed = true
		collision_mask = 1 | 2 | 4 | 8
		_body.disabled = false
		Audio.instance.play_event(&"body", self, global_position, -3, &"Combat", 12, 0.52)
	var offset := (target.global_position - global_position).slide(Vector3.UP)
	var distance := offset.length()
	var direction := offset.normalized()
	var recoil := 1.0 - smoothstep(1.15, 1.48, t)
	# Clear the end of the slab and the east lamp before turning inward.
	if absf(home.basis.z.x) > 0.9 and position.z < 16.25 and offset.z > 1.0 and distance > 1.6:
		var corner := Vector3(8.52 if home.origin.x > 0 else -7.32, position.y, 16.5)
		direction = (corner - position).normalized()
	cooldown -= dt
	if swing < 0:
		rotation.y = rotate_toward(rotation.y, atan2(direction.x, direction.z), 5.2 * dt)
		if distance < 1.58 and cooldown <= 0 and t > 1.58 and global_basis.z.dot(direction) > 0.91:
			swing = 0.0
			connected = false
			hand *= -1.0
	var seek := direction * clampf((distance - 1.16) * 2.3, 0, 1)
	for other: CharacterBody3D in others:
		if other == self:
			continue
		var away := (global_position - other.global_position).slide(Vector3.UP)
		var gap := away.length()
		if gap < 1.52:
			seek += away.normalized() * (1.52 - gap) * 1.35
	var goal := seek.limit_length() * speed if swing < 0 and t > 1.4 else Vector3.ZERO
	var planar := velocity.slide(Vector3.UP).move_toward(goal, dt * 14.0)
	velocity = planar + Vector3.UP * (minf(velocity.y, 0.0) - 18.0 * dt)
	var previous := position
	move_and_slide()
	var distance_moved := (position - previous).slide(Vector3.UP).length()
	run = move_toward(run, clampf(distance_moved / (speed * dt), 0, 1), dt * 5)
	var old_phase := phase
	phase += distance_moved * TAU / 3.2
	if floori(old_phase / PI) != floori(phase / PI):
		Audio.instance.play_event(&"body", self, global_position, -10, &"Footsteps", 6, 0.61)
	if swing >= 0:
		swing += dt
		if swing >= 0.31 and swing - dt < 0.31:
			Audio.instance.play_event(&"swing", self, global_position, -3, &"Combat", 14, 0.65)
		if swing > 0.93:
			swing = -1
			cooldown = 0.66 + delay
	var wind := smoothstep(0, 0.29, swing) * (1.0 - smoothstep(0.29, 0.47, swing))
	var strike := smoothstep(0.3, 0.53, swing) * (1.0 - smoothstep(0.58, 0.92, swing))
	rig.animate(lift, release, recoil, phase, run, hand, wind, strike, sin(3 * time + delay * 28))
	if strike < 0.88 or connected or not can_hit:
		return false
	var fist := rig.to_global(rig.fist)
	var chest := target.global_position + Vector3.UP * 1.38
	if fist.distance_to(chest) > 0.62:
		return false
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.65, chest, 1 | 2 | 4 | 8, [get_rid()])
	if get_world_3d().direct_space_state.intersect_ray(ray).get("collider") != target:
		return false
	connected = true
	if target.health.apply_damage(2, &"unarmed", self, direction):
		Audio.instance.play_event(&"body", self, fist, 2, &"Combat", 20, 0.76)
		return true
	return false
