extends Area3D

const LAYER := 16


static func mount(parent: Node3D, at: Vector3, dimensions: Vector3, wet: float) -> Area3D:
	var zone := Area3D.new()
	zone.name = "AcousticZone"
	zone.collision_layer = LAYER
	zone.collision_mask = 0
	zone.monitoring = false
	zone.monitorable = false
	zone.reverb_bus_enabled = true
	zone.reverb_bus_name = &"Reverb"
	zone.reverb_bus_amount = wet
	parent.add_child(zone, true)
	zone.position = at
	var volume := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	volume.shape = shape
	zone.add_child(volume)
	volume.add_to_group(&"audio_zone")
	return zone
