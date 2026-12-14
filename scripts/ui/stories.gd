extends RefCounted

const Period = preload("res://scripts/ui/period_theme.gd")
const GOLD := Color("dfbb84")
const IVORY := Color("f6ead3")
const ART := preload("res://resources/embankment.png")


static func panel(color: Color, padding := 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(padding)
	return box


static func theme() -> Theme:
	var skin := Theme.new()
	skin.default_font_size = 17
	for kind in ["Button","OptionButton","CheckButton","PopupMenu"]:
		for state in ["normal","hover","pressed","focus","disabled"]:
			var box := panel(Color("ffffff08") if state=="normal" else Color("793342d9"),7)
			if state=="disabled":
				box.bg_color = Color.TRANSPARENT
			if state=="focus":
				box.bg_color = Color("ac734027")
				box.border_width_left = 3
				box.border_color = GOLD
			skin.set_stylebox(state,kind,box)
		for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
			skin.set_color(key,kind,IVORY)
	skin.set_stylebox("panel","PopupMenu",panel(Color("15191c")))
	skin.set_stylebox("slider","HSlider",panel(Color("414547"),3))
	for state in ["grabber_area","grabber_area_highlight"]:
		skin.set_stylebox(state,"HSlider",panel(GOLD,3))
	return skin


static func backdrop(parent: Control, art: Texture2D = ART) -> void:
	var photo := TextureRect.new()
	photo.texture = art
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var film := ShaderMaterial.new()
	film.shader = preload("res://materials/embankment.gdshader")
	photo.material = film
	parent.add_child(photo)
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func logo(parent: Control, pixels: int) -> void:
	for line in ["GANGSTABURG","━━   1 8 9 9   ━━","S  T  O  R  I  E  S"]:
		var title := Label.new()
		title.text = line
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_override("font",Period.typeface())
		title.add_theme_font_size_override("font_size",pixels)
		title.add_theme_color_override("font_color",IVORY if line=="GANGSTABURG" else GOLD)
		parent.add_child(title)
		pixels = maxi(15,roundi(pixels*.48))


static func reveal(item: Control, delay := 0.0) -> Tween:
	item.modulate.a = 0
	var tween := item.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(item,"modulate:a",1.,.28).set_delay(delay)
	return tween
