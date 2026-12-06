class_name Defs
extends RefCounted
## Costanti tecniche ed economiche del gioco.

const MAP_W := 240          # celle di mappa (1 cella = 1 km)
const MAP_H := 160
const CELL_KM := 1.0

const GEN_ORDER := ["2G", "3G", "4G", "5G"]

## Tecnologie di accesso radio.
## eff: efficienza spettrale media di cella (bit/s/Hz) in downlink
## min_dbm: livello minimo di servizio outdoor (RxLev / RSRP-equivalente)
const TECHS := {
	"2G": {"name": "GSM", "long": "GSM / GPRS / EDGE", "eff": 0.06, "min_dbm": -104.0,
		"year": 1992, "radio_cost": 60000.0, "radio_opex": 350.0, "color": Color("#8f9bb3"), "gen": 0},
	"3G": {"name": "UMTS", "long": "UMTS / HSPA+", "eff": 0.55, "min_dbm": -106.0,
		"year": 2002, "radio_cost": 85000.0, "radio_opex": 450.0, "color": Color("#4fa3e0"), "gen": 1},
	"4G": {"name": "LTE", "long": "LTE / LTE-Advanced", "eff": 1.65, "min_dbm": -112.0,
		"year": 2011, "radio_cost": 70000.0, "radio_opex": 400.0, "color": Color("#3fd0c9"), "gen": 2},
	"5G": {"name": "NR", "long": "5G New Radio (SA/NSA)", "eff": 3.6, "min_dbm": -110.0,
		"year": 2019, "radio_cost": 110000.0, "radio_opex": 600.0, "color": Color("#c77dff"), "gen": 3},
}

## Bande di frequenza. block_mhz = larghezza downlink di un blocco (FDD: 2x block_mhz).
## blocks = blocchi totali nazionali. price = prezzo base asta per blocco (EUR).
const BANDS := {
	"GSM900":  {"tech": "2G", "mhz": 900.0,   "label": "GSM 900",     "year": 1992, "block_mhz": 5.0,  "blocks": 7,  "price": 22000000.0, "duplex": "FDD"},
	"DCS1800": {"tech": "2G", "mhz": 1800.0,  "label": "DCS 1800",    "year": 1995, "block_mhz": 5.0,  "blocks": 14, "price": 7000000.0,  "duplex": "FDD"},
	"UMTS2100":{"tech": "3G", "mhz": 2100.0,  "label": "UMTS 2100",   "year": 2002, "block_mhz": 5.0,  "blocks": 12, "price": 60000000.0, "duplex": "FDD"},
	"U900":    {"tech": "3G", "mhz": 900.0,   "label": "UMTS 900",    "year": 2009, "block_mhz": 5.0,  "blocks": 0,  "price": 0.0,        "duplex": "FDD", "refarm": "GSM900"},
	"LTE800":  {"tech": "4G", "mhz": 800.0,   "label": "LTE 800",     "year": 2011, "block_mhz": 5.0,  "blocks": 6,  "price": 120000000.0,"duplex": "FDD"},
	"LTE1800": {"tech": "4G", "mhz": 1800.0,  "label": "LTE 1800",    "year": 2012, "block_mhz": 5.0,  "blocks": 0,  "price": 0.0,        "duplex": "FDD", "refarm": "DCS1800"},
	"LTE2600": {"tech": "4G", "mhz": 2600.0,  "label": "LTE 2600",    "year": 2011, "block_mhz": 10.0, "blocks": 7,  "price": 18000000.0, "duplex": "FDD"},
	"NR700":   {"tech": "5G", "mhz": 700.0,   "label": "NR 700 (n28)","year": 2020, "block_mhz": 5.0,  "blocks": 6,  "price": 230000000.0,"duplex": "FDD"},
	"NR3500":  {"tech": "5G", "mhz": 3600.0,  "label": "NR 3.6 GHz (n78)","year": 2019, "block_mhz": 20.0, "blocks": 10, "price": 180000000.0,"duplex": "TDD"},
	"NR26G":   {"tech": "5G", "mhz": 26000.0, "label": "NR 26 GHz (n258)","year": 2020, "block_mhz": 200.0,"blocks": 5,  "price": 35000000.0, "duplex": "TDD"},
}

## Tipologie di sito.
const SITE_TYPES := {
	"macro":   {"label": "Traliccio macro", "height": 35.0, "build_cost": 180000.0, "rent": 1600.0, "power": 900.0,
		"days": 150, "tx_dbm": 46.0, "gain_dbi": 17.5, "sectors": 3, "max_radios": 6, "needs": "land"},
	"rooftop": {"label": "Sito su tetto",   "height": 22.0, "build_cost": 85000.0,  "rent": 2100.0, "power": 700.0,
		"days": 75,  "tx_dbm": 43.0, "gain_dbi": 16.0, "sectors": 3, "max_radios": 5, "needs": "urban"},
	"small":   {"label": "Small cell",      "height": 8.0,  "build_cost": 22000.0,  "rent": 350.0,  "power": 180.0,
		"days": 30,  "tx_dbm": 33.0, "gain_dbi": 6.0,  "sectors": 1, "max_radios": 2, "needs": "dense"},
}

## Unità di capacità per tecnologia: TRX GSM (200 kHz, 8 timeslot) o portanti 3G/4G/5G.
## cost/opex per unità aggiuntiva oltre a quelle incluse nell'apparato (base).
const CAPACITY := {
	"2G": {"unit": "TRX", "units": "TRX", "mhz": 0.2, "base": 3, "cost": 6500.0, "opex": 45.0},
	"3G": {"unit": "portante", "units": "portanti", "mhz": 5.0, "base": 1, "cost": 18000.0, "opex": 120.0},
	"4G": {"unit": "portante", "units": "portanti", "mhz": 10.0, "base": 1, "cost": 14000.0, "opex": 90.0},
	"5G": {"unit": "portante", "units": "portanti", "mhz": 100.0, "base": 1, "cost": 22000.0, "opex": 140.0},
}
## Riuso di frequenza GSM effettivo (con frequency hopping): portanti per settore = portanti / riuso
const GSM_REUSE := 7.0
const GSM_MAX_TRX := 12
## Sectorizzazione: passaggio da 3 a 6 settori (guadagno ~85% per settore aggiuntivo)
const SECTOR_SPLIT := {"cost": 45000.0, "days": 20, "to": 6, "eff": 0.85}
## Traffico voce per abbonato nell'ora di punta (Erlang) e banda equivalente per Erlang (Mbps)
const ERL_PER_SUB := 0.025
const MBPS_PER_ERL := 0.0244

const BACKHAUL := {
	"mw":    {"label": "Ponte radio",  "cost": 25000.0, "opex": 280.0,  "cap_mbps": 400.0},
	"fiber": {"label": "Fibra ottica", "cost": 90000.0, "opex": 650.0,  "cap_mbps": 10000.0},
}

## Clutter (morfologia del territorio)
enum Clutter { WATER, FOREST, RURAL, SUBURBAN, URBAN, DENSE }
const CLUTTER_NAMES := ["Acqua", "Bosco", "Rurale", "Suburbano", "Urbano", "Urbano denso"]
## Perdita aggiuntiva oltre a Hata (vegetazione, canyon urbani) in dB
const CLUTTER_LOSS := [0.0, 8.0, 0.0, 0.0, 0.0, 3.0]
## Penetrazione indoor (dB)
const INDOOR_LOSS := 14.0

## Segmenti di mercato
const SEGMENTS := {
	"giovani":  {"label": "Giovani",  "share": 0.32, "price_w": 0.135, "data_w": 1.30, "voice_w": 0.35, "cov_w": 2.8, "q_w": 2.0, "brand_w": 0.9},
	"famiglie": {"label": "Famiglie", "share": 0.48, "price_w": 0.105, "data_w": 0.75, "voice_w": 0.70, "cov_w": 3.6, "q_w": 2.6, "brand_w": 1.3},
	"business": {"label": "Business", "share": 0.20, "price_w": 0.045, "data_w": 0.90, "voice_w": 0.90, "cov_w": 5.0, "q_w": 4.2, "brand_w": 1.8},
}

const COMPETITORS := [
	{"id": "telenova", "name": "Telenova",      "color": Color("#e5484d"), "founded": 1960},
	{"id": "ventus",   "name": "Ventus Mobile", "color": Color("#f0b429"), "founded": 1994},
	{"id": "iride",    "name": "Iride Telecom", "color": Color("#46a758"), "founded": 1999},
]

const MONTHS_IT := ["Gen", "Feb", "Mar", "Apr", "Mag", "Giu", "Lug", "Ago", "Set", "Ott", "Nov", "Dic"]


## Penetrazione SIM per abitante in funzione dell'anno (curva logistica).
static func sim_penetration(year_f: float) -> float:
	return 1.32 / (1.0 + exp(-0.48 * (year_f - 2000.5)))


## Traffico dati medio mensile per utente (GB) richiesto dal mercato.
static func data_demand_gb(year_f: float) -> float:
	if year_f < 2001.0:
		return 0.0
	# crescita esponenziale (~+49%/anno) fino al 2019, poi rallenta come nei mercati reali
	var y := year_f - 2001.0
	var e := 0.40 * minf(y, 18.0) + 0.22 * clampf(y - 18.0, 0.0, 6.0) + 0.14 * maxf(y - 24.0, 0.0)
	return clampf(0.004 * exp(e), 0.0, 150.0)


## Minuti voce medi mensili per utente.
static func voice_demand_min(year_f: float) -> float:
	return clampf(60.0 + (year_f - 1995.0) * 9.0, 60.0, 320.0)


## Traduzione di una stringa (chiave = testo italiano).
static func t(s: String) -> String:
	return TranslationServer.translate(s)


static func is_english() -> bool:
	return TranslationServer.get_locale().begins_with("en")


## Carica le traduzioni da res://i18n/<lingua>.tsv e imposta la lingua.
static var _translations := {}

static func setup_language(lang: String) -> void:
	# l'italiano è la lingua delle chiavi: nessuna traduzione caricata (altrimenti Godot ripiega sull'inglese)
	for code in _translations:
		TranslationServer.remove_translation(_translations[code])
	_translations.clear()
	var path := "res://i18n/%s.tsv" % lang
	if lang != "it" and FileAccess.file_exists(path):
		var tr := Translation.new()
		tr.locale = lang
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.begins_with("#") or not line.contains("\t"):
				continue
			var parts := line.split("\t")
			tr.add_message(parts[0].c_unescape(), parts[1].c_unescape())
		TranslationServer.add_translation(tr)
		_translations[lang] = tr
	TranslationServer.set_locale(lang)


static var _erl_cache: Array = []

## Anno corrente della simulazione (aggiornato da Game), per i parametri che evolvono nel tempo.
static var sim_year := 1995.0
## Evoluzione dell'efficienza spettrale media (bit/s/Hz per settore): R99→HSPA+, LTE→LTE-A Pro, NR rel.15→rel.18.
const EFF_RAMP := {"2G": [1992, 0.06, 2005, 0.06], "3G": [2002, 0.45, 2013, 1.05], "4G": [2011, 1.35, 2021, 2.3], "5G": [2019, 3.0, 2030, 5.0]}

static func tech_eff(t: String) -> float:
	var r: Array = EFF_RAMP[t]
	var k := clampf((sim_year - float(r[0])) / (float(r[2]) - float(r[0])), 0.0, 1.0)
	return lerpf(float(r[1]), float(r[3]), k)


## Traffico offerto (Erlang) sostenibile da n canali con probabilità di blocco gos (Erlang B).
static func erlang_capacity(n: int, gos := 0.02) -> float:
	if n <= 0:
		return 0.0
	if gos == 0.02 and n < _erl_cache.size():
		return _erl_cache[n]
	if gos == 0.02 and _erl_cache.is_empty():
		for k in 161:
			_erl_cache.append(_erlang_solve(k, 0.02))
		if n < _erl_cache.size():
			return _erl_cache[n]
	return _erlang_solve(n, gos)


static func erlang_b(n: int, a: float) -> float:
	var b := 1.0
	for k in range(1, n + 1):
		b = a * b / (k + a * b)
	return b


static func _erlang_solve(n: int, gos: float) -> float:
	if n <= 0:
		return 0.0
	var lo := 0.0
	var hi := float(n) * 1.5 + 10.0
	for i in 50:
		var mid := (lo + hi) * 0.5
		if erlang_b(n, mid) > gos:
			hi = mid
		else:
			lo = mid
	return lo


static func tech_available(tech: String, year: int) -> bool:
	return year >= int(TECHS[tech]["year"])


static func band_available(band_id: String, year: int) -> bool:
	return year >= int(BANDS[band_id]["year"])


static func gen_index(tech: String) -> int:
	return GEN_ORDER.find(tech)


static func fmt_money(v: float, decimals := 1) -> String:
	var a := absf(v)
	var s := ""
	var en := is_english()
	if a >= 1e9:
		s = ("%." + str(decimals) + ("f bn" if en else "f mld")) % (a / 1e9)
	elif a >= 1e6:
		s = ("%." + str(decimals) + ("f M" if en else "f mln")) % (a / 1e6)
	elif a >= 1e4:
		s = "%.0fk" % (a / 1e3)
	else:
		s = "%.0f" % a
	return ("-" if v < 0 else "") + "€ " + s


static func fmt_int(v: float) -> String:
	var n := int(round(v))
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	var sep := "," if is_english() else "."
	while s.length() > 3:
		out = sep + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out


static func fmt_pct(v: float, decimals := 1) -> String:
	return ("%." + str(decimals) + "f%%") % (v * 100.0)
