extends RefCounted

enum Finish { WOOL, SKIN, HAIR, LEATHER, METAL, COTTON, EYE, FACE, FELT, STRIPED_WOOL, LINEN, SILK }

const SURFACE := preload("res://materials/characters/character_surface.gdshader")
const PORTRAIT := preload("res://resources/textures/characters/portrait_albedo.png")
const HAIR := preload("res://resources/textures/characters/fur_albedo.png")
const WOOL_ALBEDO := preload("res://resources/textures/characters/wool_albedo.jpg")
const WOOL_NORMAL := preload("res://resources/textures/characters/wool_normal.jpg")
const WOOL_CHANNELS := preload("res://resources/textures/characters/wool_ao_roughness.jpg")
const SKIN = preload("res://materials/characters/anatomical_skin.gdshader")
const EYES = preload("res://materials/characters/anatomical_eyes.gdshader")
const FIBRES = preload("res://materials/characters/anatomical_fibres.gdshader")
const SKIN_MAP := preload("res://resources/characters/hero/skin_albedo.png")
const EYE_MAP := preload("res://resources/characters/hero/eyes_albedo.png")
const HAIR_MAP := preload("res://resources/characters/hero/hair_albedo.png")
const BROW_MAP := preload("res://resources/characters/hero/eyebrows_albedo.png")
const WEAVE_MAP := preload("res://resources/characters/hero/shirt_weave_albedo.png")
const WEAVE_NORMAL := preload("res://resources/characters/hero/shirt_weave_normal.png")
const WEAVE_CHANNELS := preload("res://resources/characters/hero/shirt_weave_ao_roughness.png")
const LEATHER_MAP := preload("res://resources/characters/hero/boot_leather_albedo.png")
const ROUGHNESS := [0.90, 0.86, 0.91, 0.58, 0.42, 0.94, 0.29, 0.86, 0.94, 0.91, 0.87, 0.53]
const SPECULAR := [0.12, 0.15, 0.13, 0.28, 0.52, 0.10, 0.30, 0.15, 0.12, 0.12, 0.14, 0.32]

static var _materials: Dictionary = {}


static func get_material(color: Color, finish: Finish = Finish.WOOL, profile := 0) -> Material:
	var key := "%d/%s/%d" % [finish, color.to_html(false), profile]
	if _materials.has(key):
		return _materials[key]
	var material: Material
	if finish == Finish.METAL:
		var metal := StandardMaterial3D.new()
		metal.albedo_color = color
		metal.metallic = 0.76
		metal.roughness = ROUGHNESS[finish]
		metal.metallic_specular = 0.52
		material = metal
	else:
		var surface := ShaderMaterial.new()
		surface.shader = SURFACE
		surface.set_shader_parameter("tint", color)
		surface.set_shader_parameter("profile", profile)
		surface.set_shader_parameter("finish", finish)
		surface.set_shader_parameter("base_roughness", ROUGHNESS[finish])
		surface.set_shader_parameter("base_specular", SPECULAR[finish])
		if finish == Finish.FACE:
			surface.set_shader_parameter(&"portrait_albedo", PORTRAIT)
		elif finish == Finish.HAIR:
			surface.set_shader_parameter(&"hair_albedo", HAIR)
		elif finish == Finish.LEATHER:
			surface.set_shader_parameter(&"tanned_leather_albedo", LEATHER_MAP)
			surface.set_shader_parameter(&"use_tanned_leather", true)
		elif finish in [Finish.WOOL, Finish.COTTON, Finish.STRIPED_WOOL, Finish.LINEN]:
			var plain := finish == Finish.COTTON or finish == Finish.LINEN
			surface.set_shader_parameter(&"wool_albedo", WEAVE_MAP if plain else WOOL_ALBEDO)
			surface.set_shader_parameter(&"wool_normal", WEAVE_NORMAL if plain else WOOL_NORMAL)
			surface.set_shader_parameter(&"wool_ao_roughness", WEAVE_CHANNELS if plain else WOOL_CHANNELS)
			surface.set_shader_parameter(&"wear", clampf(profile / 3.0, 0.0, 1.0))
		material = surface
	_materials[key] = material
	return material


# A small palette of age bands, never one material per person. Skin and eye
# atlases are in MakeHuman UV space, not projected onto the old portrait.
static func anatomical_skin(tint: Color, age: int) -> Material:
	var band := clampi(roundi((age - 23) / 10.0), 0, 5)
	var key := "skin/%s/%d" % [tint.to_html(false), band]
	if not _materials.has(key):
		var skin := ShaderMaterial.new()
		skin.shader = SKIN
		skin.set_shader_parameter(&"dermis", SKIN_MAP)
		skin.set_shader_parameter(&"tint", tint)
		skin.set_shader_parameter(&"reference", Color("#c48c6f"))
		skin.set_shader_parameter(&"maturity", band / 5.0)
		_materials[key] = skin
	return _materials[key]


static func anatomical_eyes(iris: Color) -> Material:
	var key := "iris/%s" % iris.to_html(false)
	if not _materials.has(key):
		var eye := ShaderMaterial.new()
		eye.shader = EYES
		eye.set_shader_parameter(&"atlas", EYE_MAP)
		eye.set_shader_parameter(&"tint", iris)
		_materials[key] = eye
	return _materials[key]


static func anatomical_hair(tint: Color, brows := false) -> Material:
	return _cutout("brows" if brows else "hair", tint, BROW_MAP if brows else HAIR_MAP)


static func _cutout(kind: String, tint: Color, atlas: Texture2D) -> Material:
	var key := "%s/%s" % [kind, tint.to_html(false)]
	if not _materials.has(key):
		var fibre := ShaderMaterial.new()
		fibre.shader = FIBRES
		fibre.set_shader_parameter(&"atlas", atlas)
		fibre.set_shader_parameter(&"tint", tint)
		fibre.set_shader_parameter(&"brows", kind == "brows")
		_materials[key] = fibre
	return _materials[key]
