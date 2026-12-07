extends Node
## Partita lunga automatica 1995 → fine mandato: -- --longtest [--years N]

func _ready() -> void:
	Game.ensure_geo()
	Game.headless_test = true
	var args := OS.get_cmdline_user_args()
	var years := 30
	var yi := args.find("--years")
	if yi >= 0:
		years = int(args[yi + 1])
	var start := 1995
	var si := args.find("--start")
	if si >= 0:
		start = int(args[si + 1])
	var it: int = Game.geo.country_by_iso["IT"]["id"]
	Game.new_game({"name": "Lungo Mobile", "seed": 11, "year": start, "cid": it, "duration": years})
	var mk: CountryMarket = Game.market(it)
	Game.buy_spectrum(it, "GSM900", 1)
	Game.buy_spectrum(it, "DCS1800", 2)
	print("start ", start, " cash ", Defs.fmt_money(Game.cash), " free GSM900=", mk.blocks_free("GSM900"), " DCS=", mk.blocks_free("DCS1800"), " held=", mk.holdings["player"])
	var cities: Array = Game.geo.cities_in_country(it).slice(0, 1500)
	var nc := 0
	for c in cities.slice(0, 40):
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
	nc = 40
	mk.marketing_budget = 700000.0
	# offerte: 12% sotto il concorrente principale, per segmento
	for seg in Defs.SEGMENTS:
		var tpl := mk.comp_offer_template(mk.competitors[0], seg, Game.year_f())
		tpl["price"] = maxf(snappedf(tpl["price"] * 0.88, 0.5) - 0.01, 0.99)
		tpl["name"] = "Bot " + seg
		Game.create_offer(mk, tpl)
	var t0 := Time.get_ticks_msec()
	var offered := {"2G": true}
	while Game.running:
		Game.advance_day()
		if Game.day != 10:
			continue
		var yf := Game.year_f()
		# spettro: compra blocchi delle nuove bande appena disponibili
		for b in Defs.BANDS:
			var bd: Dictionary = Defs.BANDS[b]
			if bd.has("refarm") or not mk.bands_released.has(b) or int(mk.holdings["player"].get(b, 0)) > 0:
				continue
			if bd["tech"] == "3G" and Game.year >= 2012:
				continue
			var n := 2 if bd["tech"] != "5G" else 1
			if mk.blocks_free(b) >= n and mk.band_price(b, yf) * n * 1.4 < Game.cash:
				Game.buy_spectrum(it, b, n)
		for d in Mvno.deals(mk, "offer"):
			if Game.net.country_quality(it) > 0.72:
				Mvno.accept(mk, d)
		if Game.month % 3 == 0:
			Game.apply_capacity_plan(it)
			var nsp := 0
			for s in Game.sites:
				if float(s.get("max_util", 0.0)) > 1.0 and Game.can_split(s) and nsp < 40:
					Game.split_sectors(s)
					nsp += 1
			if Game.net.country_kpi(it, "congested") > Game.sites.size() * 0.1:
				for b in ["LTE2600", "LTE800", "NR3500", "UMTS2100", "DCS1800", "GSM900"]:
					if Defs.BANDS[b]["tech"] == "3G" and Game.year >= 2012:
						continue
					if mk.bands_released.has(b) and Game.year >= mk.band_year(b) and mk.blocks_free(b) > 0 and mk.band_price(b, yf) < Game.cash * 0.5:
						Game.buy_spectrum(it, b, 1)
						break
			# nuove tecnologie sui siti più carichi
			for t in ["3G", "4G", "5G"]:
				if Game.year < int(round(mk.tech_year(t))):
					continue
				var band := ""
				for b in Defs.BANDS:
					if Defs.BANDS[b]["tech"] == t and int(mk.holdings["player"].get(Network.spectrum_source(b), 0)) > 0 and Game.year >= mk.band_year(b) and not Defs.BANDS[b].has("refarm"):
						band = b
						break
				if band == "":
					continue
				for ub in Game.usable_bands(it):
					if Defs.BANDS[ub]["tech"] == t and Game.cash > 10e6:
						Game.apply_rollout(it, ub, 15)
				if not offered.has(t) and Game.sites.filter(func(s): return s["radios"].any(func(r): return Network.band_tech(r["band"]) == t)).size() > 30:
					offered[t] = true
					var need := mk.data_demand_gb(yf)
					var best := 99.0
					for o in mk.offers:
						if o["op"] != "player" and o["active"] and o["tech"] == t:
							best = minf(best, float(o["price"]))
					if best > 90.0:
						best = 20.0
					Game.create_offer(mk, {"name": "Smart %s" % t, "price": snappedf(best * 1.02, 0.5) - 0.01, "minutes": -1.0, "sms": -1, "gb": snappedf(maxf(need * 1.5, 0.5), 0.5), "tech": t, "contract": "postpaid"})
					Game.create_offer(mk, {"name": "Giovani %s" % t, "price": snappedf(best * 0.8, 0.5) - 0.01, "minutes": 300.0, "sms": -1, "gb": snappedf(maxf(need, 0.3), 0.5), "tech": t, "contract": "prepaid"})
			if Game.cash > 20e6:
				Game.apply_coverage_plan(it, clampi(int(Game.cash / 15e6), 5, 40))
			if Game.cash > 20e6:
				Game.apply_densify(it, clampi(int(Game.cash / 6e6), 3, 60))
			if Game.cash > 400e6 and Game.debt <= 0.0 and Game.year - Game.start_year >= 5:
				Game.pay_dividend(Game.cash - 300e6)
			# rinfresca i bundle dati ogni anno
			if Game.month == 12:
				var need2 := mk.data_demand_gb(yf)
				for o in mk.player_offers():
					if o["tech"] != "2G" and o["gb"] >= 0.0 and o["gb"] < need2 * 1.2:
						Game.update_offer(o, {"gb": snappedf(need2 * 1.6, 0.5)})
		if Game.month == 1:
			var sh := ""
			for c in mk.competitors:
				if mk.op_active(c["id"]):
					sh += " %s=%s" % [c["name"].split(" ")[0], Defs.fmt_pct(mk.market_share(c["id"]), 0)]
			var cov := ""
			for t in Defs.GEN_ORDER:
				cov += " %s=%s" % [t, Defs.fmt_pct(Game.net.country_cov(it, t), 0)]
			print(Game.year, " subs=", Defs.fmt_int(Game.player_subs()), " share=", Defs.fmt_pct(mk.market_share("player")), sh, cov,
				" q=", snappedf(Game.net.country_quality(it), 0.01), " rev=", Defs.fmt_money(Game.last_pl.get("revenue", 0)),
				" ebitda=", Defs.fmt_money(Game.last_pl.get("ebitda", 0)), " cash=", Defs.fmt_money(Game.cash), " debt=", Defs.fmt_money(Game.debt),
				" sites=", Game.sites.size(), " cda=", int(Game.board.confidence), " gb=", snappedf(mk.data_demand_gb(yf), 0.01), " ms=", Time.get_ticks_msec() - t0)
			var ut := {}
			var bh := 0
			for s in Game.sites:
				for t in s.get("util", {}):
					var a: Array = ut.get(t, [0, 0])
					a[0] += 1
					if float(s["util"][t]) > 1.0:
						a[1] += 1
					ut[t] = a
				var sd := 0.0
				for t in s.get("demand", {}):
					sd += float(s["demand"][t])
				if sd > float(Defs.BACKHAUL[s["backhaul"]]["cap_mbps"]):
					bh += 1
			print("   mvno=", Defs.fmt_int(Mvno.subs(mk)), " rev=", Defs.fmt_money(Mvno.revenue(mk)), " deals=", mk.mvnos.map(func(d): return "%s:%s" % [d["name"], d["status"]]))
			print("   held=", mk.holdings["player"], " cap=", snappedf(Game.net.country_kpi(it, "capacity"), 1), " dem=", snappedf(Game.net.country_kpi(it, "demand"), 1), " congested=", Game.net.country_kpi(it, "congested"), " over(t)=", ut, " bh_over=", bh)
	for g in Game.board.past.slice(0, 30):
		print("  CdA ", g["year"], " ", g["label"], " -> ", Board.fmt_metric(g["kind"], g["final"]), " ", "OK" if g["met"] else ("quasi" if g.get("near", false) else "NO"))
	print("FINE: ", Game.last_report.get("reason", "?"), " voto ", Game.last_report.get("grade", "?"), " valore ", Defs.fmt_money(Game.last_report.get("value", 0.0)), " x", snappedf(Game.last_report.get("multiple", 0.0), 0.1), " cagr ", Defs.fmt_pct(Game.last_report.get("cagr", 0.0)), " div ", Defs.fmt_money(Game.dividends_paid))
	for l in Game.logs.slice(0, 400):
		if l["kind"] in ["danger"] or String(l["text"]).contains(" — "):
			pass
	get_tree().quit()
