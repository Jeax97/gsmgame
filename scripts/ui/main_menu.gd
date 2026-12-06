extends Control
## Menu principale con il pianeta che scorre sullo sfondo.

signal new_game_requested
signal load_requested(slot: String)

var _map: MapView
var _side: PanelContainer
var _side_v: VBoxContainer
var _side_mode := ""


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
	var saves := Game.list_saves()
	var latest := ""
	var latest_t := ""
	for sl in saves:
		var m: Dictionary = saves[sl]
		if not m.is_empty() and String(m.get("saved", "")) >= latest_t:
			latest_t = String(m.get("saved", ""))
			latest = sl
	if latest != "":
		var bc := UI.accent_button(Defs.t("Continua  ·  %s, %s") % [saves[latest].get("company", ""), saves[latest].get("date", "")], func(): load_requested.emit(latest))
		bc.custom_minimum_size = Vector2(300, 46)
		bc.add_theme_font_size_override("font_size", 15)
		col.add_child(bc)
	var b1: Button = (UI.button if latest != "" else UI.accent_button).call("Nuova partita", func(): new_game_requested.emit())
	b1.custom_minimum_size = Vector2(300, 44)
	b1.add_theme_font_size_override("font_size", 15)
	col.add_child(b1)
	var b2 := UI.button("Carica partita", func(): _toggle_side("load"))
	b2.custom_minimum_size = Vector2(300, 42)
	b2.disabled = latest == ""
	col.add_child(b2)
	var b4 := UI.button("Albo d'oro", func(): _toggle_side("records"))
	b4.custom_minimum_size = Vector2(300, 42)
	col.add_child(b4)
	var b6 := UI.button(Defs.t("Traguardi  (%d/%d)") % [Achievements.count(), Achievements.LIST.size()], func(): _toggle_side("achievements"))
	b6.custom_minimum_size = Vector2(300, 42)
	col.add_child(b6)
	var b5 := UI.button("Impostazioni", func(): _toggle_side("settings"))
	b5.custom_minimum_size = Vector2(300, 42)
	col.add_child(b5)
	var b3 := UI.button("Esci", func(): get_tree().quit())
	b3.custom_minimum_size = Vector2(300, 42)
	col.add_child(b3)
	_side = UI.panel(Color(0.05, 0.07, 0.10, 0.94), 22)
	_side.position = Vector2(620, 110)
	_side.custom_minimum_size = Vector2(620, 0)
	_side.visible = false
	add_child(_side)
	_side_v = UI.vbox(10)
	_side.add_child(_side_v)
	var foot := UI.label("Dati: ETOPO 2022 (NOAA) · GHSL 2020 (JRC, CC-BY 4.0) · Natural Earth · GeoNames (CC-BY 4.0)", 11, UI.FAINT)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(24, -30)
	add_child(foot)
	var ver := UI.label("v0.4 alpha", 11, UI.FAINT, UI.font_mono)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position = Vector2(-120, -30)
	add_child(ver)


func _process(delta: float) -> void:
	if _map:
		_map.center.x += delta * 60.0
		_map._clamp_center()
		_map._redraw_all()


func _toggle_side(mode: String) -> void:
	if _side_mode == mode and _side.visible:
		_side.visible = false
		return
	_side_mode = mode
	_side.visible = true
	UI.clear(_side_v)
	_side.reset_size()
	match mode:
		"load":
			_fill_load()
		"records":
			_fill_records()
		"settings":
			_fill_settings()
		"achievements":
			_fill_achievements()


func _fill_load() -> void:
	_side_v.add_child(UI.title("Carica partita", 22))
	var saves := Game.list_saves()
	for sl in Game.SLOTS:
		var m: Dictionary = saves[sl]
		var p := UI.panel(UI.PANEL2, 12)
		var h := UI.hbox(12)
		p.add_child(h)
		var nm := "Salvataggio automatico" if sl == "auto" else Defs.t("Slot %s") % sl
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.caption(nm))
		if m.is_empty():
			v.add_child(UI.label("vuoto", 14, UI.FAINT))
		else:
			v.add_child(UI.label("%s — %s" % [m.get("company", ""), m.get("country", "")], 15, UI.TEXT, UI.font_semibold))
			v.add_child(UI.label(Defs.t("%s · %s clienti · cassa %s") % [m.get("date", ""), Defs.fmt_int(float(m.get("subs", 0))), Defs.fmt_money(float(m.get("cash", 0)))], 12, UI.DIM))
		h.add_child(v)
		if not m.is_empty():
			var b := UI.accent_button("Carica", func(): load_requested.emit(sl))
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(b)
		_side_v.add_child(p)


func _fill_records() -> void:
	_side_v.add_child(UI.title("Albo d'oro", 22))
	var recs := Game.records()
	if recs.is_empty():
		_side_v.add_child(UI.label("Nessuna partita conclusa. Completa un mandato per entrare nell'albo.", 13, UI.FAINT))
		return
	var w := [40, 200, 110, 120, 100]
	_side_v.add_child(UI.table_row(["", "Società", "Paese", "Valore", "Rendimento"], w, true))
	for i in recs.size():
		var r: Dictionary = recs[i]
		_side_v.add_child(UI.table_row([String(r.get("grade", "")), "%s (%d–%s)" % [r.get("company", ""), int(r.get("start_year", 0)), String(r.get("end", "")).right(4)],
			String(r.get("country", "")), Defs.fmt_money(float(r.get("value", 0))), Defs.t("%s/anno") % Defs.fmt_pct(float(r.get("cagr", 0)), 0)], w, false,
			[UI.ACCENT, UI.TEXT, UI.DIM, UI.TEXT, UI.GREEN if float(r.get("multiple", 0)) >= 1.0 else UI.RED]))


func _fill_achievements() -> void:
	_side_v.add_child(UI.title(Defs.t("Traguardi  %d/%d") % [Achievements.count(), Achievements.LIST.size()], 22))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	_side_v.add_child(g)
	for a in Achievements.LIST:
		var on := Achievements.is_unlocked(a["id"])
		var p := UI.panel(UI.PANEL2 if on else Color(0.06, 0.08, 0.10, 0.9), 8, Color("#ffd166") if on else UI.BORDER)
		p.custom_minimum_size = Vector2(282, 0)
		var v := UI.vbox(0)
		p.add_child(v)
		v.add_child(UI.label(("🏆 " if on else "🔒 ") + a["name"], 13, UI.TEXT if on else UI.FAINT, UI.font_semibold))
		var d := UI.label(a["desc"], 11, UI.DIM if on else UI.FAINT)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
		g.add_child(p)


func _fill_settings() -> void:
	_side_v.add_child(UI.title("Impostazioni", 22))
	var fs := CheckButton.new()
	fs.text = "Schermo intero"
	fs.button_pressed = Settings.get_value("fullscreen")
	fs.toggled.connect(func(on): Settings.set_value("fullscreen", on))
	_side_v.add_child(fs)
	var tut := CheckButton.new()
	tut.text = "Mostra il tutorial nelle nuove partite"
	tut.button_pressed = Settings.get_value("tutorial")
	tut.toggled.connect(func(on): Settings.set_value("tutorial", on))
	_side_v.add_child(tut)
	_side_v.add_child(_choice("Lingua (richiede riavvio)", [["it", "Italiano"], ["en", "English"]], "lang"))
	_side_v.add_child(_choice("Salvataggio automatico", [[0, "Mai"], [3, "Ogni 3 mesi"], [6, "Ogni 6 mesi"], [12, "Ogni anno"]], "autosave"))
	_side_v.add_child(_choice("Dimensione interfaccia", [[0.9, "90%"], [1.0, "100%"], [1.15, "115%"], [1.3, "130%"]], "ui_scale"))
	var vh := UI.hbox(10)
	vh.add_child(UI.label("Volume effetti", 13, UI.DIM))
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = float(Settings.get_value("volume"))
	sl.custom_minimum_size = Vector2(260, 0)
	sl.value_changed.connect(func(x): Settings.set_value("volume", x))
	vh.add_child(UI.spacer())
	vh.add_child(sl)
	_side_v.add_child(vh)


func _choice(label: String, opts: Array, key: String) -> Control:
	var h := UI.hbox(10)
	h.add_child(UI.label(label, 13, UI.DIM))
	h.add_child(UI.spacer())
	var ob := OptionButton.new()
	var cur = Settings.get_value(key)
	for i in opts.size():
		ob.add_item(opts[i][1])
		if (typeof(cur) == TYPE_STRING and str(opts[i][0]) == cur) or (typeof(cur) != TYPE_STRING and is_equal_approx(float(opts[i][0]), float(cur))):
			ob.select(i)
	ob.custom_minimum_size = Vector2(200, 0)
	ob.item_selected.connect(func(i): Settings.set_value(key, opts[i][0]))
	h.add_child(ob)
	return h
