extends Node

## The three fixed story contacts have no CitizenNPC or path. They share the
## regular pose pipeline while close; the mission, damage and death own all
## exclusive poses. Never move a quest marker or add a second physics body.
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const Health = preload("res://scripts/combat/health_component.gd")
const Gait = preload("res://scripts/npc/gait_profile.gd")

var _actor: CharacterBody3D
var _visual: Visual
var _health: Health
var _observer: Node3D
var _elapsed := 0.0
var _wait := 0.0


func attach(actor: CharacterBody3D, visual: Visual) -> void:
	name = "StoryPresence"
	_actor = actor
	_visual = visual
	_health = actor.get_node("Health")
	var role := Gait.Kind.LABOUR if actor.name == &"Stablehand" else Gait.Kind.STROLL
	_visual.gait_profile = Gait.new(role, hash(str(actor.name)))
	_visual.seed_presence(_visual.gait_profile.phase_offset)
	_wait = 0.12 * _visual.gait_profile.phase_offset
	visual.add_child(self)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.20
	var camera := get_viewport().get_camera_3d()
	if not camera or not _actor.is_visible_in_tree() or _health.is_dead() or _visual.is_damage_reacting() \
			or camera.global_position.distance_squared_to(_actor.global_position) > 34.0 * 34.0:
		_elapsed = 0.0
		return
	if not is_instance_valid(_observer):
		_observer = get_tree().get_first_node_in_group(&"district_explorer") as Node3D
	var target := 0.0
	if _observer:
		var offset := _observer.global_position - _actor.global_position
		if offset.length_squared() < 18.0 and -_actor.global_basis.z.dot(offset.normalized()) > 0.46:
			target = angle_difference(_actor.global_rotation.y, atan2(-offset.x, -offset.z))
	_wait = 1.0 / 30.0 if camera.global_position.distance_squared_to(_actor.global_position) < 196.0 else 1.0 / 12.0
	var step := minf(_elapsed, 0.10)
	_visual.animate(step, Vector3.ZERO, Vector3.ZERO, true, Vector3.UP, 0.0, false, 1.0, false, false, false)
	_visual.pose_attention(step, target, false)
	_elapsed = 0.0
