extends Node
## Screenshot di prova della mappa: --mapshot <dir>

func _ready() -> void:
	var out := "res://shots"
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i >= 0:
		out = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out)
	var root: Control = get_parent()
	root.theme = UI.theme()
	var t0 := Time.get_ticks_msec()
	var geo := WorldData.new()
	geo.load_all()
	print("geo load ms ", Time.get_ticks_msec() - t0)
	var mv := MapView.new()
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(mv)
	mv.setup(geo)
	var views := [["mondo", 0.0, 25.0, 0.038], ["europa", 12.0, 48.0, 0.16], ["italia", 12.5, 42.0, 0.55], ["alpi", 10.0, 46.0, 1.6], ["napoli", 14.3, 40.85, 6.0], ["giappone", 138.5, 36.5, 0.5], ["andes", -70.0, -20.0, 1.0]]
	for v in views:
		mv.look_at_lonlat(v[1], v[2], v[3])
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/map_" + v[0] + ".png")
		print("shot ", v[0])
	get_tree().quit()
