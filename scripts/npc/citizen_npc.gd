extends CharacterBody3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
const TownVoices = preload("res://scripts/audio/town_voices.gd")
const VoiceProfile = preload("res://scripts/audio/voice_profile.gd")

@export var voice_profile: VoiceProfile

enum State { IDLE, WALK, WAIT, LOOK_AROUND, TALK, FLEE, YIELD_TRAFFIC }
enum CitizenType { RESIDENT, NOBLE, SOLDIER }
enum Headwear { TYPE_DEFAULT, BOWLER, CAP, BARE }

const CitySchedule = preload("res://scripts/city/citizen_schedule.gd")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const CharacterVisual = preload("res://scripts/player/historical_character_visual.gd")
const HealthComponent = preload("res://scripts/combat/health_component.gd")
const CitizenCombat = preload("res://scripts/npc/citizen_combat.gd")
const CombatProfile = preload("res://scripts/npc/citizen_combat_profile.gd")
const Player = preload("res://scripts/player/player_controller.gd")
const WALK_ACCELERATION := 3.5
const WALK_BRAKING := 4.5
const ALLEY_RENDER_DISTANCE := 130.0
const CROWD_WAKE_DISTANCE := 60.0
const WAYPOINT_TOLERANCE := 0.10
const GaitProfile = preload("res://scripts/npc/gait_profile.gd")
const Spacing = preload("res://scripts/npc/pedestrian_spacing.gd")
const CharacterStep = preload("res://scripts/world/character_step.gd")
const STALL_SECONDS := 2.0
const TALK_DISTANCE := 2.35
const GUNSHOT_RADIUS := 30.0
const OCCUPANT_LAYER := 16
const FLEE_TURNS := [0.0, -0.65, 0.65, -1.30, 1.30, -1.90, 1.90]
const SHADOW_SILHOUETTE := {
	&"CoatShoulders": true, &"CoatTorso": true, &"CoatHem": true, &"CoatSkirts": true,
	&"GoredSkirt": true, &"ShoulderCape": true, &"Skull": true, &"BowlerCrown": true,
	&"SilkTopHat": true, &"CapCrown": true, &"UpperSleeve": true, &"ForeSleeve": true,
	&"Thigh": true, &"TrouserLeg": true, &"BootShaft": true, &"BootUpper": true,
	&"TailoredCostume": true,
}

@export var citizen_type := CitizenType.RESIDENT
@export_range(0.2, 3.5, 0.05, "suffix:m/s") var walk_speed := 1.45
@export_range(0.5, 30.0, 0.5, "suffix:rad/s") var turn_speed := 5.0
## Zero keeps the NPC active at any distance.
@export_range(0.0, 150.0, 1.0, "suffix:m") var activity_radius := 28.0
## Ordered points in world space via Path3D transforms. The last point links back to the first.
## Leave empty for a stationary NPC.
@export var route: Path3D
@export_range(0.0, 60.0, 0.1, "suffix:s") var wait_time := 2.0

@export_group("Appearance")
@export var outfit := Wardrobe.Outfit.DEFAULT
@export var headwear := Headwear.TYPE_DEFAULT
## An alpha of zero uses the clothing palette for the selected citizen type.
@export var coat_color := Color.TRANSPARENT
@export var waistcoat_color := Color.TRANSPARENT
@export var trousers_color := Color.TRANSPARENT

@export_group("Combat")
@export var retaliates := true
@export var combat_profile: CombatProfile = preload("res://resources/combat/citizen_profile.tres")

@onready var visual: CharacterVisual = $CharacterVisual
@onready var health: HealthComponent = $Health

# Populations opt into distance tiers. Bodies and visuals remain in the tree in every tier.
signal city_assault(victim: Node3D, source: Node3D, reason: StringName)

var city_at_home := false
var _city_goal := -2
var _city_speed := 1.0
var _city_talk_distance := TALK_DISTANCE
var _city_hold := 0.0
var _city_gesture_left := 0.0
var _city_gesture_duration := 0.0
var _city_gesture_speaking := false
var _city_look := Vector3.INF
var _conversation_duration := 0.0
var _conversation_starter := false
var _conversation_replied := false
var _conversation_ray := PhysicsRayQueryParameters3D.new()
var _city_pursuit := Vector3.INF
var _city_pursuit_speed := 2.45
# Open itineraries return along the pavement instead of cutting across the block.
var open_itinerary := false
var working_round := false
var occupation_override: CitySchedule
var crowd_lod := false
var _full_simulation_distance := 24.0
var benchmark_skip_animation := false
var benchmark_profile := false
static var benchmark_usec := Vector4i.ZERO
var variation_seed := 0
var _lod_sleeping := false
var _shadow_meshes: Array[MeshInstance3D] = []
var _shadow_enabled := true
var _animation_time := 0.0
var _animation_travel := Vector3.ZERO
var struck_down := false
var _launched := false
var state := State.IDLE
var _waypoint := 0
var _wait_remaining := 0.0
var _observer: Node3D
var _rng := RandomNumberGenerator.new()
var _pace := 1.0
var _direction := 1
var _last_stop := -1
var _laps := 0
var _stalled := 0.0
var _idle_check := 1.0
var _attention_time := 0.0
var _talk_cooldown := 0.0
var _recovery_cooldown := 0.0
var _head_target := 0.0
var _partner: CharacterBody3D
var _probe := KinematicCollision3D.new()
var stride_scale := 1.0
var combat: CitizenCombat
var _vehicle_body: PhysicsBody3D
var _seat_shape: Shape3D
var _seat_shape_position := Vector3.ZERO
var _walking_layer := 4
var _walking_mask := 1
var _yield_left := 0.0
var _yield_direction := Vector3.ZERO
var _flee_left := 0.0
var _flee_probe_left := 0.0
var _flee_origin := Vector3.ZERO
var _flee_motion := Vector3.ZERO
var _fear_floor := PhysicsRayQueryParameters3D.new()
var _spacing := Spacing.new()
var gait_profile: GaitProfile
var _daily_gait: GaitProfile
var _urgent_gait: GaitProfile
var _wardrobe_stride := 1.0
var _pose_stride := 1.0
var _identity := 0
var _preview_lod := -1
var _lod_check := 0.0
var _glance: Node3D
var _traffic_source := Vector3.INF


func _ready() -> void:
	health.died.connect(_on_health_depleted)
	health.damage_taken.connect(_on_damage_taken)
	_observer = get_tree().get_first_node_in_group(&"district_explorer") as Node3D
	add_to_group(&"street_citizens")
	_rng.seed = hash(str(get_path()))
	_pace = _rng.randf_range(0.97, 1.06)
	_idle_check = _rng.randf_range(0.3, 2.4)
	_wait_remaining = wait_time
	var selected := outfit
	if selected == Wardrobe.Outfit.DEFAULT:
		selected = [Wardrobe.Outfit.WORKER, Wardrobe.Outfit.OVERCOAT, Wardrobe.Outfit.SENTRY][citizen_type]
	match selected:
		Wardrobe.Outfit.SENTRY, Wardrobe.Outfit.PATROLMAN, Wardrobe.Outfit.WORKER, Wardrobe.Outfit.COACHMAN:
			visual.shoe_gain_db = 1.2
			visual.shoe_pitch = 0.92
		Wardrobe.Outfit.TOWNSWOMAN, Wardrobe.Outfit.LADY_IN_DRESS, Wardrobe.Outfit.LADY_IN_CAPE:
			visual.shoe_gain_db = -2.0
			visual.shoe_pitch = 1.12
	if variation_seed != 0:
		_vary_clothes(selected)
	var hat := -1 if headwear == Headwear.TYPE_DEFAULT else headwear - 1
	var portrait_seed := variation_seed if variation_seed != 0 else hash(str(name))
	# Vehicle occupants repeat the same node names. Include the fleet slot, not
	# an instance ID, so a released driver and a reloaded driver keep their face.
	if variation_seed == 0 and (name == &"NPCDriver" or name == &"Coachman") and get_parent().get_parent():
		portrait_seed = hash("%s/%s" % [get_parent().get_parent().name, name])
	_identity = portrait_seed
	if voice_profile == null:
		var role := &"street"
		match selected:
			Wardrobe.Outfit.LADY_IN_DRESS, Wardrobe.Outfit.LADY_IN_CAPE, Wardrobe.Outfit.TOWNSWOMAN:
				role = &"townswoman"
			Wardrobe.Outfit.CLERK, Wardrobe.Outfit.FROCK_COAT, Wardrobe.Outfit.OVERCOAT:
				role = &"clerk"
			Wardrobe.Outfit.VENDOR, Wardrobe.Outfit.MERCHANT:
				role = &"vendor"
		voice_profile = TownVoices.cast(role, portrait_seed)
	_wardrobe_stride = Wardrobe.new().dress(visual, selected, hat, coat_color, waistcoat_color, trousers_color, portrait_seed)
	visual.enable_skeletal_visual()
	set_gait_kind(-1)
	_pose_stride = stride_scale
	visual.seed_presence(gait_profile.phase_offset)
	_spacing.configure(self, gait_profile.phase_offset)
	if crowd_lod:
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			if open_itinerary:
				mesh.visibility_range_end = ALLEY_RENDER_DISTANCE
				mesh.visibility_range_end_margin = 8.0
			if mesh.visible and mesh.name in SHADOW_SILHOUETTE:
				_shadow_meshes.append(mesh)
			else:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var capsule := $CollisionShape3D.shape.duplicate() as CapsuleShape3D
	capsule.height *= visual.scale.y
	$CollisionShape3D.shape = capsule
	$CollisionShape3D.position.y = capsule.height * 0.5


func _daily_style() -> GaitProfile.Kind:
	if citizen_type == CitizenType.SOLDIER:
		return GaitProfile.Kind.PARADE
	match outfit:
		Wardrobe.Outfit.SENTRY, Wardrobe.Outfit.PATROLMAN:
			return GaitProfile.Kind.PARADE
		Wardrobe.Outfit.LADY_IN_DRESS, Wardrobe.Outfit.LADY_IN_CAPE, Wardrobe.Outfit.TOWNSWOMAN:
			return GaitProfile.Kind.DRESS
		Wardrobe.Outfit.ELDER:
			return GaitProfile.Kind.ELDERLY
		Wardrobe.Outfit.OVERCOAT:
			return GaitProfile.Kind.OVERCOAT
		Wardrobe.Outfit.WORKER, Wardrobe.Outfit.COACHMAN:
			return GaitProfile.Kind.TIRED if posmod(_identity, 4) == 0 else GaitProfile.Kind.LABOUR
		Wardrobe.Outfit.CLERK:
			return GaitProfile.Kind.BUSINESS
		Wardrobe.Outfit.VENDOR:
			return GaitProfile.Kind.BUSINESS if working_round else GaitProfile.Kind.TIRED
	return GaitProfile.Kind.STROLL


func set_gait_kind(kind: int) -> void:
	var style := _daily_style() if kind < 0 or kind >= GaitProfile.Kind.size() else kind as GaitProfile.Kind
	_daily_gait = GaitProfile.new(style, _identity)
	_set_gait(_daily_gait)


func _set_gait(profile: GaitProfile) -> void:
	gait_profile = profile
	visual.gait_profile = profile
	# Keep a cut-specific allowance: weighted hems can follow a normal walk.
	# Applying the full sprint restriction here forced 170–210 steps/min
	# on Nevsky. Preserve the more restrictive cut for urgent movement.
	var allowance := lerpf(1.0, _wardrobe_stride, 0.22)
	if profile.kind == GaitProfile.Kind.URGENT:
		allowance = _wardrobe_stride
	stride_scale = allowance * profile.stride


func set_preview_lod(level: int) -> void:
	_preview_lod = clampi(level, -1, 3)
	_lod_check = 0.0
	if _preview_lod >= 0:
		_apply_lod(_preview_lod)


func _apply_lod(level: int) -> void:
	if visual.character_lod == level:
		return
	visual.character_lod = level
	visual.set_portrait_lod(level)


func _update_lod(delta: float, distance: float, forced: bool) -> void:
	if _preview_lod >= 0:
		return
	if forced:
		_apply_lod(0)
		return
	_lod_check -= delta
	if _lod_check > 0.0 and distance > 5.0:
		return
	_lod_check = 0.115 + _daily_gait.phase_offset * 0.055
	var camera := get_viewport().get_camera_3d()
	# The normal 15 m preset keeps full pose at 9 m, half at 20 m,
	# and full IK through 15 m. Zoom can promote a large projected figure.
	var apparent := 0.0
	if camera and distance > 5.0:
		var range_to_camera := maxf(camera.global_position.distance_to(global_position), 0.5)
		var height := get_viewport().get_visible_rect().size.y
		apparent = height * 0.875 * visual.scale.y / (range_to_camera * tan(deg_to_rad(camera.fov * 0.5)))
	var margin := 1.1 if visual.character_lod > 0 else 0.0
	var level := 0
	if distance > _full_simulation_distance * 0.6 - margin and apparent < 164.0:
		level = 1
	if distance > _full_simulation_distance + (4.0 if visual.character_lod >= 2 else 5.0) and apparent < 76.0:
		level = 2
	if distance > (43.0 if visual.character_lod == 3 else 46.0) and apparent < 34.0:
		level = 3
	_apply_lod(level)


func seat_in(vehicle: PhysicsBody3D, seat: Vector3) -> void:
	_vehicle_body = vehicle
	var collision := $CollisionShape3D as CollisionShape3D
	_seat_shape = collision.shape
	_seat_shape_position = collision.position
	_walking_layer = collision_layer
	_walking_mask = collision_mask
	var seated := CapsuleShape3D.new()
	seated.radius = 0.21
	seated.height = 0.75
	collision.shape = seated
	collision.position = Vector3(0, 0.39, 0.0)
	collision_layer = OCCUPANT_LAYER
	collision_mask = 0
	position = seat
	set_physics_process(false)
	remove_from_group(&"street_citizens")
	visual.cache_driver_pose = true
	visual.pose_seated()


func vehicle_body() -> PhysicsBody3D:
	return _vehicle_body


func exit_vehicle(ground_parent: Node3D, site: Vector3, danger: Vector3) -> void:
	visual.cache_driver_pose = false
	_vehicle_body = null
	var heading := global_rotation.y
	reparent(ground_parent, true)
	global_rotation = Vector3(0.0, heading, 0.0)
	var collision := $CollisionShape3D as CollisionShape3D
	collision.shape = _seat_shape
	collision.position = _seat_shape_position
	collision_layer = 0
	var motion := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	motion.tween_property(self, "global_position", site, 0.36)
	motion.tween_callback(_finish_vehicle_exit.bind(danger))


func _finish_vehicle_exit(danger: Vector3) -> void:
	visual.leave_seat()
	reset_physics_interpolation()
	if health.is_dead():
		_on_health_depleted(&"firearm", null, global_position - danger)
		return
	collision_layer = _walking_layer
	collision_mask = _walking_mask
	set_physics_process(true)
	add_to_group(&"street_citizens")
	_start_flee(danger, 7.0)


func hear_gunshot(origin: Vector3) -> void:
	if city_at_home:
		return
	if _vehicle_body or health.is_dead() or is_in_group(&"story_contacts") or not is_physics_processing():
		return
	if global_position.distance_squared_to(origin) > GUNSHOT_RADIUS * GUNSHOT_RADIUS:
		return
	_start_flee(origin, 6.5 + _rng.randf_range(0.0, 2.2))


func yield_to_traffic(vehicle_position: Vector3, travel_heading: Vector3) -> void:
	if _vehicle_body or health.is_dead() or is_fleeing() or _yield_left > 0.0 \
			or is_in_group(&"story_contacts") or not is_physics_processing() or (combat and combat.is_active()):
		return
	var side := travel_heading.cross(Vector3.UP).normalized()
	var relative := (global_position - vehicle_position).dot(side)
	_yield_direction = side if relative >= 0.0 else -side
	if not _safe_step_in(_yield_direction):
		_yield_direction = -_yield_direction
		if not _safe_step_in(_yield_direction):
			return
	_end_talk()
	_stalled = 0.0
	_traffic_source = vehicle_position
	_spacing.reset()
	_yield_left = 1.24


func is_fleeing() -> bool:
	return _flee_left > 0.0


func _start_flee(origin: Vector3, duration: float) -> void:
	_spacing.reset()
	_flee_origin = origin
	_flee_left = maxf(_flee_left, duration)
	_flee_probe_left = 0.0
	_end_talk()
	_stalled = 0.0
	if combat:
		combat.disengage()
		visual.set_melee_pose(0, 0.0, 0.0)
		visual.set_melee_reaction(Vector3.ZERO)


func _flee(delta: float) -> Vector3:
	_flee_left = maxf(0.0, _flee_left - delta)
	_flee_probe_left -= delta
	if state != State.FLEE:
		GameAudio.instance.speak(voice_profile, &"danger", self, true)
	state = State.FLEE
	if _flee_probe_left > 0.0:
		return _flee_motion
	_flee_probe_left = 0.22 + _rng.randf_range(0.0, 0.12)
	var away := (global_position - _flee_origin).slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = -global_basis.z
	_flee_motion = Vector3.ZERO
	for turn: float in FLEE_TURNS:
		var candidate := away.rotated(Vector3.UP, turn)
		if not _safe_step_in(candidate):
			continue
		_flee_motion = candidate * (3.45 * _pace)
		break
	return _flee_motion


func _safe_step_in(direction: Vector3) -> bool:
	var step := direction * 1.35
	if direction.is_zero_approx() or test_move(global_transform, step, _probe, 0.01):
		return false
	var ahead := global_position + step
	_fear_floor.collision_mask = 1
	_fear_floor.exclude = [get_rid()]
	_fear_floor.from = ahead + Vector3.UP * 0.37
	_fear_floor.to = ahead - Vector3.UP * 0.38
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(_fear_floor)
	return not floor_hit.is_empty() and floor_hit.normal.y >= 0.68


func _physics_process(delta: float) -> void:
	if city_at_home:
		return
	if _launched:
		_advance_impact_flight(delta)
		return
	var distance := global_position.distance_to(_observer.global_position) if is_instance_valid(_observer) else 0.0
	var phase_start := Time.get_ticks_usec() if benchmark_profile else 0
	if _talk_cooldown > 0.0:
		_talk_cooldown = maxf(0.0, _talk_cooldown - delta)
	if _recovery_cooldown > 0.0:
		_recovery_cooldown = maxf(0.0, _recovery_cooldown - delta)
	# Reuse only the inert result of the idle branch below. Wake on the same
	# tick as before, and keep camera LOD, cooldowns and new stimuli live.
	if _lod_sleeping and distance > CROWD_WAKE_DISTANCE and crowd_lod and activity_radius > 0.0 \
			and not _shadow_enabled and state == State.IDLE and _partner == null \
			and _flee_left <= 0.0 and _yield_left == 0.0 and not _city_pursuit.is_finite() \
			and gait_profile == _daily_gait and (not combat or not combat.is_active()) \
			and is_on_floor() and velocity.length_squared() < 0.0001 and visual.is_motion_settled():
		# A sleeping actor is outside the 5 m immediate LOD-check zone.
		# Only dispatch the camera query on the exact same deadline.
		if _preview_lod < 0:
			if _lod_check > delta:
				_lod_check -= delta
			else:
				_update_lod(delta, distance, false)
		_conversation_duration = 0.0
		_animation_time = 0.0
		_animation_travel = Vector3.ZERO
		return
	var active := _is_active_at(distance)
	if crowd_lod:
		var use_shadows := distance < (36.0 if _shadow_enabled else 29.0)
		if use_shadows != _shadow_enabled:
			_shadow_enabled = use_shadows
			for mesh in _shadow_meshes:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if use_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if crowd_lod and activity_radius > 0.0:
		_lod_sleeping = distance > (CROWD_WAKE_DISTANCE if _lod_sleeping else 68.0)
		active = active and not _lod_sleeping
	var fleeing := is_fleeing()
	var yielding := not fleeing and _yield_left > 0.0
	_yield_left = maxf(0.0, _yield_left - delta)
	var avoiding_danger := fleeing or yielding
	var combat_step := not avoiding_danger and combat != null and combat.is_active()
	_update_lod(delta, distance, combat_step or avoiding_danger or visual.is_damage_reacting() or not crowd_lod)
	if fleeing or _city_pursuit.is_finite():
		if _urgent_gait == null:
			_urgent_gait = GaitProfile.new(GaitProfile.Kind.URGENT, _identity)
		if gait_profile != _urgent_gait:
			_set_gait(_urgent_gait)
	elif gait_profile != _daily_gait:
		_set_gait(_daily_gait)
	var motion := Vector3.ZERO
	if fleeing:
		motion = _flee(delta)
	elif yielding:
		if state != State.YIELD_TRAFFIC:
			GameAudio.instance.speak(voice_profile, &"traffic", self)
		state = State.YIELD_TRAFFIC
		motion = _yield_direction * 1.64
	elif combat_step:
		if not retaliates or is_in_group(&"story_contacts"):
			combat.disengage()
		motion = combat.plan(delta)
		if combat.needs_route_recovery:
			combat.needs_route_recovery = false
			_recover_route()
	elif active:
		motion = _choose_motion(delta)
	else:
		_end_talk()
		state = State.IDLE
		if is_on_floor() and visual.is_motion_settled() and velocity.length_squared() < 0.0001:
			_animation_time = 0.0
			_animation_travel = Vector3.ZERO
			return
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if combat_step:
		combat.melee.apply_push(self, delta)
		horizontal = horizontal.move_toward(motion, WALK_ACCELERATION * delta).limit_length(motion.length())
	else:
		var decelerating := horizontal.dot(motion - horizontal) < 0.0
		var acceleration := WALK_BRAKING if decelerating else WALK_ACCELERATION * gait_profile.response
		if avoiding_danger or horizontal.length_squared() > 5.0:
			acceleration = 8.0
		horizontal = horizontal.move_toward(motion, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity += get_gravity() * delta
	var stepped := combat_step and combat.try_step(horizontal * delta)
	if not combat_step and state == State.WALK and is_on_floor() and (_spacing.step_ahead or _stalled > 0.035):
		stepped = CharacterStep.try_step(self, horizontal * delta, $CollisionShape3D.shape.radius, _probe)
	if benchmark_profile:
		var now := Time.get_ticks_usec()
		benchmark_usec.x += now - phase_start
		phase_start = now
	move_and_slide()
	if stepped:
		apply_floor_snap()
	if benchmark_profile:
		benchmark_usec.y += Time.get_ticks_usec() - phase_start
		benchmark_usec.w += 1
	if active and not avoiding_danger and not combat_step and state == State.WALK:
		var traveled := get_position_delta().dot(motion.normalized())
		_stalled = 0.0 if traveled >= delta * 0.16 else _stalled + delta
	if active and not avoiding_danger and not combat_step and _recovery_cooldown <= 0.0 and ((_stalled >= STALL_SECONDS and not _city_pursuit.is_finite()) or global_position.y < -0.6):
		_recover_route()
	if avoiding_danger or combat_step or active or not visual.is_motion_settled() or not is_on_floor():
		if combat_step and not combat.facing.is_zero_approx():
			_face(combat.facing, delta)
		elif not combat_step and state == State.TALK and is_instance_valid(_partner):
			if _conversation_duration - _attention_time > 0.13:
				_face(_partner.global_position - global_position, delta)
		elif not motion.is_zero_approx():
			_face(horizontal if horizontal.length_squared() > 0.06 else motion, delta)
		elif _city_hold > 0.0 and _city_look.is_finite() and global_position.distance_squared_to(_city_look) < 20.25:
			if _city_gesture_duration - _city_gesture_left > 0.13:
				_face(_city_look - global_position, delta)
		if benchmark_skip_animation:
			return
		_animation_time += delta
		_animation_travel += get_position_delta()
		var stride := 1
		var full_animation := combat_step or avoiding_danger or visual.is_damage_reacting() or not crowd_lod
		if not full_animation and (activity_radius > 0.0 or _preview_lod >= 0):
			stride = 1 if visual.character_lod == 0 else (2 if visual.character_lod == 1 else 4)
		if stride == 1 or posmod(Engine.get_physics_frames() + get_instance_id(), stride) == 0:
			if benchmark_profile:
				phase_start = Time.get_ticks_usec()
			if combat_step:
				combat.animate(visual, _animation_time)
			# Ease a mid-step switch in either direction without changing travel.
			var target_stride := stride_scale
			if combat_step or avoiding_danger:
				target_stride = _wardrobe_stride * gait_profile.stride
			_pose_stride = move_toward(_pose_stride, target_stride, _animation_time * 1.8)
			visual.animate(_animation_time, _animation_travel, Vector3.ZERO, is_on_floor(),
					get_floor_normal() if is_on_floor() else Vector3.UP, velocity.y, fleeing, _pose_stride,
					full_animation or (distance <= _full_simulation_distance and visual.character_lod < 2), false,
					combat_step or visual.is_damage_reacting())
			if combat_step:
				combat.after_motion(visual)
			elif not visual.is_damage_reacting():
				_animate_attention(_animation_time)
			if benchmark_profile:
				benchmark_usec.z += Time.get_ticks_usec() - phase_start
			_animation_time = 0.0
			_animation_travel = Vector3.ZERO


func _on_damage_taken(_amount: int, reason: StringName, source: Node, direction: Vector3) -> void:
	if source is Player and source.is_in_group(&"district_explorer"):
		city_assault.emit(self, source, reason)
	var firearm_hit := reason == &"firearm"
	if firearm_hit and not health.is_dead():
		visual.react_to_damage(direction, true)
	var player := source as Player
	if player == null or health.is_dead() or _vehicle_body or is_fleeing() or not retaliates or not is_physics_processing() \
			or is_in_group(&"story_contacts") or not player.can_be_combat_target() \
			or combat_profile == null or combat_profile.strikes.is_empty():
		return
	if combat == null:
		combat = CitizenCombat.new(self, combat_profile, $CollisionShape3D.shape.radius)
		visual.enable_melee_support()
	if not combat.is_active():
		_end_talk()
		_wait_remaining = 0.0
		_stalled = 0.0
		state = State.IDLE
		_animation_time = 0.0
		_animation_travel = Vector3.ZERO
	combat.provoke(player, direction, not firearm_hit)
	if player.equipment.equipped and reason == player.equipment.equipped.id:
		combat.arm(player.equipment.equipped, visual)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and combat != null:
		combat.disengage()


func _exit_tree() -> void:
	if combat:
		combat.disable()


func city_route_size() -> int:
	return route.curve.point_count if _has_route() else 1


func city_route_point(index: int) -> Vector3:
	return _route_point(clampi(index if index >= 0 else _waypoint, 0, city_route_size() - 1)) if _has_route() else global_position


func update_city_presence(wants_home: bool) -> void:
	if wants_home == city_at_home or not _has_route() or health.is_dead() or is_fleeing() 			or _city_pursuit.is_finite() or _city_hold > 0.0 or (combat and combat.is_active()):
		return
	# Distant crowd members sleep in place and cannot walk home until reactivated.
	var distant := is_in_group(&"capital_residents") and is_instance_valid(_observer) and global_position.distance_to(_observer.global_position) > ALLEY_RENDER_DISTANCE + 20.0
	if wants_home and not distant and global_position.distance_squared_to(_route_point(0)) > 0.2:
		return
	var camera := get_viewport().get_camera_3d()
	if not camera or (not distant and _can_player_see(camera, global_position)):
		return
	if not wants_home:
		var shape: CollisionShape3D = $CollisionShape3D
		var clearance := PhysicsShapeQueryParameters3D.new()
		clearance.shape = shape.shape
		clearance.transform.origin = global_position + Vector3.UP * (shape.position.y + 0.02)
		clearance.collision_mask = 15
		clearance.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(clearance, 1).is_empty():
			return
	_end_talk()
	city_at_home = wants_home
	visible = not wants_home
	collision_layer = 0 if wants_home else _walking_layer
	velocity = Vector3.ZERO


func set_city_goal(index: int, pace: float, talk_distance: float) -> void:
	_city_goal = index
	_city_speed = pace
	_city_talk_distance = talk_distance


func can_visit_city_venue() -> bool:
	return not city_at_home and not health.is_dead() and not is_fleeing() and is_on_floor() \
			and not _city_pursuit.is_finite() and citizen_type != CitizenType.SOLDIER \
			and outfit != Wardrobe.Outfit.PATROLMAN and not (combat and combat.is_active())


func set_city_pursuit(point: Vector3, pace := 2.45) -> void:
	_city_pursuit = point
	_city_pursuit_speed = pace


func clear_city_pursuit() -> void:
	_city_pursuit = Vector3.INF


func perform_city_gesture(seconds: float, speaking: bool, look := Vector3.INF) -> void:
	if look.is_finite():
		_end_talk()
	_city_look = look
	pause_for_city(seconds)
	_city_gesture_duration = seconds
	_city_gesture_left = seconds
	_city_gesture_speaking = speaking


func pause_for_city(seconds: float) -> void:
	_city_hold = maxf(_city_hold, seconds)
	_wait_remaining = maxf(_wait_remaining, seconds)


func set_full_simulation_distance(value: float) -> void:
	_full_simulation_distance = value


func _choose_motion(delta: float) -> Vector3:
	if _city_pursuit.is_finite() and is_on_floor():
		var offset := (_city_pursuit - global_position).slide(Vector3.UP)
		if offset.length_squared() < 1.0:
			state = State.WAIT
			return Vector3.ZERO
		var direction := offset.normalized()
		if _safe_step_in(direction):
			state = State.WALK
			return direction * _city_pursuit_speed
	if is_instance_valid(_partner):
		_attention_time -= delta
		_wait_remaining = maxf(_wait_remaining - delta, 0.0)
		var gap := global_position.distance_to(_partner.global_position)
		if _attention_time > 0.0 and gap >= 0.85 and gap <= _city_talk_distance and _partner._partner == self:
			state = State.TALK
			if not _conversation_starter and not _conversation_replied and _attention_time <= _conversation_duration * 0.51:
				_conversation_replied = true
				GameAudio.instance.speak(voice_profile, &"greeting", self)
			return Vector3.ZERO
		_end_talk()

	_city_hold = maxf(0.0, _city_hold - delta)
	var routed := _has_route()
	_wait_remaining = maxf(_wait_remaining, _city_hold)
	if _city_goal >= 0 and _last_stop == _city_goal and global_position.distance_squared_to(city_route_point(_city_goal)) < 0.36:
		_update_pause(delta, false)
		return Vector3.ZERO
	if not routed or _wait_remaining > 0.0:
		_wait_remaining = maxf(_wait_remaining - delta, 0.0)
		_update_pause(delta, routed)
		return Vector3.ZERO

	_waypoint = posmod(_waypoint, route.curve.point_count)
	var offset := (_route_point(_waypoint) - global_position).slide(Vector3.UP)
	var distance := offset.length()
	if distance <= WAYPOINT_TOLERANCE:
		_arrive()
		return Vector3.ZERO

	state = State.WALK
	var heading := offset / distance
	var braking_speed := sqrt(2.0 * WALK_BRAKING * maxf(0.0, distance - WAYPOINT_TOLERANCE * 0.6))
	var speed := minf(walk_speed * _pace * _city_speed * gait_profile.pace, minf(braking_speed, distance / delta))
	var motion := _spacing.steer(self, heading, distance, speed, delta, visual.character_lod)
	if motion.is_zero_approx():
		state = State.WAIT
		_stalled += delta
	return motion


func _arrive() -> void:
	_spacing.reset()
	_last_stop = _waypoint
	_stalled = 0.0
	# Open walks and scheduled routes reverse at their ends, using only verified legs.
	if _city_goal != -2 or open_itinerary:
		if _city_goal >= 0:
			_direction = 1 if _waypoint < _city_goal else -1
		elif _waypoint == 0 or _waypoint == route.curve.point_count - 1:
			_direction = 1 if _waypoint == 0 else -1
		_waypoint = clampi(_waypoint + _direction, 0, route.curve.point_count - 1)
		_wait_remaining = wait_time if _city_goal < 0 else 0.12
		state = State.WAIT
		return
	# Traditional loop routes occasionally reverse after a complete circuit.
	if _waypoint == 0 and route.curve.point_count > 2 and citizen_type != CitizenType.SOLDIER:
		_laps += 1
		if _laps > 1 and (_laps % 3 == 0 or _rng.randf() < 0.24):
			_direction = -_direction
	_waypoint = posmod(_waypoint + _direction, route.curve.point_count)
	if citizen_type == CitizenType.SOLDIER:
		_wait_remaining = clampf(wait_time + _rng.randf_range(0.9, 1.4), 2.0, 8.0)
	else:
		var visit := _rng.randf_range(-0.9, 2.2)
		if _rng.randf() < 0.20:
			visit += 2.4
		_wait_remaining = clampf(wait_time + visit, 2.0, 8.0)
	_idle_check = _rng.randf_range(0.18, 0.8)
	state = State.WAIT


func _update_pause(delta: float, routed: bool) -> void:
	_attention_time = maxf(0.0, _attention_time - delta)
	state = State.WAIT if routed else State.IDLE
	if citizen_type == CitizenType.SOLDIER:
		return
	if _attention_time > 0.0:
		state = State.LOOK_AROUND
		return
	_idle_check -= delta
	if _idle_check > 0.0:
		return
	_idle_check = _rng.randf_range(2.2, 5.0)
	if not _try_talk() and _rng.randf() < 0.78:
		_head_target = _rng.randf_range(0.16, 0.42) * (-1 if _rng.randf() < 0.5 else 1)
		_attention_time = _rng.randf_range(0.8, 2.0)
		state = State.LOOK_AROUND


func _try_talk() -> bool:
	if _talk_cooldown > 0.0:
		return false
	var origin := global_position
	var max_distance := _city_talk_distance * _city_talk_distance
	_glance = null
	for result: Dictionary in _spacing.neighbours(self):
		var candidate = result.collider
		if not candidate.is_in_group(&"street_citizens"):
			continue
		if candidate.state == State.WALK and not candidate.city_at_home and visual.character_lod < 2:
			var bearing := origin.direction_to(candidate.global_position)
			if -global_basis.z.dot(bearing) > 0.40:
				_glance = candidate
		if candidate == self or candidate.city_at_home or candidate.citizen_type == CitizenType.SOLDIER or is_instance_valid(candidate._partner):
			continue
		var separation := origin.distance_squared_to(candidate.global_position)
		if separation < 1.05 * 1.05 or separation > max_distance:
			continue
		if candidate.health.is_dead() or candidate.is_fleeing() or candidate._city_pursuit.is_finite() \
				or (candidate.combat != null and candidate.combat.is_active()):
			continue
		if candidate._talk_cooldown > 0.0 or candidate.state == State.WALK or not candidate.is_on_floor() or not candidate._is_active() or candidate._lod_sleeping:
			continue
		if candidate._has_route() and candidate._wait_remaining < 0.9:
			continue
		var eye := Vector3.UP * 1.25
		_conversation_ray.from = origin + eye
		_conversation_ray.to = candidate.global_position + eye
		_conversation_ray.collision_mask = 1
		if not get_world_3d().direct_space_state.intersect_ray(_conversation_ray).is_empty():
			continue
		var duration := _rng.randf_range(2.4, 4.6)
		_begin_conversation(candidate, duration, true)
		candidate._begin_conversation(self, duration, false)
		GameAudio.instance.speak(voice_profile, &"greeting", self)
		return true
	return false


func _begin_conversation(partner: CharacterBody3D, duration: float, initiator: bool) -> void:
	_partner = partner
	_attention_time = duration
	_conversation_duration = duration
	_conversation_starter = initiator
	_conversation_replied = false
	state = State.TALK


func _end_talk() -> void:
	_conversation_duration = 0.0
	if not is_instance_valid(_partner):
		_partner = null
		return
	var other := _partner
	_partner = null
	_attention_time = 0.0
	_talk_cooldown = _rng.randf_range(9.0, 15.0)
	_idle_check = _rng.randf_range(0.8, 2.0)
	if other._partner == self:
		other._partner = null
		other._conversation_duration = 0.0
		other._attention_time = 0.0
		other._talk_cooldown = other._rng.randf_range(9.0, 15.0)
		other._idle_check = other._rng.randf_range(0.8, 2.0)


func _bearing(to: Vector3) -> float:
	var direction := to - global_position
	return angle_difference(global_rotation.y, atan2(-direction.x, -direction.z))


func _animate_attention(delta: float) -> void:
	if _city_gesture_left > 0.0 and state != State.WALK:
		_city_gesture_left = maxf(0.0, _city_gesture_left - delta)
		var passed := _city_gesture_duration - _city_gesture_left
		if _city_gesture_speaking:
			var yaw := _bearing(_city_look) if _city_look.is_finite() else 0.0
			visual.pose_conversation(passed, _city_gesture_duration, true, yaw, delta)
		else:
			visual.pose_inspect(passed, _city_gesture_duration)
		return
	if state == State.TALK and is_instance_valid(_partner):
		# A short attention link can exist without a scripted exchange.
		# Follow its partner but never sample a zero-length speech cycle.
		if _conversation_duration <= 0.0:
			visual.pose_attention(delta, _bearing(_partner.global_position), false)
			return
		var elapsed := _conversation_duration - _attention_time
		var turn_length := _conversation_duration * 0.5
		var first_turn := elapsed < turn_length
		visual.pose_conversation(fposmod(elapsed, turn_length), turn_length,
				first_turn == _conversation_starter, _bearing(_partner.global_position), delta)
		return
	var target := 0.0
	if state == State.LOOK_AROUND:
		var yaw := _bearing(_glance.global_position) if is_instance_valid(_glance) else _head_target
		target = yaw * smoothstep(0.0, 0.38, _attention_time)
	elif state == State.YIELD_TRAFFIC and _traffic_source.is_finite():
		target = _bearing(_traffic_source) * smoothstep(0.1, 0.65, _yield_left)
	elif state == State.FLEE:
		target = _bearing(_flee_origin) * smoothstep(5.8, 6.6, _flee_left)
	elif visual.character_lod < 2 and is_instance_valid(_spacing.attention):
		target = clampf(_bearing(_spacing.attention.global_position), -0.33, 0.33)
	visual.pose_attention(delta, target, false)


func _recover_route() -> void:
	_spacing.reset()
	_stalled = 0.0
	_recovery_cooldown = 0.22
	if not _has_route():
		return
	var candidates := [_waypoint]
	if _last_stop >= 0 and _last_stop < route.curve.point_count:
		candidates.append(_last_stop)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		return global_position.distance_squared_to(_route_point(a)) < global_position.distance_squared_to(_route_point(b)))
	for index: int in candidates:
		var floor_position := _safe_floor(_route_point(index))
		if not floor_position.is_finite():
			continue
		var motion := (floor_position - global_position).slide(Vector3.UP)
		if is_on_floor() and not test_move(global_transform, motion):
			if index == _last_stop and citizen_type != CitizenType.SOLDIER:
				_direction = -_direction
			_waypoint = index
			return

	# Recover a fallen or completely wedged NPC only when both ends are outside the player's view.
	var camera := get_viewport().get_camera_3d()
	if is_on_floor() or not camera or not is_instance_valid(_observer):
		return
	for index: int in candidates:
		var floor_position := _safe_floor(_route_point(index))
		if not floor_position.is_finite():
			continue
		if _can_player_see(camera, global_position) or _can_player_see(camera, floor_position):
			continue
		global_position = floor_position + Vector3.UP * 0.035
		velocity = Vector3.ZERO
		visual.reset_locomotion()
		_animation_travel = Vector3.ZERO
		_animation_time = 0.0
		reset_physics_interpolation()
		_waypoint = index
		_wait_remaining = 2.0
		return


func _can_player_see(camera: Camera3D, site: Vector3) -> bool:
	if site.distance_squared_to(_observer.global_position) < 19.0 * 19.0:
		return true
	for height in [0.0, 1.0, 1.9]:
		if camera.is_position_in_frustum(site + Vector3.UP * height):
			return true
	return false


func _safe_floor(site: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(site + Vector3.UP * 0.23, site - Vector3.UP * 0.18, 1)
	var floor_hit := space.intersect_ray(ray)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.7:
		return Vector3.INF
	var shape: CollisionShape3D = $CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape.shape
	query.transform.origin = floor_hit.position + Vector3.UP * (shape.position.y + 0.04)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	return floor_hit.position


func _is_active() -> bool:
	if struck_down:
		return false
	return activity_radius <= 0.0 or not is_instance_valid(_observer) \
			or global_position.distance_squared_to(_observer.global_position) <= activity_radius * activity_radius


func _is_active_at(observer_distance: float) -> bool:
	return not struck_down and (activity_radius <= 0.0 or observer_distance <= activity_radius)


func _has_route() -> bool:
	return is_instance_valid(route) and route.curve != null and route.curve.point_count >= 2


func _route_point(index: int) -> Vector3:
	return route.to_global(route.curve.get_point_position(index))


func _face(direction: Vector3, delta: float) -> void:
	var parent_3d := get_parent_node_3d()
	var parent_yaw := parent_3d.global_rotation.y if parent_3d else 0.0
	rotation.y = rotate_toward(rotation.y, atan2(-direction.x, -direction.z) - parent_yaw, turn_speed * delta)


func _vary_clothes(selected: Wardrobe.Outfit) -> void:
	var palette: Array = Wardrobe.PRESETS[selected]
	var tones := [Color("#7d594f"), Color("#455867"), Color("#526251"), Color("#60525e"), Color("#85735a")]
	var tint: Color = tones[variation_seed % tones.size()]
	if coat_color.a == 0.0:
		coat_color = Color(palette[3]).lerp(tint, 0.58)
	if waistcoat_color.a == 0.0:
		waistcoat_color = Color(palette[4]).lerp(tint.lightened(0.15), 0.30)
	if trousers_color.a == 0.0:
		trousers_color = Color(palette[5]).lerp(tint.darkened(0.29), 0.38)


func fall_after_vehicle_impact(direction: Vector3) -> void:
	health.apply_damage(health.get_current_health(), &"vehicle_impact", null, direction)


func launch_from_horse(direction: Vector3, horse: PhysicsBody3D) -> void:
	health.apply_damage(health.get_current_health(), &"horse_impact", horse, direction)


func _on_health_depleted(reason: StringName, source: Node, direction: Vector3) -> void:
	struck_down = true
	if _vehicle_body:
		set_deferred("collision_layer", 0)
		visual.pose_unconscious_at_wheel()
		if _vehicle_body.has_method(&"lose_driver"):
			_vehicle_body.call(&"lose_driver")
		return
	if combat:
		combat.disable()
		visual.set_melee_pose(0, 0.0, 0.0)
		visual.set_melee_reaction(Vector3.ZERO)
	_end_talk()
	state = State.IDLE
	remove_from_group(&"street_citizens")
	set_deferred("collision_layer", 0)
	velocity = Vector3.ZERO
	visual.leave_seat()
	if not direction.slide(Vector3.UP).is_zero_approx():
		rotation.y = atan2(-direction.x, -direction.z)
	visual.rotation = Vector3.ZERO
	if reason == &"horse_impact" and source is PhysicsBody3D:
		_begin_impact_flight(direction, source)
		return
	set_physics_process(false)
	set_deferred("collision_mask", 0)
	var fall := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fall.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(visual, "rotation:x", -PI / 2.0, 0.29)
	fall.parallel().tween_property(visual, "position:y", 0.16, 0.29)
	fall.tween_interval(7.0)
	fall.tween_callback(queue_free)


func _begin_impact_flight(direction: Vector3, horse: PhysicsBody3D) -> void:
	add_collision_exception_with(horse)
	# Keep world collisions during flight so the character cannot fly through a building.
	collision_mask = 1
	velocity = direction * 24.0 + Vector3.UP * 6.5
	_launched = true


func _advance_impact_flight(delta: float) -> void:
	velocity += get_gravity() * delta
	move_and_slide()
	visual.rotation.x = move_toward(visual.rotation.x, -PI / 2.0, delta * 3.1)
	visual.position.y = move_toward(visual.position.y, 0.16, delta * 0.55)
	if global_position.y < -12.0:
		queue_free()
	elif is_on_floor():
		_launched = false
		velocity = Vector3.ZERO
		visual.rotation.x = -PI / 2.0
		visual.position.y = 0.16
		set_physics_process(false)
		get_tree().create_timer(7.0, false, true).timeout.connect(queue_free)
