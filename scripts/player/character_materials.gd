extends RefCounted

enum Finish { WOOL, SKIN, HAIR, LEATHER, METAL, COTTON, EYE, FACE, FELT, STRIPED_WOOL }

const SURFACE := preload("res://materials/characters/character_surface.gdshader")
const PORTRAIT := preload("res://resources/textures/characters/portrait_albedo.png")
const HAIR := preload("res://resources/textures/characters/fur_albedo.png")
const WOOL_ALBEDO := preload("res://resources/textures/characters/wool_albedo.jpg")
const WOOL_NORMAL := preload("res://resources/textures/characters/wool_normal.jpg")
const WOOL_CHANNELS := preload("res://resources/textures/characters/wool_ao_roughness.jpg")
const ROUGHNESS := [0.90, 0.86, 0.91, 0.58, 0.42, 0.94, 0.29, 0.86, 0.94, 0.91]
const SPECULAR := [0.12, 0.15, 0.13, 0.28, 0.52, 0.10, 0.30, 0.15, 0.12, 0.12]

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
		elif finish in [Finish.WOOL, Finish.COTTON, Finish.STRIPED_WOOL]:
			surface.set_shader_parameter(&"wool_albedo", WOOL_ALBEDO)
			surface.set_shader_parameter(&"wool_normal", WOOL_NORMAL)
			surface.set_shader_parameter(&"wool_ao_roughness", WOOL_CHANNELS)
		material = surface
	_materials[key] = material
	return material
