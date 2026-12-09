extends CanvasLayer


var _label := Label.new()
var _geometry := MeshInstance3D.new()
var _lines := ImmediateMesh.new()
var _enabled := false
var _refresh := 0.0


func _ready() -> void:
	layer = 90
	_label.position = Vector2(18, 110)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_label)
	_label.hide()
	_geometry.mesh = _lines
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	_geometry.material_override = material
	_geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_geometry)
	set_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or event.physical_keycode != KEY_F10:
		return
	_enabled = not _enabled
	_label.visible = _enabled
	_geometry.visible = _enabled
	set_process(_enabled)


func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.3
	var audio := get_parent()
	var counts: Vector2i = audio.active_counts()
	var atmosphere := get_tree().get_first_node_in_group(&"district_audio")
	var rows := PackedStringArray(["Audio • %d/%d  ·  loops %d  ·  events %d" %
			[counts.x + counts.y, audio.BUDGETS[audio.quality], counts.x, counts.y]])
	if atmosphere:
		rows.append("%s / %s  ·  rain %.2f" % [atmosphere.district, atmosphere.acoustic, atmosphere.rain])
	rows.append("Music: %s  ·  occlusion: %d rays / tick" %
			[audio.music.state, audio.RAYS_PER_TICK[audio.quality]])
	var peaks := PackedStringArray()
	for i in AudioServer.bus_count:
		var peak := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
		peaks.append("%s %.0f" % [AudioServer.get_bus_name(i), peak])
	rows.append("Peak dB  " + "  ".join(peaks))
	rows.append_array(audio.describe_sources())
	_label.text = "\n".join(rows)
	_draw(audio.source_radii())


func _draw(sources: Array[Vector4]) -> void:
	_lines.clear_surfaces()
	if sources.is_empty() and get_tree().get_nodes_in_group(&"audio_zone").is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for source in sources:
		var center := Vector3(source.x, source.y, source.z)
		_lines.surface_set_color(Color(0.35, 0.81, 0.95))
		for i in 32:
			for sample in [i, i + 1]:
				var angle := TAU * float(sample) / 32.0
				_lines.surface_add_vertex(center + Vector3(cos(angle), 0.0, sin(angle)) * source.w)
	_lines.surface_set_color(Color(0.9, 0.63, 0.28))
	for volume: CollisionShape3D in get_tree().get_nodes_in_group(&"audio_zone"):
		var half := (volume.shape as BoxShape3D).size * 0.5
		for i in 8:
			for axis in 3:
				if i & (1 << axis):
					continue
				for corner in [i, i | (1 << axis)]:
					var direction := Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)
					_lines.surface_add_vertex(volume.to_global(direction * half))
	_lines.surface_end()
