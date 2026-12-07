extends Node
## Scenario automatico + screenshot: -- --autoshot --out <dir>

var out := "res://shots"


func _shot(name: String) -> void:
	await get_tree().process_frame
	for i in 300:
		await get_tree().process_frame
		if Game.geo.pending_tiles() == 0:
			break
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i >= 0:
		out = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out)
	var main: Control = get_parent()
	main.show_menu()
	await _shot("01_menu")
	main.show_new_game()
	await _shot("02_nuova_partita")
	var it: int = Game.geo.country_by_iso["IT"]["id"]
	Game.new_game({"name": "Onda Mobile", "color": Color("#3fd0c9"), "year": 1995, "cid": it, "seed": 7})
	Settings.values["tutorial"] = true
	var gs0: Control = main.show_game()
	await get_tree().process_frame
	gs0.panels["map"].map.look_at_lonlat(12.5, 42.2, 0.9)
	await _shot("02b_tutorial")
	Game.buy_spectrum(it, "GSM900", 1)
	Game.buy_spectrum(it, "DCS1800", 2)
	var cities: Array = Game.geo.cities_in_country(it).slice(0, 70)
	for c in cities.slice(0, 40):
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
	for k in 400:
		Game.advance_day()
	var mk: CountryMarket = Game.market(it)
	Game.create_offer(mk, {"name": "Giovani 100", "price": 15.5, "minutes": 100.0, "sms": 300, "gb": 0.0, "tech": "2G", "contract": "prepaid"})
	Game.create_offer(mk, {"name": "Business Pro", "price": 49.0, "minutes": 600.0, "sms": 200, "gb": 0.0, "tech": "2G", "contract": "postpaid"})
	mk.marketing_budget = 900000.0
	for c in cities.slice(40, 70):
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
	for c in cities.slice(0, 6):
		Game.build_site("macro", int(c["gx"]) + 3, int(c["gy"]) - 2, ["DCS1800"], "mw")
	for k in 700:
		Game.advance_day()
		if Game.day == 15 and Game.month % 3 == 0:
			Game.apply_capacity_plan(it)
	var de: int = Game.geo.country_by_iso["DE"]["id"]
	Game.enter_country(de)
	Game.buy_spectrum(de, "DCS1800", 2)
	for c in Game.geo.cities_in_country(de).slice(0, 12):
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["DCS1800"], "mw")
	for k in 200:
		Game.advance_day()
	var gs: Control = main.show_game()
	await get_tree().process_frame
	var mp = gs.panels["map"]
	mp.map.look_at_lonlat(12.5, 42.2, 0.9)
	await _shot("03_mappa_italia")
	mp.map.look_at_lonlat(12.48, 41.9, 7.0)
	var roma: Dictionary = Game.site_at(int(cities[0]["gx"]), int(cities[0]["gy"]))
	mp.selected_site = roma.get("id", -1)
	mp._refresh_inspector()
	await _shot("04_roma_sito")
	mp._set_layer("load")
	mp.map.look_at_lonlat(9.19, 45.46, 4.0)
	mp.selected_site = -1
	mp.sel_cell = Vector2i(int(cities[1]["gx"]) + 2, int(cities[1]["gy"]) + 1)
	mp._refresh_inspector()
	await _shot("05_milano_carico")
	mp._set_layer("best")
	# accordi MVNO di esempio: uno attivo e una proposta in attesa
	mk.mvnos.append({"id": "mvA", "name": "Lumo Mobile", "kind": "catena di supermercati", "status": "active", "subs": 84000.0, "target": 420000.0,
		"rate": 8.9, "months": 41, "expires": 0, "renewal": false})
	mk.mvnos.append({"id": "mvB", "name": "Pixa", "kind": "marchio giovane digitale", "status": "offer", "subs": 0.0, "target": 610000.0,
		"rate": 7.4, "months": 48, "expires": Game.month_index() + 2, "renewal": false})
	for t in ["network", "spectrum", "market", "finance", "world", "board", "news", "help"]:
		gs.show_tab(t)
		await _shot("06_" + t)
	gs.show_tab("offers")
	var po: Control = gs.panels["offers"]
	po._editing = mk.player_offers()[0]
	po.refresh()
	await _shot("06_offers")
	gs.set_country(de)
	gs.show_tab("map")
	await _shot("08_germania")
	Game.finish_game("Hai completato il mandato: 3 anni alla guida di Onda Mobile.", true)
	await get_tree().create_timer(1.0).timeout
	await _shot("09_rapporto_finale")
	main.show_menu()
	await get_tree().process_frame
	main._current._toggle_side("records")
	await _shot("10_albo")
	main._current._toggle_side("settings")
	await _shot("11_impostazioni")
	main._current._toggle_side("load")
	await _shot("12_carica")
	get_tree().quit()
