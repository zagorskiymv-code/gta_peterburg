extends RefCounted

## Tallow warehouses at the old Pryazhka mouth. The closed
## warehouse bays, three usable portals and iron ribs share existing
## capital mesh batches, light pools and Jolt static compounds.
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Finish = preload("res://scripts/world/district_surfaces.gd")
const Courtyards = preload("res://scripts/world/petersburg_courtyards.gd")
var city


func build(host) -> void:
	city = host
	city.finishes.buyan_lime = Finish.make(Color("d8cbb1"),Finish.Finish.PLASTER)
	city.finishes.buyan_seam = Finish.make(Color("b4a589"),Finish.Finish.CUT_STONE)
	city.finishes.buyan_roof = Finish.make(Color("727971"),Finish.Finish.SHEET_METAL)
	city.finishes.buyan_iron = Finish.make(Color("465752"),Finish.Finish.SHEET_METAL)
	_bridge(city.survey.salny_bridge)
	for wing: Array in city.survey.salny_wings:
		_wing(wing)
	_portal(city.survey.salny_portal)
	for lot: Array in city.survey.salny_annexes:
		_annex(lot)
	for p in [Vector3(-572.2,0,-323.75),Vector3(-566.8,0,-320.0),Vector3(-551.5,0,-320.65)]:
		city._site(p.x,p.z)
		_box("boards",Vector3(0,.43,0),Vector3(1.13,.86,.81),true,117)
		_box("quay_sash",Vector3(0,.87,0),Vector3(1.19,.073,.85),false,105)
		city._piece("boards",Vector3(-.91,.37,-.21),Vector3(.62,.74,.62),false,Vector3.ZERO,"tube",120)
		for y in [.21,.51]:
			city._piece("iron",Vector3(-.91,y,-.21),Vector3(.64,.041,.64),false,Vector3.ZERO,"tube",104)
	city.frame = Transform3D.IDENTITY


func _box(material: String, p: Vector3, size: Vector3, solid := false, reach := 310) -> void:
	city._piece(material,p,size,solid,Vector3.ZERO,"box",reach)


func _bridge(span: Array) -> void:
	var a := Vector3(span[1],0,span[2])
	var b := Vector3(span[3],0,span[4])
	var length := a.distance_to(b)
	var width: float = span[5]
	city.frame = Transform3D(Basis.looking_at(b-a),a.lerp(b,.5))
	_box("buyan_iron",Vector3.DOWN*.205,Vector3(width,.405,length+.13),false,285)
	for side in [-1,1]:
		var edge: float = side*(width*.5-.064)
		_box("stone",Vector3(0,-1.31,side*(length*.5+.095)),Vector3(width+.22,2.52,.68),true)
		_box("buyan_iron",Vector3(edge,1.016,0),Vector3(.116,.124,length+.35),true)
		_box("buyan_iron",Vector3(edge,.148,0),Vector3(.148,.107,length+.36),true)
		var posts := ceili(length/1.49)
		for i in posts+1:
			var z: float = lerpf(-length*.5,length*.5,float(i)/posts)
			_box("buyan_iron",Vector3(edge,.53,z),Vector3(.128,1.02,.135),false,208)
			if i == 0:
				continue
			for j in [1,2,3,4]:
				_box("buyan_iron",Vector3(edge,.571,z-length/posts*j*.2),
						Vector3(.052,.821,.056),false,132)
	# Three open iron ribs: there is no mid-channel pier or solid fill.
	for x in [-3.34,0.,3.34]:
		var prev := Vector3(x,-1.91,-length*.5)
		for i in range(1,25):
			var t := float(i)/24.0
			var next := Vector3(x,-1.91 + 1.49*(4.*t*(1.-t)),(t-.5)*length)
			var line := next-prev
			city._piece("buyan_iron",(next+prev)*.5,Vector3(.198,.23,line.length()+.045),false,
					Vector3(-atan2(line.y,line.z),0,0),"box",255)
			if i%2==0 and i<24:
				var upper := -.33
				_box("buyan_iron",Vector3(x,(next.y+upper)*.5,next.z),
						Vector3(.113,upper-next.y,.122),false,203)
			prev = next


func _wing(lot: Array) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	var h := 4.12 if lot[5] == "portico" else 3.78
	city._site(lot[0],lot[1],lot[4])
	var pose: Transform3D = city.frame
	city.footprints.append(pose.scaled_local(Vector3(w,1,d)))
	_box("buyan_lime",Vector3.UP*(h*.5-.08),Vector3(w,h+.16,d),true)
	_box("buyan_seam",Vector3.UP*.23,Vector3(w+.20,.47,d+.25))
	_box("trim",Vector3.UP*(h-.061),Vector3(w+.23,.23,d+.25))
	city._piece("buyan_roof",Vector3.UP*(h+.047),Vector3(d+.26,1.47,w+.26),false,
			Vector3(0,PI*.5,0),"gable",285)
	for side in [-1,1]:
		var face: float = side*d*.5
		# The outward faces are windowless; bands and deeply framed blind
		# recesses catch the light without running relief across apertures.
		for i in 6:
			var y := .70+i*(h-.94)/6.
			_box("buyan_seam",Vector3(0,y,face+side*.009),Vector3(w+.048,.051,.035),false,173)
		if side < 0:
			# Plain timber loading doors face the internal court.
			var bays := maxi(2,floori(w/5.6))
			for j in bays:
				var x := ((j+.5)/bays-.5)*w
				_loading_leaf(x,face,side,1.67)
	if lot[5] == "portico":
		_portico(w,d,h)


func _loading_leaf(x: float, z: float, side: int, width: float) -> void:
	var depth := z+side*.074
	_box("buyan_seam",Vector3(x,1.27,depth),Vector3(width+.31,2.54,.213),false,212)
	_box("quay_sash",Vector3(x,1.13,depth+side*.111),Vector3(width,2.21,.09),false,209)
	_box("iron",Vector3(x,1.13,depth+side*.17),Vector3(.042,2.17,.087),false,121)
	for i in 6:
		_box("boards",Vector3(x+(i-2.5)*width/6.,1.16,depth+side*.157),
				Vector3(.052,2.18,.027),false,103)


func _portico(w: float, d: float, h: float) -> void:
	var face := d*.5+.57
	var scale := minf(w*.43,5.08)
	_loading_leaf(0,d*.5,1,1.69)
	_box("stone",Vector3(0,.09,face+.19),Vector3(scale+.39,.17,1.66),false,240)
	for ratio in [-.43,-.23,.23,.43]:
		var p := Vector3(scale*ratio,.17,face+.34)
		_box("buyan_seam",p+Vector3.UP*.06,Vector3(.52,.21,.53),true)
		city._piece("trim",p+Vector3.UP*1.35,Vector3(.41,2.62,.41),false,Vector3.ZERO,"quay_shaft",241)
		_box("trim",p+Vector3.UP*2.7,Vector3(.53,.19,.54))
	_box("trim",Vector3(0,3.10,face),Vector3(scale+.27,.31,1.41))
	city._piece("buyan_lime",Vector3(0,3.23,face),Vector3(scale+.28,.84,1.28),false,
			Vector3.ZERO,"gable",266)
	city._piece("buyan_roof",Vector3(0,3.33,face),Vector3(scale+.46,.9,1.47),false,
			Vector3.ZERO,"gable",281)
	_box("trim",Vector3(0,h-.19,d*.5+.04),Vector3(scale+.26,.12,.19),false,203)


func _portal(portal: Array) -> void:
	var depth: float = portal[3]
	var height := 6.72
	city._site(portal[0],portal[1],portal[4])
	var pose: Transform3D = city.frame
	city.footprints.append(pose.scaled_local(Vector3(portal[2],1,depth)))
	var vaults := Courtyards.new()
	var axes := [[0.,5.24,true],[-5.135,1.59,false],[5.135,1.59,false]]
	for bay: Array in axes:
		var tall: bool = bay[2]
		var sy := 1.05 if tall else .84
		var stock := vaults._arch_mesh(height/sy,&"round" if tall else &"lintel")
		var bake := SurfaceTool.new()
		bake.begin(Mesh.PRIMITIVE_TRIANGLES)
		bake.append_from(stock,0,Transform3D(Basis.from_scale(Vector3(bay[1]/3.6,sy,depth/6.5)),Vector3.ZERO))
		var mesh := bake.commit()
		var tr := pose.translated_local(Vector3(bay[0],0,0))
		var model := Geometry.mesh_part(city,"SalnyCarriageVault" if tall else "SalnyWalkVault",
				Vector3.ZERO,mesh,city.finishes.buyan_lime)
		model.transform = tr
		var shell := mesh.create_trimesh_shape()
		shell.backface_collision = true
		var collider := CollisionShape3D.new()
		collider.shape = shell
		collider.transform = tr
		city.solid.add_child(collider)
		city.court_floors.append(tr.scaled_local(Vector3(bay[1]-.11,1,depth+.19)))
		for side in [-1,1]:
			var face: float = side*(depth*.5+.09)
			if not tall:
				_box("trim",Vector3(bay[0],3.02,face),Vector3(1.78,.24,.31))
				continue
			var before := Vector3(bay[0]-2.62,2.678,face)
			for i in range(1,17):
				var u := -1.+float(i)/8.
				var next := Vector3(bay[0]+u*2.62,(2.55+1.8*sqrt(maxf(0.,1.-u*u)))*sy+.125,face)
				var edge := next-before
				city._piece("trim",(next+before)*.5,Vector3(edge.length()+.032,.237,.27),false,
						Vector3(0,0,atan2(edge.y,edge.x)),"box",235)
				before = next
	for pier: Array in city.survey.salny_piers:
		city._site(pier[0],pier[1],pier[4])
		var w: float = pier[2]
		_box("buyan_lime",Vector3.UP*(height*.5-.08),Vector3(w,height+.16,depth),true)
		_box("stone",Vector3.UP*.27,Vector3(w,.56,depth+.18))
		for y in [.71,1.27,1.83,2.39,2.95,3.51,4.07,4.63,5.19,5.75]:
			for side in [-1,1]:
				_box("buyan_seam",Vector3(0,y,side*(depth*.5+.015)),Vector3(w,.052,.041),false,195)
	city.frame = pose
	_box("trim",Vector3.UP*(height-.126),Vector3(14.55,.29,depth+.66))
	city._piece("buyan_lime",Vector3.UP*(height-.044),Vector3(14.48,2.03,depth+.24),false,
			Vector3.ZERO,"gable",320)
	city._piece("buyan_roof",Vector3.UP*(height+.039),Vector3(14.69,2.08,depth+.55),false,
			Vector3.ZERO,"gable",325)
	city._sign("САЛЬНЫЕ АМБАРЫ",Vector3(0,5.46,depth*.5+.201),4.6)


func _annex(lot: Array) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	city._site(lot[0],lot[1],lot[4])
	city.footprints.append(city.frame.scaled_local(Vector3(w,1,d)))
	var tint := "brick" if lot[5] == "watch" else "ochre"
	_box(tint,Vector3.UP*1.81,Vector3(w,3.7,d),true)
	_box("stone",Vector3.UP*.18,Vector3(w+.12,.37,d+.1))
	city._piece("buyan_roof",Vector3.UP*3.67,Vector3(d+.29,1.16,w+.26),false,
			Vector3(0,PI*.5,0),"gable",230)
	_loading_leaf(0,d*.5,1,1.13)
	city.front_doors.append(city.frame.translated_local(Vector3(0,0,d*.5)))
	for side in [-1,1]:
		var u: float = side*w*.31
		_box("trim",Vector3(u,1.96,d*.5+.052),Vector3(.87,1.16,.19))
		_box("panes",Vector3(u,1.96,d*.5+.152),Vector3(.68,.94,.085),false,169)
		_box("quay_sash",Vector3(u,1.96,d*.5+.204),Vector3(.047,.97,.033),false,122)
	if lot[5] == "scale":
		city._sign("ВѢСОВАЯ",Vector3(0,2.93,d*.5+.147),1.99)
