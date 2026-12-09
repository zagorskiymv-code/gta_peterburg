extends RefCounted

var engine := 1.0
var wheels := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var impact_pulse := 0.0


func impact(speed: float, side: Vector2, durability: float) -> void:
	impact_pulse = maxf(impact_pulse, clampf(speed / 10.0, 0.0, 1.0))
	var severity := maxf(0.0, speed * speed - 4.0) / (180.0 * durability)
	engine = maxf(0.0, engine - severity * (0.35 + absf(side.x) * 0.65))
	var near_wheel := (0 if side.x > 0.0 else 2) + (1 if side.y > 0.0 else 0)
	wheels[near_wheel] = maxf(0.2, wheels[near_wheel] - severity * 1.1)
	wheels[near_wheel ^ 1] = maxf(0.2, wheels[near_wheel ^ 1] - severity * absf(side.x) * 0.45)


func wear(index: int, slip: float, speed: float, delta: float) -> void:
	wheels[index] = maxf(0.2, wheels[index] - clampf(slip, 0.0, 1.0) * speed * delta * 0.000035)


func repair() -> void:
	engine = 1.0
	wheels.fill(1.0)
	impact_pulse = 0.0
