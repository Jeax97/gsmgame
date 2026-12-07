class_name CountryMarket
extends RefCounted
## Mercato mobile di un singolo paese: economia, concorrenti locali, spettro, offerte.

# radici inventate, per non riprodurre marchi reali
const OP_ROOTS := ["Aster", "Brevia", "Calyx", "Doriana", "Elara", "Fulvia", "Gemmar", "Isolde", "Junora", "Korvi", "Lyrae", "Mirta",
	"Nerea", "Opalis", "Quarzia", "Rubra", "Selenis", "Tessar", "Ulmia", "Vestara", "Zefira", "Ondina", "Pervinca", "Sorbia", "Talisa", "Caldera"]
const OP_SUFFIX := [" Mobile", " Telecom", " Wireless", " Comunicazioni", " Mobile", " Telecom"]

var cid := 0
var name := ""
var iso2 := ""
var total_pop := 0.0
var gdppc := 10000.0
var price_level := 0.5       # 1.0 ≈ livello prezzi europeo occidentale
var tech_delay := 0.0        # anni di ritardo nell'introduzione delle tecnologie
var max_pen := 1.3
var cost_level := 0.7

var competitors: Array = []
var holdings := {}           # op -> {band: blocks}
var bands_released := {}
var auctions := {}           # band -> month_index chiusura
var offers: Array = []
var awareness := 0.02
var marketing_budget := 150000.0
var entered := false
var entered_year := 0
var last_pl := {}
var history: Array = []
var rng := RandomNumberGenerator.new()
var mods: Array = []          # effetti degli eventi: {k, v, until, id}
var events_done := {}
var mvnos: Array = []        # operatori virtuali ospitati (vedi Mvno)


## Moltiplicatore attivo per una chiave (per "rate" ritorna i punti aggiuntivi).
func mod(k: String) -> float:
	var mi: int = Game.month_index()
	var r := 0.0 if k == "rate" else 1.0
	for m in mods:
		if m["k"] != k or (int(m["until"]) >= 0 and mi >= int(m["until"])):
			continue
		if k == "rate":
			r += float(m["v"])
		else:
			r *= float(m["v"])
	return r


func prune_mods() -> void:
	var mi: int = Game.month_index()
	mods = mods.filter(func(m): return int(m["until"]) < 0 or mi < int(m["until"]))


func setup(country: Dictionary, year: int, p_seed: int) -> void:
	cid = int(country["id"])
	name = country["name"]
	iso2 = country["iso2"]
	total_pop = maxf(float(country.get("pop_ghsl", 0.0)), float(country.get("pop_est", 0.0)) * 0.5)
	var gdp := float(country.get("gdp_md", 0.0)) * 1e6
	var pe := maxf(float(country.get("pop_est", 1.0)), 1.0)
	gdppc = clampf(gdp / pe, 300.0, 150000.0)
	price_level = pow(clampf(gdppc / 42000.0, 0.03, 2.0), 0.72)
	cost_level = 0.35 + 0.65 * clampf(price_level, 0.05, 1.5)
	var inc := String(country.get("income", "3"))
	var g := int(inc.substr(0, 1)) if inc.length() > 0 else 3
	tech_delay = [0.0, 0.0, 0.5, 2.5, 4.5, 6.5][clampi(g, 0, 5)]
	max_pen = [1.35, 1.35, 1.3, 1.2, 1.05, 0.85][clampi(g, 0, 5)]
	rng.seed = p_seed + cid * 7919
	marketing_budget = 120000.0 * price_level * clampf(total_pop / 20e6, 0.2, 4.0)
	_make_competitors()
	holdings = {"player": {}}
	for c in competitors:
		holdings[c["id"]] = {}
	for b in Defs.BANDS:
		var bd: Dictionary = Defs.BANDS[b]
		if bd.has("refarm"):
			continue
		if band_year(b) <= year:
			bands_released[b] = true
			allocate_competitors(b, band_year(b) < year, year)
	_make_competitor_offers(year)
	_seed_subscribers(year)


func _make_competitors() -> void:
	competitors.clear()
	var used := {}
	var palette := [Color("#e5484d"), Color("#f0b429"), Color("#46a758"), Color("#4fa3e0")]
	var n := 3 if total_pop > 4e6 else 2
	var roles := [
		{"delay": 0.0, "price_factor": 1.12, "quality": 0.88, "awareness": 0.92, "maxcov": 0.99, "founded_off": -30},
		{"delay": 1.5, "price_factor": 0.95, "quality": 0.85, "awareness": 0.55, "maxcov": 0.97, "founded_off": 2},
		{"delay": 3.0, "price_factor": 0.86, "quality": 0.80, "awareness": 0.25, "maxcov": 0.95, "founded_off": 7},
	]
	for i in n:
		var nm := ""
		for attempt in 20:
			nm = OP_ROOTS[rng.randi() % OP_ROOTS.size()]
			if not used.has(nm):
				break
		used[nm] = true
		nm += Defs.t(OP_SUFFIX[rng.randi() % OP_SUFFIX.size()])
		if i == 0:
			nm = nm.split(" ")[0] + " " + name.split(" ")[0]
		var r: Dictionary = roles[i]
		var c := {"id": "c%d" % i, "name": nm, "color": palette[i], "delay": r["delay"] + tech_delay,
			"price_factor": r["price_factor"], "quality": r["quality"] - 0.04 * tech_delay / 6.5,
			"awareness": r["awareness"], "maxcov": r["maxcov"] - 0.08 * tech_delay / 6.5,
			"founded": 1992 + int(tech_delay) + int(r["founded_off"]) if r["founded_off"] > 0 else 1960}
		competitors.append(c)


func band_year(b: String) -> int:
	return int(Defs.BANDS[b]["year"]) + int(round(tech_delay))


func tech_year(t: String) -> float:
	return float(Defs.TECHS[t]["year"]) + tech_delay


func tech_allowed(t: String, year: int) -> bool:
	return year >= int(round(tech_year(t)))


func band_blocks(b: String) -> int:
	return int(Defs.BANDS[b]["blocks"])


func blocks_free(b: String) -> int:
	var used := 0
	for op in holdings:
		used += int(holdings[op].get(b, 0))
	return band_blocks(b) - used


func allocate_competitors(band: String, full: bool, year: int) -> void:
	var total := band_blocks(band)
	var shares := [0.34, 0.27, 0.21] if full else [0.30, 0.22, 0.18]
	for i in competitors.size():
		var c: Dictionary = competitors[i]
		if int(c["founded"]) > year + 2:
			continue
		var n := mini(maxi(1, int(round(total * shares[i]))), blocks_free(band))
		holdings[c["id"]][band] = int(holdings[c["id"]].get(band, 0)) + n


## Prezzo di un blocco di spettro: scala con popolazione e livello dei prezzi del paese.
func band_price(band: String, year_f: float) -> float:
	var bd: Dictionary = Defs.BANDS[band]
	var p: float = float(bd["price"]) * (total_pop / 59e6) * (price_level / 0.82)
	p = maxf(p, 150000.0)
	var years_after := maxf(0.0, year_f - float(band_year(band)))
	var scarcity := 1.0 + 0.6 * (1.0 - float(blocks_free(band)) / maxf(float(band_blocks(band)), 1.0))
	return p * scarcity * (1.0 + 0.05 * years_after)


## Costo della licenza di operatore (ingresso nel mercato).
func entry_fee() -> float:
	return maxf(250000.0, 2.5e6 * (total_pop / 59e6) * price_level)


func sim_penetration(year_f: float) -> float:
	return max_pen / (1.0 + exp(-0.48 * (year_f - (2000.5 + tech_delay))))


func data_demand_gb(year_f: float) -> float:
	return Defs.data_demand_gb(year_f - tech_delay * 0.7) * clampf(0.4 + price_level, 0.4, 1.3) * mod("data")


func comp_coverage(c: Dictionary, t: String, year_f: float) -> float:
	var y0: float = float(Defs.TECHS[t]["year"]) + float(c["delay"])
	if t == "2G":
		y0 = maxf(y0, float(c["founded"]))
	if year_f < y0:
		return 0.0
	var mc: float = float(c["maxcov"]) * (0.92 if t == "5G" else 1.0)
	return mc / (1.0 + exp(-1.25 * (year_f - (y0 + 1.6))))


func competitor(id: String) -> Dictionary:
	for c in competitors:
		if c["id"] == id:
			return c
	return {}


func op_name(op: String) -> String:
	if op == "player":
		return Game.company["name"]
	return competitor(op).get("name", op)


func op_color(op: String) -> Color:
	if op == "player":
		return Game.company["color"]
	return competitor(op).get("color", Color.GRAY)


# ------------------------------------------------------------------ offerte

const SEG_NAMES := {"giovani": ["Smart", "Young", "Go"], "famiglie": ["Casa", "Insieme", "Easy"], "business": ["Pro", "Business", "Corporate"]}


func comp_offer_template(c: Dictionary, seg: String, yf: float) -> Dictionary:
	var gen := 0
	for t in Defs.GEN_ORDER:
		if yf >= float(Defs.TECHS[t]["year"]) + float(c["delay"]) * 0.5 + tech_delay * 0.5 + 0.5:
			gen = Defs.gen_index(t)
	var base_price := (14.0 + 34.0 * exp(-0.11 * (yf - 1995.0 - tech_delay * 0.5))) * price_level
	var mult := {"giovani": 0.75, "famiglie": 1.0, "business": 1.7}
	var need: float = data_demand_gb(yf) * Market.SEG_DATA_MULT[seg]
	var vneed := Defs.voice_demand_min(yf)
	var gb := 0.0 if need < 0.001 else snappedf(need * (1.6 if seg == "giovani" else 1.2), 0.5 if need > 1.0 else 0.05)
	var mins := snappedf(vneed * (1.3 if seg != "giovani" else 1.0), 10.0)
	if yf > 2014.0 + tech_delay:
		mins = -1.0
	var price := maxf(snappedf(base_price * mult[seg] * float(c["price_factor"]), 0.5) - 0.01, 0.99)
	return {"price": price, "gb": gb, "minutes": mins, "sms": 100 if yf < 2012.0 else -1, "tech": Defs.GEN_ORDER[gen],
		"contract": "postpaid" if seg == "business" else ("prepaid" if seg == "giovani" else ("postpaid" if c["id"] == "c0" else "prepaid"))}


func _make_competitor_offers(year: int) -> void:
	for c in competitors:
		var k := 0
		for seg in Defs.SEGMENTS:
			var o := {"id": Game.new_offer_id(), "op": c["id"], "name": "%s %s" % [String(c["name"]).split(" ")[0], SEG_NAMES[seg][k % 3]],
				"segment_hint": seg, "active": true, "subs": {}, "launched": year}
			o.merge(comp_offer_template(c, seg, float(year)), true)
			offers.append(o)
			k += 1


func refresh_competitor_offers(yf: float) -> void:
	var notes := {}
	for o in offers:
		if o["op"] == "player":
			continue
		var old_p: float = o["price"]
		var old_t: String = o.get("tech", "2G")
		o.merge(comp_offer_template(competitor(o["op"]), o["segment_hint"], yf), true)
		if not entered or not op_active(o["op"]):
			continue
		var cname: String = competitor(o["op"])["name"]
		if String(o["tech"]) != old_t and Defs.gen_index(o["tech"]) > Defs.gen_index(old_t):
			notes[cname + "t"] = Defs.t("%s lancia le prime offerte %s: \"%s\" a %s/mese.") % [cname, Defs.TECHS[o["tech"]]["name"], o["name"], Defs.fmt_money(o["price"], 2)]
		elif float(o["price"]) < old_p * 0.93:
			notes[cname + "p"] = Defs.t("%s taglia i prezzi: \"%s\" passa da %s a %s/mese.") % [cname, o["name"], Defs.fmt_money(old_p, 2), Defs.fmt_money(o["price"], 2)]
		elif float(o["price"]) > old_p * 1.07:
			notes[cname + "r"] = Defs.t("%s rincara: \"%s\" ora costa %s/mese.") % [cname, o["name"], Defs.fmt_money(o["price"], 2)]
	for k in notes:
		Game.add_log("%s: %s" % [name, notes[k]], "comp")


func _seed_subscribers(year: int) -> void:
	var yf := float(year)
	var pen := sim_penetration(yf)
	var weights := {}
	var tot := 0.0
	for c in competitors:
		var w := comp_coverage(c, "2G", yf) * float(c["awareness"])
		weights[c["id"]] = w
		tot += w
	if tot <= 0.0:
		return
	for seg in Defs.SEGMENTS:
		var M: float = total_pop * pen * float(Defs.SEGMENTS[seg]["share"])
		for o in offers:
			var sh: float = float(weights.get(o["op"], 0.0)) / tot
			o["subs"][seg] = M * sh * (0.85 if o["segment_hint"] == seg else 0.075)


# ------------------------------------------------------------------ interfaccia per Market

func year_f() -> float:
	return Game.year_f()


func op_active(op: String) -> bool:
	if op == "player":
		return entered
	var c := competitor(op)
	return year_f() >= float(c["founded"]) and comp_coverage(c, "2G", year_f()) > 0.02


func op_coverage(op: String, gen_upto: int) -> float:
	if op == "player":
		return Game.net.country_cov_upto(cid, gen_upto)
	var c := competitor(op)
	var best := 0.0
	for g in gen_upto + 1:
		best = maxf(best, comp_coverage(c, Defs.GEN_ORDER[g], year_f()))
	return best


func op_quality(op: String) -> float:
	if op == "player":
		return Game.net.country_quality(cid)
	return competitor(op)["quality"]


func op_awareness(op: String) -> float:
	if op == "player":
		return awareness
	return competitor(op)["awareness"]


func op_subs(op: String) -> float:
	var t := 0.0
	for o in offers:
		if o["op"] == op:
			t += Market.offer_subs(o)
	return t


func total_subs() -> float:
	var t := 0.0
	for o in offers:
		t += Market.offer_subs(o)
	return t


func market_share(op: String) -> float:
	var t := total_subs()
	return 0.0 if t <= 0.0 else op_subs(op) / t


func player_offers() -> Array:
	return offers.filter(func(o): return o["op"] == "player")


func competitors_ai(rng_g: RandomNumberGenerator, aggr := 1.0) -> void:
	var tot := total_subs()
	const ROLE_W := [1.45, 1.0, 0.7]
	var wsum := 0.0
	for i in competitors.size():
		if op_active(competitors[i]["id"]):
			wsum += ROLE_W[mini(i, 2)]
	var rest := 1.0 - (0.0 if tot <= 0.0 else op_subs("player") / tot)
	for i in competitors.size():
		var c: Dictionary = competitors[i]
		var share := 0.0 if tot <= 0.0 else op_subs(c["id"]) / tot
		var prev: float = c.get("last_share", share)
		# quota "giusta" secondo il ruolo: l'incumbent difende un premio, gli altri inseguono
		var target: float = rest * ROLE_W[mini(i, 2)] / maxf(wsum, 0.01)
		if share < target * 0.92 and share <= prev + 0.0002:
			c["price_factor"] = maxf(0.75, c["price_factor"] * (1.0 - 0.005 * aggr))
		elif share > target * 1.08:
			c["price_factor"] = minf(1.25, c["price_factor"] * 1.001)
		c["last_share"] = share
		c["quality"] = clampf(c["quality"] + rng_g.randf_range(-0.004, 0.0045 * aggr), 0.65, 0.96)
		# gli sfidanti investono in marketing finché non raggiungono la notorietà dell'incumbent
		var push := 0.011 if c["id"] != "c0" and year_f() >= float(c["founded"]) else 0.002
		c["awareness"] = clampf(c["awareness"] + push * (1.0 - c["awareness"]), 0.0, 0.95)


func to_dict() -> Dictionary:
	var comps := []
	for c in competitors:
		var cc: Dictionary = c.duplicate()
		cc["color"] = (c["color"] as Color).to_html()
		comps.append(cc)
	return {"cid": cid, "competitors": comps, "holdings": holdings, "bands_released": bands_released, "auctions": auctions,
		"offers": offers, "awareness": awareness, "marketing_budget": marketing_budget, "entered": entered,
		"entered_year": entered_year, "last_pl": last_pl, "history": history, "mods": mods, "events_done": events_done, "mvnos": mvnos}


func from_dict(country: Dictionary, d: Dictionary, p_seed: int) -> void:
	# ricalcola i parametri economici, poi sovrascrive lo stato
	var y := int(Game.year)
	setup(country, y, p_seed)
	competitors = []
	for c in d["competitors"]:
		c["color"] = Color(c["color"])
		c["founded"] = int(c["founded"])
		competitors.append(c)
	holdings = {}
	for op in d["holdings"]:
		holdings[op] = {}
		for b in d["holdings"][op]:
			holdings[op][b] = int(d["holdings"][op][b])
	bands_released = d["bands_released"]
	auctions = d["auctions"]
	offers = d["offers"]
	for o in offers:
		o["id"] = int(o["id"])
	awareness = d["awareness"]
	mods = d.get("mods", [])
	for m in mods:
		m["until"] = int(m["until"])
	events_done = d.get("events_done", {})
	mvnos = d.get("mvnos", [])
	for m in mvnos:
		for k in ["months", "expires"]:
			m[k] = int(m.get(k, 0))
	marketing_budget = d["marketing_budget"]
	entered = d["entered"]
	entered_year = int(d["entered_year"])
	last_pl = d["last_pl"]
	history = d["history"]
