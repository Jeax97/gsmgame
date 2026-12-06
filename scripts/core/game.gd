extends Node
## Stato di gioco e simulazione (autoload "Game"). Operatore mobile su scala mondiale.

signal day_passed
signal month_passed
signal network_changed
signal state_changed
signal log_added(entry: Dictionary)
signal game_started
signal game_over(reason: String)
signal speed_changed(speed: int)
signal achievement_unlocked(id: String)
signal event_popup(country: String, title: String, text: String, effects: String)

const DAYS_IN_MONTH := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const SPEED_SEC_PER_DAY := [0.0, 0.40, 0.12, 0.035]
const SAVE_DIR := "user://saves"
const LEGACY_SAVE := "user://salvataggio.json"
const SLOTS := ["auto", "1", "2", "3"]
const DIFFICULTY := [
	{"label": "Facile", "cash": 1.35, "board": 0.6, "aggr": 0.6, "desc": "Più capitale, concorrenti meno aggressivi, CdA paziente."},
	{"label": "Normale", "cash": 1.0, "board": 1.0, "aggr": 1.0, "desc": "Esperienza bilanciata."},
	{"label": "Difficile", "cash": 0.75, "board": 1.35, "aggr": 1.45, "desc": "Capitale ridotto, guerra dei prezzi, CdA esigente."},
]
const RECORDS_PATH := "user://albo.json"
const ERA_CASH := {1995: 140e6, 2005: 600e6, 2012: 1000e6, 2020: 1400e6}

var geo: WorldData
var net: Network
var running := false
var rng := RandomNumberGenerator.new()

var company := {"name": "Nuovo Operatore", "short": "NO", "color": Color("#3fd0c9")}
var seed_value := 1
var start_year := 1995
var year := 1995
var month := 1
var day := 1
var speed := 0
var _acc := 0.0

var home_cid := 0
var markets := {}            # cid -> CountryMarket
var cash := 0.0
var debt := 0.0
var interest_rate := 0.065
var assets := 0.0
var distress_months := 0
var month_capex := 0.0
var sites: Array = []
var next_site_id := 1
var _next_offer_id := 1
var history: Array = []
var logs: Array = []
var last_pl := {}
var board := Board.new()
var difficulty := 1
var end_year := 0            # 0 = partita senza fine
var initial_cash := 0.0
var finished := false
var last_report := {}
var dividends_paid := 0.0
var _advice_cd := {}         # chiave consiglio -> mese_index dell'ultimo avviso


# ------------------------------------------------------------------ audio

const SFX := ["click", "ok", "build", "alert", "money", "spectrum", "goal"]
var _sfx := {}
var _sfx_last := {}
var _sfx_players: Array = []
var sfx_enabled := true
var headless_test := false   # test automatici: niente traguardi né albo d'oro


func play_sfx(name: String) -> void:
	if not sfx_enabled or DisplayServer.get_name() == "headless":
		return
	if _sfx.is_empty():
		for n in SFX:
			_sfx[n] = load("res://assets/sfx/%s.wav" % n)
		for i in 6:
			var p := AudioStreamPlayer.new()
			add_child(p)
			_sfx_players.append(p)
	var now := Time.get_ticks_msec()
	if now - int(_sfx_last.get(name, -10000)) < (60 if name == "click" else 450):
		return
	_sfx_last[name] = now
	for p in _sfx_players:
		if not p.playing:
			p.stream = _sfx[name]
			p.play()
			return


func _sfx_for_log(text: String, kind: String) -> void:
	if text.begins_with("Obiettivo raggiunto"):
		play_sfx("goal")
		return
	match kind:
		"ok": play_sfx("ok")
		"build": play_sfx("build")
		"danger": play_sfx("alert")
		"money": play_sfx("money")
		"spectrum": play_sfx("spectrum")


func ensure_geo() -> bool:
	if geo != null:
		return true
	geo = WorldData.new()
	return geo.load_all()


# ------------------------------------------------------------------ nuova partita

func new_game(params: Dictionary) -> void:
	ensure_geo()
	company["name"] = params.get("name", "Nuovo Operatore")
	company["short"] = params.get("short", _initials(company["name"]))
	company["color"] = params.get("color", Color("#3fd0c9"))
	seed_value = int(params.get("seed", randi() % 100000))
	start_year = int(params.get("year", 1995))
	home_cid = int(params.get("cid", geo.country_by_iso["IT"]["id"]))
	rng.seed = seed_value * 7 + 3
	year = start_year
	month = 1
	day = 1
	speed = 0
	markets.clear()
	sites.clear()
	logs.clear()
	history.clear()
	next_site_id = 1
	_next_offer_id = 1
	distress_months = 0
	month_capex = 0.0
	debt = 0.0
	assets = 0.0
	last_pl = {}
	_make_net()
	var mk := ensure_market(home_cid)
	var scale := (0.4 + 0.6 * clampf(mk.price_level, 0.05, 1.6)) * clampf(sqrt(mk.total_pop / 59e6), 0.35, 2.5)
	difficulty = clampi(int(params.get("difficulty", 1)), 0, 2)
	var dur := int(params.get("duration", 25))
	end_year = 0 if dur <= 0 else start_year + dur
	finished = false
	cash = float(ERA_CASH.get(start_year, 300e6)) * scale * float(DIFFICULTY[difficulty]["cash"])
	initial_cash = cash
	dividends_paid = 0.0
	mk.entered = true
	mk.entered_year = year
	mk.awareness = 0.03
	_create_default_offer(mk)
	running = true
	add_log(Defs.t("Fondata %s con sede in %s. Capitale iniziale %s.") % [company["name"], mk.name, Defs.fmt_money(cash)], "info")
	add_log("Primo passo: acquista spettro (scheda Spettro), poi costruisci siti nelle città principali.", "hint")
	board = Board.new()
	_advice_cd = {}
	board.new_year_goals()
	_record_history()
	game_started.emit()
	state_changed.emit()
	network_changed.emit()


func _make_net() -> void:
	net = Network.new(geo)
	net.sites_ref = sites
	net.holdings_fn = func(cid: int) -> Dictionary:
		return markets[cid].holdings["player"] if markets.has(cid) else {}


func _initials(n: String) -> String:
	var s := ""
	for p in n.strip_edges().split(" ", false):
		s += p.substr(0, 1).to_upper()
		if s.length() >= 2:
			break
	return s if s != "" else "OP"


func new_offer_id() -> int:
	_next_offer_id += 1
	return _next_offer_id - 1


## Crea (se serve) il modello di mercato di un paese, anche solo per consultarlo.
func ensure_market(cid: int) -> CountryMarket:
	if markets.has(cid):
		return markets[cid]
	var mk := CountryMarket.new()
	mk.setup(geo.country_by_id[cid], year, seed_value)
	markets[cid] = mk
	return mk


func market(cid: int) -> CountryMarket:
	return markets.get(cid, null)


func market_pop(cid: int) -> float:
	if markets.has(cid):
		return markets[cid].total_pop
	return float(geo.country_by_id[cid].get("pop_ghsl", 1.0))


func entered_markets() -> Array:
	var out := []
	for cid in markets:
		if markets[cid].entered:
			out.append(markets[cid])
	return out


func enter_country(cid: int) -> bool:
	var mk := ensure_market(cid)
	if mk.entered:
		return true
	var fee := mk.entry_fee()
	if not spend(fee, Defs.t("Licenza di operatore in %s") % mk.name):
		return false
	mk.entered = true
	mk.entered_year = year
	mk.awareness = 0.01
	_create_default_offer(mk)
	add_log(Defs.t("Ottenuta la licenza di operatore mobile in %s (%s).") % [mk.name, Defs.fmt_money(fee)], "spectrum")
	state_changed.emit()
	return true


func _create_default_offer(mk: CountryMarket) -> void:
	var t := "2G"
	for k in Defs.GEN_ORDER:
		if mk.tech_allowed(k, year):
			t = k
	var need := mk.data_demand_gb(year_f())
	var base := (12.0 + 18.0 * exp(-0.11 * (year_f() - 1995.0 - mk.tech_delay * 0.5))) * mk.price_level
	create_offer(mk, {"name": Defs.t("Prima"), "price": maxf(snappedf(base * 0.95, 0.5) - 0.01, 0.99), "minutes": snappedf(Defs.voice_demand_min(year_f()), 10.0),
		"sms": 100, "gb": snappedf(need * 1.3, 0.5) if need > 0.5 else 0.0, "tech": t, "contract": "prepaid"})


# ------------------------------------------------------------------ spettro

func buy_spectrum(cid: int, band: String, n: int) -> bool:
	var mk := ensure_market(cid)
	if not mk.entered:
		add_log(Defs.t("Serve prima la licenza di operatore in %s.") % mk.name, "warn")
		return false
	if not mk.bands_released.has(band) or mk.blocks_free(band) < n:
		return false
	var cost := mk.band_price(band, year_f()) * n
	if not spend(cost, Defs.t("Spettro %s in %s") % [Defs.t(Defs.BANDS[band]["label"]), mk.name]):
		return false
	mk.holdings["player"][band] = int(mk.holdings["player"].get(band, 0)) + n
	add_log(Defs.t("%s: acquisiti %d blocchi %s (%.0f MHz) per %s.") % [mk.name, n, Defs.t(Defs.BANDS[band]["label"]), n * float(Defs.BANDS[band]["block_mhz"]), Defs.fmt_money(cost)], "spectrum")
	net.rebuild_country(cid)
	network_changed.emit()
	state_changed.emit()
	return true


# ------------------------------------------------------------------ offerte

func create_offer(mk: CountryMarket, spec: Dictionary) -> Dictionary:
	var o := {"id": new_offer_id(), "op": "player", "name": spec.get("name", "Offerta"), "price": float(spec.get("price", 20.0)),
		"minutes": float(spec.get("minutes", 200.0)), "sms": int(spec.get("sms", 100)), "gb": float(spec.get("gb", 1.0)),
		"tech": spec.get("tech", "2G"), "contract": spec.get("contract", "prepaid"), "active": true, "subs": {},
		"launched": year, "segment_hint": ""}
	mk.offers.append(o)
	state_changed.emit()
	return o


func update_offer(o: Dictionary, spec: Dictionary) -> void:
	var old_price: float = o["price"]
	for k in spec:
		o[k] = spec[k]
	if float(o["price"]) > old_price * 1.02 and Market.offer_subs(o) > 0.0:
		o["price_shock"] = clampf((float(o["price"]) / old_price - 1.0) * 0.25, 0.0, 0.12)
		add_log(Defs.t("Rimodulazione tariffaria '%s': i clienti possono recedere senza penali.") % o["name"], "warn")
	state_changed.emit()


# ------------------------------------------------------------------ query

func year_f() -> float:
	return year + (month - 1) / 12.0 + (day - 1) / 365.0


func month_index() -> int:
	return year * 12 + month - 1


func date_string() -> String:
	return "%02d %s %d" % [day, Defs.t(Defs.MONTHS_IT[month - 1]), year]


func player_subs() -> float:
	var t := 0.0
	for mk in entered_markets():
		t += mk.op_subs("player")
	return t


func site_by_id(id: int) -> Dictionary:
	for s in sites:
		if s["id"] == id:
			return s
	return {}


func site_at(gx: int, gy: int) -> Dictionary:
	for s in sites:
		if s["gx"] == gx and s["gy"] == gy:
			return s
	return {}


func sites_in(cid: int) -> Array:
	return sites.filter(func(s): return s["cid"] == cid)


# ------------------------------------------------------------------ rete

## "" se si può costruire, altrimenti il motivo.
func can_build(type: String, gx: int, gy: int) -> String:
	var cid := geo.country_at(gx, gy)
	if cid == 0:
		return "Impossibile costruire in mare o fuori dai confini nazionali"
	var mk := market(cid)
	if mk == null or not mk.entered:
		return Defs.t("Nessuna licenza di operatore in %s") % geo.country_name(cid)
	if not site_at(gx, gy).is_empty():
		return "Cella già occupata da un sito"
	var cl := geo.clutter(gx, gy)
	var need: String = Defs.SITE_TYPES[type]["needs"]
	if need == "urban" and cl < Defs.Clutter.SUBURBAN:
		return "Serve un'area edificata"
	if need == "dense" and cl < Defs.Clutter.URBAN:
		return "Le small cell richiedono area urbana"
	return ""


func site_cost(cid: int, type: String, radios: Array, backhaul: String) -> float:
	var mk := ensure_market(cid)
	var c: float = (float(Defs.SITE_TYPES[type]["build_cost"]) + float(Defs.BACKHAUL[backhaul]["cost"])) * mk.cost_level
	for b in radios:
		c += float(Defs.TECHS[Network.band_tech(b)]["radio_cost"])
	return c


func permit_days(type: String, gx: int, gy: int) -> int:
	var base: int = Defs.SITE_TYPES[type]["days"]
	var cl := geo.clutter(gx, gy)
	var f := 1.0
	var cid := geo.country_at(gx, gy)
	if markets.has(cid):
		f *= markets[cid].mod("permits")
	if cl == Defs.Clutter.DENSE:
		f *= 1.5
	elif cl == Defs.Clutter.URBAN:
		f *= 1.25
	return int(base * f * rng.randf_range(0.85, 1.2))


func nearest_city(gx: int, gy: int, cc := "") -> Dictionary:
	var best := {}
	var bd := 1e12
	for c in geo.cities_near(gx, gy):
		if cc != "" and c["cc"] != cc:
			continue
		var dx := absf(c["gx"] - gx)
		var dy := absf(c["gy"] - gy)
		if dx > 400 or dy > 400:
			continue
		var d := dx * dx + dy * dy
		if d < bd:
			bd = d
			best = c
	return best


func build_site(type: String, gx: int, gy: int, radios: Array, backhaul: String) -> Dictionary:
	var why := can_build(type, gx, gy)
	if why != "":
		add_log(why, "warn")
		return {}
	var cid := geo.country_at(gx, gy)
	var st: Dictionary = Defs.SITE_TYPES[type]
	radios = radios.slice(0, st["max_radios"])
	var cost := site_cost(cid, type, radios, backhaul)
	var city := nearest_city(gx, gy, geo.country_by_id[cid]["iso2"])
	var nm := String(city.get("n", "XX")).to_upper().replace(" ", "").replace("'", "")
	var code := "%s%03d" % [nm.substr(0, 3), next_site_id]
	if not spend(cost, Defs.t("Costruzione sito %s") % code):
		return {}
	assets += cost
	var days := permit_days(type, gx, gy)
	var s := {"id": next_site_id, "name": code, "type": type, "gx": gx, "gy": gy, "cid": cid, "height": float(st["height"]),
		"tx_dbm": float(st["tx_dbm"]), "backhaul": backhaul, "build_left": days, "build_total": days, "radios": [],
		"demand": {}, "capacity": {}, "util": {}, "subs": 0.0, "max_util": 0.0, "down": 0, "city": city.get("n", "")}
	for b in radios:
		s["radios"].append({"band": b, "build_left": 0})
	next_site_id += 1
	sites.append(s)
	net.register_site(s)  # in costruzione: non emette ancora
	add_log(Defs.t("Avviato iter autorizzativo sito %s (%s, %s): attivazione stimata in %d giorni.") % [code, Defs.t(st["label"]), s["city"], days], "build")
	state_changed.emit()
	network_changed.emit()
	return s


func add_radio(site: Dictionary, band: String) -> bool:
	var st: Dictionary = Defs.SITE_TYPES[site["type"]]
	if site["radios"].size() >= int(st["max_radios"]):
		add_log(Defs.t("Sito %s: numero massimo di apparati raggiunto.") % site["name"], "warn")
		return false
	for r in site["radios"]:
		if r["band"] == band:
			return false
	var cost: float = Defs.TECHS[Network.band_tech(band)]["radio_cost"]
	if not spend(cost, Defs.t("Apparato %s su %s") % [band, site["name"]]):
		return false
	assets += cost
	site["radios"].append({"band": band, "build_left": 14 if site["build_left"] <= 0 else 0})
	net.register_site(site)  # la nuova radio entra in servizio dopo l'installazione
	add_log(Defs.t("Ordinato apparato %s per il sito %s (installazione 14 giorni).") % [Defs.t(Defs.BANDS[band]["label"]), site["name"]], "build")
	state_changed.emit()
	return true


func remove_radio(site: Dictionary, band: String) -> void:
	for r in site["radios"]:
		if r["band"] == band:
			site["radios"].erase(r)
			break
	net.touch_site(site)
	network_changed.emit()
	state_changed.emit()


func upgrade_backhaul(site: Dictionary, quiet := false) -> bool:
	if site["backhaul"] == "fiber":
		return false
	var cost: float = float(Defs.BACKHAUL["fiber"]["cost"]) * ensure_market(site["cid"]).cost_level
	if not spend(cost, Defs.t("Fibra per %s") % site["name"]):
		return false
	assets += cost
	site["backhaul"] = "fiber"
	if not quiet:
		add_log(Defs.t("Sito %s collegato in fibra ottica.") % site["name"], "build")
	state_changed.emit()
	return true


## Costo di un'unità di capacità (TRX/portante) per una banda in un paese.
func unit_cost(cid: int, band: String) -> float:
	return float(Defs.CAPACITY[Network.band_tech(band)]["cost"]) * ensure_market(cid).cost_level


## Limite di unità per settore per un apparato, dato lo spettro posseduto.
func unit_limit(site: Dictionary, band: String) -> int:
	var h: Dictionary = markets[site["cid"]].holdings["player"] if markets.has(site["cid"]) else {}
	return Network.max_units(band, Network.band_bw(h, band))


## Aggiunge n TRX/portanti a un apparato. Ritorna il numero effettivamente aggiunto.
func add_units(site: Dictionary, band: String, n := 1, quiet := false) -> int:
	for r in site["radios"]:
		if r["band"] != band:
			continue
		var cur := Network.radio_units(r)
		var lim := unit_limit(site, band)
		n = mini(n, lim - cur)
		if n <= 0:
			if not quiet:
				add_log(Defs.t("Sito %s: %s al massimo consentito dallo spettro (%d per settore).") % [site["name"], Defs.CAPACITY[Network.band_tech(band)]["units"], lim], "warn")
			return 0
		var cost := unit_cost(site["cid"], band) * n * Network.site_sectors(site) / 3.0
		if not spend(cost, Defs.t("Capacità %s su %s") % [band, site["name"]]):
			return 0
		assets += cost
		r["units"] = cur + n
		if not quiet:
			var t := Network.band_tech(band)
			add_log(Defs.t("Sito %s: %s portato a %d %s per settore.") % [site["name"], Defs.t(Defs.BANDS[band]["label"]), cur + n, Defs.t(Defs.CAPACITY[t]["units"])], "build")
			state_changed.emit()
		return n
	return 0


func can_split(site: Dictionary) -> bool:
	return site["type"] != "small" and Network.site_sectors(site) < int(Defs.SECTOR_SPLIT["to"])


## Sectorizzazione: da 3 a 6 settori (più capacità, stessa copertura).
func split_sectors(site: Dictionary) -> bool:
	if not can_split(site):
		return false
	var cost := split_cost(site)
	if not spend(cost, Defs.t("Sectorizzazione %s") % site["name"]):
		return false
	assets += cost
	site["sectors"] = int(Defs.SECTOR_SPLIT["to"])
	add_log(Defs.t("Sito %s: antenne sostituite, ora %d settori (+85%% capacità circa).") % [site["name"], site["sectors"]], "build")
	state_changed.emit()
	return true


## Siti saturi (oltre il 95%) che si possono ancora sectorizzare, i più carichi prima.
func split_candidates(cid: int) -> Array:
	var out: Array = sites.filter(func(s): return s["cid"] == cid and s["build_left"] <= 0 and float(s.get("max_util", 0.0)) >= 0.95 and can_split(s))
	out.sort_custom(func(a, b): return float(a.get("max_util", 0.0)) > float(b.get("max_util", 0.0)))
	return out


func split_cost(site: Dictionary) -> float:
	var cost := float(Defs.SECTOR_SPLIT["cost"]) * ensure_market(site["cid"]).cost_level
	for r in site["radios"]:
		cost += unit_cost(site["cid"], r["band"]) * Network.radio_units(r)
	return cost


func split_saturated(cid: int, n: int) -> int:
	var k := 0
	for s in split_candidates(cid).slice(0, n):
		if not split_sectors(s):
			break
		k += 1
	if k > 0:
		_compute_loads(ensure_market(cid))
	return k


## Stima delle unità necessarie a portare un apparato sotto la soglia di carico.
func units_needed(site: Dictionary, r: Dictionary, target := 0.75) -> int:
	var t := Network.band_tech(r["band"])
	var dem: float = site["demand"].get(t, 0.0)
	if dem <= 0.0:
		return Network.radio_units(r)
	var h: Dictionary = markets[site["cid"]].holdings["player"]
	var bw := Network.band_bw(h, r["band"])
	var lim := Network.max_units(r["band"], bw)
	# la domanda della tecnologia si ripartisce sugli apparati della stessa tecnologia
	var cap_t: float = site["capacity"].get(t, 0.0)
	var own := Network.radio_capacity(site, r, bw)
	var others := cap_t - own
	var probe := r.duplicate()
	for u in range(Network.radio_units(r), lim + 1):
		probe["units"] = u
		if (others + Network.radio_capacity(site, probe, bw)) * target >= dem:
			return u
	return lim


## Piano di potenziamento della capacità per i siti carichi di un paese: [{site, band, add}], costo.
func capacity_plan(cid: int, threshold := 0.85) -> Dictionary:
	var plan: Array = []
	var cost := 0.0
	for s in sites:
		if s["cid"] != cid or s["build_left"] > 0 or float(s.get("max_util", 0.0)) < threshold:
			continue
		if s["backhaul"] != "fiber":
			var sd := 0.0
			for t in s["demand"]:
				sd += float(s["demand"][t])
			if sd >= float(Defs.BACKHAUL[s["backhaul"]]["cap_mbps"]) * 0.8:
				plan.append({"site": s, "fiber": true, "add": 0})
				cost += float(Defs.BACKHAUL["fiber"]["cost"]) * ensure_market(cid).cost_level
		for r in s["radios"]:
			if not net.radio_active(s, r):
				continue
			var t := Network.band_tech(r["band"])
			if float(s["util"].get(t, 0.0)) < threshold:
				continue
			var need := units_needed(s, r) - Network.radio_units(r)
			if need > 0:
				plan.append({"site": s, "band": r["band"], "add": need})
				cost += unit_cost(cid, r["band"]) * need * Network.site_sectors(s) / 3.0
	return {"items": plan, "cost": cost}


## Esegue il piano di capacità (fino a esaurimento fondi).
func apply_capacity_plan(cid: int) -> int:
	var p := capacity_plan(cid)
	var n := 0
	var units := 0
	var fib := 0
	for it in p["items"]:
		if it.get("fiber", false):
			if it["site"]["backhaul"] != "fiber" and upgrade_backhaul(it["site"], true):
				fib += 1
			continue
		var a := add_units(it["site"], it["band"], it["add"], true)
		if a > 0:
			n += 1
			units += a
	if n > 0:
		add_log(Defs.t("Potenziamento capacità: %d unità radio aggiunte su %d apparati.") % [units, n], "build")
	if fib > 0:
		add_log(Defs.t("Potenziamento capacità: %d siti collegati in fibra ottica.") % fib, "build")
	if n > 0 or fib > 0:
		_compute_loads(ensure_market(cid))
		state_changed.emit()
	return n


# ------------------------------------------------------------------ pianificazione automatica

## Bande utilizzabili oggi in un paese (spettro posseduto e banda autorizzata).
func usable_bands(cid: int) -> Array:
	var out: Array = []
	if not markets.has(cid):
		return out
	var mk: CountryMarket = markets[cid]
	for b in Defs.BANDS:
		var t: String = Defs.BANDS[b]["tech"]
		if int(mk.holdings["player"].get(Network.spectrum_source(b), 0)) <= 0:
			continue
		if year < mk.band_year(b) or not mk.tech_allowed(t, year):
			continue
		out.append(b)
	return out


## Per la copertura: la banda più bassa per ogni tecnologia.
func coverage_radios(cid: int) -> Array:
	var best := {}
	for b in usable_bands(cid):
		var t: String = Defs.BANDS[b]["tech"]
		if not best.has(t) or float(Defs.BANDS[b]["mhz"]) < float(Defs.BANDS[best[t]]["mhz"]):
			best[t] = b
	return best.values()


## Zone popolate di un paese sulla griglia GHSL (blocchi di ~5,5 km), le più popolose prima.
## La popolazione non cambia durante la partita: il risultato è in cache.
var _grid_cand := {}

func grid_candidates(cid: int) -> Array:
	if _grid_cand.has(cid):
		return _grid_cand[cid]
	var out: Array = []
	var r := geo.country_rect(cid)
	if r.size.x <= 0.0:
		_grid_cand[cid] = out
		return out
	var area := r.size.x * r.size.y
	var step := maxi(6, int(ceil(sqrt(area / 60000.0))))
	var y := int(r.position.y) + step / 2
	while y < int(r.end.y):
		var x := int(r.position.x) + step / 2
		while x < int(r.end.x):
			# campiona il centro e due punti interni al blocco, per prendere il centro abitato
			var best := 0.0
			var bx := x
			var by := y
			for o: Vector2i in [Vector2i(0, 0), Vector2i(-step / 4, -step / 4), Vector2i(step / 4, step / 4), Vector2i(step / 4, -step / 4), Vector2i(-step / 4, step / 4)]:
				var p := geo.pop(x + o.x, y + o.y)
				if p > best:
					best = p
					bx = x + o.x
					by = y + o.y
			if best >= 30.0 and geo.country_at(bx, by) == cid:
				out.append({"gx": bx, "gy": by, "pop": best})
			x += step
		y += step
	out.sort_custom(func(a, b): return float(a["pop"]) > float(b["pop"]))
	if out.size() > 4000:
		out = out.slice(0, 4000)
	_grid_cand[cid] = out
	return out


func _indoor_covered(gx: int, gy: int) -> bool:
	var sig := net.cell_signal(gx, gy)
	for t in sig:
		if float(sig[t]["dbm"]) >= float(Defs.TECHS[t]["min_dbm"]) + Defs.INDOOR_LOSS:
			return true
	return false


## Piano di copertura: prima le città più popolose, poi le zone popolate della griglia,
## escludendo quelle con copertura indoor o con un nostro sito vicino.
func coverage_plan(cid: int, n: int) -> Dictionary:
	var radios := coverage_radios(cid)
	var out: Array = []
	if radios.is_empty() or not markets.has(cid):
		return {"items": out, "cost": 0.0, "radios": radios}
	var near := {}
	for s in sites:
		if s["cid"] == cid:
			near[Vector2i(int(s["gx"]) / 4, int(s["gy"]) / 4)] = true
	var cost := 0.0
	var unit := site_cost(cid, "macro", radios, "mw")
	var cands: Array = []
	for c in geo.cities_in_country(cid):
		cands.append({"gx": int(c["gx"]), "gy": int(c["gy"]), "city": c["n"], "pop": float(c["p"])})
	cands.append_array(grid_candidates(cid))
	var checks := 0
	for c in cands:
		if out.size() >= n or checks > 3000:
			break
		var gx := int(c["gx"])
		var gy := int(c["gy"])
		var k := Vector2i(gx / 4, gy / 4)
		var busy := false
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if near.has(k + Vector2i(dx, dy)):
					busy = true
		if busy:
			continue
		checks += 1
		if _indoor_covered(gx, gy) or can_build("macro", gx, gy) != "":
			continue
		near[k] = true
		var city: String = c.get("city", "")
		if city == "":
			city = String(nearest_city(gx, gy).get("n", "—"))
		out.append({"gx": gx, "gy": gy, "city": city, "pop": float(c["pop"])})
		cost += unit
	return {"items": out, "cost": cost, "radios": radios}


func apply_coverage_plan(cid: int, n: int) -> int:
	var p := coverage_plan(cid, n)
	var built := 0
	for it in p["items"]:
		if build_site("macro", it["gx"], it["gy"], p["radios"], "mw").is_empty():
			break
		built += 1
	if built > 0:
		add_log(Defs.t("Piano di copertura: avviati %d nuovi siti nelle zone scoperte.") % built, "build")
	return built


## Rollout di una banda sui siti più carichi che non la hanno ancora.
func rollout_plan(cid: int, band: String, n: int) -> Dictionary:
	var cand: Array = []
	for s in sites:
		if s["cid"] != cid or s["type"] == "small":
			continue
		if s["radios"].size() >= int(Defs.SITE_TYPES[s["type"]]["max_radios"]):
			continue
		if s["radios"].any(func(r): return r["band"] == band):
			continue
		cand.append(s)
	cand.sort_custom(func(a, b): return float(a.get("subs", 0.0)) > float(b.get("subs", 0.0)))
	cand = cand.slice(0, n)
	return {"items": cand, "cost": cand.size() * float(Defs.TECHS[Network.band_tech(band)]["radio_cost"])}


func apply_rollout(cid: int, band: String, n: int) -> int:
	var p := rollout_plan(cid, band, n)
	var k := 0
	for s in p["items"]:
		if not add_radio(s, band):
			break
		k += 1
	if k > 0:
		add_log(Defs.t("Rollout %s: apparati ordinati su %d siti.") % [Defs.t(Defs.BANDS[band]["label"]), k], "build")
	return k


## Densificazione: nuovi siti accanto a quelli saturi che non hanno più margini
## (unità radio al massimo consentito dallo spettro e già sectorizzati).
func densify_plan(cid: int, n: int) -> Dictionary:
	var radios := coverage_radios(cid)
	var out: Array = []
	if radios.is_empty() or not markets.has(cid):
		return {"items": out, "cost": 0.0, "radios": radios}
	var cand: Array = []
	for s in sites:
		if s["cid"] != cid or s["build_left"] > 0 or float(s.get("max_util", 0.0)) < 0.95:
			continue
		if can_split(s):
			continue
		var maxed := true
		for r in s["radios"]:
			if float(s["util"].get(Network.band_tech(r["band"]), 0.0)) >= 0.95 and Network.radio_units(r) < unit_limit(s, r["band"]):
				maxed = false
		if maxed:
			cand.append(s)
	cand.sort_custom(func(a, b): return float(a.get("max_util", 0.0)) > float(b.get("max_util", 0.0)))
	var taken := {}
	var cost := 0.0
	for s in cand:
		if out.size() >= n:
			break
		var sx := int(s["gx"])
		var sy := int(s["gy"])
		# la cella più popolosa a 1-2 km dal sito saturo
		var best := {}
		var bp := -1.0
		for o: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var gx := sx + o.x
			var gy := sy + o.y
			if taken.has(Vector2i(gx, gy)) or geo.country_at(gx, gy) != cid:
				continue
			var type := "macro"
			var cl := geo.clutter(gx, gy)
			if cl >= Defs.Clutter.URBAN:
				type = "rooftop" if cl < Defs.Clutter.DENSE else "small"
			elif cl >= Defs.Clutter.SUBURBAN:
				type = "rooftop"
			if can_build(type, gx, gy) != "":
				continue
			var p := geo.pop(gx, gy)
			if p > bp:
				bp = p
				best = {"gx": gx, "gy": gy, "type": type, "near": s["name"], "pop": p}
		if best.is_empty():
			continue
		taken[Vector2i(best["gx"], best["gy"])] = true
		out.append(best)
		cost += site_cost(cid, best["type"], radios.slice(0, Defs.SITE_TYPES[best["type"]]["max_radios"]), "mw")
	return {"items": out, "cost": cost, "radios": radios}


func apply_densify(cid: int, n: int) -> int:
	var p := densify_plan(cid, n)
	var built := 0
	for it in p["items"]:
		if build_site(it["type"], it["gx"], it["gy"], p["radios"], "mw").is_empty():
			break
		built += 1
	if built > 0:
		add_log(Defs.t("Densificazione: avviati %d nuovi siti accanto alle celle sature.") % built, "build")
	return built


func set_site_power(site: Dictionary, dbm: float) -> void:
	site["tx_dbm"] = dbm
	net.touch_site(site)
	network_changed.emit()
	state_changed.emit()


func demolish_site(site: Dictionary) -> void:
	sites.erase(site)
	net.touch_site(site, true)
	assets *= 0.99
	add_log(Defs.t("Sito %s dismesso.") % site["name"], "warn")
	network_changed.emit()
	state_changed.emit()


# ------------------------------------------------------------------ economia

func spend(amount: float, what: String, allow_credit := true) -> bool:
	if cash >= amount:
		cash -= amount
		month_capex += amount
		return true
	if allow_credit:
		var need := amount - cash
		if debt + need <= credit_limit():
			debt += need
			cash = 0.0
			month_capex += amount
			add_log(Defs.t("Utilizzata linea di credito per %s: %s.") % [what, Defs.fmt_money(need)], "money")
			return true
	add_log(Defs.t("Fondi insufficienti per: %s (%s).") % [what, Defs.fmt_money(amount)], "warn")
	return false


func credit_limit() -> float:
	var ebitda: float = last_pl.get("ebitda", 0.0)
	var base := float(ERA_CASH.get(start_year, 300e6)) * 0.6
	return base + maxf(0.0, ebitda) * 12.0 * 2.5 + assets * 0.3


func borrow(amount: float) -> bool:
	if debt + amount > credit_limit():
		return false
	debt += amount
	cash += amount
	add_log(Defs.t("Finanziamento bancario ottenuto: %s.") % Defs.fmt_money(amount), "money")
	state_changed.emit()
	return true


func repay(amount: float) -> bool:
	amount = minf(amount, debt)
	if amount <= 0.0 or cash < amount:
		return false
	debt -= amount
	cash -= amount
	add_log(Defs.t("Rimborsati %s di debito.") % Defs.fmt_money(amount), "money")
	state_changed.emit()
	return true


# ------------------------------------------------------------------ tempo

func set_speed(s: int) -> void:
	speed = clampi(s, 0, 3)
	speed_changed.emit(speed)


func _process(delta: float) -> void:
	if not running or speed == 0:
		return
	_acc += delta
	var spd: float = SPEED_SEC_PER_DAY[speed]
	var steps := 0
	while _acc >= spd and steps < 4:
		_acc -= spd
		advance_day()
		steps += 1
	if steps >= 4:
		_acc = 0.0


func advance_day() -> void:
	if not running:
		return
	Defs.sim_year = year_f()
	var touched: Array = []
	for s in sites:
		var changed := false
		if s["build_left"] > 0:
			s["build_left"] -= 1
			if s["build_left"] == 0:
				changed = true
				add_log(Defs.t("Sito %s on air (%s).") % [s["name"], s["city"]], "ok")
		if s.get("down", 0) > 0:
			s["down"] -= 1
			if s["down"] == 0:
				changed = true
				add_log(Defs.t("Sito %s ripristinato.") % s["name"], "ok")
		for r in s["radios"]:
			if r["build_left"] > 0:
				r["build_left"] -= 1
				if r["build_left"] == 0 and s["build_left"] <= 0:
					changed = true
					add_log(Defs.t("Apparato %s attivo su %s.") % [Defs.BANDS[r["band"]]["label"], s["name"]], "ok")
		if changed:
			touched.append(s)
	if touched.size() > 0:
		net.add_sites(touched)
		network_changed.emit()
	day += 1
	if day > DAYS_IN_MONTH[month - 1]:
		day = 1
		month += 1
		if month > 12:
			month = 1
			year += 1
			_new_year()
		_month_tick()
	day_passed.emit()


func _new_year() -> void:
	for mk in markets.values():
		for b in Defs.BANDS:
			var bd: Dictionary = Defs.BANDS[b]
			if mk.band_year(b) != year:
				continue
			if bd.has("refarm"):
				if mk.entered:
					add_log(Defs.t("%s: autorizzato il refarming, %s utilizzabile su spettro %s.") % [mk.name, Defs.t(bd["label"]), bd["refarm"]], "spectrum")
				continue
			if not mk.bands_released.has(b):
				mk.bands_released[b] = true
				mk.auctions[b] = month_index() + 4
				if mk.entered:
					add_log(Defs.t("%s — ASTA: messi a gara %d blocchi in banda %s. Chiusura tra 4 mesi.") % [mk.name, bd["blocks"], Defs.t(bd["label"])], "spectrum")
		for t in Defs.TECHS:
			if int(round(mk.tech_year(t))) == year and mk.entered:
				add_log(Defs.t("%s: tecnologia %s (%s) autorizzata.") % [mk.name, Defs.TECHS[t]["name"], Defs.TECHS[t]["long"]], "tech")
		mk.refresh_competitor_offers(year_f())


func _month_tick() -> void:
	var tot := {}
	for mk in markets.values():
		for b in mk.auctions.keys():
			if month_index() >= int(mk.auctions[b]):
				mk.allocate_competitors(b, false, year)
				mk.auctions.erase(b)
				if mk.entered:
					add_log(Defs.t("%s: asta %s chiusa. Blocchi residui: %d.") % [mk.name, Defs.t(Defs.BANDS[b]["label"]), mk.blocks_free(b)], "spectrum")
		IndustryEvents.check(mk, rng)
		mk.prune_mods()
		if not mk.entered:
			continue
		_compute_loads(mk)
		Mvno.monthly(mk, rng)
		var mres := Market.step_month(mk)
		var pl := _finance_country(mk, mres)
		for k in pl:
			tot[k] = float(tot.get(k, 0.0)) + float(pl[k])
		mk.competitors_ai(rng, diff("aggr"))
		if month % 6 == 1:
			mk.refresh_competitor_offers(year_f())
		mk.history.append({"y": year, "m": month, "subs": mk.op_subs("player"), "share": mk.market_share("player"),
			"revenue": pl["revenue"], "ebitda": pl["ebitda"], "cov": net.country_cov_upto(mk.cid, 3), "quality": net.country_quality(mk.cid),
			"shares": _comp_shares(mk)})
	_company_finance(tot)
	_random_events()
	_advisor()
	if not headless_test:
		Achievements.check_monthly()
	var verdict := board.monthly()
	if verdict != "" and running:
		finish_game(verdict, false)
	elif month == 1 and end_year > 0 and year >= end_year and running:
		finish_game(Defs.t("Hai completato il mandato: %d anni alla guida di %s.") % [year - start_year, company["name"]], true)
	elif month == 1:
		board.new_year_goals()
	_record_history()
	month_capex = 0.0
	var asv := int(Settings.get_value("autosave"))
	if asv > 0 and running and not headless_test and month_index() % asv == 0:
		save_game("auto")
	month_passed.emit()
	state_changed.emit()
	network_changed.emit()


func home_mod_rate() -> float:
	return markets[home_cid].mod("rate") if markets.has(home_cid) else 0.0


func diff(k: String) -> float:
	return float(DIFFICULTY[difficulty][k])


## Valore d'impresa: multiplo dell'EBITDA annuo più cassa netta (mai negativo sul multiplo).
func company_value() -> float:
	var eb := 0.0
	var n := 0
	for i in range(history.size() - 1, maxi(history.size() - 13, -1), -1):
		eb += float(history[i].get("ebitda", 0.0))
		n += 1
	var annual := 0.0 if n == 0 else eb / n * 12.0
	var mult := 7.0 + 3.0 * clampf(player_subs() / maxf(market_pop(home_cid), 1.0) * 4.0, 0.0, 1.0)
	return maxf(annual, 0.0) * mult + cash - debt + assets * 0.25


## Voto dal rendimento annuo composto per l'azionista (valore finale + dividendi).
static func grade_for(cagr: float) -> Array:
	if cagr >= 0.30:
		return ["S", "Leggenda delle telecomunicazioni"]
	if cagr >= 0.22:
		return ["A", "Eccellente"]
	if cagr >= 0.15:
		return ["B", "Ottimo"]
	if cagr >= 0.08:
		return ["C", "Buono"]
	if cagr >= 0.02:
		return ["D", "Sufficiente"]
	return ["E", "Insufficiente"]


## Distribuisce un dividendo agli azionisti: aumenta la fiducia del CdA.
func pay_dividend(amount: float) -> bool:
	if amount <= 0.0 or amount > cash or debt > 0.0:
		return false
	cash -= amount
	dividends_paid += amount
	var val := maxf(company_value(), 1.0)
	var gain := clampf(amount / val * 120.0, 0.0, 12.0)
	board.confidence = clampf(board.confidence + gain, 0.0, 100.0)
	add_log(Defs.t("Distribuito un dividendo di %s agli azionisti. Fiducia del CdA +%d.") % [Defs.fmt_money(amount), int(gain)], "money")
	state_changed.emit()
	return true


## Riepilogo finale della partita.
func final_report(reason: String, success: bool) -> Dictionary:
	var val := company_value()
	var mult := (val + dividends_paid) / maxf(initial_cash, 1.0)
	if not success:
		mult *= 0.5
	var yrs := maxf(year_f() - float(start_year), 1.0)
	var cagr := pow(maxf(mult, 0.0001), 1.0 / yrs) - 1.0
	var g := grade_for(cagr)
	var mk := market(home_cid)
	return {"reason": reason, "success": success, "value": val, "multiple": mult, "cagr": cagr, "dividends": dividends_paid, "grade": g[0], "grade_label": g[1],
		"company": company["name"], "country": mk.name if mk else "", "start_year": start_year, "end": "%s %d" % [Defs.t(Defs.MONTHS_IT[month - 1]), year],
		"subs": player_subs(), "share": mk.market_share("player") if mk else 0.0, "markets": entered_markets().size(),
		"sites": sites.size(), "cov": net.country_cov_upto(home_cid, 3), "quality": net.country_quality(home_cid),
		"board": board.confidence, "difficulty": Defs.t(DIFFICULTY[difficulty]["label"]), "cash": cash, "debt": debt,
		"goals_met": board.past.filter(func(x): return x["met"]).size(), "goals_total": board.past.size()}


func finish_game(reason: String, success: bool) -> void:
	if finished:
		return
	finished = true
	running = false
	set_speed(0)
	var rep := final_report(reason, success)
	last_report = rep
	if not headless_test:
		_store_record(rep)
		Achievements.check_final(rep)
	game_over.emit(reason)


func _store_record(rep: Dictionary) -> void:
	var recs := records()
	var r := rep.duplicate()
	r.erase("reason")
	recs.append(r)
	recs.sort_custom(func(a, b): return float(a.get("cagr", 0.0)) > float(b.get("cagr", 0.0)))
	recs = recs.slice(0, 15)
	var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(recs))


func records() -> Array:
	if not FileAccess.file_exists(RECORDS_PATH):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(RECORDS_PATH))
	return d if typeof(d) == TYPE_ARRAY else []


func _comp_shares(mk: CountryMarket) -> Dictionary:
	var d := {}
	for c in mk.competitors:
		d[c["id"]] = mk.market_share(c["id"])
	return d


func _compute_loads(mk: CountryMarket) -> void:
	Defs.sim_year = year_f()
	var sg := [0.0, 0.0, 0.0, 0.0]
	var gb_acc := [0.0, 0.0, 0.0, 0.0]
	var need := mk.data_demand_gb(year_f())
	for o in mk.player_offers():
		var g := Market.offer_gen(o)
		var n := Market.offer_subs(o)
		sg[g] += n
		var gb: float = o["gb"] if o["gb"] >= 0.0 else need * 2.5
		gb_acc[g] += n * minf(minf(gb, need * 1.3), Market.TECH_GB_CAP[o["tech"]])
	# clienti degli operatori virtuali ospitati: generazione massima delle nostre offerte
	var mv := Mvno.subs(mk)
	if mv > 0.0:
		var gmax := 0
		for o in mk.player_offers():
			gmax = maxi(gmax, Market.offer_gen(o))
		sg[gmax] += mv
		gb_acc[gmax] += mv * minf(need * 0.8, Market.TECH_GB_CAP[Defs.GEN_ORDER[gmax]])
	var mbps := [0.0, 0.0, 0.0, 0.0]
	for g in 4:
		var avg_gb: float = 0.0 if sg[g] <= 0.0 else gb_acc[g] / sg[g]
		# voce: 25 mErl in ora di punta * 12,2 kbps (x2 overhead); dati: ~9% del traffico giornaliero nell'ora di punta
		mbps[g] = 0.025 * 0.0122 * 2.0 + avg_gb * 8000.0 / 30.0 * 0.09 / 3600.0
	net.compute_loads(mk.cid, sg, mbps)


func _finance_country(mk: CountryMarket, mres: Dictionary) -> Dictionary:
	var subs := mk.op_subs("player")
	var rev := 0.0
	var pre := 0.0
	var post := 0.0
	for o in mk.player_offers():
		rev += Market.offer_subs(o) * float(o["price"])
		var ga: float = mres["gross_adds"].get(o["id"], 0.0)
		if o["contract"] == "prepaid":
			pre += ga
		else:
			post += ga
	var pl_ := mk.price_level
	var cl := mk.cost_level
	var pw := mk.mod("power")
	# interconnessione: tariffa di terminazione per minuto, in calo con la regolazione.
	# Il traffico verso/da altre reti cresce quanto più piccola è la tua quota.
	var yf := year_f()
	var term := maxf(0.20 * exp(-(yf - mk.tech_year("2G") - 3.0) * 0.14), 0.007) * pl_ / 0.84
	term = minf(term, 0.22 * pl_ / 0.84)
	var vmin := Defs.voice_demand_min(yf)
	var offnet := 1.0 - mk.market_share("player") * 0.8
	var ic_in := subs * vmin * 0.75 * offnet * term
	var site_opex := 0.0
	var n_sites := 0
	for s in sites:
		if s["cid"] != mk.cid:
			continue
		n_sites += 1
		var st: Dictionary = Defs.SITE_TYPES[s["type"]]
		if s["build_left"] > 0:
			site_opex += float(st["rent"]) * 0.5 * cl
			continue
		site_opex += (float(st["rent"]) + float(st["power"]) * pw * (0.6 + 0.4 * clampf(float(s.get("max_util", 0.0)), 0.0, 1.0))) * cl
		site_opex += float(Defs.BACKHAUL[s["backhaul"]]["opex"]) * cl
		for r in s["radios"]:
			var t := Network.band_tech(r["band"])
			var extra := maxi(Network.radio_units(r) - int(Defs.CAPACITY[t]["base"]), 0)
			site_opex += (float(Defs.TECHS[t]["radio_opex"]) + extra * float(Defs.CAPACITY[t]["opex"])) * cl * Network.site_sectors(s) / 3.0
	var spectrum_fee := 0.0
	for b in mk.holdings["player"]:
		spectrum_fee += float(mk.holdings["player"][b]) * mk.band_price(b, float(mk.band_year(b))) * 0.004 / 12.0
	var ic_out := subs * vmin * 0.70 * offnet * term
	var care := subs * 1.9 * cl
	var cac := (pre * 38.0 + post * 165.0) * pl_
	var staff := (90000.0 + n_sites * 450.0 + subs * 1.5) * cl
	var it_cost := (40000.0 + subs * 0.7) * cl
	var dealer := 0.0
	for o in mk.player_offers():
		dealer += Market.offer_subs(o) * float(o["price"]) * (0.075 if o["contract"] == "prepaid" else 0.025)
	var reg_fee := rev * 0.025
	var mkt := mk.marketing_budget
	var opex := site_opex + spectrum_fee + ic_out + care + cac + staff + mkt + it_cost + dealer + reg_fee
	var wholesale := Mvno.revenue(mk)
	var revenue := rev + ic_in + wholesale
	var mkt_scale := maxf(1e6 * pl_ * clampf(mk.total_pop / 30e6, 0.15, 5.0), 1.0)
	mk.awareness = clampf(mk.awareness + (mkt / mkt_scale) * 0.035 * (1.0 - mk.awareness) - 0.004 * mk.awareness + net.country_cov_upto(mk.cid, 3) * 0.002, 0.0, 0.97)
	mk.last_pl = {"revenue": revenue, "rev_services": rev, "ic_in": ic_in, "wholesale": wholesale, "site_opex": site_opex, "spectrum_fee": spectrum_fee,
		"ic_out": ic_out, "care": care, "cac": cac, "staff": staff, "it": it_cost, "dealer": dealer, "reg_fee": reg_fee, "term_rate": term, "marketing": mkt, "opex": opex, "ebitda": revenue - opex,
		"gross_adds": pre + post, "subs": subs, "arpu": 0.0 if subs <= 0.0 else rev / subs}
	return mk.last_pl


func _company_finance(tot: Dictionary) -> void:
	var hq := 150000.0 + 60000.0 * maxf(entered_markets().size() - 1, 0)
	var revenue: float = tot.get("revenue", 0.0)
	var opex: float = float(tot.get("opex", 0.0)) + hq
	var ebitda := revenue - opex
	var dep := assets * 0.0085
	assets -= dep
	var interest := debt * (interest_rate + home_mod_rate() / 100.0) / 12.0
	var ebt := ebitda - dep - interest
	var tax := maxf(0.0, ebt) * 0.24
	var net_income := ebt - tax
	cash += ebitda - interest - tax
	if cash < 0.0:
		var need := -cash
		if debt + need <= credit_limit():
			debt += need
			cash = 0.0
			add_log(Defs.t("Cassa negativa coperta con la linea di credito (%s).") % Defs.fmt_money(need), "money")
			distress_months = 0
		else:
			distress_months += 1
			add_log(Defs.t("ATTENZIONE: insolvenza! Mesi di tolleranza rimasti: %d.") % (4 - distress_months), "danger")
			if distress_months >= 4:
				finish_game("Fallimento: la società non è più in grado di onorare i debiti.", false)
	else:
		distress_months = 0
	last_pl = tot.duplicate()
	last_pl.merge({"revenue": revenue, "opex": opex, "hq": hq, "ebitda": ebitda, "dep": dep, "interest": interest, "tax": tax,
		"net_income": net_income, "capex": month_capex}, true)


func _random_events() -> void:
	var built := []
	for s in sites:
		if s["build_left"] <= 0 and s.get("down", 0) == 0:
			built.append(s)
	if built.size() > 0 and rng.randf() < clampf(0.05 + built.size() * 0.004, 0.0, 0.6):
		var s: Dictionary = built[rng.randi() % built.size()]
		var kinds := [["Fulmine su %s: apparati danneggiati, fuori servizio %d giorni.", 6], ["Furto di cavi in rame al sito %s: fuori servizio %d giorni.", 4],
			["Guasto all'alimentazione del sito %s: fuori servizio %d giorni.", 2], ["Vandalismo al sito %s: fuori servizio %d giorni.", 3]]
		var k: Array = kinds[rng.randi() % kinds.size()]
		var d: int = int(k[1]) + rng.randi() % 5
		s["down"] = d
		cash -= (8000.0 + rng.randf() * 12000.0) * ensure_market(s["cid"]).cost_level
		add_log(k[0] % [s["name"], d], "danger")
		net.touch_site(s)


# ------------------------------------------------------------------ consulente

func _advise(key: String, every_months: int, text: String, kind := "hint") -> void:
	var mi := month_index()
	if mi - int(_advice_cd.get(key, -999)) < every_months:
		return
	_advice_cd[key] = mi
	add_log(text, kind)


func _advisor() -> void:
	for mk in entered_markets():
		# rete satura
		var hot: Array = []
		for s in sites:
			if s["cid"] == mk.cid and float(s.get("max_util", 0.0)) > 1.0 and s["build_left"] <= 0:
				hot.append(s)
		if hot.size() > 0:
			hot.sort_custom(func(a, b): return float(a["max_util"]) > float(b["max_util"]))
			var ex := ", ".join(hot.slice(0, 3).map(func(x): return "%s %s (%s)" % [x["name"], x["city"], Defs.fmt_pct(x["max_util"], 0)]))
			_advise("hot%d" % mk.cid, 4, Defs.t("%s: %d siti saturi all'ora di punta, es. %s. Le chiamate cadono e i clienti se ne vanno: aggiungi TRX/portanti (Rete → Potenzia capacità), poi usa sectorizzazione e densificazione nella pianificazione automatica, oppure compra altro spettro.") % [mk.name, hot.size(), ex], "warn")
		# proposte MVNO in scadenza
		for d in Mvno.deals(mk, "offer"):
			if int(d["expires"]) - month_index() <= 1:
				_advise("mv%s" % d["id"], 6, Defs.t("%s: la proposta di %s scade il mese prossimo. Accettala o rifiutala nella scheda Mercato.") % [mk.name, d["name"]], "hint")
		# competitività delle offerte
		var yf := year_f()
		for seg in Defs.SEGMENTS:
			var best_p := -1e9
			var best_r := -1e9
			var rival := {}
			for o in mk.offers:
				if not o["active"] or not mk.op_active(o["op"]):
					continue
				var u := Market.utility(mk, o, seg, yf)
				if o["op"] == "player":
					best_p = maxf(best_p, u)
				elif u > best_r:
					best_r = u
					rival = o
			if best_p > -1e8 and best_r - best_p > 1.6 and not rival.is_empty():
				_advise("off%d%s" % [mk.cid, seg], 9, Defs.t("%s: per il segmento %s le tue offerte sono poco attraenti. La migliore rivale è \"%s\" di %s a %s/mese.") % [mk.name, Defs.t(Defs.SEGMENTS[seg]["label"]), rival["name"], mk.op_name(rival["op"]), Defs.fmt_money(rival["price"], 2)])
	# autonomia di cassa
	var eb: float = last_pl.get("ebitda", 0.0)
	if eb < 0.0:
		var runway := (cash + maxf(credit_limit() - debt, 0.0)) / -eb
		if runway < 6.0:
			_advise("cash", 3, Defs.t("Liquidità in esaurimento: con le perdite attuali restano circa %d mesi di autonomia (credito incluso).") % int(runway), "danger")


func _record_history() -> void:
	history.append({"y": year, "m": month, "cash": cash, "debt": debt, "subs": player_subs(),
		"revenue": last_pl.get("revenue", 0.0), "ebitda": last_pl.get("ebitda", 0.0), "net": last_pl.get("net_income", 0.0),
		"capex": last_pl.get("capex", 0.0)})


func add_log(text: String, kind := "info") -> void:
	var e := {"date": date_string(), "text": text, "kind": kind}
	logs.push_front(e)
	if logs.size() > 400:
		logs.pop_back()
	log_added.emit(e)
	_sfx_for_log(text, kind)


# ------------------------------------------------------------------ salvataggio

func _slot_path(slot: String) -> String:
	return "%s/slot_%s.json" % [SAVE_DIR, slot]


func save_game(slot := "1") -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var mks := {}
	for cid in markets:
		mks[str(cid)] = markets[cid].to_dict()
	var meta := {"company": company["name"], "country": geo.country_name(home_cid), "date": date_string(), "cash": cash,
		"subs": player_subs(), "saved": Time.get_datetime_string_from_system(false, true), "color": (company["color"] as Color).to_html()}
	var data := {"version": 2, "meta": meta, "company": {"name": company["name"], "short": company["short"], "color": (company["color"] as Color).to_html()},
		"seed": seed_value, "start_year": start_year, "year": year, "month": month, "day": day, "cash": cash, "debt": debt,
		"assets": assets, "home_cid": home_cid, "sites": sites, "next_site_id": next_site_id, "next_offer_id": _next_offer_id,
		"markets": mks, "history": history, "logs": logs.slice(0, 100), "last_pl": last_pl, "board": board.to_dict(),
		"difficulty": difficulty, "end_year": end_year, "initial_cash": initial_cash, "dividends_paid": dividends_paid}
	var f := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "", false))
	if slot != "auto":
		add_log(Defs.t("Partita salvata nello slot %s.") % slot, "info")
	return true


func _migrate_legacy() -> void:
	if FileAccess.file_exists(LEGACY_SAVE) and not FileAccess.file_exists(_slot_path("1")):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)
		DirAccess.rename_absolute(LEGACY_SAVE, _slot_path("1"))


## Metadati degli slot di salvataggio: slot -> meta (vuoto se libero).
func list_saves() -> Dictionary:
	_migrate_legacy()
	var out := {}
	for sl in SLOTS:
		var p := _slot_path(sl)
		if not FileAccess.file_exists(p):
			out[sl] = {}
			continue
		var f := FileAccess.open(p, FileAccess.READ)
		# i metadati sono all'inizio del file: basta una lettura parziale
		var head := f.get_buffer(mini(f.get_length(), 4096)).get_string_from_utf8()
		var i0 := head.find("\"meta\":")
		var meta := {}
		if i0 >= 0:
			var j := head.find("}", i0)
			var parsed = JSON.parse_string(head.substr(i0 + 7, j - i0 - 6))
			if typeof(parsed) == TYPE_DICTIONARY:
				meta = parsed
		if meta.is_empty():
			meta = {"company": "Partita salvata", "date": ""}
		out[sl] = meta
	return out


func has_save() -> bool:
	for sl in list_saves().values():
		if not sl.is_empty():
			return true
	return false


func load_game(slot := "1") -> bool:
	_migrate_legacy()
	if not FileAccess.file_exists(_slot_path(slot)):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(_slot_path(slot)))
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != 2:
		return false
	ensure_geo()
	company = {"name": data["company"]["name"], "short": data["company"]["short"], "color": Color(data["company"]["color"])}
	seed_value = int(data["seed"])
	start_year = int(data["start_year"]); year = int(data["year"]); month = int(data["month"]); day = int(data["day"])
	cash = data["cash"]; debt = data["debt"]; assets = data["assets"]
	home_cid = int(data["home_cid"])
	sites.clear()
	for s in data["sites"]:
		for k in ["id", "gx", "gy", "cid", "build_left", "build_total", "down"]:
			s[k] = int(s.get(k, 0))
		if s.has("sectors"):
			s["sectors"] = int(s["sectors"])
		for r in s["radios"]:
			r["build_left"] = int(r["build_left"])
			if r.has("units"):
				r["units"] = int(r["units"])
		sites.append(s)
	next_site_id = int(data["next_site_id"])
	markets.clear()
	for k in data["markets"]:
		var cid := int(k)
		var mk := CountryMarket.new()
		mk.from_dict(geo.country_by_id[cid], data["markets"][k], seed_value)
		markets[cid] = mk
	_next_offer_id = int(data["next_offer_id"])
	history = data["history"]
	logs = data["logs"]
	last_pl = data["last_pl"]
	board = Board.new()
	board.from_dict(data.get("board", {}))
	difficulty = int(data.get("difficulty", 1))
	end_year = int(data.get("end_year", 0))
	initial_cash = float(data.get("initial_cash", 140e6))
	dividends_paid = float(data.get("dividends_paid", 0.0))
	finished = false
	_advice_cd = {}
	rng.seed = seed_value * 7 + month_index()
	speed = 0
	_make_net()
	net.rebuild_all()
	for mk in entered_markets():
		_compute_loads(mk)
	running = true
	add_log("Partita caricata.", "info")
	game_started.emit()
	state_changed.emit()
	network_changed.emit()
	return true
