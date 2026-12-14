extends Node3D

## Stylized props. The markers track the ends of the visible steel.
@export var style := 0
@export var length := 0.98


func _ready() -> void:
	var gold := _finish(Color("dcaa54"), 0.72)
	var silver := _finish(Color("d7eaff"), 0.48)
	var leather := _finish(Color("522e25"), 0.05)
	var trim := silver if style == 2 else gold
	_rod(0.0, 0.16, 0.021, 0.021, leather)
	for i in 7:
		_rod(-0.065 + i * 0.021, 0.004, 0.022, 0.022, trim)
	_rod(0.106, 0.06, 0.032, 0.017, trim)
	var width := [0.016, 0.041, 0.021][style] as float
	_rod(-(length + 0.09) * 0.5, length - 0.09, width, 0.002, silver, 4)
	var cross := _rod(-0.09, 0.33 if style == 1 else 0.23, 0.014, 0.014, trim)
	cross.rotation = Vector3(0, 0, PI / 2)
	if style != 1:
		_rod(-0.09, 0.065, 0.082, 0.03, trim)
		for side in [-1.0, 1.0]:
			var loop := TorusMesh.new()
			loop.inner_radius = 0.061
			loop.outer_radius = 0.071
			loop.material = trim
			var ring := MeshInstance3D.new()
			ring.mesh = loop
			ring.position = Vector3(side * 0.052, 0, -0.049)
			ring.rotation.x = side * 0.68
			ring.scale.z = 1.32
			add_child(ring)
	for key in ["BladeHeel", "BladeTip"]:
		var marker := Marker3D.new()
		marker.name = key
		marker.position.z = -length if key == "BladeTip" else -0.09
		add_child(marker)


func _finish(color: Color, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.29
	return mat


func _rod(z: float, span: float, base: float, tip: float, mat: Material, sides := 12) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.height = span
	mesh.bottom_radius = base
	mesh.top_radius = tip
	mesh.radial_segments = sides
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.rotation.x = -PI / 2
	part.position.z = z
	add_child(part)
	return part
