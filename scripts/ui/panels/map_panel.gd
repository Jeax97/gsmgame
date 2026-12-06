extends Control
## Pannello mappa: costruzione siti, livelli di copertura, ispettore tecnico.

var screen  # GameScreen
var map: MapView
var tool := "select"
var selected_site := -1
var sel_cell := Vector2i(-1, -1)
var _tool_btns := {}
var _layer_btns := {}
var _band_checks := {}
var _bands_box: VBoxContainer
var _backhaul := "mw"
var _bh_btn: Button
var _cost_lbl: Label
var _inspector: VBoxContainer
var _legend: Control
var _hover_lbl: Label


func _ready() -> void:
	map = MapView.new()
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(map)
	map.setup(Game.geo)
	map.sites_provider = _sites_for_map
	map.cell_clicked.connect(_on_click)
	map.cell_hovered.connect(_on_hover)
	_build_layers_bar()
	_build_tools()
	_build_inspector()
	_build_legend()
	Game.network_changed.connect(_pull_coverage)
	Game.month_passed.connect(func():
		if Game.net.layer == "load":
			_pull_coverage()
		_refresh_inspector())
	_set_layer("best")
	_focus_country()


func _focus_country() -> void:
	var cid: int = screen.cid
	map.highlight_country = cid
	var mine := Game.sites_in(cid)
	if mine.size() > 0:
		var r := Rect2(Vector2(mine[0]["gx"], mine[0]["gy"]), Vector2.ONE)
		for s in mine:
			r = r.expand(Vector2(s["gx"], s["gy"]))
		map.fit_rect(r.grow(60))
	else:
		var r := Game.geo.country_rect(cid)
		map.fit_rect(r.grow(r.size.length() * 0.04))


func on_country_changed() -> void:
	selected_site = -1
	sel_cell = Vector2i(-1, -1)
	map.selected_cell = sel_cell
	_refresh_inspector()
	_focus_country()
	_rebuild_bands()


func refresh() -> void:
	_rebuild_bands()
	_refresh_inspector()
	map.redraw_overlay()


# ------------------------------------------------------------------ costruzione UI

func _floating(pos: Vector2) -> PanelContainer:
	var p := UI.panel(Color(0.07, 0.09, 0.12, 0.93), 10)
	p.position = pos
	add_child(p)
	return p


func _build_layers_bar() -> void:
	var p := _floating(Vector2(12, 12))
	var h := UI.hbox(4)
	p.add_child(h)
	h.add_child(UI.caption("Livello"))
	for l in [["terrain", "Terreno"], ["pop", "Popolazione"], ["best", "Copertura"], ["2G", "2G"], ["3G", "3G"], ["4G", "4G"], ["5G", "5G"], ["load", "Carico celle"]]:
		var b := Button.new()
		b.text = l[1]
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(_set_layer.bind(l[0]))
		h.add_child(b)
		_layer_btns[l[0]] = b


func _build_tools() -> void:
	var p := _floating(Vector2(12, 64))
	p.custom_minimum_size = Vector2(230, 0)
	var v := UI.vbox(6)
	p.add_child(v)
	v.add_child(UI.caption("Strumenti"))
	for t in [["select", "Seleziona", "Ispeziona celle e siti"], ["macro", "Traliccio macro", "35 m, 3 settori, copertura ampia"], ["rooftop", "Sito su tetto", "22 m, solo aree edificate"], ["small", "Small cell", "8 m, capacità in centro città"]]:
		var b := Button.new()
		b.text = t[1]
		b.tooltip_text = t[2]
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_set_tool.bind(t[0]))
		v.add_child(b)
		_tool_btns[t[0]] = b
	v.add_child(UI.hsep())
	v.add_child(UI.caption("Apparati da installare"))
	_bands_box = UI.vbox(2)
	v.add_child(_bands_box)
	_bh_btn = UI.button("Backhaul: ponte radio", _toggle_backhaul, "Collegamento del sito al core network")
	v.add_child(_bh_btn)
	_cost_lbl = UI.label("", 12, UI.DIM)
	_cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cost_lbl.custom_minimum_size = Vector2(210, 0)
	v.add_child(_cost_lbl)
	_set_tool("select")


func _build_inspector() -> void:
	var p := UI.panel(Color(0.07, 0.09, 0.12, 0.95), 14)
	p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	p.position = Vector2(-352, 12)
	p.custom_minimum_size = Vector2(340, 0)
	add_child(p)
	_inspector = UI.vbox(6)
	p.add_child(_inspector)
	_hover_lbl = UI.label("", 11, UI.FAINT, UI.font_mono)
	_hover_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hover_lbl.position = Vector2(-430, -24)
	add_child(_hover_lbl)


func _build_legend() -> void:
	_legend = Control.new()
	_legend.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_legend.position = Vector2(12, -96)
	_legend.custom_minimum_size = Vector2(330, 50)
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.draw.connect(_draw_legend)
	add_child(_legend)


func _draw_legend() -> void:
	var c := _legend
	c.draw_rect(Rect2(0, 0, 330, 50), Color(0.04, 0.06, 0.09, 0.85))
	var l := Game.net.layer if Game.net else "best"
	if _layer_btns.has("terrain") and (_layer_btns["terrain"].button_pressed or _layer_btns["pop"].button_pressed):
		return
	if l == "load":
		c.draw_string(UI.font_semibold, Vector2(10, 16), "UTILIZZO CELLA SERVENTE (ORA DI PUNTA)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.DIM)
		var labels := [["<50%", 0.3], ["50-75%", 0.6], ["75-90%", 0.8], [">90%", 1.0]]
		for i in 4:
			c.draw_rect(Rect2(10 + i * 78, 24, 70, 10), UI.util_color(labels[i][1]))
			c.draw_string(UI.font_mono, Vector2(10 + i * 78, 46), labels[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.DIM)
		return
	c.draw_string(UI.font_semibold, Vector2(10, 16), "LIVELLO DI SEGNALE (dBm, OUTDOOR)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.DIM)
	var steps := [-65.0, -75.0, -85.0, -95.0, -103.0, -110.0]
	var txt := ["≥-70", "-80", "-90", "-100", "-106", "<-106"]
	for i in 6:
		c.draw_rect(Rect2(10 + i * 52, 24, 48, 10), UI.dbm_color(steps[i]))
		c.draw_string(UI.font_mono, Vector2(10 + i * 52, 46), txt[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.DIM)


func _rebuild_bands() -> void:
	if _bands_box == null:
		return
	var prev := {}
	for b in _band_checks:
		prev[b] = _band_checks[b].button_pressed
	UI.clear(_bands_box)
	_band_checks.clear()
	var mk: CountryMarket = Game.market(screen.cid)
	if mk == null or not mk.entered:
		_bands_box.add_child(UI.label("Nessuna licenza in questo paese.\nVai su Espansione.", 12, UI.AMBER))
		return
	var h: Dictionary = mk.holdings["player"]
	var any := false
	for b in Defs.BANDS:
		var src := Network.spectrum_source(b)
		if int(h.get(src, 0)) <= 0:
			continue
		var t: String = Defs.BANDS[b]["tech"]
		if not mk.tech_allowed(t, Game.year) or Game.year < mk.band_year(b):
			continue
		var cb := CheckBox.new()
		cb.text = "%s  · %s" % [Defs.t(Defs.BANDS[b]["label"]), Defs.TECHS[t]["name"]]
		cb.add_theme_font_size_override("font_size", 12)
		cb.button_pressed = prev.get(b, true)
		cb.toggled.connect(func(_on): _update_cost())
		_bands_box.add_child(cb)
		_band_checks[b] = cb
		any = true
	if not any:
		_bands_box.add_child(UI.label("Nessuno spettro posseduto:\nacquistalo nella scheda Spettro.", 12, UI.AMBER))
	_update_cost()


func _selected_bands() -> Array:
	var out := []
	for b in _band_checks:
		if _band_checks[b].button_pressed:
			out.append(b)
	return out


func _toggle_backhaul() -> void:
	_backhaul = "fiber" if _backhaul == "mw" else "mw"
	_bh_btn.text = "Backhaul: " + ("fibra ottica" if _backhaul == "fiber" else "ponte radio")
	_update_cost()


func _update_cost() -> void:
	if _cost_lbl == null:
		return
	if tool == "select":
		_cost_lbl.text = "Clicca sulla mappa per ispezionare. Trascina per spostarti, rotella per lo zoom."
		return
	var c := Game.site_cost(screen.cid, tool, _selected_bands(), _backhaul)
	var st: Dictionary = Defs.SITE_TYPES[tool]
	var mk: CountryMarket = Game.ensure_market(screen.cid)
	_cost_lbl.text = Defs.t("Costo: %s\nCanone + energia: %s/mese\nPermessi e lavori: ~%d giorni") % [Defs.fmt_money(c), Defs.fmt_money((st["rent"] + st["power"]) * mk.cost_level), st["days"]]


func _set_tool(t: String) -> void:
	tool = t
	for k in _tool_btns:
		_tool_btns[k].button_pressed = k == t
	map.ghost = {}
	_update_cost()
	map.redraw_overlay()


func _set_layer(l: String) -> void:
	for k in _layer_btns:
		_layer_btns[k].button_pressed = k == l
	if l == "terrain":
		map.set_terrain_mode(0)
		map.show_coverage = false
	elif l == "pop":
		map.set_terrain_mode(1)
		map.show_coverage = false
	else:
		map.set_terrain_mode(0)
		map.show_coverage = true
		Game.net.set_layer(l)
		_pull_coverage()
	map.redraw_coverage()
	if _legend:
		_legend.queue_redraw()


func _pull_coverage() -> void:
	var upd := Game.net.take_dirty_textures()
	for k in upd:
		if upd[k] == null:
			map.coverage_tex.erase(k)
		else:
			map.coverage_tex[k] = upd[k]
	map.redraw_coverage()
	map.redraw_overlay()


# ------------------------------------------------------------------ mappa

func _sites_for_map() -> Array:
	var out := []
	for s in Game.sites:
		var state := "on"
		if s["build_left"] > 0:
			state = "building"
		elif s.get("down", 0) > 0:
			state = "down"
		var col: Color = Game.company["color"]
		if Game.net.layer == "load" and s.get("max_util", 0.0) > 0.0:
			col = UI.util_color(s["max_util"])
		out.append({"gx": s["gx"], "gy": s["gy"], "color": col, "state": state, "label": s["name"], "selected": s["id"] == selected_site})
	return out


func _site_near(gx: int, gy: int) -> Dictionary:
	var tol := maxf(1.0, 10.0 / map.zoom)
	var best := {}
	var bd := 1e9
	for s in Game.sites:
		var d := Vector2(s["gx"] - gx, s["gy"] - gy).length()
		if d <= tol and d < bd:
			bd = d
			best = s
	return best


func _on_click(gx: int, gy: int, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		_set_tool("select")
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	if tool == "select":
		var s := _site_near(gx, gy)
		selected_site = s.get("id", -1)
		sel_cell = Vector2i(gx, gy)
		map.selected_cell = sel_cell
		var cid := Game.geo.country_at(gx, gy)
		if cid > 0 and cid != screen.cid and s.is_empty():
			screen.set_country(cid)
		_refresh_inspector()
		map.redraw_overlay()
		return
	var bands := _selected_bands()
	var s := Game.build_site(tool, gx, gy, bands, _backhaul)
	if not s.is_empty():
		selected_site = s["id"]
		_refresh_inspector()
	map.redraw_overlay()


func _on_hover(gx: int, gy: int) -> void:
	var lat := WorldData.gy_to_lat(gy + 0.5)
	var lon := WorldData.gx_to_lon(gx + 0.5)
	_hover_lbl.text = Defs.t("%.4f°%s  %.4f°%s   cella %d,%d") % [absf(lat), "N" if lat >= 0 else "S", absf(lon), "E" if lon >= 0 else "O", gx, gy]
	if tool != "select":
		var why := Game.can_build(tool, gx, gy)
		var f: float = 900.0
		if _selected_bands().size() > 0:
			f = Defs.BANDS[_selected_bands()[0]]["mhz"]
		var rk := float(Propagation.radius_for(f, tool)) / WorldData.KM_PER_CELL * 0.45
		map.ghost = {"gx": gx, "gy": gy, "ok": why == "", "radius_cells": rk, "kx": WorldData.cell_km_x(gy) / WorldData.KM_PER_CELL}
		map.redraw_overlay()


# ------------------------------------------------------------------ ispettore

func _row(parent: Control, k: String, v: String, col := UI.TEXT) -> void:
	var h := UI.hbox(6)
	h.add_child(UI.label(k, 12, UI.DIM))
	h.add_child(UI.spacer())
	h.add_child(UI.mono(v, 12, col))
	parent.add_child(h)


func _refresh_inspector() -> void:
	if _inspector == null:
		return
	UI.clear(_inspector)
	var site := Game.site_by_id(selected_site) if selected_site >= 0 else {}
	if not site.is_empty():
		_site_inspector(site)
	elif sel_cell.x >= 0:
		_cell_inspector(sel_cell.x, sel_cell.y)
	else:
		_country_summary()


func _country_summary() -> void:
	var cid: int = screen.cid
	var mk: CountryMarket = Game.ensure_market(cid)
	_inspector.add_child(UI.caption("Paese"))
	_inspector.add_child(UI.title(mk.name, 20))
	_row(_inspector, "Popolazione", Defs.fmt_int(mk.total_pop))
	_row(_inspector, "Licenza operatore", "sì" if mk.entered else "no", UI.GREEN if mk.entered else UI.AMBER)
	_row(_inspector, "Siti", str(Game.sites_in(cid).size()))
	_inspector.add_child(UI.hsep())
	_inspector.add_child(UI.caption("Copertura popolazione (outdoor / indoor)"))
	for t in Defs.GEN_ORDER:
		_cov_bar(t, Game.net.country_cov(cid, t), Game.net.country_cov(cid, t, true))


func _cov_bar(t: String, out: float, indoor: float) -> void:
	var h := UI.hbox(8)
	var l := UI.label(t, 12, Defs.TECHS[t]["color"], UI.font_semibold)
	l.custom_minimum_size = Vector2(26, 0)
	h.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = out
	bar.custom_minimum_size = Vector2(170, 10)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", UI.sb(Color("#0f151d"), Color(0, 0, 0, 0), 0, 3, 0))
	bar.add_theme_stylebox_override("fill", UI.sb(Defs.TECHS[t]["color"], Color(0, 0, 0, 0), 0, 3, 0))
	h.add_child(bar)
	h.add_child(UI.mono("%s / %s" % [Defs.fmt_pct(out, 0), Defs.fmt_pct(indoor, 0)], 11, UI.DIM))
	_inspector.add_child(h)


func _cell_inspector(gx: int, gy: int) -> void:
	var geo := Game.geo
	var cid := geo.country_at(gx, gy)
	var lat := WorldData.gy_to_lat(gy + 0.5)
	var lon := WorldData.gx_to_lon(gx + 0.5)
	_inspector.add_child(UI.caption(Defs.t("Cella 30\" · %.2f km²") % (WorldData.cell_km_x(gy) * WorldData.KM_PER_CELL)))
	var city := Game.nearest_city(gx, gy)
	_inspector.add_child(UI.title(String(city.get("n", geo.country_name(cid))), 18))
	_row(_inspector, "Paese", geo.country_name(cid))
	_row(_inspector, "Coordinate", "%.4f, %.4f" % [lat, lon])
	_row(_inspector, "Altitudine", "%d m" % int(geo.elev(gx, gy)))
	_row(_inspector, "Densità", "%s ab/km²" % Defs.fmt_int(geo.density(gx, gy)))
	_row(_inspector, "Morfologia", Defs.CLUTTER_NAMES[geo.clutter(gx, gy)])
	_inspector.add_child(UI.hsep())
	_inspector.add_child(UI.caption("Segnale ricevuto (best server)"))
	var sig := Game.net.cell_signal(gx, gy)
	if sig.is_empty():
		_inspector.add_child(UI.label("Nessuna copertura della tua rete.", 12, UI.FAINT))
	for t in Defs.GEN_ORDER:
		if not sig.has(t):
			continue
		var v: float = sig[t]["dbm"]
		var s := Game.site_by_id(sig[t]["site"])
		var thr: float = Defs.TECHS[t]["min_dbm"]
		var q := "indoor" if v >= thr + Defs.INDOOR_LOSS else ("outdoor" if v >= thr else Defs.t("assente"))
		_row(_inspector, "%s · %s" % [t, s.get("name", "?")], "%.1f dBm  %s" % [v, q], UI.dbm_color(v))


func _site_inspector(s: Dictionary) -> void:
	var st: Dictionary = Defs.SITE_TYPES[s["type"]]
	_inspector.add_child(UI.caption(st["label"]))
	var hh := UI.hbox(8)
	hh.add_child(UI.title(s["name"], 20))
	hh.add_child(UI.spacer())
	var state := "IN ESERCIZIO"
	var sc := UI.GREEN
	if s["build_left"] > 0:
		state = "IN COSTRUZIONE"
		sc = UI.AMBER
	elif s.get("down", 0) > 0:
		state = "GUASTO"
		sc = UI.RED
	hh.add_child(UI.label(state, 11, sc, UI.font_semibold))
	_inspector.add_child(hh)
	_row(_inspector, "Località", "%s (%s)" % [s["city"], Game.geo.country_name(s["cid"])])
	_row(_inspector, "Quota terreno", Defs.t("%d m s.l.m.") % int(Game.geo.elev(s["gx"], s["gy"])))
	_row(_inspector, "Altezza antenne", "%d m" % int(s["height"]))
	_row(_inspector, "Potenza TX / EIRP", Defs.t("%.0f dBm / %.1f dBm") % [s["tx_dbm"], Network.eirp_for(s) - Propagation.CABLE_LOSS])
	var sech := UI.hbox(6)
	sech.add_child(UI.label("Settori", 12, UI.DIM))
	sech.add_child(UI.spacer())
	sech.add_child(UI.mono(str(Network.site_sectors(s)), 12))
	if Game.can_split(s):
		var spc := float(Defs.SECTOR_SPLIT["cost"]) * Game.ensure_market(s["cid"]).cost_level
		for r0 in s["radios"]:
			spc += Game.unit_cost(s["cid"], r0["band"]) * Network.radio_units(r0)
		var spb := UI.button("Sectorizza a 6", func(): Game.split_sectors(s); _refresh_inspector(),
			Defs.t("Sostituisce le antenne con 6 settori più stretti: circa +70%% di capacità, stessa copertura. Costo %s") % Defs.fmt_money(spc))
		spb.custom_minimum_size = Vector2(0, 22)
		sech.add_child(spb)
	_inspector.add_child(sech)
	_row(_inspector, "Backhaul", Defs.t("%s (%s Mbps)") % [Defs.t(Defs.BACKHAUL[s["backhaul"]]["label"]), Defs.fmt_int(Defs.BACKHAUL[s["backhaul"]]["cap_mbps"])])
	if s["build_left"] > 0:
		var pb := ProgressBar.new()
		pb.max_value = s["build_total"]
		pb.value = s["build_total"] - s["build_left"]
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 8)
		pb.add_theme_stylebox_override("fill", UI.sb(UI.AMBER, Color(0, 0, 0, 0), 0, 3, 0))
		pb.add_theme_stylebox_override("background", UI.sb(Color("#0f151d"), Color(0, 0, 0, 0), 0, 3, 0))
		_inspector.add_child(pb)
		_inspector.add_child(UI.label(Defs.t("Permessi e lavori: %d giorni rimanenti") % s["build_left"], 12, UI.AMBER))
	_inspector.add_child(UI.hsep())
	_inspector.add_child(UI.caption("Apparati radio"))
	for r in s["radios"]:
		var b: String = r["band"]
		var t: String = Defs.BANDS[b]["tech"]
		var h := UI.hbox(6)
		h.add_child(UI.label(t, 12, Defs.TECHS[t]["color"], UI.font_semibold))
		h.add_child(UI.label(Defs.BANDS[b]["label"], 12))
		h.add_child(UI.spacer())
		var cu := Network.radio_units(r)
		var lim := Game.unit_limit(s, b)
		h.add_child(UI.mono("%d/%d %s" % [cu, lim, Defs.CAPACITY[t]["unit"] if t == "2G" else "port."], 11, UI.DIM))
		if cu < lim:
			var plus := UI.button("+", func(): Game.add_units(s, b, 1); _refresh_inspector(),
				Defs.t("Aggiungi 1 %s per settore (%s)") % [Defs.CAPACITY[t]["unit"], Defs.fmt_money(Game.unit_cost(s["cid"], b) * Network.site_sectors(s) / 3.0)])
			plus.custom_minimum_size = Vector2(24, 22)
			h.add_child(plus)
		if r["build_left"] > 0:
			h.add_child(UI.mono(Defs.t("install. %dg") % r["build_left"], 11, UI.AMBER))
		elif s["util"].has(t):
			var u: float = s["util"][t]
			h.add_child(UI.mono("%s" % Defs.fmt_pct(u, 0), 11, UI.util_color(u)))
		var rm := UI.button("✕", func(): Game.remove_radio(s, b), "Rimuovi apparato")
		rm.custom_minimum_size = Vector2(26, 22)
		h.add_child(rm)
		_inspector.add_child(h)
	# aggiunta apparati
	var mk: CountryMarket = Game.market(s["cid"])
	if mk != null:
		var add := OptionButton.new()
		add.add_item("+ Aggiungi apparato…")
		var opts := ["" ]
		for b in Defs.BANDS:
			var src := Network.spectrum_source(b)
			if int(mk.holdings["player"].get(src, 0)) <= 0 or Game.year < mk.band_year(b):
				continue
			if s["radios"].any(func(r): return r["band"] == b):
				continue
			add.add_item("%s (%s)" % [Defs.t(Defs.BANDS[b]["label"]), Defs.fmt_money(Defs.TECHS[Defs.BANDS[b]["tech"]]["radio_cost"])])
			opts.append(b)
		add.item_selected.connect(func(i):
			if i > 0:
				Game.add_radio(s, opts[i])
				_refresh_inspector())
		_inspector.add_child(add)
	if s["subs"] > 0.0:
		_inspector.add_child(UI.hsep())
		_inspector.add_child(UI.caption("Traffico (ultimo mese)"))
		_row(_inspector, "Utenti serviti", Defs.fmt_int(s["subs"]))
		for t in s["demand"]:
			if t == "2G":
				_row(_inspector, "2G traffico / capacità", Defs.t("%.1f / %.1f Erl") % [s["demand"][t] / Defs.MBPS_PER_ERL, s["capacity"].get(t, 0.0) / Defs.MBPS_PER_ERL], UI.util_color(s["util"].get(t, 0.0)))
			else:
				_row(_inspector, Defs.t("%s domanda / capacità") % t, Defs.t("%.1f / %.1f Mbps") % [s["demand"][t], s["capacity"].get(t, 0.0)], UI.util_color(s["util"].get(t, 0.0)))
	_inspector.add_child(UI.hsep())
	var ph := UI.hbox(6)
	ph.add_child(UI.label("Potenza TX", 12, UI.DIM))
	var sl := HSlider.new()
	sl.min_value = st["tx_dbm"] - 6.0
	sl.max_value = st["tx_dbm"] + 3.0
	sl.step = 1.0
	sl.value = s["tx_dbm"]
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.drag_ended.connect(func(_c): Game.set_site_power(s, sl.value); _refresh_inspector())
	ph.add_child(sl)
	ph.add_child(UI.mono(Defs.t("%.0f dBm") % s["tx_dbm"], 11))
	_inspector.add_child(ph)
	var acts := UI.hbox(6)
	if s["backhaul"] != "fiber":
		acts.add_child(UI.button("Passa a fibra", func(): Game.upgrade_backhaul(s); _refresh_inspector()))
	acts.add_child(UI.spacer())
	var dem := UI.button("Dismetti", func():
		Game.demolish_site(s)
		selected_site = -1
		_refresh_inspector())
	dem.add_theme_color_override("font_color", UI.RED)
	acts.add_child(dem)
	_inspector.add_child(acts)
