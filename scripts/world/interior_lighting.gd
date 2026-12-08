extends RefCounted


static func environment(color: Color, energy: float, occlusion_radius: float) -> Environment:
	var result := Environment.new()
	result.background_mode = Environment.BG_COLOR
	result.background_color = Color("#17171a")
	result.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	result.ambient_light_color = color
	result.ambient_light_energy = energy
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.ssao_enabled = true
	result.ssao_radius = occlusion_radius
	result.ssao_intensity = 1.22
	result.ssao_light_affect = 0.22
	return result


static func omni(parent: Node3D, at: Vector3, color: Color, energy: float, reach: float,
		shadows := false) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.6
	light.shadow_enabled = shadows
	light.shadow_bias = 0.12
	light.light_size = 0.14
	parent.add_child(light)
	return light
