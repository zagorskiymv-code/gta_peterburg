extends "res://scripts/tools/test_palace_routes.gd"
## Repeat the ORIGINAL route script verbatim in both trees, but pin the
## upstream wall-clock HUD/roster input to the same 16:00 start and seed.
## Never remove, hide, disable, move, or mask ordinary participants/bodies.
func _initialize()->void:
 seed(0x1899)
 scene_changed.connect(_pin_clock, CONNECT_ONE_SHOT)
 super._initialize()
func _pin_clock()->void:
 var clock:Node=current_scene.get_node("Lighting")
 clock.call("restore_city_time",960)
 clock.set_process(false)
 var traffic:=current_scene.get_node("DistrictTraffic")
 print("MATCHED PALACE START seed=0x1899 minute=",clock.call("minute_of_day"),
   " walking_bodies=",get_nodes_in_group("street_citizens").size(),
   " cars=",traffic.get_node("TrafficFleet").get_child_count(),
   " carriages=",traffic.get_node("CarriageFleet").get_child_count())
