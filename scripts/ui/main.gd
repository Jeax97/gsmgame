extends Control
## Radice dell'applicazione: carica i dati del mondo e gestisce le schermate.

var _current: Control


func _ready() -> void:
	theme = UI.theme()
	Settings.load_settings()
	var lang := String(Settings.get_value("lang"))
	var li := OS.get_cmdline_user_args().find("--lang")
	if li >= 0:
		lang = OS.get_cmdline_user_args()[li + 1]
	Defs.setup_language(lang)
	Settings.apply()
	var args := OS.get_cmdline_user_args()
	if "--perftest" in args:
		add_child(load("res://scripts/dev/perf_test.gd").new())
		return
	if "--longtest" in args:
		add_child(load("res://scripts/dev/long_test.gd").new())
		return
	if "--simtest" in args:
		add_child(load("res://scripts/dev/sim_test.gd").new())
		return
	if "--mapshot" in args:
		add_child(load("res://scripts/dev/mapshot.gd").new())
		return
	_show_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	if not Game.ensure_geo():
		_show_error("Dati geografici non trovati.\nGenera i dati con tools/worldgen/build_world.py")
		return
	Game.game_over.connect(_on_game_over)
	if "--autoshot" in args:
		add_child(load("res://scripts/dev/autoshot.gd").new())
		return
	show_menu()


func _set_screen(c: Control) -> void:
	if _current != null:
		_current.queue_free()
	_current = c
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)


func _show_loading() -> void:
	var c := ColorRect.new()
	c.color = UI.BG
	var v := UI.vbox(10)
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(v)
	var t := UI.label("FREQUENZA", 44, UI.ACCENT, UI.font_bold)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := UI.label("Caricamento dati geografici del pianeta…", 14, UI.DIM)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	_set_screen(c)
	v.position -= v.get_combined_minimum_size() * 0.5


func _show_error(msg: String) -> void:
	var c := ColorRect.new()
	c.color = UI.BG
	var l := UI.label(msg, 16, UI.RED)
	l.set_anchors_preset(Control.PRESET_CENTER)
	c.add_child(l)
	_set_screen(c)


func show_menu() -> void:
	var m = load("res://scripts/ui/main_menu.gd").new()
	m.new_game_requested.connect(show_new_game)
	m.load_requested.connect(func(slot: String):
		if Game.load_game(slot):
			show_game())
	_set_screen(m)


func show_new_game() -> void:
	var n = load("res://scripts/ui/new_game.gd").new()
	n.back.connect(show_menu)
	n.start.connect(func(params: Dictionary):
		Game.new_game(params)
		show_game())
	_set_screen(n)


func show_game() -> Control:
	var g = load("res://scripts/ui/game_screen.gd").new()
	g.quit_to_menu.connect(func():
		Game.running = false
		Game.set_speed(0)
		show_menu())
	_set_screen(g)
	return g


func _on_game_over(_reason: String) -> void:
	# lascia il tempo all'ultimo aggiornamento della schermata di gioco
	await get_tree().create_timer(0.6).timeout
	show_report(Game.last_report)


func show_report(rep: Dictionary) -> Control:
	var r = load("res://scripts/ui/final_report.gd").new()
	r.rep = rep
	r.done.connect(show_menu)
	_set_screen(r)
	return r
