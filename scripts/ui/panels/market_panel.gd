extends Control
## Pannello mercato: quote, segmenti, concorrenti, storico.

var screen
var _v: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	UI.clear(_v)
	var mk: CountryMarket = Game.ensure_market(screen.cid)
	var yf := Game.year_f()
	UI.header(_v, Defs.t("Mercato mobile — %s") % mk.name, "Penetrazione, quote di mercato e posizionamento dei concorrenti")
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	_v.add_child(g)
	var tot := mk.total_subs()
	var pen := tot / maxf(mk.total_pop, 1.0)
	for c in [["SIM attive", Defs.fmt_int(tot), Defs.t("su %s abitanti") % Defs.fmt_int(mk.total_pop), UI.TEXT],
			["Penetrazione", Defs.fmt_pct(pen, 1), "SIM per abitante", UI.ACCENT],
			["La tua quota", Defs.fmt_pct(mk.market_share("player"), 2), Defs.t("%s clienti") % Defs.fmt_int(mk.op_subs("player")), Game.company["color"]],
			["Notorietà del marchio", Defs.fmt_pct(mk.awareness, 0), Defs.t("investimento marketing: %s/mese") % Defs.fmt_money(mk.marketing_budget), UI.TEXT]]:
		var k := UI.kpi(c[0], c[1], c[2], c[3])
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(k)
	# barra quote
	var p := UI.panel(UI.PANEL2, 14)
	_v.add_child(p)
	var pv := UI.vbox(8)
	p.add_child(pv)
	pv.add_child(UI.caption("Quote di mercato (clienti)"))
	var ops := ["player"]
	for c in mk.competitors:
		ops.append(c["id"])
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 26)
	bar.draw.connect(func():
		var x := 0.0
		for op in ops:
			var w: float = bar.size.x * mk.market_share(op)
			bar.draw_rect(Rect2(x, 0, w, 26), mk.op_color(op))
			x += w
		if x < bar.size.x:
			bar.draw_rect(Rect2(x, 0, bar.size.x - x, 26), Color("#0f151d")))
	pv.add_child(bar)
	var w := [230, 90, 120, 80, 80, 80, 80, 90, 90]
	pv.add_child(UI.table_row(["Operatore", "Quota", "Clienti", "Cop. 2G", "Cop. 3G", "Cop. 4G", "Cop. 5G", "Qualità", "Marchio"], w, true))
	for op in ops:
		if not mk.op_active(op) and op != "player":
			continue
		var cells := [mk.op_name(op), Defs.fmt_pct(mk.market_share(op), 1), Defs.fmt_int(mk.op_subs(op))]
		for gi in 4:
			var cv := 0.0
			if op == "player":
				cv = Game.net.country_cov(mk.cid, Defs.GEN_ORDER[gi])
			else:
				cv = mk.comp_coverage(mk.competitor(op), Defs.GEN_ORDER[gi], yf)
			cells.append(Defs.fmt_pct(cv, 0))
		cells.append(Defs.fmt_pct(mk.op_quality(op), 0))
		cells.append(Defs.fmt_pct(mk.op_awareness(op), 0))
		pv.add_child(UI.table_row(cells, w, false, [mk.op_color(op)]))
	for c in mk.competitors:
		if not mk.op_active(c["id"]) and float(c["founded"]) > yf:
			pv.add_child(UI.label(Defs.t("In arrivo: %s ha ottenuto la licenza e prevede di lanciare il servizio nel %d.") % [c["name"], int(c["founded"])], 12, UI.AMBER))
	_mvno_box(mk)
	# storico quote
	if mk.history.size() >= 2:
		var ch := LineChart.new()
		ch.title = "Quota di mercato nel tempo"
		ch.custom_minimum_size = Vector2(0, 240)
		ch.fmt = func(v: float) -> String: return Defs.fmt_pct(v, 0)
		var series := [{"name": Game.company["name"], "color": Game.company["color"], "values": mk.history.map(func(h): return h["share"])}]
		for c in mk.competitors:
			var vals: Array = mk.history.map(func(h): return float(h["shares"].get(c["id"], 0.0)))
			if vals.max() <= 0.0005:
				continue  # operatore non ancora sul mercato
			series.append({"name": c["name"], "color": c["color"], "values": vals})
		ch.set_data(series, _year_labels(mk.history))
		_v.add_child(ch)
	# segmenti
	var sp := UI.panel(UI.PANEL2, 14)
	_v.add_child(sp)
	var sv := UI.vbox(4)
	sp.add_child(sv)
	sv.add_child(UI.caption("Segmenti di clientela"))
	var sw := [140, 110, 130, 130, 130, 130]
	sv.add_child(UI.table_row(["Segmento", "Peso", "Sensib. prezzo", "Peso copertura", "Peso qualità", "Tuoi clienti"], sw, true))
	for seg in Defs.SEGMENTS:
		var sd: Dictionary = Defs.SEGMENTS[seg]
		var mine := 0.0
		for o in mk.player_offers():
			mine += float(o["subs"].get(seg, 0.0))
		sv.add_child(UI.table_row([Defs.t(sd["label"]), Defs.fmt_pct(sd["share"], 0), "%.3f" % sd["price_w"], "%.1f" % sd["cov_w"], "%.1f" % sd["q_w"], Defs.fmt_int(mine)], sw))


func _mvno_box(mk: CountryMarket) -> void:
	if not mk.entered:
		return
	var p := UI.panel(UI.PANEL2, 14)
	_v.add_child(p)
	var v := UI.vbox(6)
	p.add_child(v)
	v.add_child(UI.caption("Operatori virtuali (MVNO) sulla tua rete"))
	if mk.mvnos.is_empty():
		v.add_child(UI.label("Nessuna proposta per ora. Gli operatori virtuali cercano reti con buona copertura (oltre il 45%) e qualità (oltre il 70%): portano ricavi all'ingrosso ma occupano capacità.", 13, UI.DIM))
		return
	v.add_child(UI.label(Defs.t("Clienti ospitati %s · ricavi all'ingrosso %s/mese") % [Defs.fmt_int(Mvno.subs(mk)), Defs.fmt_money(Mvno.revenue(mk))], 13))
	var w := [170, 190, 110, 110, 120, 110]
	v.add_child(UI.table_row(["Operatore", "Tipo", "Clienti", "Obiettivo", "Canone/cliente", "Stato"], w, true))
	var mi := Game.month_index()
	for d in mk.mvnos:
		var st := ""
		var col = null
		match d["status"]:
			"offer":
				st = Defs.t("rinnovo") if d.get("renewal", false) else Defs.t("proposta")
				col = UI.AMBER
			"active":
				st = Defs.t("%d mesi") % int(d["months"])
				col = UI.GREEN
			"lost":
				st = Defs.t("perso")
				col = UI.RED
			_:
				st = Defs.t("chiuso")
				col = UI.FAINT
		var row := UI.table_row([d["name"], Defs.t(d["kind"]), Defs.fmt_int(d["subs"]), Defs.fmt_int(d["target"]), Defs.fmt_money(d["rate"]), st], w, false,
			[null, null, null, null, null, col])
		if d["status"] == "offer":
			row.add_child(UI.accent_button("Accetta", func():
				Mvno.accept(mk, d)
				refresh()))
			row.add_child(UI.button("Rifiuta", func():
				Mvno.decline(mk, d)
				refresh()))
			row.add_child(UI.label(Defs.t("scade tra %d mesi") % maxi(int(d["expires"]) - mi, 0), 12, UI.FAINT))
		v.add_child(row)


static func _year_labels(hist: Array) -> Array:
	var out := []
	for h in hist:
		out.append(str(h["y"]) if int(h["m"]) == 1 else "")
	return out
