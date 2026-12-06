class_name LineChart
extends Control
## Grafico a linee minimale: più serie, asse Y con etichette, etichette anno sull'asse X.

var series: Array = []      # [{name, color, values: Array[float]}]
var x_labels: Array = []    # stringhe (una per punto, vuote dove non serve)
var fmt := func(v: float) -> String: return Defs.fmt_money(v, 0)
var title := ""
var y_min_zero := true


func _init() -> void:
	custom_minimum_size = Vector2(300, 190)


func set_data(p_series: Array, p_labels: Array) -> void:
	series = p_series
	x_labels = p_labels
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, UI.PANEL2)
	draw_rect(r, UI.BORDER, false, 1.0)
	var font := UI.font_regular
	var mono := UI.font_mono
	if title != "":
		draw_string(UI.font_semibold, Vector2(12, 20), Defs.t(title).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.DIM)
	var plot := Rect2(Vector2(64, 32), size - Vector2(80, 58))
	var n := 0
	var vmin := 0.0 if y_min_zero else 1e30
	var vmax := -1e30
	for s in series:
		var vals: Array = s["values"]
		n = maxi(n, vals.size())
		for v in vals:
			vmin = minf(vmin, v)
			vmax = maxf(vmax, v)
	if n < 2 or vmax <= vmin:
		draw_string(font, plot.get_center() - Vector2(60, 0), "Dati insufficienti", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.FAINT)
		return
	var span := vmax - vmin
	vmax += span * 0.08
	if not y_min_zero:
		vmin -= span * 0.08
	for i in 5:
		var t := i / 4.0
		var y := plot.position.y + plot.size.y * (1.0 - t)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.05), 1.0)
		var val: float = vmin + (vmax - vmin) * t
		var txt: String = fmt.call(val)
		var w := mono.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(mono, Vector2(plot.position.x - w - 6, y + 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.FAINT)
	if vmin < 0.0 and vmax > 0.0:
		var y0 := plot.position.y + plot.size.y * (1.0 - (0.0 - vmin) / (vmax - vmin))
		draw_line(Vector2(plot.position.x, y0), Vector2(plot.end.x, y0), Color(1, 1, 1, 0.25), 1.0)
	for i in x_labels.size():
		var lab: String = x_labels[i]
		if lab == "":
			continue
		var x := plot.position.x + plot.size.x * i / float(n - 1)
		draw_line(Vector2(x, plot.end.y), Vector2(x, plot.end.y + 4), UI.FAINT, 1.0)
		draw_string(mono, Vector2(x - 14, plot.end.y + 16), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.FAINT)
	var lx := plot.end.x
	for s in series:
		var vals: Array = s["values"]
		if vals.size() < 2:
			continue
		var pts := PackedVector2Array()
		for i in vals.size():
			var x := plot.position.x + plot.size.x * i / float(n - 1)
			var y := plot.position.y + plot.size.y * (1.0 - (float(vals[i]) - vmin) / (vmax - vmin))
			pts.append(Vector2(x, y))
		draw_polyline(pts, s["color"], 2.0, true)
		draw_circle(pts[pts.size() - 1], 3.0, s["color"])
		var nm: String = s["name"]
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		lx -= w + 26
		draw_rect(Rect2(Vector2(lx, 13), Vector2(10, 3)), s["color"])
		draw_string(font, Vector2(lx + 14, 20), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.DIM)
