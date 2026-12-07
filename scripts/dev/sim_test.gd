extends Node
## Test di bilanciamento: -- --simtest  (scenario Italia 1995, stampa annuale)

func _ready() -> void:
	Game.ensure_geo()
	Game.headless_test = true
	var it: int = Game.geo.country_by_iso["IT"]["id"]
	Game.new_game({"name": "Test Mobile", "seed": 7, "year": 1995, "cid": it})
	var mk: CountryMarket = Game.market(it)
	print("cash ", Defs.fmt_money(Game.cash), " price_level ", snappedf(mk.price_level, 0.01))
	Game.buy_spectrum(it, "GSM900", 1)
	Game.buy_spectrum(it, "DCS1800", 2)
	var cities: Array = Game.geo.cities_in_country(it).slice(0, 400)
	var next_city := 70
	for c in cities.slice(0, 40):
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
	print("dopo build cash ", Defs.fmt_money(Game.cash))
	var t0 := Time.get_ticks_msec()
	for i in 365 * 6:
		Game.advance_day()
		if Game.day == 1 and Game.month == 4 and Game.year == 1996:
			Game.create_offer(mk, {"name": "Giovani 100", "price": 15.5, "minutes": 100.0, "sms": 300, "gb": 0.0, "tech": "2G", "contract": "prepaid"})
			Game.create_offer(mk, {"name": "Business Pro", "price": 49.0, "minutes": 600.0, "sms": 200, "gb": 0.0, "tech": "2G", "contract": "postpaid"})
			mk.marketing_budget = 900000.0
			for c in cities.slice(40, 70):
				Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
		if Game.day == 15 and Game.year >= 1997 and Game.month % 3 == 0:
			# giocatore "competente": capacità dove serve, nuove città ogni trimestre
			Game.apply_capacity_plan(it)
			var hot := 0
			for st in Game.sites.duplicate():
				if float(st.get("max_util", 0.0)) > 1.0 and Game.can_split(st) and hot < 10:
					Game.split_sectors(st)
					hot += 1
			hot = 0
			for st in Game.sites.duplicate():
				if float(st.get("max_util", 0.0)) > 1.3 and st["type"] == "macro" and hot < 10:
					var off: Vector2i = [Vector2i(3, 2), Vector2i(-3, -2), Vector2i(2, -3)][hot % 3]
					if Game.build_site("rooftop", int(st["gx"]) + off.x, int(st["gy"]) + off.y, ["DCS1800"], "mw").size() > 0:
						hot += 1
			for c in cities.slice(next_city, next_city + 20):
				Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
			next_city += 20
		if Game.day == 1 and (Game.month == 1 or Game.month == 7):
			var sh := ""
			for c in mk.competitors:
				sh += " %s=%s" % [c["name"].split(" ")[0], Defs.fmt_pct(mk.market_share(c["id"]))]
			print(Game.year, "/", Game.month, " subs=", int(Game.player_subs()), " share=", Defs.fmt_pct(mk.market_share("player")), sh,
				" pen=", Defs.fmt_pct(mk.sim_penetration(Game.year_f())),
				" cov=", Defs.fmt_pct(Game.net.country_cov(it, "2G")), " q=", snappedf(Game.net.country_quality(it), 0.01),
				" rev=", Defs.fmt_money(Game.last_pl.get("revenue", 0)), " ebitda=", Defs.fmt_money(Game.last_pl.get("ebitda", 0)),
				" cash=", Defs.fmt_money(Game.cash), " aw=", snappedf(mk.awareness, 0.01), " sites=", Game.sites.size(), " cda=", int(Game.board.confidence))
	var st: Dictionary = Game.net.country_stats[it]
	print("quality ", st.get("quality"), " drop ", st.get("drop"), " congested ", st.get("congested"), "/", Game.sites.size(), " dem ", st.get("demand"), " cap ", st.get("capacity"))
	for seg in Defs.SEGMENTS:
		for o in mk.offers:
			if o["active"] and mk.op_active(o["op"]):
				print("  ", seg, " ", o["op"], " ", o["name"], " p=", o["price"], " min=", o["minutes"], " u=", snappedf(Market.utility(mk, o, seg, Game.year_f()), 0.01), " cov=", snappedf(mk.op_coverage(o["op"], 0), 0.01), " q=", snappedf(mk.op_quality(o["op"]), 0.01), " aw=", snappedf(mk.op_awareness(o["op"]), 0.01))
	print("sim ms: ", Time.get_ticks_msec() - t0)
	get_tree().quit()
