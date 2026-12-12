extends SceneTree

const Design := preload("res://scripts/world/facade_composition.gd")
const Facades := preload("res://scripts/world/district_facades.gd")
const Gates := preload("res://scripts/world/petersburg_courtyards.gd")
const Modules := preload("res://scripts/world/frontage_modules.gd")
const Protected := preload("res://scripts/world/protected_zones.gd")
var failures := 0
var checks := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var fixture := Node3D.new()
	fixture.position.x = -1000
	root.add_child(fixture)
	var generator := Facades.new()
	var shapes := {}
	var families := {}
	var modules := Design.all()
	for i in modules.size():
		var design: Dictionary = modules[i]
		var parent := Node3D.new()
		parent.position = Vector3(i*19,0,-1000)
		fixture.add_child(parent,true)
		var site := Modules.rectangle(Vector2(15,6))
		generator.add_polygon_building(parent,"Surveyed",site,11.08,4,Color.BISQUE,Color.GRAY,1.3,
				[], -0.05,[1,3],2,Vector2.INF,{"configuration":design.id})
		var building: Node3D = parent.get_child(0)
		var wall := building.get_node("PolygonMasonry") as MeshInstance3D
		_check(wall.mesh.get_surface_count()==2 and wall.get_active_material(0)!=wall.get_active_material(1),"Distinct surfaces "+String(design.id))
		_check(building.get_meta(&"ap4_configuration")==design.id and building.get_meta(&"city_building").has_main_entrance,"Actual configured house retains entry")
		# Compare the actual triangle/transform recipe on several lot widths;
		# differing names, pigments and style IDs do not count as geometry.
		if design.id == &"plaster_arcade":
			var lunette := building.get_node("ArchedFanlights") as MultiMeshInstance3D
			_check(lunette.multimesh.mesh==Modules.fanlight_mesh() and lunette.multimesh.instance_count>1,
					"Round principal windows submit one real curved glass mesh in a batch")
		var samples := PackedInt64Array()
		for span in [11.0,15.0,21.5,26.4]:
			var openings: Array[Transform3D] = []; var trim: Array[Transform3D] = []
			var iron: Array[Transform3D] = []; var cellar: Array[Transform3D] = []
			Modules.face(Transform3D.IDENTITY,span,11.08,4,design,true,true,false,openings,trim,iron,cellar)
			samples.append(hash([openings,trim,iron,cellar]))
		var roof := building.get_node("HippedRoof") as MeshInstance3D
		samples.append(hash(roof.mesh.surface_get_arrays(0)))
		shapes[str(samples)] = true; families[design.family] = true
		_check(Design.select(&"A",{"configuration":design.id}).id==design.id, "Explicit catalogue lookup")
	_check(shapes.size()>=30 and families.size()==8,"At least 30 different geometric designs in eight families")
	for i in 80:
		_check(Design.select(StringName(str(i)),{}).family!=&"early_modern","No general modernisation")
	var arches := Gates.new()
	for i in Gates.ARCHES.size():
		var kind: StringName = Gates.ARCHES[i]
		arches.add_passage(fixture,"Arch"+String(kind),Vector2(i*12,-20),0,4,8.0,kind)
	arches.add_passage(fixture,"JoinedVault",Vector2(80,-20),0,4,8.0,&"barrel",true)
	var joined := fixture.get_node("JoinedVault") as Node3D
	_check(joined.has_node("VaultCollision") and joined.find_children("MasonryPier*","",false,false).is_empty(),
			"Attached wing walls replace duplicate masonry piers, not the vaulted ceiling")
	_check((joined.get_node("PitchedRoof") as MeshInstance3D).get_aabb().size.z <= Gates.OPENING_HALF_WIDTH*2.0+0.001,
			"Roof ends at neighbouring masonry")
	generator.add_building(fixture,"Trimmed",Vector2(40,40),0,Vector2(12,6),4,Facades.Kind.TENEMENT,
			Color.BISQUE,{},Vector2(40,41.5))
	var trimmed := fixture.get_node("Trimmed") as Node3D
	_check(String(trimmed.get_meta(&"city_building").id).ends_with("Trimmed@4000,4150"),
			"An approved rear trim retains the legacy surveyed address key")
	await physics_frame
	await physics_frame
	var space := fixture.get_world_3d().direct_space_state
	for i in Gates.ARCHES.size():
		var kind: StringName = Gates.ARCHES[i]
		var gate := fixture.get_node("Arch"+String(kind)) as Node3D
		_check(gate.get_meta(&"ap4_arch")==kind,"Physical arch type matches requested form")
		for dx in [-0.75,0.0,0.75]:
			var a := gate.to_global(Vector3(dx,2.1,-Gates.FRONT-0.8))
			var b := gate.to_global(Vector3(dx,2.1,Gates.FRONT+0.8))
			_check(space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1)).is_empty(),"Unobstructed wagon/player envelope")
		var y := arches._soffit(0,kind,11.08)
		var ray := PhysicsRayQueryParameters3D.create(gate.to_global(Vector3.UP*(y-0.18)),gate.to_global(Vector3.UP*(y+0.18)),1)
		ray.hit_back_faces = true
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty() and hit.collider.name==&"VaultCollision","Visible soffit is collidable from below")
		if kind == &"barrel":
			# The rib is part of the continuous mesh, not a decorative strip
			# inside a generic arch. Detect its 85 mm drop on the real collider.
			var z := Gates.FRONT*0.34
			var from := gate.to_global(Vector3(0,y-0.18,z)); var to := gate.to_global(Vector3(0,y+0.02,z))
			var rib_ray := PhysicsRayQueryParameters3D.create(from,to,1)
			rib_ray.hit_back_faces = true
			var rib := space.intersect_ray(rib_ray)
			_check(not rib.is_empty() and absf(gate.to_local(rib.position).y-(y-0.085)) < 0.006,
					"Barrel spring rings share real collision at measured profile")

	_check(get_nodes_in_group(&"audio_zone").size()==5,"All five entrances have real reverb volumes")
	print("FRONTAGE COMPOSITIONS: %d configurations, %d families, %d aperture types, %d checks, %d failures" % [shapes.size(),families.size(),Gates.ARCHES.size(),checks,failures])
	quit(int(failures>0))

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
