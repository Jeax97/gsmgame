extends Control
## Pannello offerte: listino del giocatore, editor con stima di attrattività, offerte dei concorrenti.

var screen
var _v: VBoxContainer
var _editing: Dictionary = {}     # offerta in modifica ({} = nuova)
var _f := {}                       # campi dell'editor
var _preview: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func on_country_changed() -> void:
	_editing = {}


func refresh() -> void:
	if _f.has("name") and is_instance_valid(_f["name"]) and _f["name"].has_focus():
		return  # non distruggere l'editor mentre si scrive
	UI.clear(_v)
	_f.clear()
	var mk: CountryMarket = Game.ensure_market(screen.cid)
	UI.header(_v, Defs.t("Offerte commerciali — %s") % mk.name, "Prezzi in euro al mese. Il mercato sceglie in base a prezzo, bundle, copertura, qualità e notorietà del marchio.")
	if not mk.entered:
		_v.add_child(UI.label("Serve la licenza di operatore in questo paese (scheda Espansione).", 13, UI.AMBER))
		_competitor_table(mk)
		return
	var row := UI.hbox(14)
	_v.add_child(row)
	var left := UI.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(UI.caption("Il tuo listino"))
	for o in mk.player_offers():
		left.add_child(_offer_card(mk, o))
	left.add_child(UI.button("+ Nuova offerta", func():
		_editing = {}
		refresh()))
	var right := UI.panel(UI.PANEL2, 16)
	right.custom_minimum_size = Vector2(470, 0)
	row.add_child(right)
	_build_editor(right, mk)
	_competitor_table(mk)


func _offer_card(mk: CountryMarket, o: Dictionary) -> Control:
	var sel: bool = not _editing.is_empty() and _editing["id"] == o["id"]
	var p := UI.panel(UI.PANEL2, 14, UI.ACCENT if sel else UI.BORDER)
	var v := UI.vbox(6)
	p.add_child(v)
	var h := UI.hbox(8)
	h.add_child(UI.title(o["name"], 18))
	h.add_child(UI.label(o["tech"], 12, Defs.TECHS[o["tech"]]["color"], UI.font_bold))
	h.add_child(UI.label("ricaricabile" if o["contract"] == "prepaid" else "abbonamento", 12, UI.DIM))
	h.add_child(UI.spacer())
	h.add_child(UI.mono("€ %.2f" % o["price"], 20, Color.WHITE))
	h.add_child(UI.label("/mese", 12, UI.DIM))
	v.add_child(h)
	var b := UI.hbox(18)
	b.add_child(UI.label(Defs.t("Minuti: %s") % ("illimitati" if o["minutes"] < 0 else Defs.fmt_int(o["minutes"])), 13))
	b.add_child(UI.label(Defs.t("SMS: %s") % ("illimitati" if o["sms"] < 0 else str(o["sms"])), 13))
	b.add_child(UI.label(Defs.t("Dati: %s") % ("illimitati" if o["gb"] < 0 else ("%.2f GB" % o["gb"] if o["gb"] < 1.0 else "%.0f GB" % o["gb"])), 13))
	v.add_child(b)
	var subs := Market.offer_subs(o)
	var s := UI.hbox(18)
	s.add_child(UI.mono(Defs.t("%s clienti") % Defs.fmt_int(subs), 13, UI.ACCENT))
	s.add_child(UI.mono(Defs.t("%s/mese") % Defs.fmt_money(subs * float(o["price"])), 13, UI.GREEN))
	for seg in Defs.SEGMENTS:
		s.add_child(UI.label("%s %s" % [Defs.t(Defs.SEGMENTS[seg]["label"]), Defs.fmt_int(o["subs"].get(seg, 0.0))], 12, UI.DIM))
	s.add_child(UI.spacer())
	s.add_child(UI.button("Modifica", func():
		_editing = o
		refresh()))
	var tb := UI.button("Ritira" if o["active"] else "Rilancia", func():
		o["active"] = not o["active"]
		Game.state_changed.emit())
	s.add_child(tb)
	v.add_child(s)
	if not o["active"]:
		v.add_child(UI.label("Offerta ritirata dal mercato: i clienti migrano gradualmente.", 12, UI.AMBER))
	return p


func _spin(minv: float, maxv: float, step: float, val: float, suffix := "") -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step
	s.value = val
	s.suffix = suffix
	s.custom_minimum_size = Vector2(150, 0)
	s.value_changed.connect(func(_v): _update_preview())
	return s


func _build_editor(parent: Control, mk: CountryMarket) -> void:
	var v := UI.vbox(8)
	parent.add_child(v)
	var e := _editing
	v.add_child(UI.caption("Modifica offerta" if not e.is_empty() else "Nuova offerta"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	var nm := LineEdit.new()
	nm.text = e.get("name", "Nuova offerta")
	nm.custom_minimum_size = Vector2(200, 0)
	_f["name"] = nm
	g.add_child(UI.label("Nome", 13, UI.DIM)); g.add_child(nm)
	var ct := OptionButton.new()
	ct.add_item("Ricaricabile (prepagato)")
	ct.add_item("Abbonamento (postpagato)")
	ct.select(1 if e.get("contract", "prepaid") == "postpaid" else 0)
	ct.item_selected.connect(func(_i): _update_preview())
	_f["contract"] = ct
	g.add_child(UI.label("Contratto", 13, UI.DIM)); g.add_child(ct)
	var tc := OptionButton.new()
	var techs := []
	for t in Defs.GEN_ORDER:
		if mk.tech_allowed(t, Game.year):
			tc.add_item("%s — %s" % [t, Defs.TECHS[t]["long"]])
			techs.append(t)
	var cur: String = e.get("tech", techs[techs.size() - 1])
	tc.select(maxi(techs.find(cur), 0))
	tc.set_meta("techs", techs)
	tc.item_selected.connect(func(_i): _update_preview())
	_f["tech"] = tc
	g.add_child(UI.label("Tecnologia max", 13, UI.DIM)); g.add_child(tc)
	_f["price"] = _spin(0.5, 300.0, 0.5, e.get("price", snappedf(20.0 * mk.price_level, 0.5)), " €")
	g.add_child(UI.label("Prezzo mensile", 13, UI.DIM)); g.add_child(_f["price"])
	_f["minutes"] = _spin(-10.0, 5000.0, 10.0, e.get("minutes", 200.0), " min")
	g.add_child(UI.label("Minuti (<0 = illimitati)", 13, UI.DIM)); g.add_child(_f["minutes"])
	_f["sms"] = _spin(-10.0, 5000.0, 10.0, e.get("sms", 100), "")
	g.add_child(UI.label("SMS (<0 = illimitati)", 13, UI.DIM)); g.add_child(_f["sms"])
	_f["gb"] = _spin(-1.0, 1000.0, 0.05, e.get("gb", 1.0), " GB")
	g.add_child(UI.label("Dati (-1 = illimitati)", 13, UI.DIM)); g.add_child(_f["gb"])
	var need := mk.data_demand_gb(Game.year_f())
	v.add_child(UI.label(Defs.t("Fabbisogno medio di mercato: %s min voce · %s GB dati al mese") % [Defs.fmt_int(Defs.voice_demand_min(Game.year_f())), "%.2f" % need], 12, UI.FAINT))
	v.add_child(UI.hsep())
	v.add_child(UI.caption("Quota di scelta stimata tra i nuovi clienti"))
	_preview = UI.vbox(4)
	v.add_child(_preview)
	var btns := UI.hbox(8)
	v.add_child(btns)
	btns.add_child(UI.spacer())
	if not e.is_empty():
		btns.add_child(UI.button("Annulla", func():
			_editing = {}
			refresh()))
	btns.add_child(UI.accent_button("Salva modifiche" if not e.is_empty() else "Lancia offerta", _save))
	_update_preview()


func _spec() -> Dictionary:
	var techs: Array = _f["tech"].get_meta("techs")
	return {"name": _f["name"].text.strip_edges(), "contract": "postpaid" if _f["contract"].selected == 1 else "prepaid",
		"tech": techs[_f["tech"].selected], "price": _f["price"].value, "minutes": -1.0 if _f["minutes"].value < 0 else _f["minutes"].value,
		"sms": -1 if _f["sms"].value < 0 else int(_f["sms"].value), "gb": _f["gb"].value}


func _update_preview() -> void:
	if _preview == null or not _f.has("gb"):
		return
	UI.clear(_preview)
	var mk: CountryMarket = Game.ensure_market(screen.cid)
	var spec := _spec()
	var cand := spec.duplicate()
	cand["op"] = "player"
	cand["id"] = -1
	var w := [90, 100, 70, 170]
	_preview.add_child(UI.table_row(["Segmento", "Quota stimata", "Utilità", "Miglior rivale"], w, true))
	for seg in Defs.SEGMENTS:
		var yf := Game.year_f()
		var u_me := Market.utility(mk, cand, seg, yf)
		var a_me := pow(maxf(mk.op_coverage("player", Market.offer_gen(cand)), 0.0), 0.7)
		var den := exp(clampf(u_me, -50, 50)) * a_me
		var best_u := -1e9
		var best_name := "—"
		for o in mk.offers:
			if not o["active"] or not mk.op_active(o["op"]) or o["id"] == _editing.get("id", -2):
				continue
			var u := Market.utility(mk, o, seg, yf)
			den += exp(clampf(u, -50, 50)) * pow(maxf(mk.op_coverage(o["op"], Market.offer_gen(o)), 0.0), 0.7)
			if o["op"] != "player" and u > best_u:
				best_u = u
				best_name = o["name"]
		var share := 0.0 if den <= 0.0 else exp(clampf(u_me, -50, 50)) * a_me / den
		var col := UI.GREEN if share > 0.2 else (UI.AMBER if share > 0.05 else UI.RED)
		_preview.add_child(UI.table_row([Defs.t(Defs.SEGMENTS[seg]["label"]), Defs.fmt_pct(share, 1), "%.2f" % u_me, "%s (%.2f)" % [best_name, best_u]], w, false, [null, col, null, UI.DIM]))
	var cov := mk.op_coverage("player", Market.offer_gen(cand))
	if cov < 0.3:
		_preview.add_child(UI.label(Defs.t("La tua copertura (%s) limita fortemente le vendite: chi non è coperto non può abbonarsi.") % Defs.fmt_pct(cov, 0), 12, UI.AMBER))


func _save() -> void:
	var mk: CountryMarket = Game.ensure_market(screen.cid)
	var spec := _spec()
	if spec["name"] == "":
		spec["name"] = "Offerta"
	if _editing.is_empty():
		Game.create_offer(mk, spec)
		Game.add_log(Defs.t("%s: lanciata l'offerta '%s' a € %.2f/mese.") % [mk.name, spec["name"], spec["price"]], "info")
	else:
		Game.update_offer(_editing, spec)
	_editing = {}
	refresh()


func _competitor_table(mk: CountryMarket) -> void:
	var p := UI.panel(UI.PANEL2, 14)
	_v.add_child(p)
	var v := UI.vbox(4)
	p.add_child(v)
	v.add_child(UI.caption("Offerte dei concorrenti"))
	var w := [190, 60, 100, 90, 80, 90, 110, 220]
	v.add_child(UI.table_row(["Offerta", "Tecn.", "Contratto", "Prezzo", "Minuti", "Dati", "Clienti", "Operatore"], w, true))
	v.add_child(UI.hsep())
	for o in mk.offers:
		if o["op"] == "player" or not mk.op_active(o["op"]):
			continue
		var gb := "illim." if o["gb"] < 0 else ("%.2f GB" % o["gb"] if o["gb"] < 1.0 else "%.0f GB" % o["gb"])
		v.add_child(UI.table_row([o["name"], o["tech"], "ricaric." if o["contract"] == "prepaid" else "abbon.", "€ %.2f" % o["price"],
			"illim." if o["minutes"] < 0 else Defs.fmt_int(o["minutes"]), gb, Defs.fmt_int(Market.offer_subs(o)), mk.op_name(o["op"])],
			w, false, [null, Defs.TECHS[o["tech"]]["color"], null, null, null, null, null, mk.op_color(o["op"])]))
