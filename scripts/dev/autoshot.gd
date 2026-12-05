extends Node
## Scenario automatico + screenshot: -- --autoshot --out <dir>

var out := "res://shots"


func _shot(name: String) -> void:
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
	Game.buy_spectrum(it, "GSM900", 1)
	Game.buy_spectrum(it, "DCS1800", 2)
	var cities: Array = Game.geo.cities_in_country(it).slice(0, 40)
	for c in cities:
		Game.build_site("macro", int(c["gx"]), int(c["gy"]), ["GSM900", "DCS1800"], "mw")
	for k in 420:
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
	gs.show_tab("network")
	await _shot("06_rete")
	gs.show_tab("spectrum")
	await _shot("07_spettro")
	get_tree().quit()
