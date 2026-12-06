class_name Achievements
extends RefCounted
## Traguardi persistenti tra le partite (identificativi compatibili con Steamworks).

const PATH := "user://traguardi.json"
const LIST := [
	{"id": "FIRST_SITE", "name": "Prima antenna", "desc": "Metti in esercizio il primo sito radio."},
	{"id": "FIRST_PROFIT", "name": "In attivo", "desc": "Chiudi un mese con EBITDA positivo."},
	{"id": "SUBS_100K", "name": "Centomila", "desc": "Raggiungi 100.000 clienti."},
	{"id": "SUBS_1M", "name": "Il primo milione", "desc": "Raggiungi 1 milione di clienti."},
	{"id": "SUBS_10M", "name": "Operatore nazionale", "desc": "Raggiungi 10 milioni di clienti."},
	{"id": "SUBS_50M", "name": "Gigante delle telecomunicazioni", "desc": "Raggiungi 50 milioni di clienti."},
	{"id": "COV_50", "name": "Mezzo paese", "desc": "Copri il 50% della popolazione del paese di origine."},
	{"id": "COV_95", "name": "Ovunque", "desc": "Copri il 95% della popolazione del paese di origine."},
	{"id": "SITES_500", "name": "Una rete vera", "desc": "Gestisci 500 siti radio."},
	{"id": "SITES_2000", "name": "Foresta di tralicci", "desc": "Gestisci 2.000 siti radio."},
	{"id": "TECH_3G", "name": "Banda larga mobile", "desc": "Accendi la tua prima cella UMTS."},
	{"id": "TECH_4G", "name": "Tutto IP", "desc": "Accendi la tua prima cella LTE."},
	{"id": "TECH_5G", "name": "Nuova radio", "desc": "Accendi la tua prima cella 5G NR."},
	{"id": "LEADER", "name": "Numero uno", "desc": "Diventa il primo operatore del tuo paese per clienti."},
	{"id": "MARKETS_3", "name": "Multinazionale", "desc": "Opera in 3 paesi."},
	{"id": "MARKETS_10", "name": "Impero globale", "desc": "Opera in 10 paesi."},
	{"id": "QUALITY_90", "name": "Rete eccellente", "desc": "Porta la qualità del servizio sopra il 90%."},
	{"id": "BOARD_100", "name": "Il CdA ti adora", "desc": "Raggiungi fiducia 100/100."},
	{"id": "MANDATE_DONE", "name": "Mandato compiuto", "desc": "Completa una partita fino alla scadenza del mandato."},
	{"id": "GRADE_A", "name": "Manager dell'anno", "desc": "Ottieni una valutazione finale A o superiore."},
	{"id": "GRADE_S", "name": "Leggenda", "desc": "Ottieni la valutazione finale S."},
	{"id": "HARD_DONE", "name": "Sangue freddo", "desc": "Completa un mandato a difficoltà Difficile."},
]

static var unlocked := {}
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(d) == TYPE_DICTIONARY:
			unlocked = d


static func is_unlocked(id: String) -> bool:
	_load()
	return unlocked.has(id)


static func count() -> int:
	_load()
	return unlocked.size()


static func info(id: String) -> Dictionary:
	for a in LIST:
		if a["id"] == id:
			return a
	return {}


static func unlock(id: String) -> void:
	_load()
	if unlocked.has(id):
		return
	unlocked[id] = Time.get_date_string_from_system()
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(unlocked))
	var a := info(id)
	Game.add_log(Defs.t("Traguardo sbloccato: %s — %s") % [Defs.t(a.get("name", id)), Defs.t(a.get("desc", ""))], "ok")
	Game.achievement_unlocked.emit(id)
	# integrazione Steam (GodotSteam), se presente nella build
	if Engine.has_singleton("Steam"):
		var steam = Engine.get_singleton("Steam")
		steam.setAchievement(id)
		steam.storeStats()


## Controllo mensile dei traguardi legati allo stato della partita.
static func check_monthly() -> void:
	var subs := Game.player_subs()
	var cid: int = Game.home_cid
	var mk: CountryMarket = Game.market(cid)
	if Game.sites.any(func(s): return s["build_left"] <= 0):
		unlock("FIRST_SITE")
	if float(Game.last_pl.get("ebitda", 0.0)) > 0.0:
		unlock("FIRST_PROFIT")
	for t in [[1e5, "SUBS_100K"], [1e6, "SUBS_1M"], [1e7, "SUBS_10M"], [5e7, "SUBS_50M"]]:
		if subs >= t[0]:
			unlock(t[1])
	var cov := Game.net.country_cov_upto(cid, 3)
	if cov >= 0.5:
		unlock("COV_50")
	if cov >= 0.95:
		unlock("COV_95")
	if Game.sites.size() >= 500:
		unlock("SITES_500")
	if Game.sites.size() >= 2000:
		unlock("SITES_2000")
	for t in [["3G", "TECH_3G"], ["4G", "TECH_4G"], ["5G", "TECH_5G"]]:
		if Game.net.country_cov(cid, t[0]) > 0.0:
			unlock(t[1])
	if mk and subs > 0.0:
		var lead := true
		for c in mk.competitors:
			if mk.op_subs(c["id"]) >= subs:
				lead = false
		if lead:
			unlock("LEADER")
	var nm := Game.entered_markets().size()
	if nm >= 3:
		unlock("MARKETS_3")
	if nm >= 10:
		unlock("MARKETS_10")
	if Game.net.country_quality(cid) >= 0.9 and subs > 10000.0:
		unlock("QUALITY_90")
	if Game.board.confidence >= 100.0:
		unlock("BOARD_100")


static func check_final(rep: Dictionary) -> void:
	if rep.get("success", false):
		unlock("MANDATE_DONE")
		if Game.difficulty == 2:
			unlock("HARD_DONE")
	if rep.get("grade", "E") in ["S", "A"]:
		unlock("GRADE_A")
	if rep.get("grade", "E") == "S":
		unlock("GRADE_S")
