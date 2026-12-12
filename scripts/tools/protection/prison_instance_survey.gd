extends "res://scripts/city/east_prison.gd"
## Test-only instrumented copy of the ORIGINAL constructor. Capture the poses
## it hands to the renderer rather than reading a dummy renderer's empty buffer.
var flat_corners:=PackedVector2Array()
func _flush() -> void:
	var box:=_unit.get_aabb()
	for record: Dictionary in _sets.values():
		for t: Transform3D in record.poses:
			for i in 8:
				var p:=t*box.get_endpoint(i)
				flat_corners.append(Vector2(p.x,p.z))
	super()
