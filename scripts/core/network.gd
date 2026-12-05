class_name Network
extends RefCounted
## Rete radio del giocatore su scala mondiale.
## Struttura sparsa a blocchi (chunk) di CH x CH celle: si memorizza e ricalcola solo dove esistono siti.

const CH := 120
const CPR := 360              # chunk per riga (43200 / 120)

var geo: WorldData
var sites_ref: Array = []     # riferimento all'elenco siti di Game
var holdings_fn: Callable     # (cid) -> {band: blocks}
var fields := {}              # chiave radio -> field
var chunks := {}              # chunk_key -> chunk
var chunk_sites := {}         # chunk_key -> {site_id: true}
var site_chunks := {}         # site_id -> [chunk_key]
var country_stats := {}       # cid -> statistiche aggregate
var dirty_tex := {}           # chunk da ridisegnare
var layer := "best"           # best | 2G | 3G | 4G | 5G | load | none
var _prev_quality := {}


func _init(p_geo: WorldData) -> void:
	geo = p_geo


static func band_tech(band: String) -> String:
	return Defs.BANDS[band]["tech"]


static func spectrum_source(band: String) -> String:
	return Defs.BANDS[band].get("refarm", band)


static func eirp_for(site: Dictionary) -> float:
	var st: Dictionary = Defs.SITE_TYPES[site["type"]]
	return float(site.get("tx_dbm", st["tx_dbm"])) + float(st["gain_dbi"])


## Settori del sito (3 di base, 6 dopo la sectorizzazione).
static func site_sectors(site: Dictionary) -> int:
	return int(site.get("sectors", Defs.SITE_TYPES[site["type"]]["sectors"]))


## Settori efficaci per la capacità (i settori aggiunti rendono meno per interferenza).
static func sector_eff(site: Dictionary) -> float:
	var base := int(Defs.SITE_TYPES[site["type"]]["sectors"])
	var n := site_sectors(site)
	return base + (n - base) * float(Defs.SECTOR_SPLIT["eff"])


static func radio_units(r: Dictionary) -> int:
	return int(r.get("units", Defs.CAPACITY[band_tech(r["band"])]["base"]))


## Banda (MHz downlink) disponibile per una banda dato il portafoglio spettro.
static func band_bw(holdings: Dictionary, band: String) -> float:
	var src := spectrum_source(band)
	return minf(float(holdings.get(src, 0)) * float(Defs.BANDS[src]["block_mhz"]), 800.0)


## Massimo numero di unità (TRX/portanti) per settore con lo spettro disponibile.
static func max_units(band: String, bw: float) -> int:
	var t := band_tech(band)
	var cw: float = Defs.CAPACITY[t]["mhz"]
	if t == "2G":
		return clampi(int(floor(bw / cw / Defs.GSM_REUSE)), 1, Defs.GSM_MAX_TRX)
	return maxi(1, int(ceil(bw / cw - 0.01)))


## Capacità di un apparato (Mbps equivalenti, somma dei settori).
## GSM: canali = 8 timeslot per TRX meno il segnalamento, dimensionati con Erlang B al 2% di blocco.
static func radio_capacity(site: Dictionary, r: Dictionary, bw: float) -> float:
	var t := band_tech(r["band"])
	var units := mini(radio_units(r), max_units(r["band"], bw))
	var sec := sector_eff(site)
	if t == "2G":
		var ch := maxi(units * 8 - 1 - int(ceil(units / 4.0)), 1)
		return Defs.erlang_capacity(ch) * Defs.MBPS_PER_ERL * sec
	var used := minf(units * float(Defs.CAPACITY[t]["mhz"]), bw)
	return used * float(Defs.TECHS[t]["eff"]) * sec


static func chunk_key(cx: int, cy: int) -> int:
	return posmod(cx, CPR) + cy * CPR


func field_for(site: Dictionary, band: String) -> Dictionary:
	var key := "%d:%s:%d:%d" % [site["id"], band, int(site["height"]), int(site.get("tx_dbm", 0))]
	if not fields.has(key):
		var f: float = Defs.BANDS[band]["mhz"]
		fields[key] = Propagation.compute_field_geo(geo, site["gx"], site["gy"], site["cid"], site["height"], eirp_for(site), f, site["type"])
	return fields[key]


func radio_active(site: Dictionary, radio: Dictionary) -> bool:
	if site["build_left"] > 0 or radio["build_left"] > 0 or site.get("down", 0) > 0:
		return false
	var h: Dictionary = holdings_fn.call(site["cid"])
	return int(h.get(spectrum_source(radio["band"]), 0)) > 0


# ------------------------------------------------------------------ indice spaziale

func _site_chunk_keys(site: Dictionary) -> Array:
	var R := 0.0
	for r in site["radios"]:
		R = maxf(R, float(Propagation.radius_for(float(Defs.BANDS[r["band"]]["mhz"]), site["type"])))
	if R <= 0.0:
		R = 1.0
	var kx := WorldData.cell_km_x(site["gy"] + 0.5)
	var rx := int(ceil(R / kx))
	var ry := int(ceil(R / WorldData.KM_PER_CELL))
	var out := []
	for cy in range(maxi((int(site["gy"]) - ry) / CH, 0), mini((int(site["gy"]) + ry) / CH, 179) + 1):
		for cx in range(int(floor(float(site["gx"] - rx) / CH)), int(floor(float(site["gx"] + rx) / CH)) + 1):
			out.append(chunk_key(cx, cy))
	return out


## Aggiorna l'indice per un sito e ricalcola i chunk interessati.
func touch_site(site: Dictionary, removed := false) -> void:
	var dirty := {}
	_touch_one(site, removed, dirty)
	_rebuild_chunks(dirty.keys())


## Registra un sito (o nuove radio) che non emettono ancora: nessun ricalcolo del segnale.
func register_site(site: Dictionary) -> void:
	var sid: int = site["id"]
	for k in site_chunks.get(sid, []):
		if chunk_sites.has(k):
			chunk_sites[k].erase(sid)
	var keys := _site_chunk_keys(site)
	site_chunks[sid] = keys
	for k in keys:
		if not chunk_sites.has(k):
			chunk_sites[k] = {}
		chunk_sites[k][sid] = true


## Aggiorna più siti insieme: i chunk condivisi vengono ricalcolati una volta sola.
func touch_sites(list: Array) -> void:
	if list.is_empty():
		return
	var dirty := {}
	for site in list:
		_touch_one(site, false, dirty)
	_rebuild_chunks(dirty.keys())


func _touch_one(site: Dictionary, removed: bool, dirty: Dictionary) -> void:
	var sid: int = site["id"]
	for k in site_chunks.get(sid, []):
		dirty[k] = true
		if chunk_sites.has(k):
			chunk_sites[k].erase(sid)
	site_chunks.erase(sid)
	var prefix := "%d:" % sid
	if removed:
		for fk in fields.keys():
			if String(fk).begins_with(prefix):
				fields.erase(fk)
	else:
		var keys := _site_chunk_keys(site)
		site_chunks[sid] = keys
		for k in keys:
			dirty[k] = true
			if not chunk_sites.has(k):
				chunk_sites[k] = {}
			chunk_sites[k][sid] = true


func rebuild_all() -> void:
	chunk_sites.clear()
	site_chunks.clear()
	for s in sites_ref:
		var keys := _site_chunk_keys(s)
		site_chunks[s["id"]] = keys
		for k in keys:
			if not chunk_sites.has(k):
				chunk_sites[k] = {}
			chunk_sites[k][s["id"]] = true
	var all := chunk_sites.keys()
	for k in chunks.keys():
		if not chunk_sites.has(k):
			all.append(k)
	_rebuild_chunks(all)


## Ricalcola i chunk dove è presente almeno un sito del paese (es. dopo acquisto di spettro).
func rebuild_country(cid: int) -> void:
	var dirty := {}
	for s in sites_ref:
		if s["cid"] == cid:
			for k in site_chunks.get(s["id"], []):
				dirty[k] = true
	_rebuild_chunks(dirty.keys())


func _site_index() -> Dictionary:
	var idx := {}
	for s in sites_ref:
		idx[s["id"]] = s
	return idx


func _new_chunk(key: int) -> Dictionary:
	var cx := key % CPR
	var cy := key / CPR
	var win := geo.window(cx * CH, cy * CH, CH, CH)
	var c := {"key": key, "x0": cx * CH, "y0": cy * CH, "pop": win["pop"], "country": win["country"], "best": {}, "bsite": {}, "stats": {}, "sitew": {}}
	for t in Defs.GEN_ORDER:
		var b := PackedFloat32Array(); b.resize(CH * CH)
		var s := PackedInt32Array(); s.resize(CH * CH)
		c["best"][t] = b
		c["bsite"][t] = s
	return c


func _rebuild_chunks(keys: Array) -> void:
	var idx := _site_index()
	for key in keys:
		var ids: Dictionary = chunk_sites.get(key, {})
		if ids.is_empty():
			chunks.erase(key)
			dirty_tex[key] = true
			continue
		if not chunks.has(key):
			chunks[key] = _new_chunk(key)
		var c: Dictionary = chunks[key]
		var cx0: int = c["x0"]
		var cy0: int = c["y0"]
		for t in Defs.GEN_ORDER:
			var fb: PackedFloat32Array = c["best"][t]
			fb.fill(-999.0)
			c["best"][t] = fb
			var fs: PackedInt32Array = c["bsite"][t]
			fs.fill(-1)
			c["bsite"][t] = fs
		for sid in ids:
			if idx.has(sid):
				_merge_site(c, idx[sid])
		_chunk_stats(c)
		dirty_tex[key] = true
	_aggregate_country_stats()


## Fonde il campo di tutte le radio attive di un sito nel "best server" del chunk (massimo).
func _merge_site(c: Dictionary, site: Dictionary) -> void:
	var sid: int = site["id"]
	var cx0: int = c["x0"]
	var cy0: int = c["y0"]
	for radio in site["radios"]:
		if not radio_active(site, radio):
			continue
		var t := band_tech(radio["band"])
		var fd := field_for(site, radio["band"])
		var b: PackedFloat32Array = c["best"][t]
		var bs: PackedInt32Array = c["bsite"][t]
		var data: PackedFloat32Array = fd["data"]
		var fw: int = fd["w"]
		var fh: int = fd["h"]
		var fx0: int = fd["x0"]
		var fy0: int = fd["y0"]
		# allineamento con wrap orizzontale (antimeridiano)
		var shift := 0
		if fx0 + fw < cx0 - WorldData.GW / 2:
			shift = WorldData.GW
		elif fx0 > cx0 + WorldData.GW / 2:
			shift = -WorldData.GW
		var ox := fx0 + shift - cx0
		var oy := fy0 - cy0
		var xa := maxi(0, ox)
		var xb := mini(CH, ox + fw)
		var ya := maxi(0, oy)
		var yb := mini(CH, oy + fh)
		if xa >= xb or ya >= yb:
			continue
		for yy in range(ya, yb):
			var frow := (yy - oy) * fw - ox
			var crow := yy * CH
			for xx in range(xa, xb):
				var v := data[frow + xx]
				if v > b[crow + xx]:
					b[crow + xx] = v
					bs[crow + xx] = sid
		c["best"][t] = b
		c["bsite"][t] = bs


## Siti che hanno solo GUADAGNATO segnale (entrata in servizio, ripristino, nuova radio):
## fusione incrementale senza ricalcolare gli altri siti del chunk.
func add_sites(list: Array) -> void:
	if list.is_empty():
		return
	var full := {}
	var merge := {}
	for site in list:
		var sid: int = site["id"]
		var keys := _site_chunk_keys(site)
		var old: Array = site_chunks.get(sid, [])
		if keys != old:
			_touch_one(site, false, full)
			continue
		for k in keys:
			if not merge.has(k):
				merge[k] = []
			merge[k].append(site)
	var stats_keys: Array = []
	for k in merge:
		if full.has(k) or not chunks.has(k):
			full[k] = true
			continue
		var c: Dictionary = chunks[k]
		for site in merge[k]:
			_merge_site(c, site)
		stats_keys.append(k)
	for k in stats_keys:
		_chunk_stats(chunks[k])
		dirty_tex[k] = true
	if full.size() > 0:
		_rebuild_chunks(full.keys())
	else:
		_aggregate_country_stats()


## Statistiche del chunk: copertura per paese e "peso di popolazione" servito da ogni sito per gruppo di offerta.
func _chunk_stats(c: Dictionary) -> void:
	var pop: PackedFloat32Array = c["pop"]
	var country: PackedInt32Array = c["country"]
	var st := {}
	var sitew := {}
	var bests := []
	var bsites := []
	var thr := []
	for t in Defs.GEN_ORDER:
		bests.append(c["best"][t])
		bsites.append(c["bsite"][t])
		thr.append(float(Defs.TECHS[t]["min_dbm"]))
	var b0: PackedFloat32Array = bests[0]
	var b1: PackedFloat32Array = bests[1]
	var b2: PackedFloat32Array = bests[2]
	var b3: PackedFloat32Array = bests[3]
	var w := [0.0, 0.0, 0.0, 0.0]
	for i in CH * CH:
		var cid := country[i]
		if cid == 0:
			continue
		if b0[i] < -900.0 and b1[i] < -900.0 and b2[i] < -900.0 and b3[i] < -900.0:
			continue
		var p := pop[i]
		var any := false
		for g in 4:
			var v: float = bests[g][i]
			w[g] = 0.0
			if v >= thr[g]:
				w[g] = 0.35 + 0.65 * clampf((v - thr[g]) / Defs.INDOOR_LOSS, 0.0, 1.0)
				any = true
		if not any:
			continue
		if not st.has(cid):
			st[cid] = {"pop_out": [0.0, 0.0, 0.0, 0.0], "pop_in": [0.0, 0.0, 0.0, 0.0], "upto": [0.0, 0.0, 0.0, 0.0], "wsum": 0.0, "area": [0, 0, 0, 0]}
		var s: Dictionary = st[cid]
		var maxw := 0.0
		for g in 4:
			if w[g] > 0.0:
				s["pop_out"][g] += p
				s["area"][g] += 1
				if w[g] >= 0.999:
					s["pop_in"][g] += p
			maxw = maxf(maxw, w[g])
			s["upto"][g] += p * maxw
		s["wsum"] += p * maxw
		if p <= 0.0:
			continue
		# per ogni gruppo di offerta (gen massima g) serve la tecnologia più evoluta disponibile <= g
		for g in 4:
			var tsel := -1
			for gg in range(g, -1, -1):
				if w[gg] > 0.0:
					tsel = gg
					break
			if tsel < 0:
				continue
			var sid: int = bsites[tsel][i]
			if not sitew.has(sid):
				sitew[sid] = {}
			var sw: Dictionary = sitew[sid]
			var k := g * 4 + tsel
			var pw := p * maxw
			sw[k] = float(sw.get(k, 0.0)) + pw
			if w[tsel] < 0.6:
				sw[k + 100] = float(sw.get(k + 100, 0.0)) + pw
	c["stats"] = st
	c["sitew"] = sitew


func _aggregate_country_stats() -> void:
	country_stats.clear()
	for key in chunks:
		var c: Dictionary = chunks[key]
		for cid in c["stats"]:
			var s: Dictionary = c["stats"][cid]
			if not country_stats.has(cid):
				country_stats[cid] = {"pop_out": [0.0, 0.0, 0.0, 0.0], "pop_in": [0.0, 0.0, 0.0, 0.0], "upto": [0.0, 0.0, 0.0, 0.0], "wsum": 0.0, "area": [0, 0, 0, 0]}
			var a: Dictionary = country_stats[cid]
			for g in 4:
				a["pop_out"][g] += s["pop_out"][g]
				a["pop_in"][g] += s["pop_in"][g]
				a["upto"][g] += s["upto"][g]
				a["area"][g] += s["area"][g]
			a["wsum"] += s["wsum"]
	for cid in _prev_quality:
		if country_stats.has(cid):
			country_stats[cid].merge(_prev_quality[cid], true)


func _country_pop(cid: int) -> float:
	return maxf(float(Game.market_pop(cid)), 1.0)


func country_cov(cid: int, t: String, indoor := false) -> float:
	if not country_stats.has(cid):
		return 0.0
	var g := Defs.gen_index(t)
	return clampf(float(country_stats[cid]["pop_in" if indoor else "pop_out"][g]) / _country_pop(cid), 0.0, 1.0)


func country_area_km2(cid: int, t: String) -> float:
	if not country_stats.has(cid):
		return 0.0
	return float(country_stats[cid]["area"][Defs.gen_index(t)]) * 0.75


func country_cov_upto(cid: int, g: int) -> float:
	if not country_stats.has(cid):
		return 0.0
	return clampf(float(country_stats[cid]["upto"][g]) / _country_pop(cid), 0.0, 1.0)


func country_quality(cid: int) -> float:
	if not country_stats.has(cid):
		return 0.0
	return float(country_stats[cid].get("quality", 0.0))


func country_kpi(cid: int, k: String) -> float:
	if not country_stats.has(cid):
		return 0.0
	return float(country_stats[cid].get(k, 0.0))


# ------------------------------------------------------------------ carico

## Domanda, capacità e utilizzo dei siti di un paese.
## subs_by_gen[g] = abbonati con offerta di generazione massima g; mbps_by_gen[g] = domanda in ora di punta per utente (Mbps).
func compute_loads(cid: int, subs_by_gen: Array, mbps_by_gen: Array) -> void:
	var sites := sites_ref.filter(func(s): return s["cid"] == cid)
	var by_id := {}
	var cap_total := 0.0
	var h: Dictionary = holdings_fn.call(cid)
	for s in sites:
		s["demand"] = {}
		s["capacity"] = {}
		s["util"] = {}
		s["subs"] = 0.0
		s["max_util"] = 0.0
		by_id[s["id"]] = s
		var srcs := {}
		for r in s["radios"]:
			if radio_active(s, r):
				var src := spectrum_source(r["band"])
				srcs[src] = int(srcs.get(src, 0)) + 1
		for r in s["radios"]:
			if not radio_active(s, r):
				continue
			var t := band_tech(r["band"])
			var bw := band_bw(h, r["band"])
			if int(srcs[spectrum_source(r["band"])]) > 1:
				bw /= float(srcs[spectrum_source(r["band"])])  # spettro condiviso tra tecnologie (refarming parziale)
			var cap := radio_capacity(s, r, bw)
			s["capacity"][t] = float(s["capacity"].get(t, 0.0)) + cap
			cap_total += cap
	var wsum := 0.0
	if country_stats.has(cid):
		wsum = country_stats[cid]["wsum"]
	var q := {"quality": 0.0, "tput": 0.0, "drop": 0.0, "congested": 0, "capacity": cap_total, "demand": 0.0}
	if wsum <= 0.0:
		_prev_quality[cid] = q
		if country_stats.has(cid):
			country_stats[cid].merge(q, true)
		return
	var total_dem := 0.0
	var weak_dem := 0.0
	for key in chunks:
		var sitew: Dictionary = chunks[key].get("sitew", {})
		for sid in sitew:
			if not by_id.has(sid):
				continue
			var s: Dictionary = by_id[sid]
			var sw: Dictionary = sitew[sid]
			for k in sw:
				if k >= 100:
					continue
				var g: int = k / 4
				var tsel: int = k % 4
				var subs: float = subs_by_gen[g] * float(sw[k]) / wsum
				var t: String = Defs.GEN_ORDER[tsel]
				# un'offerta 4G servita in 3G/2G non riesce a consumare tutto il traffico
				var dem: float = subs * mbps_by_gen[g] * (1.0 if tsel == g else 0.6)
				s["demand"][t] = float(s["demand"].get(t, 0.0)) + dem
				s["subs"] += subs
				total_dem += dem
				if sw.has(k + 100):
					weak_dem += dem * float(sw[k + 100]) / maxf(float(sw[k]), 1e-9)
	var q_acc := 0.0
	var tp_acc := 0.0
	var ok_acc := 0.0
	var peak := {"2G": 0.2, "3G": 21.0, "4G": 150.0, "5G": 900.0}
	var congested := 0
	for s in sites:
		var bh_cap: float = Defs.BACKHAUL[s["backhaul"]]["cap_mbps"]
		var site_dem := 0.0
		for t in s["demand"]:
			site_dem += s["demand"][t]
		var bh_factor := site_dem / bh_cap if site_dem > bh_cap else 0.0
		var maxu := 0.0
		for t in s["demand"]:
			var cap: float = s["capacity"].get(t, 0.0)
			var dem: float = s["demand"][t]
			var u := 9.99 if cap <= 0.0 else dem / cap
			u = maxf(u, bh_factor)
			s["util"][t] = u
			maxu = maxf(maxu, u)
			var served := minf(1.0, 1.0 / maxf(u, 0.001))
			q_acc += dem * served * (1.0 if u < 0.85 else 0.85)
			ok_acc += dem * served
			var users := maxf(float(s["subs"]) * 0.025, 1.0)
			tp_acc += dem * minf(peak[t], cap / users)
		s["max_util"] = maxu
		if maxu > 0.9:
			congested += 1
	var weak_frac := weak_dem / maxf(total_dem, 1e-9)
	q["quality"] = clampf(q_acc / maxf(total_dem, 1e-9), 0.0, 1.0) * (1.0 - 0.35 * weak_frac)
	q["drop"] = 0.004 + 0.035 * weak_frac + 0.06 * (1.0 - clampf(ok_acc / maxf(total_dem, 1e-9), 0.0, 1.0))
	q["tput"] = tp_acc / maxf(total_dem, 1e-9)
	q["congested"] = congested
	q["demand"] = total_dem
	_prev_quality[cid] = q
	country_stats[cid].merge(q, true)
	if layer == "load":
		for key in chunks:
			dirty_tex[key] = true


# ------------------------------------------------------------------ interrogazioni

func cell_signal(gx: int, gy: int) -> Dictionary:
	gx = WorldData.wrap_gx(gx)
	var key := chunk_key(gx / CH, gy / CH)
	var out := {}
	if not chunks.has(key):
		return out
	var c: Dictionary = chunks[key]
	var i := (gy - int(c["y0"])) * CH + (gx - int(c["x0"]))
	for t in Defs.GEN_ORDER:
		var v: float = (c["best"][t] as PackedFloat32Array)[i]
		if v > -900.0:
			out[t] = {"dbm": v, "site": (c["bsite"][t] as PackedInt32Array)[i]}
	return out


# ------------------------------------------------------------------ texture di copertura

func set_layer(l: String) -> void:
	layer = l
	for k in chunks:
		dirty_tex[k] = true


## Texture aggiornate dei chunk sporchi: {key: {tex, rect}} oppure {key: null} se da rimuovere.
func take_dirty_textures() -> Dictionary:
	var out := {}
	var idx := _site_index() if layer == "load" else {}
	for key in dirty_tex:
		if not chunks.has(key) or layer == "none":
			out[key] = null
			continue
		var c: Dictionary = chunks[key]
		var data := PackedByteArray()
		data.resize(CH * CH * 4)
		var bl := []
		var sl := []
		var th := []
		for t in Defs.GEN_ORDER:
			bl.append(c["best"][t])
			sl.append(c["bsite"][t])
			th.append(float(Defs.TECHS[t]["min_dbm"]))
		var lg := Defs.gen_index(layer)
		for i in CH * CH:
			var col := Color(0, 0, 0, 0)
			if layer == "load":
				for g in range(3, -1, -1):
					if bl[g][i] >= th[g]:
						var s: Dictionary = idx.get(sl[g][i], {})
						var u: float = 0.0 if s.is_empty() else float(s.get("util", {}).get(Defs.GEN_ORDER[g], 0.0))
						col = UI.util_color(u)
						col.a = 0.55
						break
			else:
				var v := -999.0
				if lg < 0:
					for g in 4:
						if bl[g][i] >= th[g]:
							v = maxf(v, bl[g][i])
				elif bl[lg][i] >= th[lg]:
					v = bl[lg][i]
				if v > -900.0:
					col = UI.dbm_color(v)
					col.a = 0.62
			var o := i * 4
			data[o] = col.r8
			data[o + 1] = col.g8
			data[o + 2] = col.b8
			data[o + 3] = col.a8
		var img := Image.create_from_data(CH, CH, false, Image.FORMAT_RGBA8, data)
		out[key] = {"tex": ImageTexture.create_from_image(img), "rect": Rect2(c["x0"], c["y0"], CH, CH)}
	dirty_tex.clear()
	return out
