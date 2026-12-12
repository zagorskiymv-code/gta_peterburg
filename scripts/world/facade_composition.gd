@tool
extends RefCounted

## A frontage is a composition, not a dye lot. Each row sets the opening module
## in metres, piano-nobile hood, pilaster grouping, balcony axis, cornice and
## roof section. The party-wall/courtyard plan is defined by the street survey.
## Hood: flat/triangle/segment/round. Balcony: none/axis/paired.
const DESIGNS := [
	[&"plain_three_axis",&"classicism",2.50,"flat",0,"none",1,"hip"],
	[&"paired_orders",&"classicism",2.18,"triangle",2,"none",2,"ridge"],
	[&"central_bel_etage",&"classicism",2.82,"triangle",0,"axis",2,"hip"],
	[&"pilastered_ends",&"classicism",2.40,"flat",3,"paired",2,"ridge"],
	[&"restrained_attic",&"late_classicism",2.55,"flat",3,"none",2,"attic"],
	[&"plaster_arcade",&"late_classicism",2.88,"round",0,"none",1,"hip"],
	[&"shallow_resalit",&"late_classicism",2.35,"segment",2,"axis",2,"ridge"],
	[&"rusticated_plinth",&"late_classicism",2.72,"flat",0,"paired",3,"hip"],
	[&"processional_axis",&"empire",2.96,"triangle",2,"axis",3,"hip"],
	[&"garland_belt",&"empire",2.42,"flat",2,"paired",3,"attic"],
	[&"paired_pavilions",&"empire",2.66,"round",3,"paired",2,"ridge"],
	[&"attic_order",&"empire",2.58,"triangle",3,"none",3,"attic"],
	[&"alternate_pediments",&"eclecticism",2.24,"alternate",2,"axis",2,"ridge"],
	[&"tradesmans_loggia",&"eclecticism",2.65,"segment",0,"paired",2,"attic"],
	[&"gabled_axes",&"eclecticism",2.48,"triangle",3,"paired",3,"gable"],
	[&"bow_front",&"eclecticism",2.70,"round",2,"axis",2,"gable"],
	[&"florentine_belt",&"neo_renaissance",2.52,"round",0,"none",3,"hip"],
	[&"paired_palazzo",&"neo_renaissance",2.40,"alternate",2,"paired",3,"ridge"],
	[&"merchant_palazzo",&"neo_renaissance",3.00,"triangle",2,"axis",3,"attic"],
	[&"arcaded_piano",&"neo_renaissance",2.26,"round",3,"axis",2,"hip"],
	[&"broken_pediments",&"neo_baroque",2.46,"alternate",3,"paired",3,"gable"],
	[&"curved_axis",&"neo_baroque",2.89,"segment",2,"axis",3,"gable"],
	[&"twin_bows",&"neo_baroque",2.37,"round",2,"paired",3,"attic"],
	[&"stucco_shoulder",&"neo_baroque",2.74,"segment",3,"none",3,"attic"],
	[&"brick_lesenes",&"industrial_brick",2.22,"segment",2,"none",1,"ridge"],
	[&"workshop_lintels",&"industrial_brick",2.80,"flat",0,"none",2,"ridge"],
	[&"brick_arcade",&"industrial_brick",2.57,"round",3,"none",2,"gable"],
	[&"artisan_gables",&"industrial_brick",2.33,"segment",0,"axis",1,"gable"],
	[&"shallow_curves",&"early_modern",2.84,"segment",0,"axis",1,"hip"],
	[&"grouped_lights",&"early_modern",2.04,"flat",3,"paired",1,"ridge"],
	[&"artisan_bow",&"early_modern",2.62,"round",2,"axis",1,"gable"],
	[&"tall_stair_bays",&"early_modern",2.28,"segment",3,"none",1,"attic"],
]
const PALETTES := ["#c6af8a","#d0c4a7","#aaa98e","#9faeac","#b6b5aa","#c6af9b"]
static var _entries: Array[Dictionary] = []
static var _index := {}


static func all() -> Array[Dictionary]:
	if _entries.is_empty():
		for row: Array in DESIGNS:
			var item := {"id":row[0], "family":row[1], "module":row[2], "hood":row[3],
					"order":row[4], "balcony":row[5], "cornice":row[6], "roof":row[7]}
			item.make_read_only()
			_entries.append(item)
			_index[row[0]] = item
		_entries.make_read_only()
	return _entries


static func select(id: StringName, context: Dictionary) -> Dictionary:
	var entries := all()
	if _index.has(context.get("configuration", &"")):
		return _index[context.configuration]
	var families: Array = []
	match String(context.get("character", "residential")):
		"industrial", "artisan", "workshop": families = [&"industrial_brick",&"eclecticism",&"late_classicism"]
		"commercial", "central": families = [&"neo_renaissance",&"empire",&"neo_baroque",&"eclecticism"]
		"canal", "quay": families = [&"classicism",&"late_classicism",&"neo_renaissance",&"eclecticism"]
	# Mature 1900s national romantic architecture is not a general-purpose style.
	if context.get("experiment_1899",false) and String(context.get("character","")) == "experiment_1899":
		# The two gateway halves share the same restrained street treatment.
		# Give the western return of this single surveyed estate a grouped
		# service-stair axis instead of repeating their third identical front.
		if id == &"ResidentialCourts/EastGardenStreetCourt/Range3@-990,0":
			return _index[&"tall_stair_bays"]
		return entries[28 + id.hash()%4]
	var possible: Array[Dictionary] = []
	for item in entries:
		if item.family == &"early_modern":
			if not context.get("experiment_1899", false):
				continue
		elif not families.is_empty() and not item.family in families:
			continue
		possible.append(item)
	return possible[id.hash() % possible.size()]
