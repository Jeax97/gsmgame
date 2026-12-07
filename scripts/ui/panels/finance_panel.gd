extends Control
## Pannello finanze: conto economico, storico, debito, marketing.

var screen
var _v: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	UI.clear(_v)
	UI.header(_v, Defs.t("Finanze — %s") % Game.company["name"], "Conto economico consolidato dell'ultimo mese, cassa e finanziamenti")
	var pl := Game.last_pl
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	_v.add_child(g)
	var e: float = pl.get("ebitda", 0.0)
	var rev: float = pl.get("revenue", 0.0)
	for c in [["Cassa", Defs.fmt_money(Game.cash), "disponibilità liquide", UI.TEXT],
			["Debito", Defs.fmt_money(Game.debt), Defs.t("linea di credito: %s") % Defs.fmt_money(Game.credit_limit()), UI.AMBER if Game.debt > 0 else UI.TEXT],
			["Margine EBITDA", Defs.fmt_pct(e / rev, 1) if rev > 0 else "—", Defs.t("EBITDA %s") % Defs.fmt_money(e), UI.GREEN if e >= 0 else UI.RED],
			["Investimenti (mese)", Defs.fmt_money(pl.get("capex", 0.0)), "siti, apparati, spettro", UI.TEXT]]:
		var k := UI.kpi(c[0], c[1], c[2], c[3])
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(k)
	var row := UI.hbox(14)
	_v.add_child(row)
	# conto economico
	var p := UI.panel(UI.PANEL2, 16)
	p.custom_minimum_size = Vector2(470, 0)
	row.add_child(p)
	var v := UI.vbox(3)
	p.add_child(v)
	v.add_child(UI.caption("Conto economico — ultimo mese"))
	var lines := [["Ricavi da servizi", "rev_services", 1], ["Interconnessione in entrata", "ic_in", 1], ["Ingrosso MVNO", "wholesale", 1], ["RICAVI TOTALI", "revenue", 2],
		["Siti: affitti, energia, manutenzione", "site_opex", -1], ["Canoni spettro", "spectrum_fee", -1], ["Interconnessione in uscita", "ic_out", -1],
		["Assistenza clienti", "care", -1], ["Acquisizione clienti", "cac", -1], ["Commissioni rivenditori", "dealer", -1],
		["Personale", "staff", -1], ["IT e billing", "it", -1], ["Canoni regolatori", "reg_fee", -1], ["Marketing", "marketing", -1],
		["Sede centrale", "hq", -1], ["EBITDA", "ebitda", 2], ["Ammortamenti", "dep", -1], ["Interessi passivi", "interest", -1],
		["Imposte (IRES 24%)", "tax", -1], ["UTILE NETTO", "net_income", 2]]
	for l in lines:
		var val: float = pl.get(l[1], 0.0)
		var h := UI.hbox(8)
		var strong: bool = l[2] == 2
		h.add_child(UI.label(l[0], 13, UI.TEXT if strong else UI.DIM, UI.font_semibold if strong else null))
		h.add_child(UI.spacer())
		var shown := val if l[2] >= 1 else -val
		var col := UI.TEXT
		if strong:
			col = UI.GREEN if val >= 0 else UI.RED
		h.add_child(UI.mono(Defs.fmt_money(shown), 13, col))
		v.add_child(h)
		if strong:
			v.add_child(UI.hsep())
	# grafici
	var right := UI.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var hist := Game.history
	var labels := []
	for hh in hist:
		labels.append(str(hh["y"]) if int(hh["m"]) == 1 else "")
	var c1 := LineChart.new()
	c1.title = "Ricavi ed EBITDA mensili"
	c1.y_min_zero = false
	c1.set_data([{"name": "Ricavi", "color": UI.ACCENT, "values": hist.map(func(h): return h["revenue"])},
		{"name": "EBITDA", "color": UI.GREEN, "values": hist.map(func(h): return h["ebitda"])}], labels)
	right.add_child(c1)
	var c2 := LineChart.new()
	c2.title = "Cassa e debito"
	c2.set_data([{"name": "Cassa", "color": UI.BLUE, "values": hist.map(func(h): return h["cash"])},
		{"name": "Debito", "color": UI.AMBER, "values": hist.map(func(h): return h["debt"])}], labels)
	right.add_child(c2)
	# finanziamenti e marketing
	var fp := UI.panel(UI.PANEL2, 16)
	_v.add_child(fp)
	var fv := UI.vbox(10)
	fp.add_child(fv)
	fv.add_child(UI.caption(Defs.t("Finanziamenti (tasso %.1f%% annuo)") % ((Game.interest_rate + Game.home_mod_rate() / 100.0) * 100.0)))
	var fh := UI.hbox(8)
	fv.add_child(fh)
	var unit := maxf(snappedf(Game.credit_limit() * 0.1, 1e6), 1e6)
	fh.add_child(UI.button(Defs.t("Chiedi %s") % Defs.fmt_money(unit, 0), func():
		Game.borrow(unit)
		refresh()))
	fh.add_child(UI.button(Defs.t("Rimborsa %s") % Defs.fmt_money(unit, 0), func():
		Game.repay(unit)
		refresh()))
	fh.add_child(UI.label(Defs.t("Disponibile: %s") % Defs.fmt_money(maxf(Game.credit_limit() - Game.debt, 0.0)), 13, UI.DIM))
	fv.add_child(UI.hsep())
	fv.add_child(UI.caption(Defs.t("Azionisti — valore d'impresa stimato %s · dividendi distribuiti %s") % [Defs.fmt_money(Game.company_value()), Defs.fmt_money(Game.dividends_paid)]))
	var dh := UI.hbox(8)
	fv.add_child(dh)
	for frac in [0.1, 0.25, 0.5]:
		var amt := snappedf(Game.cash * frac, 1e5)
		var db := UI.button(Defs.t("Dividendo %s") % Defs.fmt_money(amt), func():
			Game.pay_dividend(amt)
			refresh(), Defs.t("Distribuisce il %d%% della cassa agli azionisti") % int(frac * 100))
		db.disabled = amt < 1e5 or Game.debt > 0.0
		dh.add_child(db)
	dh.add_child(UI.label("I dividendi contano nel punteggio finale e aumentano la fiducia del CdA. Non consentiti con debito aperto.", 12, UI.FAINT))
	var mk: CountryMarket = Game.market(screen.cid)
	if mk != null and mk.entered:
		fv.add_child(UI.hsep())
		fv.add_child(UI.caption(Defs.t("Budget marketing mensile — %s") % mk.name))
		var mh := UI.hbox(10)
		fv.add_child(mh)
		var maxb := 4e6 * mk.price_level * clampf(mk.total_pop / 30e6, 0.15, 5.0)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = maxb
		sl.step = maxb / 100.0
		sl.value = mk.marketing_budget
		sl.custom_minimum_size = Vector2(420, 0)
		var lab := UI.mono(Defs.fmt_money(mk.marketing_budget), 14)
		sl.value_changed.connect(func(val):
			mk.marketing_budget = val
			lab.text = Defs.fmt_money(val))
		mh.add_child(sl)
		mh.add_child(lab)
		fv.add_child(UI.label(Defs.t("Il marketing aumenta la notorietà del marchio (oggi %s), che pesa sulla scelta dei clienti.") % Defs.fmt_pct(mk.awareness, 0), 12, UI.FAINT))
	# per paese
	var ms := Game.entered_markets()
	if ms.size() > 0:
		var cp := UI.panel(UI.PANEL2, 14)
		_v.add_child(cp)
		var cv := UI.vbox(4)
		cp.add_child(cv)
		cv.add_child(UI.caption("Risultati per paese — ultimo mese"))
		var w := [200, 120, 140, 140, 140, 100]
		cv.add_child(UI.table_row(["Paese", "Clienti", "Ricavi", "Costi", "EBITDA", "ARPU"], w, true))
		for m in ms:
			var l: Dictionary = m.last_pl
			var eb: float = l.get("ebitda", 0.0)
			cv.add_child(UI.table_row([m.name, Defs.fmt_int(l.get("subs", 0.0)), Defs.fmt_money(l.get("revenue", 0.0)), Defs.fmt_money(l.get("opex", 0.0)),
				Defs.fmt_money(eb), "€ %.2f" % l.get("arpu", 0.0)], w, false, [null, null, null, null, UI.GREEN if eb >= 0 else UI.RED]))
