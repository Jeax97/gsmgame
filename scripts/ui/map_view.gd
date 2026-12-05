class_name MapView
extends Control
## Mappa del mondo reale: zoom continuo dal planisfero alla cella di 1 km.

signal cell_clicked(gx: int, gy: int, button: int)
signal cell_hovered(gx: int, gy: int)
signal view_changed

const GW := WorldData.GW
const GH := WorldData.GH
const TILE := WorldData.TILE
const OVERVIEW_MAX_ZOOM := 0.45
const MIN_ZOOM := 0.018
const MAX_ZOOM := 28.0

var geo: WorldData
var center := Vector2(GW * 0.5, GH * 0.42)
var zoom := 0.04
var terrain_mode := 0
var coverage_tex := {}          # chunk_key -> {tex: Texture2D, rect: Rect2 (celle)}
var show_coverage := true
var sites_provider: Callable    # -> Array di {gx, gy, color, state, label, selected}
var ghost := {}                 # anteprima piazzamento {gx, gy, radius_cells, ok}
var highlight_country := 0
var selected_cell := Vector2i(-1, -1)

var _ov_layer: Control
var _tile_layer: Control
var _cov_layer: Control
var _ovl_layer: Control
var _ov_mat: ShaderMaterial
var _tile_mat: ShaderMaterial
var _dragging := false
var _drag_moved := false
var _drag_start := Vector2.ZERO
var _drag_center := Vector2.ZERO
var _hover := Vector2i(-1, -1)


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	var sh: Shader = load("res://shaders/terrain.gdshader")
	_ov_mat = ShaderMaterial.new()
	_ov_mat.shader = sh
	_tile_mat = ShaderMaterial.new()
	_tile_mat.shader = sh
	_ov_layer = _make_layer(_draw_overview, _ov_mat)
	_tile_layer = _make_layer(_draw_tiles, _tile_mat)
	_cov_layer = _make_layer(_draw_coverage, null)
	_ovl_layer = _make_layer(_draw_overlay, null)
	resized.connect(_on_resized)


func _process(_dt: float) -> void:
	if geo != null and is_visible_in_tree() and geo.poll_loaded():
		_tile_layer.queue_redraw()


func _make_layer(cb: Callable, mat: Material) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mat != null:
		c.material = mat
	c.draw.connect(cb.bind(c))
	add_child(c)
	return c


func _on_resized() -> void:
	if _pending_fit.size.x > 0.0 and size.x >= 10.0:
		var r := _pending_fit
		_pending_fit = Rect2()
		fit_rect(r)
	_redraw_all()


func setup(p_geo: WorldData) -> void:
	geo = p_geo
	_redraw_all()


func _redraw_all() -> void:
	if _ov_layer == null:
		return
	_ov_layer.queue_redraw()
	_tile_layer.queue_redraw()
	_cov_layer.queue_redraw()
	_ovl_layer.queue_redraw()


func redraw_overlay() -> void:
	if _ovl_layer:
		_ovl_layer.queue_redraw()


func redraw_coverage() -> void:
	if _cov_layer:
		_cov_layer.queue_redraw()


func set_terrain_mode(m: int) -> void:
	terrain_mode = m
	_redraw_all()


# ------------------------------------------------------------------ trasformazioni

func world_to_screen(g: Vector2) -> Vector2:
	return (g - center) * zoom + size * 0.5


func screen_to_world(p: Vector2) -> Vector2:
	return (p - size * 0.5) / zoom + center


func look_at_lonlat(lon: float, lat: float, z: float) -> void:
	center = Vector2(WorldData.lon_to_gx(lon), WorldData.lat_to_gy(lat))
	zoom = clampf(z, MIN_ZOOM, MAX_ZOOM)
	_clamp_center()
	_redraw_all()
	view_changed.emit()


func look_at_cell(g: Vector2, z := -1.0) -> void:
	center = g
	if z > 0.0:
		zoom = clampf(z, MIN_ZOOM, MAX_ZOOM)
	_clamp_center()
	_redraw_all()
	view_changed.emit()


var _pending_fit := Rect2()


func fit_rect(r: Rect2) -> void:
	if size.x < 10.0:
		_pending_fit = r  # layout non ancora calcolato: si applica al primo resize
		return
	center = r.get_center()
	var zx := size.x / maxf(r.size.x, 1.0)
	var zy := size.y / maxf(r.size.y, 1.0)
	zoom = clampf(minf(zx, zy) * 0.9, MIN_ZOOM, MAX_ZOOM)
	_clamp_center()
	_redraw_all()
	view_changed.emit()


func _clamp_center() -> void:
	center.x = fposmod(center.x, GW)
	var half_h := size.y * 0.5 / zoom
	if GH > half_h * 2.0:
		center.y = clampf(center.y, half_h, GH - half_h)
	else:
		center.y = GH * 0.5


## Copie orizzontali visibili del mondo (continuità attraverso l'antimeridiano).
func _wrap_offsets() -> Array:
	var out := []
	var left := screen_to_world(Vector2.ZERO).x
	var right := screen_to_world(Vector2(size.x, 0)).x
	var k0 := int(floor(left / GW))
	var k1 := int(floor(right / GW))
	for k in range(k0, k1 + 1):
		out.append(k * GW)
	return out


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#060d14"))


func _draw_overview(c: Control) -> void:
	if geo == null or geo.overview_tex == null:
		return
	_ov_mat.set_shader_parameter("mode", terrain_mode)
	_ov_mat.set_shader_parameter("km_per_texel", WorldData.KM_PER_CELL * WorldData.OV_F)
	_ov_mat.set_shader_parameter("relief", clampf(2.2 - zoom * 2.0, 1.0, 2.2))
	for off in _wrap_offsets():
		var p := world_to_screen(Vector2(off, 0))
		c.draw_texture_rect(geo.overview_tex, Rect2(p, Vector2(GW, GH) * zoom), false)


func _draw_tiles(c: Control) -> void:
	if geo == null or zoom < OVERVIEW_MAX_ZOOM:
		return
	_tile_mat.set_shader_parameter("mode", terrain_mode)
	_tile_mat.set_shader_parameter("km_per_texel", WorldData.KM_PER_CELL)
	_tile_mat.set_shader_parameter("relief", clampf(1.6 - zoom * 0.08, 0.8, 1.6))
	var tl := screen_to_world(Vector2.ZERO)
	var br := screen_to_world(size)
	var tx0 := int(floor(tl.x / TILE))
	var tx1 := int(floor(br.x / TILE))
	var ty0 := maxi(int(floor(tl.y / TILE)), 0)
	var ty1 := mini(int(floor(br.y / TILE)), WorldData.TH - 1)
	for ty in range(ty0, ty1 + 1):
		for txr in range(tx0, tx1 + 1):
			var tx := posmod(txr, WorldData.TW)
			if not geo.has_tile(tx, ty):
				continue
			var tex := geo.render_tile_async(tx, ty)
			if tex == null:
				continue
			var p := world_to_screen(Vector2(txr * TILE, ty * TILE))
			c.draw_texture_rect(tex, Rect2(p, Vector2(TILE, TILE) * zoom), false)


func _draw_coverage(c: Control) -> void:
	if not show_coverage:
		return
	for off in _wrap_offsets():
		for k in coverage_tex:
			var e: Dictionary = coverage_tex[k]
			var r: Rect2 = e["rect"]
			var p := world_to_screen(r.position + Vector2(off, 0))
			var s := r.size * zoom
			if p.x > size.x or p.y > size.y or p.x + s.x < 0 or p.y + s.y < 0:
				continue
			c.draw_texture_rect(e["tex"], Rect2(p, s), false)


func _draw_overlay(c: Control) -> void:
	if geo == null:
		return
	var offs := _wrap_offsets()
	_draw_borders(c, offs)
	if zoom < 0.09:
		_draw_country_labels(c, offs)
	_draw_cities(c, offs)
	_draw_sites(c, offs)
	_draw_ghost(c)
	_draw_cursor(c)
	_draw_scale_bar(c)


func _draw_borders(c: Control, offs: Array) -> void:
	var lod: Array = geo.borders_lod0 if zoom < 0.12 else geo.borders_lod1
	var view := Rect2(screen_to_world(Vector2.ZERO), size / zoom)
	var col := Color(0.80, 0.86, 0.92, 0.55)
	var hcol := Color(UI.ACCENT, 0.95)
	for off in offs:
		var v := Rect2(view.position - Vector2(off, 0), view.size)
		c.draw_set_transform(world_to_screen(Vector2(off, 0)), 0.0, Vector2(zoom, zoom))
		for b in lod:
			if v.intersects(b["rect"]):
				c.draw_polyline(b["pts"], col, -1.0)
		if highlight_country > 0:
			for b in geo.borders_outline:
				if b["c"] == highlight_country and v.intersects(b["rect"]):
					c.draw_polyline(b["pts"], hcol, 2.0 / zoom, true)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_country_labels(c: Control, offs: Array) -> void:
	var font := UI.font_semibold
	for off in offs:
		for ct in geo.countries:
			var cells: float = float(ct.get("cells", 0))
			if cells * zoom * zoom < 900.0:
				continue
			var lab: Array = ct["label"]
			var p := world_to_screen(Vector2(WorldData.lon_to_gx(lab[0]) + off, WorldData.lat_to_gy(lab[1])))
			if p.x < -100 or p.x > size.x + 100 or p.y < -20 or p.y > size.y + 20:
				continue
			var txt := String(ct["name"]).to_upper()
			var fs := 11 if cells * zoom * zoom < 6000.0 else 13
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string_outline(font, p - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6))
			c.draw_string(font, p - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.85, 0.9, 0.95, 0.8))


func _draw_cities(c: Control, offs: Array) -> void:
	if zoom < 0.05:
		return
	var min_pop := 6000000.0
	if zoom > 6.0:
		min_pop = 15000.0
	elif zoom > 2.0:
		min_pop = 40000.0
	elif zoom > 0.8:
		min_pop = 150000.0
	elif zoom > 0.3:
		min_pop = 500000.0
	elif zoom > 0.12:
		min_pop = 1500000.0
	var font := UI.font_regular
	var bold := UI.font_semibold
	var placed: Array[Rect2] = []
	var count := 0
	for off in offs:
		for ct in geo.cities:
			if ct["p"] < min_pop and not (ct["cap"] == 2 and zoom > 0.12):
				continue
			var p := world_to_screen(Vector2(ct["gx"] + off, ct["gy"]))
			if p.x < -40 or p.x > size.x + 40 or p.y < -20 or p.y > size.y + 20:
				continue
			var big: bool = ct["p"] > 1000000 or ct["cap"] == 2
			var fs := 13 if big else 11
			var f: Font = bold if big else font
			var txt: String = ct["n"]
			var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var r := Rect2(p + Vector2(6, -ts.y * 0.5 - 2), ts + Vector2(4, 2))
			var clash := false
			for q in placed:
				if q.intersects(r):
					clash = true
					break
			var dot_r := 3.0 if big else 2.0
			c.draw_circle(p, dot_r + 1.0, Color(0, 0, 0, 0.6))
			c.draw_circle(p, dot_r, Color(0.95, 0.95, 0.92) if ct["cap"] != 2 else UI.AMBER)
			if clash:
				continue
			placed.append(r)
			var tp := p + Vector2(7, ts.y * 0.32)
			c.draw_string_outline(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.04, 0.07, 0.85))
			c.draw_string(f, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.93, 0.95, 0.97))
			count += 1
			if count > 140:
				return


func _draw_sites(c: Control, offs: Array) -> void:
	if not sites_provider.is_valid():
		return
	var list: Array = sites_provider.call()
	var font := UI.font_mono_medium
	for off in offs:
		for s in list:
			var p := world_to_screen(Vector2(s["gx"] + 0.5 + off, s["gy"] + 0.5))
			if p.x < -20 or p.x > size.x + 20 or p.y < -20 or p.y > size.y + 20:
				continue
			var col: Color = s["color"]
			var r := clampf(zoom * 0.9, 3.0, 9.0)
			var tri := PackedVector2Array([p + Vector2(0, -r * 1.25), p + Vector2(r * 1.05, r * 0.75), p + Vector2(-r * 1.05, r * 0.75)])
			if s["state"] == "building":
				c.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), UI.AMBER, 1.5, true)
			else:
				c.draw_colored_polygon(tri, Color(0, 0, 0, 0.55))
				var t2 := PackedVector2Array()
				for v in tri:
					t2.append(p + (v - p) * 0.8)
				c.draw_colored_polygon(t2, UI.RED if s["state"] == "down" else col)
			if s.get("selected", false):
				c.draw_arc(p, r * 2.0, 0, TAU, 32, Color.WHITE, 1.5, true)
			if zoom > 5.0:
				var txt: String = s["label"]
				c.draw_string_outline(font, p + Vector2(r + 3, -r), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.8))
				c.draw_string(font, p + Vector2(r + 3, -r), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.9, 0.95, 1.0))


func _draw_ghost(c: Control) -> void:
	if ghost.is_empty():
		return
	var p := world_to_screen(Vector2(ghost["gx"] + 0.5, ghost["gy"] + 0.5))
	var col := UI.ACCENT if ghost["ok"] else UI.RED
	var rk: float = ghost.get("radius_cells", 0.0)
	if rk > 0.0:
		var kx: float = ghost.get("kx", 1.0)
		var pts := PackedVector2Array()
		for i in 65:
			var a := TAU * i / 64.0
			pts.append(p + Vector2(cos(a) * rk / kx, sin(a) * rk) * zoom)
		c.draw_polyline(pts, Color(col, 0.7), 1.5, true)
	c.draw_circle(p, 4, col)


func _draw_cursor(c: Control) -> void:
	if selected_cell.x >= 0 and zoom > 3.0:
		var p := world_to_screen(Vector2(selected_cell))
		c.draw_rect(Rect2(p, Vector2.ONE * zoom), Color(1, 1, 1, 0.9), false, 1.5)


func _draw_scale_bar(c: Control) -> void:
	var lat := WorldData.gy_to_lat(center.y)
	var km_per_px := WorldData.KM_PER_CELL * cos(deg_to_rad(lat)) / zoom
	var target := 140.0 * km_per_px
	var nice := [0.5, 1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000]
	var km: float = nice[0]
	for v in nice:
		if v <= target:
			km = v
	var w := km / km_per_px
	var o := Vector2(16, size.y - 18)
	c.draw_rect(Rect2(o - Vector2(6, 20), Vector2(w + 70, 28)), Color(0.04, 0.06, 0.09, 0.75))
	c.draw_line(o, o + Vector2(w, 0), Color.WHITE, 2.0)
	c.draw_line(o, o + Vector2(0, -6), Color.WHITE, 2.0)
	c.draw_line(o + Vector2(w, 0), o + Vector2(w, -6), Color.WHITE, 2.0)
	var txt := ("%d km" % int(km)) if km >= 1.0 else "500 m"
	c.draw_string(UI.font_mono, o + Vector2(w + 8, 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


# ------------------------------------------------------------------ input

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := 1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2
			_zoom_at(mb.position, f)
			accept_event()
			return
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_start = mb.position
				_drag_center = center
			else:
				if _dragging and not _drag_moved:
					var g := screen_to_world(mb.position)
					cell_clicked.emit(WorldData.wrap_gx(int(floor(g.x))), int(floor(g.y)), mb.button_index)
				_dragging = false
			accept_event()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _dragging:
			if mm.position.distance_to(_drag_start) > 4.0:
				_drag_moved = true
			if _drag_moved:
				center = _drag_center - (mm.position - _drag_start) / zoom
				_clamp_center()
				_redraw_all()
				view_changed.emit()
		var g := screen_to_world(mm.position)
		var cell := Vector2i(WorldData.wrap_gx(int(floor(g.x))), int(floor(g.y)))
		if cell != _hover:
			_hover = cell
			cell_hovered.emit(cell.x, cell.y)


func _zoom_at(pos: Vector2, f: float) -> void:
	var before := screen_to_world(pos)
	zoom = clampf(zoom * f, MIN_ZOOM, MAX_ZOOM)
	var after := screen_to_world(pos)
	center += before - after
	_clamp_center()
	_redraw_all()
	view_changed.emit()


func hover_cell() -> Vector2i:
	return _hover
