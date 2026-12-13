extends RefCounted

enum Outfit { DEFAULT, FROCK_COAT, OVERCOAT, LADY_IN_DRESS, LADY_IN_CAPE, SENTRY, PATROLMAN,
	WORKER, MERCHANT, CLERK, TOWNSWOMAN, ELDER, VENDOR, COACHMAN }

enum Hat { BOWLER, CAP, BARE, TOP_HAT, LADIES_HAT, BONNET, FORAGE_CAP }

const G = preload("res://scripts/world/district_geometry.gd")
const Detail = preload("res://scripts/player/character_detail.gd")
const Patterns = preload("res://scripts/player/tailor_patterns.gd")
const Drape = preload("res://scripts/player/cloth_drape.gd")
const Head = preload("res://scripts/player/character_head.gd")
const Materials = preload("res://scripts/player/character_materials.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const PRESETS := {
	Outfit.FROCK_COAT: [0.68, 1.04, Hat.TOP_HAT, "#252b35", "#d0c2ab", "#32343c"],
	Outfit.OVERCOAT: [0.65, 1.02, Hat.BOWLER, "#665044", "#8a5341", "#35363a"],
	Outfit.LADY_IN_DRESS: [0.66, 0.96, Hat.LADIES_HAT, "#60354d", "#ac6b76", "#5d3c4d"],
	Outfit.LADY_IN_CAPE: [0.66, 0.97, Hat.LADIES_HAT, "#c3ae91", "#b88766", "#65556b"],
	Outfit.SENTRY: [1.0, 1.04, Hat.FORAGE_CAP, "#253c34", "#923f37", "#272b2d"],
	Outfit.PATROLMAN: [1.0, 1.0, Hat.FORAGE_CAP, "#394b40", "#753e38", "#2f3333"],
	Outfit.WORKER: [1.0, 1.0, Hat.CAP, "#685544", "#9d8968", "#4c493f"],
	Outfit.MERCHANT: [0.70, 1.01, Hat.BOWLER, "#523b33", "#ae8044", "#413b35"],
	Outfit.CLERK: [1.0, 0.99, Hat.BOWLER, "#4c5860", "#807266", "#383e42"],
	Outfit.TOWNSWOMAN: [0.66, 0.94, Hat.BONNET, "#4e635d", "#c0a57c", "#474c56"],
	Outfit.ELDER: [0.84, 0.94, Hat.BARE, "#776a57", "#87634c", "#514c43"],
	Outfit.VENDOR: [1.0, 0.98, Hat.CAP, "#735246", "#bbab8c", "#50423a"],
	Outfit.COACHMAN: [1.0, 1.0, Hat.TOP_HAT, "#2d3f51", "#464b50", "#343333"],
}

const PORTRAITS := {
	Outfit.FROCK_COAT: [2, "#ba8972", "#534038"],
	Outfit.OVERCOAT: [1, "#b67d64", "#614237"],
	Outfit.LADY_IN_DRESS: [4, "#c89883", "#42312b"],
	Outfit.LADY_IN_CAPE: [8, "#b7846d", "#674532"],
	Outfit.SENTRY: [3, "#a87559", "#3c2d27"],
	Outfit.PATROLMAN: [6, "#b68068", "#4b392f"],
	Outfit.WORKER: [7, "#a16b52", "#473326"],
	Outfit.MERCHANT: [11, "#ba8268", "#625345"],
	Outfit.CLERK: [12, "#be9382", "#615144"],
	Outfit.TOWNSWOMAN: [9, "#a87460", "#392c28"],
	Outfit.ELDER: [5, "#a77c6c", "#827b72"],
	Outfit.VENDOR: [13, "#a57058", "#4e3b2e"],
	Outfit.COACHMAN: [6, "#aa775e", "#4b392f"],
}

static var _apron_mesh: ArrayMesh
static var _apron_pocket: ArrayMesh

var _condition := 0
var _accessory: Node3D
var _cloth: Material
var _accent: Material
var _leather := Materials.get_material(Color("#322821"), Materials.Finish.LEATHER)
var _brass := Materials.get_material(Color("#af8750"), Materials.Finish.METAL)
var _linen := Materials.get_material(Color("#c7bda5"), Materials.Finish.COTTON)


func dress(visual: Visual, outfit: Outfit, hat_override: int, coat: Color, vest: Color, trousers: Color,
		portrait_seed := 0) -> float:
	var preset: Array = PRESETS[outfit]
	var coat_tint := coat if coat.a > 0.0 else Color(preset[3])
	var accent_tint := vest if vest.a > 0.0 else Color(preset[4])
	var trousers_tint := trousers if trousers.a > 0.0 else Color(preset[5])
	_portrait(visual, outfit, portrait_seed)
	# A young office worker may study at the university. This is a costume
	# variant, not a new job: don't change enrollment, address or timetable.
	var student := outfit == Outfit.CLERK and portrait_seed != 0 and visual.appearance.age == 22 and hat_override < 0
	if student:
		coat_tint = Color("#253a35")
		accent_tint = Color("#294575")
		trousers_tint = Color("#343a42")
	_accessory = null
	_condition = posmod(hash(Vector2i(portrait_seed, 731)), 2) if portrait_seed != 0 else 0
	if outfit in [Outfit.WORKER, Outfit.VENDOR, Outfit.ELDER]:
		_condition += 2
	_cloth = Materials.get_material(coat_tint, Materials.Finish.WOOL, _condition)
	var accent_finish := Materials.Finish.WOOL
	if outfit == Outfit.WORKER:
		accent_finish = Materials.Finish.LINEN
	elif outfit in [Outfit.MERCHANT, Outfit.LADY_IN_DRESS]:
		accent_finish = Materials.Finish.SILK
	_accent = Materials.get_material(accent_tint, accent_finish, _condition)
	var formal := outfit == Outfit.FROCK_COAT or (outfit == Outfit.CLERK and not student)
	var suiting := Materials.Finish.STRIPED_WOOL if formal else Materials.Finish.WOOL
	var upper := visual.upper_body
	var replacements := {
		upper.get_node("CoatTorso").material_override: _cloth,
		upper.get_node("LeftLapel").material_override: Materials.get_material(coat_tint.lightened(0.035), Materials.Finish.WOOL, _condition),
		upper.get_node("Waistcoat").material_override: _accent,
		visual.legs[0].get_node("Thigh").material_override: Materials.get_material(trousers_tint, suiting, _condition),
	}
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override in replacements:
			mesh.material_override = replacements[mesh.material_override]
	var style: Hat = preset[2] if hat_override < 0 else hat_override
	_headwear(visual.head, Hat.FORAGE_CAP if student else style, outfit)

	if outfit in [Outfit.LADY_IN_DRESS, Outfit.LADY_IN_CAPE, Outfit.TOWNSWOMAN]:
		_dress(visual, outfit)
	elif outfit in [Outfit.SENTRY, Outfit.PATROLMAN]:
		_uniform(visual, outfit == Outfit.SENTRY)
	else:
		_civilian(visual, outfit)
		if student:
			_university_coat(visual)

	# Fit the cut and all its trim to the same measured body, before skinning.
	# Follow the curved waist rather than the tangent plane of the old back seam.
	for button in ["LeftBackButton", "RightBackButton"]:
		upper.get_node(button).position.z = .134
	for side in [-1., 1.]:
		# The tangent runs back, not out in front of the flank.
		var welt: MeshInstance3D = upper.get_node("LeftPocketWelt" if side < 0. else "RightPocketWelt")
		welt.position = Vector3(side * .110, .146, -.099)
		welt.scale = Vector3(.077, .010, .011)
		welt.rotation_degrees = Vector3(0., -side * 28., side * 4.)
	var skirt := outfit in [Outfit.LADY_IN_DRESS, Outfit.LADY_IN_CAPE, Outfit.TOWNSWOMAN]
	if not student and outfit in [Outfit.FROCK_COAT, Outfit.MERCHANT, Outfit.CLERK, Outfit.ELDER]:
		_day_coat(upper)
	_fit_collar(visual, outfit, student)
	_fit_sleeves(visual, outfit, student)
	if upper.get_node("CoatHem").visible:
		_fit_waist(visual, outfit)
	for i in 2:
		var shoe: MeshInstance3D = visual.ankles[i].get_node("BootUpper")
		shoe.mesh = Patterns.shoe(i, skirt or outfit in [Outfit.CLERK, Outfit.FROCK_COAT])
		var cuff: MeshInstance3D = visual.elbows[i].get_node("ShirtCuff")
		cuff.mesh = Patterns.profile("pleated cuff", [
				Vector4(-.5,.481,.488,0), Vector4(-.39,.50,.505,0),
				Vector4(.29,.501,.495,0), Vector4(.50,.46,.471,0)], .003)
	visual.scale = Vector3.ONE * float(preset[1])
	visual.apply_stature()
	var heavy := outfit in [Outfit.LADY_IN_CAPE, Outfit.MERCHANT, Outfit.OVERCOAT, Outfit.SENTRY]
	visual.carry_arm = visual.elbows.find(_accessory.get_parent()) if _accessory else -1
	visual._cloth = Drape.new(heavy, skirt, _accessory, visual.body.has_node("CoatSkirts"))
	return preset[0]


func _portrait(visual: Visual, outfit: Outfit, portrait_seed: int) -> void:
	var portrait: Array = PORTRAITS[outfit]
	visual.configure_portrait(portrait[0], Color(portrait[1]), Color(portrait[2]), portrait_seed, outfit)


func _headwear(head: Node3D, style: Hat, outfit: Outfit) -> void:
	var brim: MeshInstance3D = head.get_node("BowlerBrim")
	var crown: MeshInstance3D = head.get_node("BowlerCrown")
	var band: MeshInstance3D = head.get_node("BowlerBand")
	match style:
		Hat.TOP_HAT:
			brim.position = Vector3(0, .236, .001)
			brim.scale = Vector3(.256, .021, .275)
			var coachman := outfit == Outfit.COACHMAN
			var height := .116 if coachman else .162
			var silk := Patterns.profile("silk hat", [
					Vector4(-.5,.100,.104,0), Vector4(-.41,.098,.102,.001),
					Vector4(-.12,.090,.096,.002), Vector4(.31,.093,.098,.003),
					Vector4(.46,.099,.102,.004), Vector4(.50,.097,.101,.004)])
			var top := G.mesh_part(head, "SilkTopHat", Vector3(0, .235 + height * .5, .001),
					silk, Materials.get_material(Color("#2c2b2c"), Materials.Finish.SILK))
			top.scale.y = height
			crown.hide()
			band.scale = Vector3(.204, .026, .214)
			band.position = Vector3(0, .251, .001)
			if coachman:
				G.box(head, "HatBuckle", Vector3(0, .249, -.106), Vector3(.031, .023, .009), _brass)
		Hat.CAP, Hat.FORAGE_CAP:
			var service := style == Hat.FORAGE_CAP
			crown.hide()
			band.hide()
			# Both crowns fold back under the wearer’s temple line. The
			# work cap has a slouched front, not a second service cylinder.
			var shape: ArrayMesh
			if service:
				shape = Patterns.profile("service top", [
						Vector4(.249,.097,.099,0), Vector4(.257,.098,.101,0),
						Vector4(.286,.110,.114,.001), Vector4(.292,.114,.119,-.003),
						Vector4(.302,.107,.112,-.004), Vector4(.306,.073,.078,-.005)])
			else:
				shape = Patterns.profile("work cap", [
						Vector4(.220,.108,.110,0), Vector4(.224,.110,.111,0),
						Vector4(.235,.105,.107,0), Vector4(.239,.105,.108,-.003),
						Vector4(.242,.111,.122,-.015), Vector4(.253,.114,.123,-.017),
						Vector4(.271,.105,.113,-.008), Vector4(.286,.086,.092,.001),
						Vector4(.293,.055,.062,.005), Vector4(.295,.027,.034,.003)], .0021)
			G.mesh_part(head, "CapCrown", Vector3.ZERO, shape, _cloth)
			if service:
				# Ease the lower band over the swept hair above both ears.
				var welt := Patterns.profile("faced cap band", [
						Vector4(.220,.108,.109,0), Vector4(.223,.109,.110,0),
						Vector4(.227,.108,.109,0), Vector4(.237,.105,.107,0),
						Vector4(.251,.101,.103,0), Vector4(.256,.100,.102,0)])
				G.mesh_part(head, "ColoredCapBand", Vector3.ZERO, welt, _accent)
				var cockade := _cylinder(head, "Cockade", Vector3(0, .249, -.105), .008, .012, .012, _brass)
				cockade.rotation.x = PI * .5
				# The sentry wears a visorless lower-rank forage cap.
				brim.visible = outfit in [Outfit.PATROLMAN, Outfit.CLERK]
			if brim.visible:
				brim.transform = Transform3D.IDENTITY
				brim.mesh = Patterns.cap_peak()
				brim.material_override = _leather if service else _cloth
		Hat.LADIES_HAT, Hat.BONNET:
			brim.material_override = _accent
			brim.mesh = Patterns.turned_brim()
			brim.position = Vector3(0, .239, 0)
			brim.scale = Vector3.ONE if style == Hat.LADIES_HAT else Vector3(.68, .78, .79)
			crown.material_override = _cloth
			crown.position.y = .295
			crown.scale = Vector3(.203, .116, .211)
			band.hide()
			if style == Hat.LADIES_HAT:
				_hat_bow(head)
				_cylinder(head, "GrosgrainBand", Vector3(0, .256, 0), .023, .100, .104, _linen, 1.027)
			else:
				# Ease over the braided knot, whose full turn spans 126–140 mm
				# above the head pivot. A straight taper cuts through the bun.
				var hood := Patterns.profile("gathered bonnet", [
						Vector4(.086,.049,.039,.090), Vector4(.102,.069,.046,.092),
						Vector4(.119,.080,.053,.091), Vector4(.140,.082,.058,.089),
						Vector4(.165,.086,.057,.085), Vector4(.197,.093,.056,.073),
						Vector4(.215,.094,.054,.061), Vector4(.237,.093,.051,.054),
						Vector4(.250,.069,.045,.047)], .0037)
				G.mesh_part(head, "BonnetBack", Vector3.ZERO, hood, _cloth)
		Hat.BARE:
			brim.hide()
			crown.hide()
			band.hide()


func _hat_bow(head: Node3D) -> void:
	var ribbon := Materials.get_material(Color("#c7bda5"), Materials.Finish.SILK)
	var mesh := Patterns.profile("pinched silk bow", [
			Vector4(-.5,.007,.007,0), Vector4(-.3,.011,.009,.002),
			Vector4(.18,.019,.013,.002), Vector4(.44,.018,.010,0),
			Vector4(.50,.012,.006,-.002)], .001, .64, 12)
	for side in [-1.0, 1.0]:
		var loop := G.mesh_part(head, "RibbonLoop", Vector3(.079 + side*.025, .276 + side*.011, -.067), mesh, ribbon)
		loop.scale.y = .058
		loop.rotation.z = .37 - side * PI * .43
	var knot := G.mesh_part(head, "RibbonKnot", Vector3(.079, .276, -.079), mesh, _accent)
	knot.scale = Vector3(.67, .028, .91)
	knot.rotation.z = 2.87


func _fit_collar(visual: Visual, outfit: Outfit, student: bool) -> void:
	# A stock is sewn to the shoulders, not rigidly to the nodding head.
	# Uniforms and outerwear already have their own high, closed neck.
	visual.head.get_node("ShirtCollar").hide()
	if student or outfit in [Outfit.SENTRY, Outfit.PATROLMAN, Outfit.COACHMAN, Outfit.OVERCOAT]:
		return
	var stock := Patterns.profile("linen stock", [
			Vector4(.509,.085,.066,-.007), Vector4(.537,.077,.072,-.010),
			Vector4(.552,.071,.074,-.012), Vector4(.565,.066,.070,-.013),
			Vector4(.567,.064,.065,-.013)], .0006)
	var cloth := _accent if outfit == Outfit.WORKER else _linen
	if outfit == Outfit.LADY_IN_CAPE:
		cloth = _cloth
	G.mesh_part(visual.upper_body, "NeckStock", Vector3.ZERO, stock, cloth)


func _fit_sleeves(visual: Visual, outfit: Outfit, student: bool) -> void:
	var cut := Detail.Sleeve.JACKET
	match outfit:
		Outfit.LADY_IN_DRESS, Outfit.TOWNSWOMAN:
			cut = Detail.Sleeve.DAY_DRESS
		Outfit.SENTRY, Outfit.PATROLMAN, Outfit.LADY_IN_CAPE:
			cut = Detail.Sleeve.TUNIC
		Outfit.WORKER, Outfit.VENDOR:
			cut = Detail.Sleeve.SHIRT
		Outfit.OVERCOAT, Outfit.MERCHANT, Outfit.COACHMAN, Outfit.ELDER:
			cut = Detail.Sleeve.OUTERWEAR
	if student:
		cut = Detail.Sleeve.TUNIC
	if cut == Detail.Sleeve.JACKET:
		return
	for i in 2:
		var elbow: Node3D = visual.elbows[i]
		var sleeve: MeshInstance3D = visual.arms[i].get_node("UpperSleeve")
		sleeve.mesh = Detail.sleeve(cut, -1. if i == 0 else 1., elbow.position.y)
		var cuff: MeshInstance3D = elbow.get_node("Cuff")
		cuff.material_override = sleeve.material_override
		if cut == Detail.Sleeve.SHIRT:
			cuff.scale = Vector3(.105, .059, .109)
			cuff.position.y = -.211
		elif cut == Detail.Sleeve.DAY_DRESS:
			cuff.scale = Vector3(.101, .033, .103)
			cuff.material_override = _accent


func _day_coat(upper: Node3D) -> void:
	upper.get_node("CoatTorso").mesh = Patterns.fitted(Patterns.Cut.LOUNGE)
	var vest: MeshInstance3D = upper.get_node("Waistcoat")
	vest.transform = Transform3D.IDENTITY
	vest.mesh = Patterns.inset("waistcoat", [
			Vector4(.089,.042,-.117,.010), Vector4(.100,.051,-.118,.012),
			Vector4(.150,.060,-.122,.018), Vector4(.198,.066,-.126,.019),
			Vector4(.247,.072,-.131,.020), Vector4(.296,.081,-.136,.022),
			Vector4(.333,.092,-.138,.025), Vector4(.418,.104,-.127,.026),
			Vector4(.482,.111,-.104,.028)])
	var shirt: MeshInstance3D = upper.get_node("ShirtFront")
	shirt.transform = Transform3D.IDENTITY
	shirt.mesh = Patterns.inset("linen bib", [
			Vector4(.336,.002,-.142,.0), Vector4(.419,.036,-.138,.004),
			Vector4(.483,.061,-.119,.006), Vector4(.505,.071,-.104,.008),
			Vector4(.550,.052,-.071,.011)], .0016)
	for i in 4:
		var button: MeshInstance3D = upper.get_node("WaistcoatButton%d" % i)
		button.position.z = [-.125, -.129, -.134, -.139][i]
	for side in [-1.,1.]:
		var lapel: MeshInstance3D = upper.get_node("LeftLapel" if side < 0. else "RightLapel")
		lapel.mesh = Patterns.notched_lapel(side)


func _fit_waist(visual: Visual, outfit: Outfit) -> void:
	var upper := visual.upper_body
	var lower: MeshInstance3D = upper.get_node("CoatHem")
	if outfit == Outfit.WORKER:
		# Tucked linen over high-waisted trousers. A rounded, split seat
		# joins the two leg meshes; a workman no longer wears a frock tail.
		lower.position = Vector3.ZERO
		lower.scale = Vector3.ONE
		lower.mesh = Patterns.trouser_seat()
		lower.material_override = visual.legs[0].get_node("Thigh").material_override
		var band := Patterns.profile("trouser band", [Vector4(.059,.188,.149,.008),
				Vector4(.063,.192,.153,.008), Vector4(.092,.192,.154,.008),
				Vector4(.097,.189,.151,.008)])
		G.mesh_part(upper, "Waistband", Vector3.ZERO, band, lower.material_override)
	else:
		# In the NPC rig these are metres at the hip, with drape below.
		# Do not apply the legacy box-hip expansion on top of this fit.
		var hem_length := .237 if outfit in [Outfit.CLERK, Outfit.VENDOR] else .293
		lower.scale = Vector3(.492, hem_length, .353)
		lower.position = Vector3(0., .082 - .50 * hem_length, .012)
		if outfit == Outfit.COACHMAN:
			# The seated thigh bends almost 96 degrees. Start the split
			# above the hip pivot so the side seam wraps around the seat.
			lower.scale = Vector3(.516, hem_length, .364)
			lower.set_meta(&"seat_rise", Vector2(.82, .966))


func _dress(visual: Visual, outfit: Outfit) -> void:
	var upper := visual.upper_body
	_hide_parts(upper, ["CoatHem", "BackVent", "BackWaistSeam", "LeftBackButton", "RightBackButton", "LeftLapel",
			"RightLapel", "LeftPocketWelt", "RightPocketWelt", "Cravat", "Waistcoat",
			"WaistcoatButton0", "WaistcoatButton1", "WaistcoatButton2", "WaistcoatButton3"])
	visual.head.get_node("Moustache").hide()

	var bodice: MeshInstance3D = upper.get_node("CoatTorso")
	bodice.mesh = Patterns.fitted(Patterns.Cut.BODICE)
	_hide_parts(upper, ["ShirtFront", "LeftCollar", "RightCollar"])
	if outfit != Outfit.LADY_IN_CAPE:
		# Gathered, high-necked chemisette follows the bust instead of
		# reusing the men's open shirt and collar wings.
		var yoke := Patterns.inset("pintucked yoke", [
				Vector4(.366,.012,-.162,.001), Vector4(.401,.057,-.156,.009),
				Vector4(.433,.088,-.144,.017), Vector4(.480,.091,-.119,.016),
				Vector4(.514,.074,-.103,.012), Vector4(.551,.057,-.077,.009)], .0025)
		G.mesh_part(upper, "Chemisette", Vector3.ZERO, yoke, _linen)
		_buttons(upper, "covered stud", [Vector3(0,.154,-.135), Vector3(0,.208,-.142),
				Vector3(0,.268,-.154), Vector3(0,.328,-.164), Vector3(0,.376,-.163)], .0072, _accent)
	bodice.scale.x = 0.365
	upper.get_node("CoatShoulders").hide()
	upper.get_node("CoatShoulders").scale.x = 0.365
	for arm in visual.arms:
		arm.position.x *= 0.92
		arm.get_node("Shoulder").scale *= 1.22
	for leg in visual.legs:
		_hide_parts(leg, ["Thigh", "Knee/KneeVolume", "Knee/TrouserLeg", "Knee/BootShaft"])
		# Only ankle footwear is rendered. The skirt rides on the hips, independent of torso lean.
		for shoe: MeshInstance3D in leg.get_node("Knee/Ankle").get_children():
			shoe.scale.x *= 0.90
	var skirt_color: Material = _cloth
	if outfit == Outfit.LADY_IN_CAPE:
		skirt_color = Materials.get_material(Color("#635567"))
	var skirt := Patterns.gored_skirt(outfit == Outfit.LADY_IN_DRESS, outfit == Outfit.TOWNSWOMAN)
	G.mesh_part(visual.body, "GoredSkirt", Vector3(0, .091, .006), skirt, skirt_color).rotation.x = PI * .5
	var sash := Patterns.profile("gathered sash", [
			Vector4(.054,.182,.157,.009), Vector4(.059,.181,.158,.009),
			Vector4(.074,.166,.146,.008), Vector4(.083,.165,.147,.007),
			Vector4(.093,.161,.140,.007), Vector4(.105,.160,.137,.007),
			Vector4(.108,.156,.134,.007)], .0015,.0,32)
	G.mesh_part(upper, "WaistSash", Vector3.ZERO, sash, _accent)
	if outfit == Outfit.LADY_IN_CAPE:
		# The buttoned cape overlaps the shirt, not the other way around.
		G.mesh_part(upper, "ShoulderCape", Vector3.ZERO, Patterns.mantle(false), _cloth)
		G.mesh_part(upper, "CapeBinding", Vector3.ZERO, Patterns.mantle(true), _accent)
		_buttons(upper, "cape clasp", [Vector3(.0, .411, -.168)], .014, _brass)
	elif outfit == Outfit.TOWNSWOMAN:
		var hide := Materials.get_material(Color("#74472f"), Materials.Finish.LEATHER)
		_bag(upper, "HouseholdPouch", Vector3(.096,.037,-.148), Vector3(.119,.140,.067), hide)
		var clasp := Patterns.button_row("purse stud", [Vector3(.0,.094,-.542)], .060)
		G.mesh_part(_accessory, "PurseClasp", Vector3.ZERO, clasp, _brass)
	else:
		_gloves(visual)


func _uniform(visual: Visual, sentry: bool) -> void:
	var upper := visual.upper_body
	var tunic: MeshInstance3D = upper.get_node("CoatTorso")
	tunic.mesh = Patterns.fitted(Patterns.Cut.TUNIC)
	var buttons := [Vector3(0,.168,-.134), Vector3(0,.239,-.139), Vector3(0,.31,-.146),
			Vector3(0,.381,-.141), Vector3(0,.452,-.124)]
	_buttons(upper, "service brass", buttons, .0086, _brass)
	upper.get_node("CoatShoulders").hide()
	_hide_parts(upper, ["LeftLapel", "RightLapel", "LeftCollar", "RightCollar", "Cravat", "Waistcoat",
			"ShirtFront", "WaistcoatButton0", "WaistcoatButton1", "WaistcoatButton2", "WaistcoatButton3"])
	_cylinder(upper, "StandCollar", Vector3(0, .545, -.007), .064, .077, .105, _accent)
	_cylinder(upper, "LeatherBelt", Vector3(0, .095, .008), .057, .182, .201, _leather, .81)
	G.box(upper, "Buckle", Vector3(0, .095, -.148), Vector3(.070, .044, .012), _brass)
	for sign_x in [-1.0, 1.0]:
		var board := G.mesh_part(upper, "ShoulderStrap", Vector3(sign_x * .149, .512, .005),
				Patterns.profile("shoulder board", [Vector4(-.006,.060,.031,0),
					Vector4(.002,.062,.032,0), Vector4(.007,.058,.029,0)], .0,.42,12), _accent)
		board.rotation.z = -sign_x * 0.17
		_cylinder(upper, "StrapButton", Vector3(sign_x * .116, .526, -.01), .006, .006, .007, _brass)
	for leg in visual.legs:
		var boot: MeshInstance3D = leg.get_node("Knee/BootShaft")
		boot.mesh = Patterns.boot_shaft()
		boot.show()
		boot.position.y = -0.25
		boot.scale = Vector3(0.157, 0.347, 0.153)
		var trouser_leg: MeshInstance3D = leg.get_node("Knee/TrouserLeg")
		trouser_leg.position.y = -0.056
		trouser_leg.scale.y = 0.16
	if sentry:
		_gloves(visual)
	else:
		G.mesh_part(upper, "SatchelStrap", Vector3.ZERO, Patterns.ribbon("cross strap", [
				Vector3(.139,.068,-.102), Vector3(.088,.152,-.130), Vector3(.017,.278,-.152),
				Vector3(-.056,.397,-.140), Vector3(-.122,.475,-.100), Vector3(-.155,.506,-.041),
				Vector3(-.163,.505,.025)], .020), _leather)
		_bag(upper, "LeatherPouch", Vector3(.151,.046,.117), Vector3(.139,.153,.065), _leather)


func _civilian(visual: Visual, outfit: Outfit) -> void:
	var upper := visual.upper_body
	match outfit:
		Outfit.FROCK_COAT, Outfit.OVERCOAT, Outfit.MERCHANT:
			_hide_parts(upper, ["CoatHem", "BackVent"])
			var length := 0.457 if outfit == Outfit.OVERCOAT else 0.42
			var panels := Patterns.coat_panels(outfit == Outfit.OVERCOAT, outfit == Outfit.MERCHANT)
			var tails := G.mesh_part(visual.body, "CoatSkirts", Vector3(0, .092, .012), panels, _cloth)
			tails.rotation.x = PI * 0.5
			tails.scale.z = length
			if outfit == Outfit.MERCHANT:
				_bag(visual.elbows[1], "MerchantLedger", Vector3(.047,-.39,-.015), Vector3(.057,.14,.163), _leather)
			else:
				_gloves(visual)
				if outfit == Outfit.OVERCOAT:
					_overcoat(upper)
		Outfit.VENDOR:
			_vendor_apron(upper)
		Outfit.WORKER:
			_work_shirt(visual)
		Outfit.CLERK:
			_bag(visual.elbows[0], "DocumentCase", Vector3(-.054,-.412,-.012), Vector3(.072,.17,.211), _leather)
		Outfit.COACHMAN:
			_hide_parts(upper, ["Cravat", "LeftLapel", "RightLapel", "LeftCollar", "RightCollar", "Waistcoat",
					"ShirtFront", "WaistcoatButton0", "WaistcoatButton1", "WaistcoatButton2", "WaistcoatButton3"])
			var kaftan: MeshInstance3D = upper.get_node("CoatTorso")
			kaftan.mesh = Patterns.fitted(Patterns.Cut.KAFTAN)
			_buttons(upper, "kaftan", [Vector3(-.043,.171,-.136), Vector3(-.043,.238,-.139),
					Vector3(-.043,.327,-.144), Vector3(-.043,.407,-.134)], .0075, _brass)
			_cylinder(upper, "KaftanCollar", Vector3(0, .541, -.008), .068, .082, .118, _cloth, 0.88)
			_cylinder(upper, "BroadSash", Vector3(0, .097, .008), .065, .193, .202, _accent, .81)
			_gloves(visual)
		Outfit.ELDER:
			_cylinder(upper, "WoolScarf", Vector3(0, 0.484, 0), 0.095, 0.088, 0.107, _accent)


func _university_coat(visual: Visual) -> void:
	var upper := visual.upper_body
	_hide_parts(upper, ["CoatHem", "BackVent", "CoatShoulders", "LeftLapel", "RightLapel", "Cravat",
			"LeftCollar", "RightCollar", "Waistcoat", "ShirtFront", "WaistcoatButton0",
			"WaistcoatButton1", "WaistcoatButton2", "WaistcoatButton3"])
	upper.get_node("CoatTorso").mesh = Patterns.fitted(Patterns.Cut.TUNIC)
	_cylinder(upper, "UniversityCollar", Vector3(0, .545, -.007), .064, .077, .105, _accent)
	var silver := Materials.get_material(Color("#a8a8a1"), Materials.Finish.METAL)
	_buttons(upper, "student", [Vector3(0, .168, -.134), Vector3(0, .239, -.139),
			Vector3(0, .31, -.146), Vector3(0, .381, -.141), Vector3(0, .452, -.124)], .008, silver)
	var tails := G.mesh_part(visual.body, "CoatSkirts", Vector3(0, .092, .012),
			Patterns.coat_panels(false, false), _cloth)
	tails.rotation.x = PI * .5
	tails.scale.z = .46
	visual.head.get_node("Cockade").material_override = silver


func _vendor_apron(upper: Node3D) -> void:
	if _apron_mesh == null:
		var rows: Array[PackedVector3Array] = []
		# Heights, half widths, and front depths from the hem to the bib.
		for section: Vector3 in [Vector3(-.32,.161,-.253), Vector3(-.25,.167,-.238),
				Vector3(-.16,.163,-.222), Vector3(-.05,.153,-.204), Vector3(.045,.146,-.176),
				Vector3(.098,.143,-.165), Vector3(.134,.112,-.174),
				Vector3(.245,.090,-.181), Vector3(.393,.098,-.174)]:
			var row := PackedVector3Array()
			for column in 21:
				var u := column / 10.0 - 1.0
				var drape := 1.0 - smoothstep(-.26,.14,section.x)
				var folds := cos(u*15.0 + section.x*9.0) * (.002 + .007*drape)
				row.append(Vector3(u*section.y, section.x + absf(u)*.021*drape,
						section.z + .052*u*u + folds))
			rows.append(row)
		_apron_mesh = Head.mesh_rings(rows, true, false, false)
		# Copy the curved gusset rails, including their folds. A tangent
		# box would sink through the canvas on either side of the patch.
		var patch: Array[PackedVector3Array] = []
		for level in [2,3]:
			var edge := PackedVector3Array()
			for index in range(9,17):
				edge.append(rows[level][index] + Vector3.FORWARD * .003)
			patch.append(edge)
		_apron_pocket = Head.mesh_rings(patch, false, false, false)
	_hide_parts(upper, ["Cravat", "LeftLapel", "RightLapel", "LeftPocketWelt", "RightPocketWelt",
			"CoatShoulders", "Waistcoat", "WaistcoatButton0", "WaistcoatButton1",
			"WaistcoatButton2", "WaistcoatButton3", "ShirtFront"])
	upper.get_node("CoatTorso").mesh = Patterns.fitted(Patterns.Cut.BLOUSE)
	var canvas := Materials.get_material(Color("#b1a184"), Materials.Finish.LINEN, _condition)
	G.mesh_part(upper, "GatheredApron", Vector3.ZERO, _apron_mesh, canvas)
	_cylinder(upper, "ApronTies", Vector3(0, .105, .004), .021, .171, .170, _accent, .89)
	for side in [-1.0, 1.0]:
		var strap := Patterns.ribbon("apron:%s" % side, [
				Vector3(side*.083,.378,-.141), Vector3(side*.092,.418,-.132),
				Vector3(side*.114,.477,-.103), Vector3(side*.114,.519,-.055),
				Vector3(side*.115,.541,-.042), Vector3(side*.115,.555,.016),
				Vector3(side*.115,.542,.079), Vector3(side*.113,.510,.086),
				Vector3(side*.089,.435,.142), Vector3(side*.055,.322,.157),
				Vector3(side*.020,.109,.157)], .014, upper.get_node("CoatTorso"))
		G.mesh_part(upper, "ApronStrapLeft" if side < 0. else "ApronStrapRight",
				Vector3.ZERO, strap, canvas)
	G.mesh_part(upper, "ApronPocket", Vector3.ZERO, _apron_pocket, _linen)


func _gloves(visual: Visual) -> void:
	for elbow in visual.elbows:
		for path in ["Hand", "Thumb", "AnatomicalHand"]:
			elbow.get_node(path).material_override = _leather


func _hide_parts(anchor: Node3D, paths: Array) -> void:
	for path in paths:
		anchor.get_node(path).hide()


func _cylinder(anchor: Node3D, title: String, center: Vector3, height: float, top: float, bottom: float,
		material: Material, depth := 1.0) -> MeshInstance3D:
	var key := "turned:%s:%s:%s" % [title, top, bottom]
	var mesh := Patterns.profile(key, [
		Vector4(-.50, bottom*.97, bottom*.97,0), Vector4(-.39,bottom,bottom,0),
		Vector4(.36,top,top,0), Vector4(.50,top*.963,top*.963,0)], 0., 0., 16)
	var part := G.mesh_part(anchor, title, center, mesh, material)
	part.scale = Vector3(1., height, depth)
	return part


func _buttons(upper: Node3D, pattern: String, points: Array, radius: float, finish: Material) -> void:
	var row := G.mesh_part(upper, "TailoredButtons", Vector3.ZERO,
			Patterns.button_row(pattern, points, radius), finish)
	row.visibility_range_end = 12.
	row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _bag(anchor: Node3D, label: String, centre: Vector3, size: Vector3, finish: Material) -> void:
	var pattern := Patterns.purse() if label == "HouseholdPouch" else Patterns.bag()
	_accessory = G.mesh_part(anchor, label, centre, pattern, finish)
	_accessory.scale = size
	if anchor.name == &"Elbow":
		var grip := (Vector3(-signf(centre.x) * .016, -.305, -.026) - centre) / size
		G.mesh_part(_accessory, "LeatherHandle", Vector3.ZERO, Patterns.carry_loop(label, grip), finish)


func _work_shirt(visual: Visual) -> void:
	var upper := visual.upper_body
	_hide_parts(upper, ["Cravat", "LeftLapel", "RightLapel", "ShirtFront", "Waistcoat",
			"WaistcoatButton0", "WaistcoatButton1", "WaistcoatButton2", "WaistcoatButton3",
			"LeftPocketWelt", "RightPocketWelt", "CoatShoulders", "LeftBackButton", "RightBackButton"])
	var blouse := upper.get_node("CoatTorso") as MeshInstance3D
	blouse.mesh = Patterns.fitted(Patterns.Cut.BLOUSE)
	blouse.material_override = _accent
	for arm in visual.arms:
		arm.get_node("UpperSleeve").material_override = _accent
	for side: float in [-1., 1.]:
		var strip := Patterns.ribbon("braces:%s" % side, [
				Vector3(side*.095,.086,-.124), Vector3(side*.100,.102,-.122),
				Vector3(side*.112,.217,-.123), Vector3(side*.127,.333,-.120),
				Vector3(side*.135,.419,-.097), Vector3(side*.133,.481,-.061),
				Vector3(side*.127,.523,-.054), Vector3(side*.122,.539,-.036),
				Vector3(side*.121,.546,.012), Vector3(side*.122,.538,.052),
				Vector3(side*.126,.523,.082), Vector3(side*.122,.481,.097),
				Vector3(side*.091,.419,.121), Vector3(side*.046,.333,.153),
				Vector3(-side*.041,.217,.152), Vector3(-side*.111,.086,.125)], .014, blouse)
		G.mesh_part(upper, "WorkSuspenderLeft" if side < 0. else "WorkSuspenderRight", Vector3.ZERO, strip, _leather)
	_buttons(upper, "work shirt", [Vector3(.0,.173,-.136), Vector3(.0,.248,-.141),
			Vector3(.0,.331,-.148), Vector3(.0,.413,-.133)], .0055, _linen)
	_bag(visual.elbows[1], "WorkBag", Vector3(.055,-.404,-.015), Vector3(.096,.157,.181), _leather)


func _overcoat(upper: Node3D) -> void:
	_hide_parts(upper, ["Waistcoat", "ShirtFront", "WaistcoatButton0", "WaistcoatButton1",
			"WaistcoatButton2", "WaistcoatButton3", "CoatShoulders"])
	upper.get_node("CoatTorso").mesh = Patterns.fitted(Patterns.Cut.GREATCOAT)
	_hide_parts(upper, ["Cravat", "LeftCollar", "RightCollar"])
	for side in [-1.,1.]:
		var lapel: MeshInstance3D = upper.get_node("LeftLapel" if side < 0. else "RightLapel")
		lapel.mesh = Patterns.notched_lapel(side)
		lapel.scale = Vector3(1.19, 1., 1.063)
	var collar := Patterns.profile("turned collar", [
			Vector4(.505,.131,.088,-.004), Vector4(.516,.140,.098,-.004),
			Vector4(.535,.136,.098,-.004), Vector4(.555,.106,.092,-.006),
			Vector4(.564,.082,.080,-.009)], .002)
	G.mesh_part(upper, "TurnedOvercoatCollar", Vector3.ZERO, collar, _cloth)
	var fasteners := []
	for side: float in [-1.,1.]:
		fasteners.append_array([Vector3(.036*side,.126,-.133), Vector3(.036*side,.201,-.137),
				Vector3(.038*side,.282,-.147), Vector3(.043*side,.364,-.152)])
	_buttons(upper, "double breasted", fasteners, .0081, _leather)
