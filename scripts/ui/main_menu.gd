extends Control
## Menu principale con il pianeta che scorre sullo sfondo.

signal new_game_requested
signal load_requested

var _map: MapView


func _ready() -> void:
	_map = MapView.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_map)
	_map.setup(Game.geo)
	_map.look_at_lonlat(10.0, 30.0, 0.075)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.05, 0.08, 0.96))
	g.set_color(1, Color(0.03, 0.05, 0.08, 0.15))
	grad.gradient = g
	grad.fill_from = Vector2(0, 0)
	grad.fill_to = Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = grad
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)

	var col := UI.vbox(14)
	col.position = Vector2(110, 170)
	col.custom_minimum_size = Vector2(440, 0)
	add_child(col)
	var tag := UI.label("SIMULATORE DI OPERATORE MOBILE", 13, UI.ACCENT, UI.font_semibold)
	col.add_child(tag)
	col.add_child(UI.label("FREQUENZA", 76, Color.WHITE, UI.font_bold))
	var sub := UI.label("Costruisci una rete mobile su scala mondiale: spettro, siti radio,\npropagazione sul terreno reale, tariffe, concorrenza, bilanci.", 16, UI.DIM)
	col.add_child(sub)
	col.add_child(UI.gap(26))
	var b1 := UI.accent_button("Nuova partita", func(): new_game_requested.emit())
	b1.custom_minimum_size = Vector2(300, 46)
	b1.add_theme_font_size_override("font_size", 16)
	col.add_child(b1)
	var b2 := UI.button("Carica partita", func(): load_requested.emit())
	b2.custom_minimum_size = Vector2(300, 42)
	b2.disabled = not Game.has_save()
	col.add_child(b2)
	var b3 := UI.button("Esci", func(): get_tree().quit())
	b3.custom_minimum_size = Vector2(300, 42)
	col.add_child(b3)
	var foot := UI.label("Dati: ETOPO 2022 (NOAA) · GHSL 2020 (JRC, CC-BY 4.0) · Natural Earth · GeoNames (CC-BY 4.0)", 11, UI.FAINT)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(24, -30)
	add_child(foot)
	var ver := UI.label("v0.1 pre-alpha", 11, UI.FAINT, UI.font_mono)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position = Vector2(-120, -30)
	add_child(ver)


func _process(delta: float) -> void:
	if _map:
		_map.center.x += delta * 60.0
		_map._clamp_center()
		_map._redraw_all()
