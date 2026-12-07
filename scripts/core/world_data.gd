class_name WorldData
extends RefCounted
## Dati geografici reali del pianeta, caricati a tasselli su richiesta.
## Griglia globale 30" (43200 x 21600 celle, ≈0.93 km all'equatore).
##   gx = floor((lon + 180) * 120)     gy = floor((90 - lat) * 120)

const GW := 43200
const GH := 21600
const TILE := 600
const TW := 72
const TH := 36
const OV_F := 6
const ELEV_OFF := 12000
const KM_PER_CELL := 0.926625   # 30" di latitudine in km
const MAX_DATA_TILES := 48
const MAX_RENDER_TILES := 96

var base_dir := ""
var countries: Array = []
var country_by_id := {}
var country_by_iso := {}
var cities: Array = []
var borders_lod0: Array = []   # [{c, pts: PackedVector2Array (celle globali), rect: Rect2}]
var borders_lod1: Array = []
var borders_outline: Array = []  # contorni paese (per evidenziazione)
var overview_tex: Texture2D
var tile_exists := {}

var _data_cache := {}      # key -> {elev: PackedByteArray, pop: PackedFloat32Array, country: PackedByteArray}
var _data_lru: Array = []
var _render_cache := {}    # key -> ImageTexture
var _render_lru: Array = []
var _render_pending := {}  # key -> true (decodifica in corso su thread)
var _render_mutex := Mutex.new()
var _render_done: Array = []  # [key, Image] pronti per l'upload sul thread principale
signal tiles_loaded


func load_all() -> bool:
	base_dir = _resolve_dir()
	if base_dir == "":
		push_error("Dati mondo non trovati")
		return false
	_load_countries()
	_load_cities()
	_load_borders()
	_scan_tiles()
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(base_dir + "/overview.png")) == OK:
		overview_tex = ImageTexture.create_from_image(img)
	return true


func _resolve_dir() -> String:
	var candidates := [
		OS.get_executable_path().get_base_dir() + "/data/world",
		OS.get_executable_path().get_base_dir() + "/../Resources/data/world",  # bundle macOS
		OS.get_executable_path().get_base_dir() + "/../../../data/world",  # macOS: cartella data accanto a Frequenza.app
		ProjectSettings.globalize_path("res://data/world"),
		"res://data/world",
	]
	for d in candidates:
		if FileAccess.file_exists(d + "/countries.json"):
			return d
	return ""


func _load_countries() -> void:
	countries = JSON.parse_string(FileAccess.get_file_as_string(base_dir + "/countries.json"))
	var en := Defs.is_english()
	for c in countries:
		c["id"] = int(c["id"])
		if en and String(c.get("name_en", "")) != "":
			c["name"] = c["name_en"]
		country_by_id[c["id"]] = c
		country_by_iso[c["iso2"]] = c


func _load_cities() -> void:
	cities = JSON.parse_string(FileAccess.get_file_as_string(base_dir + "/cities.json"))
	var en := Defs.is_english()
	for c in cities:
		if en and c.has("en"):
			c["n"] = c["en"]
		c["gx"] = lon_to_gx(c["lon"])
		c["gy"] = lat_to_gy(c["lat"])
		c["p"] = int(c["p"])


func _load_borders() -> void:
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base_dir + "/borders.json"))
	borders_lod0 = _conv_borders(b["lod0"])
	borders_lod1 = _conv_borders(b["lod1"])
	borders_outline = _conv_borders(b.get("outline", []))


func _conv_borders(arr: Array) -> Array:
	var out := []
	for e in arr:
		var flat: Array = e["pts"]
		var pts := PackedVector2Array()
		pts.resize(flat.size() / 2)
		var mn := Vector2(1e9, 1e9)
		var mx := Vector2(-1e9, -1e9)
		for i in pts.size():
			var p := Vector2((float(flat[i * 2]) + 180.0) * 120.0, (90.0 - float(flat[i * 2 + 1])) * 120.0)
			pts[i] = p
			mn = mn.min(p)
			mx = mx.max(p)
		out.append({"c": int(e["c"]), "pts": pts, "rect": Rect2(mn, mx - mn)})
	return out


func _scan_tiles() -> void:
	var d := DirAccess.open(base_dir + "/tiles")
	if d == null:
		return
	for f in d.get_files():
		if f.begins_with("d_") and f.ends_with(".bin"):
			var parts := f.trim_prefix("d_").trim_suffix(".bin").split("_")
			tile_exists[int(parts[0]) + int(parts[1]) * TW] = true


# ------------------------------------------------------------------ coordinate

static func lon_to_gx(lon: float) -> float:
	return (lon + 180.0) * 120.0


static func lat_to_gy(lat: float) -> float:
	return (90.0 - lat) * 120.0


static func gx_to_lon(gx: float) -> float:
	return gx / 120.0 - 180.0


static func gy_to_lat(gy: float) -> float:
	return 90.0 - gy / 120.0


## Larghezza in km di una cella alla riga gy (convergenza dei meridiani).
static func cell_km_x(gy: float) -> float:
	return KM_PER_CELL * maxf(cos(deg_to_rad(gy_to_lat(gy))), 0.05)


static func wrap_gx(gx: int) -> int:
	return posmod(gx, GW)


# ------------------------------------------------------------------ dati di simulazione

func _tile_data(tx: int, ty: int) -> Dictionary:
	var key := tx + ty * TW
	if _data_cache.has(key):
		return _data_cache[key]
	if not tile_exists.has(key):
		return {}
	var raw := FileAccess.get_file_as_bytes("%s/tiles/d_%d_%d.bin" % [base_dir, tx, ty])
	var buf := raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var n := TILE * TILE
	var d := {
		"elev": buf.slice(0, n * 2),
		"pop": buf.slice(n * 2, n * 6).to_float32_array(),
		"country": buf.slice(n * 6, n * 8),
	}
	_data_cache[key] = d
	_data_lru.append(key)
	if _data_lru.size() > MAX_DATA_TILES:
		_data_cache.erase(_data_lru.pop_front())
	return d


func elev(gx: int, gy: int) -> float:
	gx = wrap_gx(gx)
	if gy < 0 or gy >= GH:
		return -4000.0
	var d := _tile_data(gx / TILE, gy / TILE)
	if d.is_empty():
		return -4000.0
	return float((d["elev"] as PackedByteArray).decode_s16(((gy % TILE) * TILE + gx % TILE) * 2))


func pop(gx: int, gy: int) -> float:
	gx = wrap_gx(gx)
	if gy < 0 or gy >= GH:
		return 0.0
	var d := _tile_data(gx / TILE, gy / TILE)
	if d.is_empty():
		return 0.0
	return (d["pop"] as PackedFloat32Array)[(gy % TILE) * TILE + gx % TILE]


func country_at(gx: int, gy: int) -> int:
	gx = wrap_gx(gx)
	if gy < 0 or gy >= GH:
		return 0
	var d := _tile_data(gx / TILE, gy / TILE)
	if d.is_empty():
		return 0
	return (d["country"] as PackedByteArray).decode_u16(((gy % TILE) * TILE + gx % TILE) * 2)


## Densità di popolazione (ab/km²) tenendo conto dell'area reale della cella.
func density(gx: int, gy: int) -> float:
	var area := cell_km_x(gy) * KM_PER_CELL
	return pop(gx, gy) / maxf(area, 0.01)


static func clutter_from(dens: float, e: float, is_land: bool) -> int:
	if not is_land:
		return Defs.Clutter.WATER
	if dens > 6000.0:
		return Defs.Clutter.DENSE
	if dens > 1500.0:
		return Defs.Clutter.URBAN
	if dens > 300.0:
		return Defs.Clutter.SUBURBAN
	if e > 1200.0:
		return Defs.Clutter.FOREST
	return Defs.Clutter.RURAL


func clutter(gx: int, gy: int) -> int:
	var c := country_at(gx, gy)
	var e := elev(gx, gy)
	return clutter_from(density(gx, gy), e, c > 0 or e > 0.0)


## Estrae una finestra rettangolare di dati (per la propagazione).
## Ritorna {x0, y0, w, h, elev: PackedFloat32Array, clutter: PackedByteArray, country: PackedInt32Array, pop: PackedFloat32Array}
func window(x0: int, y0: int, w: int, h: int) -> Dictionary:
	var n := w * h
	var e := PackedFloat32Array(); e.resize(n)
	var cl := PackedByteArray(); cl.resize(n)
	var co := PackedInt32Array(); co.resize(n)
	var po := PackedFloat32Array(); po.resize(n)
	for yy in h:
		var gy := y0 + yy
		var area := cell_km_x(gy) * KM_PER_CELL
		if gy < 0 or gy >= GH:
			for xx in w:
				e[yy * w + xx] = -4000.0
			continue
		var ty := gy / TILE
		var ry := (gy % TILE) * TILE
		var last_tx := -1
		var d := {}
		for xx in w:
			var gx := wrap_gx(x0 + xx)
			var tx := gx / TILE
			if tx != last_tx:
				d = _tile_data(tx, ty)
				last_tx = tx
			var i := yy * w + xx
			if d.is_empty():
				e[i] = -4000.0
				cl[i] = Defs.Clutter.WATER
				continue
			var k := ry + gx % TILE
			var ev := float((d["elev"] as PackedByteArray).decode_s16(k * 2))
			var c := (d["country"] as PackedByteArray).decode_u16(k * 2)
			var p := (d["pop"] as PackedFloat32Array)[k]
			e[i] = ev
			co[i] = c
			po[i] = p
			cl[i] = clutter_from(p / maxf(area, 0.01), ev, c > 0 or ev > 0.0)
	return {"x0": x0, "y0": y0, "w": w, "h": h, "elev": e, "clutter": cl, "country": co, "pop": po}


# ------------------------------------------------------------------ rendering

func render_tile(tx: int, ty: int) -> Texture2D:
	var key := tx + ty * TW
	if _render_cache.has(key):
		_render_lru.erase(key)
		_render_lru.append(key)
		return _render_cache[key]
	if not tile_exists.has(key):
		return null
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes("%s/tiles/r_%d_%d.png" % [base_dir, tx, ty])) != OK:
		return null
	var tex := ImageTexture.create_from_image(img)
	_render_cache[key] = tex
	_render_lru.append(key)
	if _render_lru.size() > MAX_RENDER_TILES:
		_render_cache.erase(_render_lru.pop_front())
	return tex


## Versione asincrona: ritorna la texture se pronta, altrimenti avvia la decodifica
## in un thread di lavoro e ritorna null (la mappa mostra la panoramica nel frattempo).
func render_tile_async(tx: int, ty: int) -> Texture2D:
	var key := tx + ty * TW
	if _render_cache.has(key):
		_render_lru.erase(key)
		_render_lru.append(key)
		return _render_cache[key]
	if not tile_exists.has(key) or _render_pending.has(key):
		return null
	_render_pending[key] = true
	var path := "%s/tiles/r_%d_%d.png" % [base_dir, tx, ty]
	WorkerThreadPool.add_task(_decode_render.bind(key, path), false, "tile")
	return null


func _decode_render(key: int, path: String) -> void:
	var img := Image.new()
	var ok := img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK
	_render_mutex.lock()
	_render_done.append([key, img if ok else null])
	_render_mutex.unlock()


## Da chiamare ogni frame dal thread principale: carica in GPU i tasselli decodificati.
func poll_loaded() -> bool:
	_render_mutex.lock()
	var done := _render_done
	_render_done = []
	_render_mutex.unlock()
	if done.is_empty():
		return false
	for d in done:
		var key: int = d[0]
		_render_pending.erase(key)
		if d[1] == null:
			continue
		_render_cache[key] = ImageTexture.create_from_image(d[1])
		_render_lru.append(key)
		if _render_lru.size() > MAX_RENDER_TILES:
			_render_cache.erase(_render_lru.pop_front())
	tiles_loaded.emit()
	return true


func pending_tiles() -> int:
	return _render_pending.size()


func has_tile(tx: int, ty: int) -> bool:
	return tile_exists.has(posmod(tx, TW) + ty * TW)


var _city_grid := {}  # (gx/400, gy/400) -> Array di città


## Città nel raggio di ~400 celle (indice a griglia costruito al primo uso).
func cities_near(gx: int, gy: int) -> Array:
	if _city_grid.is_empty():
		for c in cities:
			var k := Vector2i(int(c["gx"]) / 400, int(c["gy"]) / 400)
			if not _city_grid.has(k):
				_city_grid[k] = []
			_city_grid[k].append(c)
	var out: Array = []
	var bx := gx / 400
	var by := gy / 400
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append_array(_city_grid.get(Vector2i(posmod(bx + dx, GW / 400), by + dy), []))
	return out


func cities_in_country(cid: int) -> Array:
	var iso: String = country_by_id[cid]["iso2"]
	var out := []
	for c in cities:
		if c["cc"] == iso:
			out.append(c)
	return out


func country_rect(cid: int) -> Rect2:
	var r := Rect2()
	var first := true
	for b in borders_outline:
		if b["c"] == cid:
			if first:
				r = b["rect"]
				first = false
			else:
				r = r.merge(b["rect"])
	return r


func country_name(cid: int) -> String:
	if not country_by_id.has(cid):
		return "Acque internazionali"
	return country_by_id[cid]["name"]
