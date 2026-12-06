extends Control
## Nuova partita: nome e colore dell'operatore, paese di partenza, anno.

signal back
signal start(params: Dictionary)

const COLORS := ["#3fd0c9", "#4fa3e0", "#c77dff", "#f0b429", "#e5484d", "#46a758", "#ff7a45", "#e86fb5"]
const YEARS := [[1995, "1995 — Era GSM", "Il mercato mobile nasce: reti 2G, voce e SMS."], [2005, "2005 — Era 3G", "UMTS e i primi dati mobili."],
	[2012, "2012 — Era 4G", "Smartphone ovunque, l'LTE cambia tutto."], [2020, "2020 — Era 5G", "Mercati saturi, nuove frequenze, prezzi bassi."]]

var _map: MapView
var _name: LineEdit
var _list: ItemList
var _search: LineEdit
var _info: VBoxContainer
var _color := Color(COLORS[0])
var _year := 1995
var _cid := 0
var _sorted: Array = []
var _swatches: Array = []
var _year_btns: Array = []
var _diff := 1
var _dur := 25
var _diff_btns: Array = []
var _dur_btns: Array = []


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UI.hbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	# colonna sinistra: configurazione
	var left := UI.panel(UI.PANEL, 22, Color(0, 0, 0, 0), 0)
	left.custom_minimum_size = Vector2(430, 0)
	root.add_child(left)
	var lv := UI.vbox(10)
	left.add_child(lv)
	lv.add_child(UI.label("NUOVA PARTITA", 12, UI.ACCENT, UI.font_semibold))
	lv.add_child(UI.title("Fonda il tuo operatore", 26))
	lv.add_child(UI.gap(6))
	lv.add_child(UI.caption("Nome della società"))
	_name = LineEdit.new()
	_name.text = "Onda Mobile"
	_name.custom_minimum_size = Vector2(0, 38)
	lv.add_child(_name)
	lv.add_child(UI.caption("Colore del marchio"))
	var sw := UI.hbox(8)
	lv.add_child(sw)
	for c in COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(36, 36)
		b.toggle_mode = true
		var col := Color(c)
		b.add_theme_stylebox_override("normal", UI.sb(col, Color(0, 0, 0, 0), 0, 18))
		b.add_theme_stylebox_override("hover", UI.sb(col.lightened(0.15), Color.WHITE, 1, 18))
		b.add_theme_stylebox_override("pressed", UI.sb(col, Color.WHITE, 3, 18))
		b.button_pressed = col == _color
		b.pressed.connect(_pick_color.bind(col))
		sw.add_child(b)
		_swatches.append([b, col])
	lv.add_child(UI.caption("Anno di partenza"))
	for y in YEARS:
		var b := Button.new()
		b.toggle_mode = true
		b.text = "%s\n%s" % [y[1], y[2]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 52)
		b.add_theme_font_size_override("font_size", 12)
		b.button_pressed = y[0] == _year
		b.pressed.connect(_pick_year.bind(y[0]))
		lv.add_child(b)
		_year_btns.append([b, y[0]])
	lv.add_child(UI.caption("Difficoltà"))
	var dh := UI.hbox(6)
	lv.add_child(dh)
	for i in Game.DIFFICULTY.size():
		var b := _toggle(Game.DIFFICULTY[i]["label"], i == _diff, Game.DIFFICULTY[i]["desc"])
		b.pressed.connect(func():
			_diff = i
			_sync(_diff_btns, i)
			_update_info())
		dh.add_child(b)
		_diff_btns.append(b)
	lv.add_child(UI.caption("Durata del mandato"))
	var uh := UI.hbox(6)
	lv.add_child(uh)
	var durs := [[15, "15 anni"], [25, "25 anni"], [35, "35 anni"], [0, "Senza fine"]]
	for i in durs.size():
		var d: int = durs[i][0]
		var b := _toggle(durs[i][1], d == _dur, "La partita termina con il rapporto finale" if d > 0 else "Gioca senza limite di tempo")
		b.pressed.connect(func():
			_dur = d
			_sync(_dur_btns, i))
		uh.add_child(b)
		_dur_btns.append(b)
	lv.add_child(UI.spacer(false))
	var row := UI.hbox(10)
	lv.add_child(row)
	row.add_child(UI.button("Indietro", func(): back.emit()))
	row.add_child(UI.spacer())
	var go := UI.accent_button("Fonda la società  ▸", _on_start)
	go.custom_minimum_size = Vector2(220, 44)
	row.add_child(go)
	# colonna centrale: mappa
	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	_map = MapView.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.add_child(_map)
	_map.setup(Game.geo)
	_map.cell_clicked.connect(_on_map_click)
	var hint := UI.panel(Color(0.04, 0.06, 0.09, 0.85), 10)
	hint.position = Vector2(16, 16)
	hint.add_child(UI.label("Clicca un paese sulla mappa o sceglilo dall'elenco", 13, UI.TEXT))
	mid.add_child(hint)
	# colonna destra: elenco paesi + scheda
	var right := UI.panel(UI.PANEL, 16, Color(0, 0, 0, 0), 0)
	right.custom_minimum_size = Vector2(380, 0)
	root.add_child(right)
	var rv := UI.vbox(10)
	right.add_child(rv)
	rv.add_child(UI.caption("Paese della sede"))
	_search = LineEdit.new()
	_search.placeholder_text = "Cerca paese…"
	_search.text_changed.connect(func(_t): _fill_list())
	rv.add_child(_search)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0, 300)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_stylebox_override("panel", UI.sb(Color("#0f151d"), UI.BORDER, 1, 4, 4))
	_list.add_theme_stylebox_override("selected", UI.sb(Color("#1b3b40"), UI.ACCENT, 1, 3, 4))
	_list.add_theme_stylebox_override("selected_focus", UI.sb(Color("#1b3b40"), UI.ACCENT, 1, 3, 4))
	_list.add_theme_color_override("font_selected_color", UI.ACCENT)
	_list.add_theme_font_size_override("font_size", 13)
	_list.item_selected.connect(func(i): _select_country(int(_list.get_item_metadata(i)), true))
	rv.add_child(_list)
	_info = UI.vbox(6)
	rv.add_child(_info)
	_sorted = Game.geo.countries.filter(func(c): return float(c.get("pop_ghsl", 0)) > 50000.0 and float(c.get("gdp_md", 0)) > 0.0)
	_sorted.sort_custom(func(a, b): return String(a["name"]) < String(b["name"]))
	_fill_list()
	_select_country(int(Game.geo.country_by_iso["IT"]["id"]), true)


func _fill_list() -> void:
	_list.clear()
	var q := _search.text.strip_edges().to_lower()
	for c in _sorted:
		if q != "" and not String(c["name"]).to_lower().contains(q) and not String(c["name_en"]).to_lower().contains(q):
			continue
		var i := _list.add_item("%s   %s" % [c["name"], _short_pop(float(c["pop_ghsl"]))])
		_list.set_item_metadata(i, c["id"])
		if c["id"] == _cid:
			_list.select(i)


func _toggle(text: String, on: bool, tip: String) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.text = text
	b.tooltip_text = tip
	b.button_pressed = on
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 12)
	return b


func _sync(btns: Array, idx: int) -> void:
	for j in btns.size():
		btns[j].button_pressed = j == idx


func _short_pop(p: float) -> String:
	if p >= 1e6:
		return "%.1f M" % (p / 1e6)
	return "%.0f k" % (p / 1e3)


func _pick_color(c: Color) -> void:
	_color = c
	for s in _swatches:
		s[0].button_pressed = s[1] == c


func _pick_year(y: int) -> void:
	_year = y
	for b in _year_btns:
		b[0].button_pressed = b[1] == y
	_update_info()


func _on_map_click(gx: int, gy: int, _btn: int) -> void:
	var cid := Game.geo.country_at(gx, gy)
	if cid > 0 and float(Game.geo.country_by_id[cid].get("gdp_md", 0)) > 0.0:
		_select_country(cid, false)
		for i in _list.item_count:
			if int(_list.get_item_metadata(i)) == cid:
				_list.select(i)
				_list.ensure_current_is_visible()


func _select_country(cid: int, fly: bool) -> void:
	_cid = cid
	_map.highlight_country = cid
	if fly:
		var r := Game.geo.country_rect(cid)
		if r.size.x > 0:
			# paesi molto estesi (es. Russia, USA) inquadrati sull'area principale
			_map.fit_rect(r.grow(r.size.length() * 0.06))
	_map.redraw_overlay()
	_update_info()


func _update_info() -> void:
	UI.clear(_info)
	if _cid == 0:
		return
	var c: Dictionary = Game.geo.country_by_id[_cid]
	var mk := CountryMarket.new()
	mk.rng.seed = 1
	# stima dei parametri senza creare il mercato di gioco
	mk.total_pop = float(c["pop_ghsl"])
	var gdppc := float(c["gdp_md"]) * 1e6 / maxf(float(c["pop_est"]), 1.0)
	var pl := pow(clampf(gdppc / 42000.0, 0.03, 2.0), 0.72)
	var inc := String(c.get("income", "3"))
	var g := int(inc.substr(0, 1)) if inc.length() > 0 else 3
	var delay: float = [0.0, 0.0, 0.5, 2.5, 4.5, 6.5][clampi(g, 0, 5)]
	var scale := (0.4 + 0.6 * clampf(pl, 0.05, 1.6)) * clampf(sqrt(mk.total_pop / 59e6), 0.35, 2.5)
	var cash: float = float(Game.ERA_CASH.get(_year, 300e6)) * scale * float(Game.DIFFICULTY[_diff]["cash"])
	var p := UI.panel(UI.PANEL2, 14)
	_info.add_child(p)
	var v := UI.vbox(6)
	p.add_child(v)
	v.add_child(UI.title(c["name"], 20))
	v.add_child(UI.label("%s · %s" % [c.get("region", ""), c.get("continent", "")], 12, UI.DIM))
	v.add_child(UI.hsep())
	var rows := [
		["Popolazione (GHSL 2020)", Defs.fmt_int(mk.total_pop)],
		["PIL pro capite", "$ " + Defs.fmt_int(gdppc)],
		["Livello prezzi mobile", Defs.t("%.0f%% del riferimento UE") % (pl * 100.0)],
		["Fascia di reddito", inc.substr(3) if inc.length() > 3 else "n/d"],
		["Ritardo tecnologico", "nessuno" if delay < 0.25 else Defs.t("%.1f anni") % delay],
		["Capitale iniziale", Defs.fmt_money(cash)],
	]
	for r in rows:
		var h := UI.hbox(8)
		h.add_child(UI.label(r[0], 13, UI.DIM))
		h.add_child(UI.spacer())
		h.add_child(UI.mono(r[1], 13))
		v.add_child(h)


func _on_start() -> void:
	var nm := _name.text.strip_edges()
	if nm == "":
		nm = "Onda Mobile"
	start.emit({"name": nm, "color": _color, "year": _year, "cid": _cid, "seed": randi() % 100000, "difficulty": _diff, "duration": _dur})
