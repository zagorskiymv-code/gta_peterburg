extends SceneTree
const P := preload("res://scripts/world/protected_zones.gd")
func quad(a: Vector2,b: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])
func _initialize() -> void:
	var failures: Array[String] = []
	var list := P.zones()
	if list.size() != 27: failures.append("survey count")
	for z in list:
		if P.allows_polygon(z.polygon): failures.append("owned polygon: "+str(z.id))
	if P.allows_polygon(quad(Vector2(-35,-201),Vector2(-30,-199))): failures.append("palace interior")
	if P.allows_polygon(quad(Vector2(-91,-122),Vector2(-88,-121))): failures.append("parvis contact")
	if P.allows_polygon(quad(Vector2(155,-187),Vector2(159,-186))): failures.append("prison gate sight")
	if P.allows_polygon(PackedVector2Array()): failures.append("empty input fails open")
	if not P.allows_polygon(quad(Vector2(-34,66),Vector2(-32,68))): failures.append("ordinary unprotected land")
	print("PROTECTED ZONE POLICY: ",list.size()," measured land/view polygons; failures=",failures)
	quit(0 if failures.is_empty() else 1)
