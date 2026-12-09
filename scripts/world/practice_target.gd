extends CharacterBody3D

const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Health = preload("res://scripts/combat/health_component.gd")
const Period = preload("res://scripts/ui/period_theme.gd")

var _board: Node3D
var _result: Label3D
var _health := Health.new()
var _reset: Timer
var _rock: Tween


func _ready() -> void:
	add_to_group(&"practice_target")
	collision_layer = 4
	collision_mask = 0
	var wood := Surfaces.make(Color("#775637"), Surfaces.Finish.WOOD)
	var chalk := G.solid_material(Color("#c5b493"))
	var rings := G.solid_material(Color("#563829"))
	_board = G.group(self, "Target", Vector3(0, 1.33, 0))
	for x: float in [-0.31, 0.31]:
		G.box(self, "Leg", Vector3(x, 0.52, -0.02), Vector3(0.10, 1.04, 0.13), wood)
		G.box(self, "Foot", Vector3(x, 0.06, 0), Vector3(0.16, 0.12, 0.64), wood)
	G.box(_board, "WoodenBoard", Vector3.ZERO, Vector3(0.91, 0.90, 0.095), wood)
	for index in 5:
		var face := CylinderMesh.new()
		face.height = 0.007
		face.top_radius = 0.40 - index * 0.076
		face.bottom_radius = face.top_radius
		face.radial_segments = 24
		G.mesh_part(_board, "ScoreRing", Vector3(0, 0, 0.049 + index * 0.005), face,
				chalk if index % 2 == 0 else rings).rotation.x = PI * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.91, 0.90, 0.17)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = _board.position
	add_child(collision)

	_result = Label3D.new()
	_result.position = Vector3(0, 1.93, 0.05)
	_result.font = Period.typeface()
	_result.pixel_size = 0.0034
	_result.font_size = 39
	_result.outline_size = 7
	_result.modulate = Color("#f0d7a1")
	_result.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_result.hide()
	add_child(_result)
	_health.name = "Health"
	add_child(_health)
	_health.damage_taken.connect(_register_hit)
	_reset = Timer.new()
	_reset.one_shot = true
	_reset.timeout.connect(reset)
	add_child(_reset)


func reset() -> void:
	_reset.stop()
	_health.restore_full()
	_result.hide()


func _register_hit(amount: int, _reason: StringName, _source: Node, _direction: Vector3) -> void:
	_result.text = "−%d · %d/%d" % [amount, _health.get_current_health(), _health.get_max_health()]
	_result.show()
	if _rock:
		_rock.kill()
	_rock = create_tween().set_trans(Tween.TRANS_SINE)
	_rock.tween_property(_board, "rotation:x", -0.14 if _health.is_dead() else -0.08, 0.065)
	_rock.tween_property(_board, "rotation:x", 0.0, 0.23)
	_reset.start(1.7 if _health.is_dead() else 3.5)
