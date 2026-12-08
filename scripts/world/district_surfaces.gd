@tool
extends RefCounted

enum Finish { PLASTER, CUT_STONE, PAVEMENT, WOOD, GRAVEL, LAWN, QUAY_STONE, SHEET_METAL, BRONZE }

const GLASS := preload("res://materials/district_glazing.gdshader")
const BRICK := preload("res://materials/warehouse_brick.gdshader")
const MASONRY := preload("res://materials/district_masonry.gdshader")


static func make(tint: Color, finish: Finish) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = MASONRY
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"finish", finish)
	return material


static func brick(tint: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BRICK
	material.set_shader_parameter(&"brick_color", tint)
	return material

static func glazing() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GLASS
	return material
