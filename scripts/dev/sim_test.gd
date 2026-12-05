extends Node

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	Game.ensure_geo()
	print("geo ms ", Time.get_ticks_msec() - t0)
	t0 = Time.get_ticks_msec()
	var it: int = Game.geo.country_by_iso["IT"]["id"]
	Game.new_game({"name": "Test Mobile", "seed": 42, "year": 1995, "cid": it})
	var mk: CountryMarket = Game.market(it)
	print("new game ms ", Time.get_ticks_msec() - t0, " pop ", int(mk.total_pop), " price_level ", mk.price_level, " cash ", Defs.fmt_money(Game.cash))
	for c in mk.competitors:
		print("  comp ", c["name"], " founded ", c["founded"])
	print("  bands ", mk.bands_released.keys(), " free GSM900 ", mk.blocks_free("GSM900"), " price ", Defs.fmt_money(mk.band_price("GSM900", 1995.0)))
	Game.buy_spectrum(it, "GSM900", 1)
	Game.buy_spectrum(it, "DCS1800", 2)
	t0 = Time.get_ticks_msec()
	var cities: Array = Game.geo.cities_in_country(it).slice(0, 12)
	for c in cities:
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
		Game.build_site("macro", int(c["gx"]) + 8, int(c["gy"]) + 5, ["GSM900"], "mw")
	print("build ms ", Time.get_ticks_msec() - t0, " sites ", Game.sites.size(), " cash ", Defs.fmt_money(Game.cash))
	for i in 200:
		Game.advance_day()
	var st: Dictionary = Game.net.country_stats.get(it, {})
	print("DBG stats keys ", st.keys(), " wsum ", st.get("wsum"), " q ", st.get("quality"), " dem ", st.get("demand"), " cap ", st.get("capacity"))
	print("DBG prevq ", Game.net._prev_quality)
	var s0: Dictionary = Game.sites[0]
	print("DBG site0 ", s0["name"], " build ", s0["build_left"], " dem ", s0["demand"], " cap ", s0["capacity"], " subs ", s0["subs"])
	var nsw := 0
	for k in Game.net.chunks:
		nsw += Game.net.chunks[k]["sitew"].size()
	print("DBG sitew entries ", nsw, " subs ", Game.player_subs())
	for k in Game.net.chunks:
		var sw: Dictionary = Game.net.chunks[k]["sitew"]
		if sw.size() > 0:
			print("DBG sw sample ", sw.keys()[0], " -> ", sw[sw.keys()[0]], " typeof key ", typeof(sw.keys()[0]))
			break
	print("DBG site ids ", Game.sites.map(func(s): return s["id"]).slice(0, 5), " typeof ", typeof(Game.sites[0]["id"]))
	t0 = Time.get_ticks_msec()
	for i in 365 * 3:
		Game.advance_day()
		if Game.day == 1 and Game.month == 1:
			print(Game.year, " subs=", int(Game.player_subs()), " share=", Defs.fmt_pct(mk.market_share("player")),
				" cov2G=", Defs.fmt_pct(Game.net.country_cov(it, "2G")), " q=", snappedf(Game.net.country_quality(it), 0.01),
				" rev=", Defs.fmt_money(Game.last_pl.get("revenue", 0)), " ebitda=", Defs.fmt_money(Game.last_pl.get("ebitda", 0)),
				" cash=", Defs.fmt_money(Game.cash), " debt=", Defs.fmt_money(Game.debt), " aw=", snappedf(mk.awareness, 0.01))
	print("sim 3y ms: ", Time.get_ticks_msec() - t0, " chunks ", Game.net.chunks.size())
	for e in Game.logs.slice(0, 6):
		print("  LOG ", e["date"], " ", e["text"])
	get_tree().quit()
