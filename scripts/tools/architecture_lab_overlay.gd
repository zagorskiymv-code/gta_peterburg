extends Node3D
## Lab-only inspector. Outlines come from production resources, not parallel example assets.
enum Mode { NONE, PARCELS, COURTS, ENTRIES, PROTECTED, PATHS, COLLISION, HLOD }
const LABELS := ["Без наложения","Участки и корпуса","Дворы и проёмы","Входы и направления",
	"Охранные зоны и видовые коридоры","Пешеходный граф","Коллизии выбранного объекта","Границы HLOD"]
var line_count := 0
var _verts := PackedVector3Array()
var _colors := PackedColorArray()

func draw(world: Node3D, mode: int, focus: Node3D) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_verts.clear()
	_colors.clear()
	line_count = 0
	match mode:
		Mode.PARCELS:
			for block: Node3D in world.get_tree().get_nodes_in_group(&"ap4_city_block"):
				if not world.is_ancestor_of(block): continue
				var outline: PackedVector2Array = block.get_meta(&"ap4_parcel",PackedVector2Array())
				if outline.size() >= 3: _ring(outline,0.30,Color.CORAL)
				elif block.has_meta(&"court_outer"):
					_ring(_world_poly(block,block.get_meta(&"court_outer")),0.30,Color.CORAL)
			for h: Node3D in world.get_tree().get_nodes_in_group(&"registered_city_buildings"):
				if world.is_ancestor_of(h):
					_ring(_world_poly(h,h.get_meta(&"city_building").footprint),0.40,Color.GOLD)
		Mode.COURTS:
			for block: Node3D in world.get_tree().get_nodes_in_group(&"ap4_city_block"):
				if not world.is_ancestor_of(block): continue
				for y: Dictionary in block.get_meta(&"ap4_courts",[]):
					var level := float(y.get("grade",0.0)) + 0.22
					_ring(y.polygon,level,Color.AQUAMARINE)
					for g: Dictionary in y.gates:
						var out: Vector2 = g.outer
						var inside: Vector2 = g.inner
						var side := (inside-out).orthogonal().normalized()*float(g.width)*0.5
						var ends := PackedVector2Array([out-side,out+side,inside+side,inside-side])
						_ring(ends,level,Color.GOLD)
						_line(_v(out,level),_v(inside,level),Color.ORANGE)
		Mode.ENTRIES:
			for id in world.get_node("CityBuildingRegistry").building_ids():
				var r = world.get_node("CityBuildingRegistry").find_building(id)
				if r.has_main_entrance:
					var v: Vector3 = r.main_entrance+Vector3.UP*0.2
					_line(v,v+Vector3.UP*1.6,Color.GOLD)
					_line(v,v+r.entrance_outward*1.3,Color.ORANGE_RED)
		Mode.PROTECTED:
			var rules = load("res://scripts/world/protected_zones.gd")
			for zone: Dictionary in rules.zones():
				_ring(zone.polygon,0.6,Color.HOT_PINK if zone.kind=="land" else Color.SKY_BLUE)
		Mode.PATHS:
			var city = world.get_node_or_null("CitySimulation")
			if city:
				var graph: AStar3D = city.pathways.graph
				for a in graph.get_point_ids():
					for b in graph.get_point_connections(a):
						if b>a: _line(graph.get_point_position(a)+Vector3.UP*0.2,
								graph.get_point_position(b)+Vector3.UP*0.2,Color.LIME_GREEN)
		Mode.COLLISION:
			if focus:
				for shape: CollisionShape3D in focus.find_children("*","CollisionShape3D",true,false):
					if shape.disabled or shape.shape == null: continue
					# Draw the physics server's actual shape mesh with its real transform.
					var view := MeshInstance3D.new()
					view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					view.mesh = shape.shape.get_debug_mesh()
					view.material_override = _flat(Color(0.9,0.3,0.18))
					add_child(view)
					view.global_transform = shape.global_transform
		Mode.HLOD:
			for proxy in world.get_node("CityRenderChunks").get_children():
				if proxy is MeshInstance3D and proxy.mesh and proxy.has_meta(&"extent"):
					var a: AABB = proxy.get_aabb()
					for i in 8:
						for mask in [1,2,4]:
							if i < (i ^ int(mask)):
								_line(proxy.to_global(a.get_endpoint(i)),proxy.to_global(a.get_endpoint(i ^ int(mask))),Color.VIOLET)
	if _verts.is_empty(): return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in _verts.size():
		mesh.surface_set_color(_colors[i])
		mesh.surface_add_vertex(_verts[i])
	mesh.surface_end()
	var model := MeshInstance3D.new()
	model.name = "MeasuredOutlines"
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.mesh = mesh
	model.material_override = _flat(Color.WHITE)
	model.material_override.vertex_color_use_as_albedo = true
	add_child(model)

static func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.albedo_color = color
	return m

static func _world_poly(node: Node3D, local: PackedVector2Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for v in local:
		var w := node.to_global(Vector3(v.x,0,v.y))
		p.append(Vector2(w.x,w.z))
	return p

static func _v(v: Vector2,y: float) -> Vector3:
	return Vector3(v.x,y,v.y)

func _ring(p: PackedVector2Array,h: float,color: Color) -> void:
	for i in p.size():
		_line(_v(p[i],h),_v(p[(i+1)%p.size()],h),color)

func _line(a: Vector3,b: Vector3,color: Color) -> void:
	_verts.append(a); _verts.append(b)
	_colors.append(color); _colors.append(color)
	line_count += 1
