extends RefCounted

## Waterfront elevations of the actual campaign city. Use the same footprint
## for masonry, collision, address outlines and the pause map. Finish and
## roof shape belong to the 1899 reconstruction, not the OSM data.
const G = preload("res://scripts/world/district_geometry.gd")
const Finish = preload("res://scripts/world/district_surfaces.gd")
const Frontages = preload("res://scripts/world/isaac1899/frontages.gd")
const Map = preload("res://scripts/ui/district_map_plan.gd")
const PROFILES := {
	"165182": [6.8,.72,"academy"], "216655164": [7.6,1.38,"palace"],
	"28567241": [5.0,.95,"academy"], "2870005": [6.9,.94,"palace"],
	"28567239": [6.9,.71,"plain"], "3170387": [6.5,.83,"collegia"],
	"28566714": [7.4,.85,"ionic"], "3296328": [8.6,1.06,"museum"],
	"19826133": [7.4,.70,"warehouse"], "97552311": [6.1,.71,"warehouse"],
	"28566721": [7.6,.64,"customs"], "30352025": [7.2,.89,"hemp"],
	"6152164": [12.4,.74,"obolensky"],
}

var city
var palette_ready := false


func _init(host) -> void:
	city = host


func _palette() -> void:
	if palette_ready:
		return
	palette_ready = true
	city.finishes.quay_roof = Finish.make(Color("66736b"), Finish.Finish.SHEET_METAL)
	city.finishes.quay_dark_roof = Finish.make(Color("4a5351"), Finish.Finish.SHEET_METAL)
	city.finishes.rostral = Finish.make(Color("a5503b"), Finish.Finish.PLASTER)
	city.finishes.quay_sash = Finish.make(Color("584c3e"), Finish.Finish.WOOD)
	var order := CylinderMesh.new()
	order.height = 1.0
	order.top_radius = .38
	order.bottom_radius = .5
	order.radial_segments = 12
	order.rings = 1
	city.shapes.quay_shaft = order
	var cap := CylinderMesh.new()
	cap.height = 1.0
	cap.top_radius = 0.0
	cap.bottom_radius = .5
	cap.rings = 1
	cap.radial_segments = 8
	city.shapes.quay_cap = cap


func build(parent: Node3D, key: String, data: Dictionary) -> void:
	_palette()
	var spec: Array = PROFILES[key]
	var h: float = spec[0]
	var pitch: float = spec[1]
	var style: String = spec[2]
	var group := G.group(parent,"Site"+key)
	if data.walls.size() == 1:
		group.set_meta(&"plan_polygon",Frontages.points(data.walls[0]))
	var color_key: String = "quay_"+data.color
	if not city.finishes.has(color_key):
		city.finishes[color_key] = Finish.make(Color(data.color), Finish.Finish.PLASTER)
	var roof := _roof(group, data, h, pitch)
	roof.set_meta(&"map_ink",Map.Ink.BUILDING)
	var yaw: float = data.quay_yaw
	var center := Vector3(data.center[0],0,data.center[1])
	var basis := Basis(Vector3.UP,yaw)
	# The main elevation follows the water except for the side-on Colleges.
	var public := Vector3.BACK
	if style == "customs":
		public = Vector3.FORWARD
	elif style == "collegia":
		public = Vector3.RIGHT
	var forward := basis*public
	for ring_index in data.walls.size():
		var ring := Frontages.points(data.walls[ring_index])
		for i in ring.size():
			var a := ring[i-1]
			var b := ring[i]
			var edge := b-a
			var mid := (a+b)*.5
			var normal := Vector3(edge.y,0,-edge.x).normalized()
			var front: bool = ring_index == 0 and normal.dot(forward) > .67
			_wall(group, mid, -edge.angle(), edge.length(), h, int(data.levels), color_key, style, front, ring_index > 0)
			if front and style == "collegia" and edge.length() >= .01:
				# Detect the twelve forward projections from the two
				# returns of each OSM bay, even on the skewed street wall.
				var outward := Vector2(forward.x,forward.z)
				var projection := (a-ring[i-2]).dot(outward)>.2 and (b-ring[(i+1)%ring.size()]).dot(outward)>.2
				var local := basis.inverse()*(Vector3(mid.x,0,mid.y)-center)
				var portal: bool = projection and local.z>0 and local.z<data.quay_span[1]/12.
				_college_bay(mid,-edge.angle(),edge.length(),h,projection,portal)

	# Profile-specific classical orders use low relief where the map is
	# compressed. Cornices stay above apertures and columns sit between bays.
	city.frame = Transform3D(basis,center)
	match key:
		"165182":
			_order(Vector3(0,0,8.0),3.12,.24,4,3.05,h-.45,0.,false)
			for side in [-1,1]:
				_order(Vector3(side*7.97,0,7.45),1.75,.17,4,3.05,h-.45,0.,false)
			# The low dome above the river-facing oval hall is not on
			# the Academy's open circular court in the middle.
			_drum(Vector3(0,h+.25,6.53),2.6,.68,.77,"cream",false)
			city._piece("copper",Vector3(0,h+1.66,6.53),Vector3.ONE*.45,
					false,Vector3.ZERO,"statue",250)
		"28566714":
			_order(Vector3(0,0,2.52),6.2,.36,8,2.55,h-.35,1.16,true)
		"28566721":
			_order(Vector3(0,0,-3.04),3.76,.28,8,2.35,h-.35,.73,true,PI)
			_drum(Vector3(-.03,h+.17,-.81),2.62,1.62,.76,"ochre",true)
		"216655164":
			_order(Vector3(-.1,0,3.15),2.5,.29,4,2.2,h-.48,.84,false)
		"3296328":
			# The tower rebuilt in 1948–49 would be anachronistic here.
			# In 1899 only the squat drum and shallow cap were visible.
			_drum(Vector3(-.34,h+.18,2.3),3.24,2.56,.69,"celadon",true)
		"30352025":
			_hemp_weigh_house(h)
	city.frame = Transform3D.IDENTITY


func _roof(group: Node3D, data: Dictionary, height: float, pitch: float) -> MeshInstance3D:
	if data.hipped.is_empty():
		return Frontages.sheet(group,"Masonry",Frontages.points(data.roof),height,city.finishes.quay_roof)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,data.hipped.size(),9):
		# The stored exterior winding in XZ becomes clockwise from +Y.
		var face := PackedVector3Array()
		for j in [0,3,6]:
			face.append(Vector3(data.hipped[i+j],height+pitch*float(data.hipped[i+j+1]),data.hipped[i+j+2]))
		var normal := (face[2]-face[0]).cross(face[1]-face[0]).normalized()
		for p in face:
			st.set_uv(Vector2(p.x,p.z))
			st.set_normal(normal)
			st.add_vertex(p)
	return G.mesh_part(group,"Masonry",Vector3.ZERO,st.commit(),city.finishes.quay_roof)


func _wall(group: Node3D, mid: Vector2, yaw: float, wide: float, h: float,
		floors: int, wall: String, style: String, front: bool, courtyard: bool) -> void:
	if wide < .01:
		return
	city._site(mid.x,mid.y,yaw)
	var wall_pose: Transform3D = city.frame
	var body := G.collider(group,"Wall",wall_pose*Vector3(0,h*.5,.19),Vector3(wide+.1,h,.4))
	body.rotation.y = yaw
	city._piece(wall,Vector3(0,h*.5-.026,.19),Vector3(wide+.092,h+.053,.4),false,Vector3.ZERO,"box",320)
	city._piece("stone",Vector3(0,.27,.005),Vector3(wide+.125,.54,.19),false,Vector3.ZERO,"box",310)
	city._piece("trim",Vector3(0,h-.12,-.012),Vector3(wide+.14,.24,.35),false,Vector3.ZERO,"box",310)
	city._piece("quay_roof",Vector3(0,h-.007,-.014),Vector3(wide+.18,.12,.43),false,Vector3.ZERO,"box",290)
	if wide < 1.46 or (front and style == "collegia"):
		return
	var count := maxi(1,roundi(wide/(2.2 if courtyard else 1.72)))
	if style == "obolensky" and front and wide > 12.0:
		count = 15
	var bay := wide/count
	var rusticated := front and style in ["academy","palace","ionic","customs","hemp","obolensky"]
	var step := (h-.90)/floors
	for level in floors:
		var y := .64+step*(level+.5)
		var high := step*(.58 if style == "hemp" else .64)
		var window_w := minf(1.08,bay*(.61 if style=="obolensky" else .56))
		if front and style == "warehouse":
			high *= 1.12
			window_w = minf(1.28,bay*.69)
		if not courtyard and level>0:
			city._piece("trim",Vector3(0,y-step*.5,0),Vector3(wide+.03,.115,.22),false,Vector3.ZERO,"box",142)
		for j in count:
			var u := bay*(j+.5)-wide*.5
			var entry := front and level == 0 and j == count/2 and wide > 3.2 and style not in ["academy","collegia","hemp"]
			if entry:
				_entry(u,minf(step+.52,3.1),minf(bay*.74,1.55))
				if style == "obolensky" and wide > 12.0:
					city.front_doors.append(wall_pose.translated_local(Vector3(u,0,-.08)).rotated_local(Vector3.UP,PI))
				continue
			_window(u,y,window_w,high,front and style in ["museum","warehouse","palace","customs"],courtyard)
			if rusticated and level == 0:
				# The courses stop at the window jambs. Keep the two
				# squared ends recessed rather than visibly crossing glass.
				var remaining := (bay-window_w-.24)*.5
				if remaining>.05:
					for side in [-1,1]:
						for row in [-1,0,1]:
							city._piece("trim",Vector3(u+side*(bay-remaining)*.5,y+row*step*.24,-.055),
									Vector3(remaining-.022,.061,.14),false,Vector3.ZERO,"box",93)
			if front and style == "academy" and bay>1.45 and j>0 and level>0:
				city._piece("trim",Vector3(u-bay*.5,y,-.021),Vector3(.22,step*.86,.31),false,Vector3.ZERO,"box",124)


func _college_bay(mid: Vector2, yaw: float, width: float, h: float, projection: bool, portal: bool) -> void:
	# The compressed eastern wall is 25 segments of only 0.58–1.1 m.
	# Apply one reduced bay to each actual wall, not a row across its returns.
	city._site(mid.x,mid.y,yaw)
	var step := (h-.90)/3.
	for level in 3:
		var y := .64+step*(level+.5)
		if portal and level == 0:
			# One university entrance, not twelve eighteenth-century porches.
			# Model the existing wall in relief; do not promise a new interior.
			_entry(0,2.1,.72)
			city._piece("trim",Vector3(0,2.24,-.113),Vector3(1.15,.17,.35))
		else:
			var pane := minf(width*.50,.49)
			_window(0,y,pane,step*(.51 if level != 1 else .59),false,false)
		if level > 0:
			city._piece("trim",Vector3(0,y-step*.5,0),Vector3(width+.025,.095,.2),
					false,Vector3.ZERO,"box",142)
	if not projection:
		return
	for side in [-1,1]:
		city._piece("trim",Vector3(side*(width*.5-.034),4.4,-.038),
				Vector3(.089,3.71,.23),false,Vector3.ZERO,"box",180)
	city._piece("trim",Vector3(0,h-.015,-.03),Vector3(1.23,1.1,.29),
			false,Vector3.ZERO,"baroque_attic",225)
	city._piece("quay_dark_roof",Vector3(0,h-.019,1.64),Vector3(1.51,1.16,2.56),
			false,Vector3.ZERO,"gable",225)
	city._piece("stone",Vector3(0,h+.458,-.179),Vector3(.34,.42,.074),
			false,Vector3.ZERO,"sack",142)


func _window(x: float, y: float, w: float, h: float, arched: bool, service: bool) -> void:
	var surround := "stone" if service else "trim"
	if arched and w>.5:
		var radius := w*.5
		var spring := h*.24
		for i in 7:
			var a := PI*(i+.5)/7.
			city._piece(surround,Vector3(x+radius*cos(a),y+spring+radius*.59*sin(a),-.122),
					Vector3(maxf(.12,radius*.53),.134,.2),false,Vector3(0,0,a-PI*.5),"box",105)
		var rectangular := h*.5+spring
		city._piece("panes",Vector3(x,y+spring-rectangular*.5,-.075),Vector3(w*.94,rectangular,.067),false,Vector3.ZERO,"box",180)
		# Inset fanlight, inside the smaller radius of the stone arch.
		city._piece("panes",Vector3(x,y+spring+radius*.105,-.077),Vector3(w*.64,radius*.21,.068),false,Vector3.ZERO,"box",128)
		for side in [-1,1]:
			city._piece(surround,Vector3(x+side*radius,y+spring-rectangular*.5,-.099),Vector3(.095,rectangular+.04,.21),false,Vector3.ZERO,"box",110)
		city._piece("quay_sash",Vector3(x,y+spring-rectangular*.5,-.116),Vector3(.045,rectangular,.08),false,Vector3.ZERO,"box",86)
	else:
		city._piece(surround,Vector3(x,y,-.06),Vector3(w+.175,h+.14,.185),false,Vector3.ZERO,"box",125)
		city._piece("panes",Vector3(x,y,-.124),Vector3(w,h,.084),false,Vector3.ZERO,"box",204)
		city._piece("quay_sash",Vector3(x,y,-.169),Vector3(.046,h,.075),false,Vector3.ZERO,"box",86)
		if not service:
			city._piece("quay_sash",Vector3(x,y+.13*h,-.169),Vector3(w,.044,.075),false,Vector3.ZERO,"box",80)
	city._piece(surround,Vector3(x,y-h*.5-.065,-.14),Vector3(w+.26,.12,.27),false,Vector3.ZERO,"box",95)


func _entry(x: float, high: float, w: float) -> void:
	city._piece("trim",Vector3(x,high*.5,-.073),Vector3(w+.29,high+.11,.23))
	city._piece("quay_sash",Vector3(x,high*.5,-.168),Vector3(w,high,.115))
	for side in [-1,1]:
		city._piece("iron",Vector3(x+side*.08,high*.447,-.224),Vector3(.045,.15,.075),false,Vector3.ZERO,"box",76)


func _order(at: Vector3, width: float, depth: float, n: int, base: float,
		top: float, rise: float, ionic: bool, yaw := 0.) -> void:
	var saved: Transform3D = city.frame
	city.frame = saved.translated_local(at).rotated_local(Vector3.UP,yaw)
	for i in n:
		var x := width*(float(i)/(n-1)-.5)
		var radius := minf(.43,width/n*.36)
		city._piece("trim",Vector3(x,(base+top)*.5,depth),Vector3(radius,top-base,radius),false,Vector3.ZERO,"quay_shaft",248)
		city._piece("trim",Vector3(x,base+.061,depth),Vector3(radius*1.53,.145,radius*1.6),false,Vector3.ZERO,"box",162)
		city._piece("trim",Vector3(x,top-.11,depth),Vector3(radius*(1.9 if ionic else 1.6),.22,radius*1.65),false,Vector3.ZERO,"box",184)
		if ionic:
			for side in [-1,1]:
				city._piece("trim",Vector3(x+radius*.61*side,top-.21,depth+.07),Vector3(.148,.112,.148),
						false,Vector3(PI/2,0,0),"tube",95)
	city._piece("trim",Vector3(0,top+.11,depth*.69),Vector3(width+.49,.28,depth+.44),false,Vector3.ZERO,"box",280)
	city._piece("stone",Vector3(0,base-.12,depth*.74),Vector3(width+.51,.24,depth+.37),false,Vector3.ZERO,"box",225)
	if rise>.0:
		city._piece("trim",Vector3(0,top+.24,depth),Vector3(width+.65,rise,depth+.53),false,Vector3.ZERO,"gable",290)
	city.frame = saved


func _drum(at: Vector3, w: float, base: float, cap: float, tint: String, windows: bool) -> void:
	city._piece(tint,at+Vector3.UP*(base*.5),Vector3(w,base+.16,w),false,Vector3.ZERO,"tube",310)
	city._piece("trim",at+Vector3.UP*(base-.08),Vector3(w+.19,.21,w+.19),false,Vector3.ZERO,"tube",310)
	if windows:
		for i in 8:
			var a := TAU*i/8.
			var p := at+Vector3(sin(a)*w*.502,base*.57,cos(a)*w*.502)
			city._piece("trim",p,Vector3(.49,base*.55,.11),false,Vector3(0,a,0),"box",160)
			city._piece("panes",p+Vector3(sin(a),0,cos(a))*.06,Vector3(.34,base*.43,.08),
					false,Vector3(0,a,0),"box",186)
	city._piece("quay_dark_roof",at+Vector3.UP*(base+cap*.5),Vector3(w+.26,cap,w+.26),false,Vector3.ZERO,"quay_cap",320)


func _hemp_weigh_house(h: float) -> void:
	# Two-storey central weighing house; the flanks have four closely
	# spaced warehouse levels. Face the river, not the rear loading court.
	for u in [-.82,.82]:
		for y in [2.28,5.23]:
			city._piece("trim",Vector3(u,y,4.59),Vector3(.78,1.9,.26),false,Vector3.ZERO,"box",166)
			city._piece("panes",Vector3(u,y,4.748),Vector3(.59,1.62,.07),false,Vector3.ZERO,"box",185)
			city._piece("quay_sash",Vector3(u,y,4.804),Vector3(.039,1.63,.068),false,Vector3.ZERO,"box",80)
	city._piece("quay_sash",Vector3(0,1.42,4.71),Vector3(1.03,2.67,.17),false,Vector3.ZERO,"box",154)
	city._piece("trim",Vector3(0,3.72,4.94),Vector3(2.42,.19,.72),false,Vector3.ZERO,"box",163)
	for i in 9:
		city._piece("iron",Vector3((i-4)*.249,4.14,5.26),Vector3(.046,.79,.05),false,Vector3.ZERO,"box",98)
	city._piece("iron",Vector3(0,4.54,5.26),Vector3(2.12,.072,.096),false,Vector3.ZERO,"box",112)
	city._piece("trim",Vector3(0,h-.05,4.40),Vector3(3.92,.93,.35),false,Vector3.ZERO,"gable",238)


## The Exchange is a temple on a granite platform, not a row house with
## an eleven-column porch. Count the corners once in its 44-column order.
func build_exchange() -> void:
	_palette()
	city._site(-289,-597,PI/2)
	city.footprints.append(city.frame.scaled_local(Vector3(27,1,17)))
	city._piece("stone",Vector3.UP*.49,Vector3(26.9,1.01,15.10),true,Vector3.ZERO,"box",340)
	city._piece("trim",Vector3.UP*1.01,Vector3(26.96,.21,15.16),false,Vector3.ZERO,"box",330)
	city._piece("cream",Vector3.UP*4.97,Vector3(23.12,8.0,12.08),true,Vector3.ZERO,"box",330)
	for side in [-1,1]:
		for i in 10:
			_doric(Vector3((i-4.5)*2.77,1.12,side*7.23))
		for i in range(1,13):
			_doric(Vector3(side*12.465,1.12,(float(i)/13.-.5)*14.46))
		# Wide platform steps in the end bays; no extension into a street.
		for i in 6:
			var rise := (i+1)*.164
			city._piece("stone",Vector3(0,rise*.5,side*(9.17-i*.32)),
					Vector3(14.5,rise,.64),true,Vector3.ZERO,"box",205)
		# Tall, largely blind masonry with an upper semicircular end light.
		var z: float = side*6.085
		city._piece("quay_sash",Vector3(0,2.52,z),Vector3(2.26,2.91,.145),false,Vector3.ZERO,"box",190)
		for j in 17:
			var a := PI*(j+.5)/17.
			city._piece("trim",Vector3(3.24*cos(a),6.12+1.98*sin(a),z),Vector3(.32,.259,.26),
					false,Vector3(0,0,a-PI*.5),"box",173)
		for j in range(-4,5):
			var x := j*.662
			var h := 1.77*sqrt(1.0-pow(x/3.01,2.0))
			city._piece("panes",Vector3(x,6.12+h*.5,z+side*.116),Vector3(.60,h,.08),false,Vector3.ZERO,"box",226)
		city._piece("trim",Vector3(0,9.41,side*7.41),Vector3(26.87,.69,1.38),false,Vector3.ZERO,"box",320)
		city._piece("trim",Vector3(side*12.4,9.41,0),Vector3(1.54,.69,15.8),false,Vector3.ZERO,"box",320)
		city._piece("cream",Vector3(0,9.675,side*7.53),Vector3(26.67,1.92,.93),false,Vector3.ZERO,"gable",340)
		# Three sculptural masses recall the documented pediment groups.
		for j in [-1,0,1]:
			var size := 1.10 if j == 0 else .7
			city._piece("trim",Vector3(j*1.03,11.46-.49*absf(j),side*7.34),Vector3.ONE*size,
					false,Vector3(0,0 if side>0 else PI,0),"statue",250)
	city._piece("quay_dark_roof",Vector3(0,9.81,0),Vector3(25.95,1.67,14.91),false,Vector3.ZERO,"gable",340)


func _doric(at: Vector3) -> void:
	city._piece("trim",at+Vector3.UP*3.94,Vector3(.77,7.88,.77),true,Vector3.ZERO,"quay_shaft",315)
	city._piece("trim",at+Vector3.UP*7.76,Vector3(1.02,.37,1.02),false,Vector3.ZERO,"box",230)


func build_rostral_column() -> void:
	# Two seated figures face north and south within the existing plinth.
	# Keep the dimensions / collision and never add a modern gas flame.
	var base: Transform3D = city.frame
	city._piece("stone",Vector3.UP*1.26,Vector3(3.5,2.52,3.5),true)
	city._piece("rostral",Vector3.UP*8,Vector3(2.45,12,2.45),false,Vector3.ZERO,"stack",300)
	for i in 2:
		city.frame = base.rotated_local(Vector3.UP,i*PI)
		city._piece("trim",Vector3(0,2.52,1.455),Vector3(1.34,1.32,1.11),
				false,Vector3.ZERO,"river_figure")
	# Four opposing pairs: the first points to the Exchange and the Neva.
	# Reduce the length and alternate the axis on each higher tier.
	for tier in 4:
		var y := 4.18+tier*2.52
		var scale := 1.-tier*.126
		var radius := 1.225-(y-2.)*(.19*2.45/12.)
		for side in 2:
			var yaw := (tier+1)*PI/2+side*PI
			city.frame = base.rotated_local(Vector3.UP,yaw)
			city._piece("copper",Vector3(0,y,radius-.16),Vector3(1.12,.99,1.77)*scale,
					false,Vector3.ZERO,"rostrum")
			# Applied anchors on the free faces, not running through the bows.
			city.frame = base.rotated_local(Vector3.UP,yaw+PI/2)
			city._piece("copper",Vector3(0,y,radius+.025),Vector3(.082,1.05,.08)*scale,
					false,Vector3(-.039,0,0))
			city._piece("copper",Vector3(0,y+.34*scale,radius+.02),Vector3(.66,.09,.08)*scale)
			for k in [-1,1]:
				city._piece("copper",Vector3(k*.169*scale,y-.37*scale,radius+.018),
						Vector3(.47,.092,.084)*scale,false,Vector3(0,0,k*.63))
	city.frame = base
	city._piece("iron",Vector3.UP*14.25,Vector3(2.6,.7,2.6),false,Vector3.ZERO,"tube")
	# The historical braziers sat on tripods, not on solid drums.
	for leg in 3:
		city.frame = base.rotated_local(Vector3.UP,leg*TAU/3.)
		city._piece("copper",Vector3(0,14.91,.598),Vector3(.106,.701,.106),
				false,Vector3(-.25,0,0),"tube")
	city.frame = base
	city._piece("copper",Vector3.UP*15.42,Vector3(1.61,.46,1.61),false,Vector3(PI,0,0),"stack")
	city._piece("iron",Vector3.UP*15.68,Vector3(1.79,.13,1.79),false,Vector3.ZERO,"tube")


func build_brick_hall(lot: Array, furnace: bool) -> void:
	_palette()
	var w: float = lot[2]
	var d: float = lot[3]
	var h := 6.98
	city._site(lot[0],lot[1],lot[4])
	var base: Transform3D = city.frame
	city.footprints.append(base.scaled_local(Vector3(w,1,d)))
	city._piece("brick",Vector3.UP*(h*.5-.09),Vector3(w,h+.27,d),true,Vector3.ZERO,"box",310)
	city._piece("quay_dark_roof",Vector3.UP*h,Vector3(d+.39,.97,w+.43),false,Vector3(0,PI/2,0),"gable",270)
	for side in 4:
		city.frame = base.rotated_local(Vector3.UP,side*PI/2)
		var width := w if side%2==0 else d
		var face := (d if side%2==0 else w)*.5
		city._piece("stone",Vector3(0,.3,face),Vector3(width+.15,.59,.22),false,Vector3.ZERO,"box",209)
		city._piece("burnt",Vector3(0,h-.23,face),Vector3(width+.23,.42,.29),false,Vector3.ZERO,"box",220)
		city._piece("quay_dark_roof",Vector3(0,h+.075,face),Vector3(width+.29,.20,.31),false,Vector3.ZERO,"box",249)
		var bays := maxi(2,roundi(width/2.85))
		# Rotate the shared negative-Z face routine onto this outer wall.
		city.frame = city.frame.translated_local(Vector3(0,0,face)).rotated_local(Vector3.UP,PI)
		for j in bays:
			var x := ((j+.5)/bays-.5)*width
			var service_door: bool = (side == 0 and j == bays/2)
			if service_door:
				_entry(-x,2.73,1.67)
				city.front_doors.append(base.translated_local(Vector3(x,0,face)))
			else:
				_window(-x,1.96,1.29,1.79,true,true)
			_window(-x,4.91,1.47,2.32,true,true)
			if j>0:
				city._piece("burnt",Vector3(-x+width/bays*.5,3.54,-.061),Vector3(.23,6.11,.21),
						false,Vector3.ZERO,"box",170)
	city.frame = base
	if furnace:
		city._piece("brick",Vector3(w*.39,11.03,0),Vector3(1.18,7.81,1.18),false,Vector3.ZERO,"quay_shaft",270)
		for band in [8.14,14.84]:
			city._piece("burnt",Vector3(w*.39,band,0),Vector3(1.25,.25,1.25),false,Vector3.ZERO,"tube",255)
	city.frame = Transform3D.IDENTITY
