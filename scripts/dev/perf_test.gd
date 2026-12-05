extends Node
## Profilo prestazioni: -- --perftest

func _ready() -> void:
	Game.ensure_geo()
	var it: int = Game.geo.country_by_iso["IT"]["id"]
	Game.new_game({"name": "Perf", "seed": 7, "year": 1995, "cid": it})
	Game.cash = 1e10
	Game.buy_spectrum(it, "GSM900", 1)
	Game.buy_spectrum(it, "DCS1800", 2)
	var cities: Array = Game.geo.cities_in_country(it).slice(0, 600)
	var t0 := Time.get_ticks_usec()
	for c in cities:
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
	print("build 600 sites ms ", (Time.get_ticks_usec() - t0) / 1000)
	for i in 240:
		Game.advance_day()
	t0 = Time.get_ticks_usec()
	for i in 31:
		Game.advance_day()
	print("31 days ms ", (Time.get_ticks_usec() - t0) / 1000)
	var mk: CountryMarket = Game.market(it)
	t0 = Time.get_ticks_usec()
	for i in 30:
		Game.advance_day()
	print("30 plain days ms ", (Time.get_ticks_usec() - t0) / 1000, " day=", Game.day)
	t0 = Time.get_ticks_usec()
	Game._month_tick()
	print("month_tick ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game.net.compute_loads(it, [1e6, 0, 0, 0], [0.01, 0, 0, 0])
	print("net.compute_loads ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	var mres := Market.step_month(mk)
	print("step_month ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game._finance_country(mk, mres)
	print("finance ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game._advisor()
	print("advisor ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game._random_events()
	print("events ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game.board.monthly()
	print("board ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game._compute_loads(mk)
	print("compute_loads ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	Game.net.rebuild_country(it)
	print("rebuild_country ms ", (Time.get_ticks_usec() - t0) / 1000)
	t0 = Time.get_ticks_usec()
	var s: Dictionary = Game.sites[5]
	Game.net.touch_site(s)
	print("touch_site ms ", (Time.get_ticks_usec() - t0) / 1000)
	get_tree().quit()
