extends Control
## Pannello rete: KPI tecnici e registro dei siti.

var screen
var _v: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	UI.clear(_v)
	var cid: int = screen.cid
	var mk: CountryMarket = Game.ensure_market(cid)
	var net := Game.net
	var mine := Game.sites_in(cid)
	UI.header(_v, Defs.t("Rete radio — %s") % mk.name, "Indicatori di rete nell'ora di punta e registro dei siti")
	var on := 0
	var building := 0
	var down := 0
	for s in mine:
		if s["build_left"] > 0:
			building += 1
		elif s.get("down", 0) > 0:
			down += 1
		else:
			on += 1
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	_v.add_child(g)
	var q := net.country_quality(cid)
	var best_t := "2G"
	for t in Defs.GEN_ORDER:
		if net.country_area_km2(cid, t) > 0.0:
			best_t = t
	var cards := [
		["Siti in esercizio", str(on), Defs.t("%d in costruzione · %d guasti") % [building, down], UI.TEXT],
		["Qualità percepita", Defs.fmt_pct(q, 0), "indice di soddisfazione rete", UI.GREEN if q > 0.8 else (UI.AMBER if q > 0.6 else UI.RED)],
		["Throughput medio", Defs.t("%.2f Mbps") % net.country_kpi(cid, "tput"), "per utente attivo, ora di punta", UI.ACCENT],
		["Tasso di caduta", Defs.fmt_pct(net.country_kpi(cid, "drop"), 2), "drop call rate", UI.TEXT],
		["Capacità totale", Defs.t("%s Mbps") % Defs.fmt_int(net.country_kpi(cid, "capacity")), "somma delle celle", UI.TEXT],
		["Traffico ora di punta", Defs.t("%s Mbps") % Defs.fmt_int(net.country_kpi(cid, "demand")), "domanda offerta alla rete", UI.TEXT],
		["Siti congestionati", str(int(net.country_kpi(cid, "congested"))), "utilizzo > 90%", UI.RED if net.country_kpi(cid, "congested") > 0 else UI.TEXT],
		[Defs.t("Area coperta (%s)") % best_t, "%s km²" % Defs.fmt_int(net.country_area_km2(cid, best_t)), "" if best_t == "2G" else "2G: %s km²" % Defs.fmt_int(net.country_area_km2(cid, "2G")), UI.TEXT],
	]
	for c in cards:
		var k := UI.kpi(c[0], c[1], c[2], c[3])
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(k)
	# potenziamento capacità
	var plan := Game.capacity_plan(cid)
	var pp := UI.panel(UI.PANEL2, 14)
	_v.add_child(pp)
	var ph := UI.hbox(12)
	pp.add_child(ph)
	var pv := UI.vbox(2)
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(UI.caption("Pianificazione capacità"))
	if plan["items"].is_empty():
		pv.add_child(UI.label("Nessun apparato oltre l'85% di carico che possa essere potenziato con TRX o portanti aggiuntivi.", 13, UI.DIM))
	else:
		var nsites := {}
		var nunits := 0
		var nfib := 0
		for it in plan["items"]:
			nsites[it["site"]["id"]] = true
			nunits += int(it["add"])
			if it.get("fiber", false):
				nfib += 1
		pv.add_child(UI.label(Defs.t("%d siti carichi: servono %d TRX/portanti aggiuntivi per scendere sotto il 75%% di carico. Costo stimato %s.") % [nsites.size(), nunits, Defs.fmt_money(plan["cost"])], 13))
		if nfib > 0:
			pv.add_child(UI.label(Defs.t("Il piano collega in fibra %d siti con il ponte radio saturo.") % nfib, 12, UI.AMBER))
		pv.add_child(UI.label("Dove lo spettro non basta, sectorizza il sito (6 settori) o costruisci siti vicini.", 12, UI.FAINT))
	ph.add_child(pv)
	if not plan["items"].is_empty():
		var bt := UI.accent_button("Potenzia capacità", func(): Game.apply_capacity_plan(cid))
		bt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ph.add_child(bt)
	# pianificazione automatica: copertura e rollout
	if mk.entered:
		var ap := UI.panel(UI.PANEL2, 14)
		_v.add_child(ap)
		var av := UI.vbox(8)
		ap.add_child(av)
		av.add_child(UI.caption("Pianificazione automatica"))
		var radios := Game.coverage_radios(cid)
		var ch := UI.hbox(8)
		av.add_child(ch)
		ch.add_child(UI.label("Piano di copertura", 13, UI.TEXT, UI.font_semibold))
		if radios.is_empty():
			ch.add_child(UI.label("Serve spettro utilizzabile.", 13, UI.FAINT))
		else:
			ch.add_child(UI.label(Defs.t("tralicci macro con %s nelle città e nelle zone popolate ancora scoperte") % ", ".join(radios.map(func(b): return Defs.t(Defs.BANDS[b]["label"]))), 12, UI.DIM))
			ch.add_child(UI.spacer())
			for n in [10, 25, 50]:
				var est: float = Game.site_cost(cid, "macro", radios, "mw") * n
				ch.add_child(UI.button(Defs.t("+%d siti") % n, func():
					Game.apply_coverage_plan(cid, n)
					refresh(), Defs.t("Costo stimato %s") % Defs.fmt_money(est)))
		var sc := Game.split_candidates(cid)
		if not sc.is_empty():
			var sh := UI.hbox(8)
			av.add_child(sh)
			sh.add_child(UI.label("Sectorizzazione", 13, UI.TEXT, UI.font_semibold))
			sh.add_child(UI.label(Defs.t("%d siti saturi passano da 3 a 6 settori (+85%% di capacità per settore aggiunto)") % sc.size(), 12, UI.DIM))
			sh.add_child(UI.spacer())
			for n in [10, 50]:
				if n > sc.size() and n > 10:
					continue
				var est := 0.0
				for s in sc.slice(0, n):
					est += Game.split_cost(s)
				sh.add_child(UI.button(Defs.t("i %d più carichi") % n, func():
					Game.split_saturated(cid, n)
					refresh(), Defs.t("Costo stimato %s") % Defs.fmt_money(est)))
		if not radios.is_empty():
			var dp := Game.densify_plan(cid, 200)
			var dh := UI.hbox(8)
			av.add_child(dh)
			dh.add_child(UI.label("Densificazione", 13, UI.TEXT, UI.font_semibold))
			if dp["items"].is_empty():
				dh.add_child(UI.label("Nessun sito saturo senza margini: usa prima il piano di capacità e la sectorizzazione.", 12, UI.FAINT))
			else:
				dh.add_child(UI.label(Defs.t("%d siti saturi al limite dello spettro: nuovi siti a 1-2 km") % dp["items"].size(), 12, UI.DIM))
				dh.add_child(UI.spacer())
				for n in [5, 20]:
					if n > dp["items"].size() and n > 5:
						continue
					var dc: float = float(dp["cost"]) * mini(n, dp["items"].size()) / dp["items"].size()
					dh.add_child(UI.button(Defs.t("+%d siti") % n, func():
						Game.apply_densify(cid, n)
						refresh(), Defs.t("Costo stimato %s") % Defs.fmt_money(dc)))
		for b in Game.usable_bands(cid):
			var rp := Game.rollout_plan(cid, b, 1000)
			if rp["items"].is_empty():
				continue
			var rh := UI.hbox(8)
			av.add_child(rh)
			var t: String = Defs.BANDS[b]["tech"]
			rh.add_child(UI.label(Defs.t("Rollout %s") % Defs.t(Defs.BANDS[b]["label"]), 13, Defs.TECHS[t]["color"], UI.font_semibold))
			rh.add_child(UI.label(Defs.t("%d siti senza questa banda") % rp["items"].size(), 12, UI.DIM))
			rh.add_child(UI.spacer())
			for n in [10, 50, 200]:
				if n > rp["items"].size() * 2 and n > 10:
					continue
				var cost := float(Defs.TECHS[t]["radio_cost"]) * mini(n, rp["items"].size())
				rh.add_child(UI.button(Defs.t("ai %d più carichi") % n, func():
					Game.apply_rollout(cid, b, n)
					refresh(), Defs.t("Costo stimato %s") % Defs.fmt_money(cost)))
	# copertura per tecnologia
	var cp := UI.panel(UI.PANEL2, 14)
	_v.add_child(cp)
	var cv := UI.vbox(8)
	cp.add_child(cv)
	cv.add_child(UI.caption("Copertura della popolazione per tecnologia"))
	for t in Defs.GEN_ORDER:
		var h := UI.hbox(10)
		var tl := UI.label("%s  %s" % [t, Defs.TECHS[t]["name"]], 13, Defs.TECHS[t]["color"], UI.font_semibold)
		tl.custom_minimum_size = Vector2(110, 0)
		h.add_child(tl)
		for pair in [["outdoor", false], ["indoor", true]]:
			var val := net.country_cov(cid, t, pair[1])
			var bar := ProgressBar.new()
			bar.max_value = 1.0
			bar.value = val
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(260, 12)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.add_theme_stylebox_override("background", UI.sb(Color("#0f151d"), Color(0, 0, 0, 0), 0, 3, 0))
			var fc: Color = Defs.TECHS[t]["color"]
			bar.add_theme_stylebox_override("fill", UI.sb(fc if not pair[1] else fc.darkened(0.3), Color(0, 0, 0, 0), 0, 3, 0))
			h.add_child(bar)
			h.add_child(UI.mono("%s %s" % [pair[0], Defs.fmt_pct(val, 1)], 12, UI.DIM))
		cv.add_child(h)
	# tabella siti
	var tp := UI.panel(UI.PANEL2, 14)
	_v.add_child(tp)
	var tv := UI.vbox(4)
	tp.add_child(tv)
	tv.add_child(UI.caption(Defs.t("Registro siti (%d)") % mine.size()))
	var w := [130, 120, 110, 220, 90, 110, 110]
	tv.add_child(UI.table_row(["Sito", "Tipo", "Stato", "Apparati", "Utenti", "Carico max", "Backhaul"], w, true))
	tv.add_child(UI.hsep())
	var sorted := mine.duplicate()
	sorted.sort_custom(func(a, b): return float(a.get("max_util", 0.0)) > float(b.get("max_util", 0.0)))
	for s in sorted.slice(0, 200):
		var state := "on air"
		var sc := UI.GREEN
		if s["build_left"] > 0:
			state = "%d gg" % s["build_left"]
			sc = UI.AMBER
		elif s.get("down", 0) > 0:
			state = Defs.t("guasto")
			sc = UI.RED
		var bands := ", ".join(s["radios"].map(func(r): return "%s×%d" % [String(r["band"]), Network.radio_units(r)]))
		var u: float = s.get("max_util", 0.0)
		tv.add_child(UI.table_row([s["name"], Defs.SITE_TYPES[s["type"]]["label"], state, bands, Defs.fmt_int(s.get("subs", 0.0)), Defs.fmt_pct(u, 0), Defs.BACKHAUL[s["backhaul"]]["label"]],
			w, false, [null, null, sc, null, null, UI.util_color(u), null]))
	if mine.is_empty():
		tv.add_child(UI.label("Nessun sito. Usa la Mappa per costruire il primo traliccio.", 13, UI.FAINT))
