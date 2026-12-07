extends Control
## Schermata di gioco: barra superiore, navigazione, pannelli, notiziario.

signal quit_to_menu

const TABS := [
	["map", "Mappa", "res://scripts/ui/panels/map_panel.gd"],
	["network", "Rete", "res://scripts/ui/panels/network_panel.gd"],
	["spectrum", "Spettro", "res://scripts/ui/panels/spectrum_panel.gd"],
	["offers", "Offerte", "res://scripts/ui/panels/offers_panel.gd"],
	["market", "Mercato", "res://scripts/ui/panels/market_panel.gd"],
	["finance", "Finanze", "res://scripts/ui/panels/finance_panel.gd"],
	["world", "Espansione", "res://scripts/ui/panels/world_panel.gd"],
	["board", "Obiettivi", "res://scripts/ui/panels/board_panel.gd"],
	["news", "Notizie", "res://scripts/ui/panels/news_panel.gd"],
	["help", "Guida", "res://scripts/ui/panels/help_panel.gd"],
]

var cid := 0
var panels := {}
var current_tab := ""
var _nav_btns := {}
var _content: Control
var _date: Label
var _speed_btns: Array = []
var _kpis := {}
var _ticker: Label
var _market_sel: OptionButton
var _refresh_pending := false


func _ready() -> void:
	cid = Game.home_cid
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := UI.vbox(0)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(v)
	v.add_child(_build_topbar())
	var mid := UI.hbox(0)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(mid)
	mid.add_child(_build_nav())
	_content = Control.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.clip_contents = true
	mid.add_child(_content)
	v.add_child(_build_ticker())
	Game.state_changed.connect(_queue_refresh)
	Game.day_passed.connect(_on_day)
	Game.log_added.connect(_on_log)
	Game.speed_changed.connect(func(_s): _update_speed())
	Game.event_popup.connect(_on_event_popup)
	Game.achievement_unlocked.connect(_on_achievement)
	show_tab("map")
	_refresh_top()
	_update_speed()
	if Game.logs.size() > 0:
		_on_log(Game.logs[0])
	if Settings.get_value("tutorial") and Game.sites.is_empty() and Game.month_index() == Game.start_year * 12:
		start_tutorial()


func _confirm_quit() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Torna al menu"
	d.dialog_text = "Vuoi salvare la partita prima di uscire?"
	d.ok_button_text = "Salva ed esci"
	d.cancel_button_text = "Annulla"
	d.add_button("Esci senza salvare", true, "nosave")
	d.confirmed.connect(func():
		Game.save_game("auto")
		quit_to_menu.emit())
	d.custom_action.connect(func(a):
		if a == "nosave":
			d.hide()
			quit_to_menu.emit())
	add_child(d)
	d.popup_centered()


var _toasts := 0


func _on_achievement(id: String) -> void:
	var a := Achievements.info(id)
	var p := UI.panel(Color(0.07, 0.10, 0.12, 0.97), 14, Color("#ffd166"))
	p.custom_minimum_size = Vector2(340, 0)
	var v := UI.vbox(2)
	p.add_child(v)
	v.add_child(UI.label("🏆  TRAGUARDO SBLOCCATO", 11, Color("#ffd166"), UI.font_semibold))
	v.add_child(UI.label(a.get("name", id), 17, UI.TEXT, UI.font_semibold))
	var d := UI.label(a.get("desc", ""), 12, UI.DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	add_child(p)
	p.position = Vector2(size.x - 360, 72 + _toasts * 96)
	_toasts += 1
	Game.play_sfx("goal")
	var tw := create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		p.queue_free()
		_toasts = maxi(_toasts - 1, 0))


var _popup: Control
var _resume_speed := 0


func _on_event_popup(country: String, title: String, text: String, effects: String) -> void:
	if _popup != null and is_instance_valid(_popup):
		_popup.queue_free()
	else:
		_resume_speed = Game.speed
	Game.set_speed(0)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_popup = dim
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(cc)
	var p := UI.panel(UI.PANEL, 26, UI.AMBER)
	p.custom_minimum_size = Vector2(560, 0)
	cc.add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	v.add_child(UI.label(Defs.t("NOTIZIA DAL SETTORE · %s · %s") % [country.to_upper(), Game.date_string()], 11, UI.AMBER, UI.font_semibold))
	v.add_child(UI.title(title, 26))
	var l := UI.label(text, 15, UI.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(508, 0)
	v.add_child(l)
	if effects != "":
		var e := UI.label("Effetti: " + effects, 13, UI.ACCENT)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size = Vector2(508, 0)
		v.add_child(e)
	var r := UI.hbox(8)
	r.add_child(UI.spacer())
	r.add_child(UI.accent_button("Continua", func():
		dim.queue_free()
		_popup = null
		Game.set_speed(_resume_speed)))
	v.add_child(r)


func start_tutorial() -> void:
	var t = load("res://scripts/ui/tutorial.gd").new()
	t.screen = self
	_content.add_child(t)


func _build_topbar() -> Control:
	var p := UI.panel(UI.PANEL, 10, Color(0, 0, 0, 0), 0)
	p.custom_minimum_size = Vector2(0, 60)
	var h := UI.hbox(14)
	p.add_child(h)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UI.sb(Game.company["color"], Color(0, 0, 0, 0), 0, 6, 8))
	badge.custom_minimum_size = Vector2(40, 40)
	var bl := UI.label(Game.company["short"], 16, UI.BG, UI.font_bold)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(bl)
	h.add_child(badge)
	var nv := UI.vbox(0)
	nv.add_child(UI.label(Game.company["name"], 16, UI.TEXT, UI.font_semibold))
	_market_sel = OptionButton.new()
	_market_sel.flat = true
	_market_sel.add_theme_font_size_override("font_size", 12)
	_market_sel.item_selected.connect(func(i): set_country(int(_market_sel.get_item_metadata(i))))
	nv.add_child(_market_sel)
	h.add_child(nv)
	h.add_child(VSeparator.new())
	var dv := UI.vbox(0)
	_date = UI.mono("", 18, Color.WHITE)
	dv.add_child(_date)
	var sp := UI.hbox(4)
	for i in 4:
		var b := Button.new()
		b.text = ["❚❚", "▶", "▶▶", "▶▶▶"][i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(38, 22)
		b.add_theme_font_size_override("font_size", 10)
		b.tooltip_text = ["Pausa (Spazio)", "Velocità 1 (1)", "Velocità 2 (2)", "Velocità 3 (3)"][i]
		b.pressed.connect(func(): Game.set_speed(i))
		sp.add_child(b)
		_speed_btns.append(b)
	dv.add_child(sp)
	h.add_child(dv)
	h.add_child(VSeparator.new())
	for k in [["cash", "Cassa"], ["debt", "Debito"], ["subs", "Abbonati"], ["rev", "Ricavi/mese"], ["ebitda", "EBITDA/mese"], ["board", "Fiducia CdA"]]:
		var kv := UI.vbox(0)
		kv.add_child(UI.caption(k[1]))
		var val := UI.mono("—", 17)
		kv.add_child(val)
		_kpis[k[0]] = val
		h.add_child(kv)
		h.add_child(UI.gap(6))
	h.add_child(UI.spacer())
	var sv := MenuButton.new()
	sv.text = "Salva ▾"
	sv.flat = false
	sv.tooltip_text = "Salva la partita (F5: salvataggio rapido nello slot 1)"
	var pm := sv.get_popup()
	for sl in ["1", "2", "3"]:
		pm.add_item(Defs.t("Salva nello slot %s") % sl)
	pm.index_pressed.connect(func(i): Game.save_game(str(i + 1)))
	sv.about_to_popup.connect(func():
		var saves := Game.list_saves()
		for i in 3:
			var m: Dictionary = saves[str(i + 1)]
			pm.set_item_text(i, Defs.t("Slot %d — %s") % [i + 1, Defs.t("vuoto") if m.is_empty() else "%s, %s" % [m.get("company", ""), m.get("date", "")]]))
	h.add_child(sv)
	h.add_child(UI.button("Menu", _confirm_quit))
	return p


func _build_nav() -> Control:
	var p := UI.panel(Color("#0f151d"), 8, Color(0, 0, 0, 0), 0)
	p.custom_minimum_size = Vector2(150, 0)
	var v := UI.vbox(4)
	p.add_child(v)
	v.add_child(UI.gap(6))
	for t in TABS:
		var b := Button.new()
		b.text = "  " + Defs.t(t[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 38)
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_stylebox_override("normal", UI.sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 5, 10))
		b.add_theme_stylebox_override("hover", UI.sb(Color("#18212c"), Color(0, 0, 0, 0), 0, 5, 10))
		b.add_theme_stylebox_override("pressed", UI.sb(Color("#16303a"), Color(0, 0, 0, 0), 0, 5, 10))
		b.pressed.connect(show_tab.bind(t[0]))
		v.add_child(b)
		_nav_btns[t[0]] = b
	return p


func _build_ticker() -> Control:
	var p := UI.panel(Color("#0a0f15"), 6, Color(0, 0, 0, 0), 0)
	p.custom_minimum_size = Vector2(0, 30)
	var h := UI.hbox(10)
	p.add_child(h)
	h.add_child(UI.label("NOTIZIE", 11, UI.AMBER, UI.font_semibold))
	_ticker = UI.label("", 13, UI.TEXT)
	_ticker.clip_text = true
	_ticker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_ticker)
	return p


func show_tab(id: String) -> void:
	current_tab = id
	for k in _nav_btns:
		_nav_btns[k].button_pressed = k == id
	for k in panels:
		panels[k].visible = k == id
	if not panels.has(id):
		for t in TABS:
			if t[0] == id:
				var pnl: Control = load(t[2]).new()
				pnl.set("screen", self)
				pnl.set_anchors_preset(Control.PRESET_FULL_RECT)
				_content.add_child(pnl)
				_content.move_child(pnl, 0)  # il tutorial resta in primo piano
				panels[id] = pnl
	if panels[id].has_method("refresh"):
		panels[id].refresh()


func set_country(new_cid: int) -> void:
	cid = new_cid
	Game.ensure_market(cid)
	_refresh_market_selector()
	for k in panels:
		if panels[k].has_method("on_country_changed"):
			panels[k].on_country_changed()
	_queue_refresh()


func _refresh_market_selector() -> void:
	_market_sel.clear()
	var ids := []
	for mk in Game.entered_markets():
		ids.append(mk.cid)
	if not cid in ids:
		ids.append(cid)
	for i in ids.size():
		var mk: CountryMarket = Game.ensure_market(ids[i])
		var tag := "" if mk.entered else "  (esplorazione)"
		_market_sel.add_item(Defs.t("Mercato: %s%s") % [mk.name, tag])
		_market_sel.set_item_metadata(i, ids[i])
		if ids[i] == cid:
			_market_sel.select(i)


func _queue_refresh() -> void:
	if _refresh_pending:
		return
	_refresh_pending = true
	call_deferred("_do_refresh")


func _do_refresh() -> void:
	_refresh_pending = false
	_refresh_top()
	if panels.has(current_tab) and panels[current_tab].has_method("refresh"):
		panels[current_tab].refresh()


func _on_day() -> void:
	_date.text = Game.date_string()


func _refresh_top() -> void:
	_date.text = Game.date_string()
	_kpis["cash"].text = Defs.fmt_money(Game.cash)
	_kpis["debt"].text = Defs.fmt_money(Game.debt)
	_kpis["debt"].add_theme_color_override("font_color", UI.AMBER if Game.debt > 0.0 else UI.TEXT)
	_kpis["subs"].text = Defs.fmt_int(Game.player_subs())
	_kpis["rev"].text = Defs.fmt_money(Game.last_pl.get("revenue", 0.0))
	var e: float = Game.last_pl.get("ebitda", 0.0)
	_kpis["ebitda"].text = Defs.fmt_money(e)
	_kpis["ebitda"].add_theme_color_override("font_color", UI.GREEN if e >= 0.0 else UI.RED)
	var c := Game.board.confidence
	_kpis["board"].text = "%d/100" % int(round(c))
	_kpis["board"].add_theme_color_override("font_color", UI.GREEN if c >= 60.0 else (UI.AMBER if c >= 35.0 else UI.RED))
	_refresh_market_selector()


func _update_speed() -> void:
	for i in _speed_btns.size():
		_speed_btns[i].button_pressed = i == Game.speed


func _on_log(e: Dictionary) -> void:
	var col := UI.TEXT
	match e["kind"]:
		"danger": col = UI.RED
		"warn": col = UI.AMBER
		"ok": col = UI.GREEN
		"spectrum", "tech": col = UI.VIOLET
		"hint": col = UI.ACCENT
		"comp": col = Color("#ff8fab")
	_ticker.text = "%s   %s" % [e["date"], e["text"]]
	_ticker.add_theme_color_override("font_color", col)


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_SPACE:
				Game.set_speed(0 if Game.speed > 0 else 1)
			KEY_1:
				Game.set_speed(1)
			KEY_2:
				Game.set_speed(2)
			KEY_3:
				Game.set_speed(3)
			KEY_F5:
				Game.save_game("1")
			KEY_F1:
				show_tab("help")
			KEY_ESCAPE:
				_confirm_quit()
