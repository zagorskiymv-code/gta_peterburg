@tool
extends RefCounted
## Repair measured interpenetrations only outside all protected ensembles.
const Zones = preload("res://scripts/world/protected_zones.gd")

static func eligible(parent: Node3D, at: Vector2, yaw: float, dimensions: Vector2) -> bool:
	# Enclose the ORIGINAL build-out and possible cornices/stoops, before shrinking
	# the structure. Work in true world space even if a future parent is rotated.
	var half := dimensions*0.5+Vector2.ONE*1.10
	var shape := PackedVector2Array()
	var basis := Basis(Vector3.UP,deg_to_rad(yaw))
	for sign_pair: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p := parent.to_global(Vector3(at.x,0,at.y)+basis*Vector3(half.x*sign_pair.x,0,half.y*sign_pair.y))
		shape.append(Vector2(p.x,p.z))
	return Zones.allows_polygon(shape)
