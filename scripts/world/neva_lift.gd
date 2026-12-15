extends Node

## Fictional night opening. Keep both approaches closed until the deck is level.
signal crossing_changed(blocked: bool)

const G = preload("res://scripts/world/district_geometry.gd")
var gates: Array[Node3D] = []
var progress := 0.0
var check_in := 0.0
@onready var bridge: Node3D = get_parent()
@onready var clock = bridge.get_node("../../Lighting")


func _ready() -> void:
	add_to_group(&"neva_crossings")
	for distance in [45,87]:
		var gate := G.group(bridge,"SignalGate",Vector3(0,3.59,-distance))
		var red := G.solid_material(Color("983424"))
		G.box(gate,"Crossbar",Vector3.UP*.94,Vector3(21.9,.26,.23),red)
		G.collider(gate,"Stop",Vector3.UP*1.1,Vector3(22,2.4,.28))
		gates.append(gate)
	set_span(0.0)


func set_span(value: float) -> void:
	var blocked := progress > 0
	progress = clampf(value,0,1)
	if blocked != (progress > 0):
		crossing_changed.emit(progress > 0)
	for gate in gates:
		gate.visible = progress>0
		gate.get_node("Stop").collision_layer = 1 if progress>0 else 0
	for wing in ["NearLeaf","FarLeaf"]:
		bridge.get_node(wing+"/RaisedDeck").rotation_degrees.x = 70*smoothstep(0,1,progress)


func _physics_process(delta: float) -> void:
	var target := 1.0 if clock.hour >= 2 and clock.hour < 2.5 else 0.0
	if target == progress:
		return
	if progress == 0:
		check_in -= delta
		if check_in>0:
			return
		check_in = .5
		var query := PhysicsShapeQueryParameters3D.new()
		var zone := BoxShape3D.new()
		zone.size = Vector3(23,6,64)
		query.shape = zone
		# Ignore the many individual static truss members. Actors use layers 2, 4 and 8.
		query.collision_mask = 2 | 4 | 8
		query.transform = bridge.global_transform.translated_local(Vector3(0,4,-66))
		for hit in bridge.get_world_3d().direct_space_state.intersect_shape(query,256):
			if not bridge.is_ancestor_of(hit.collider):
				return
	set_span(move_toward(progress,target,delta/6.0))
