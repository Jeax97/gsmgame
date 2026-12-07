class_name Mvno
## Operatori virtuali (MVNO) ospitati sulla rete del giocatore.
## Portano ricavi all'ingrosso e traffico (occupano capacità); se la qualità crolla se ne vanno.

const NAMES := ["Lumo Mobile", "Pixa", "Vela Tel", "Zefiro Mobile", "Kappa Mobile", "Orsa", "Nimbo", "Tilda Mobile",
	"Fluo", "Brio Mobile", "Corallo", "Ottavia Tel", "Gaia Mobile", "Ribes", "Astra Connect", "Tuono Mobile"]
const KINDS := [
	["catena di supermercati", 0.9],
	["banca", 0.7],
	["operatore per stranieri", 1.1],
	["marchio giovane digitale", 1.2],
	["operatore di rete fissa", 1.0],
	["club calcistico", 0.6],
]


static func deals(mk: CountryMarket, status := "") -> Array:
	return mk.mvnos.filter(func(d): return status == "" or d["status"] == status)


static func subs(mk: CountryMarket) -> float:
	var t := 0.0
	for d in deals(mk, "active"):
		t += float(d["subs"])
	return t


static func revenue(mk: CountryMarket) -> float:
	var t := 0.0
	for d in deals(mk, "active"):
		t += float(d["subs"]) * float(d["rate"])
	return t


## Prezzo medio al dettaglio delle offerte del giocatore (per il canone all'ingrosso).
static func _retail_price(mk: CountryMarket) -> float:
	var n := 0.0
	var r := 0.0
	for o in mk.player_offers():
		var s := Market.offer_subs(o)
		n += s
		r += s * float(o["price"])
	return 0.0 if n <= 0.0 else r / n


static func monthly(mk: CountryMarket, rng: RandomNumberGenerator) -> void:
	var mi := Game.month_index()
	var q := Game.net.country_quality(mk.cid)
	for d in mk.mvnos:
		match d["status"]:
			"offer":
				if mi >= int(d["expires"]):
					d["status"] = "ended" if float(d["subs"]) <= 0.0 else "lost"
					if float(d["subs"]) > 0.0:
						Game.add_log(Defs.t("%s: %s non ha rinnovato l'accordo e porta i suoi %s clienti su un'altra rete.") % [mk.name, d["name"], Defs.fmt_int(d["subs"])], "warn")
						d["subs"] = 0.0
			"active":
				d["subs"] = float(d["subs"]) + (float(d["target"]) - float(d["subs"])) * 0.06
				if q < 0.6:
					d["subs"] = float(d["subs"]) * 0.97
				d["months"] = int(d["months"]) - 1
				if q < 0.5 and rng.randf() < 0.05:
					d["status"] = "lost"
					Game.add_log(Defs.t("%s: %s rescinde l'accordo per la scarsa qualità della rete (%s clienti persi).") % [mk.name, d["name"], Defs.fmt_int(d["subs"])], "danger")
					d["subs"] = 0.0
				elif int(d["months"]) <= 0:
					d["status"] = "offer"
					d["renewal"] = true
					d["rate"] = snappedf(float(d["rate"]) * rng.randf_range(0.82, 0.95), 0.01)
					d["months"] = 48
					d["expires"] = mi + 3
					Game.add_log(Defs.t("%s: scade il contratto con %s. Rinnovo proposto a %s per cliente al mese.") % [mk.name, d["name"], Defs.fmt_money(d["rate"])], "money")
	mk.mvnos = mk.mvnos.filter(func(d): return d["status"] != "ended" and d["status"] != "lost" or mi - int(d.get("expires", mi)) < 24)
	_maybe_offer(mk, rng, q)


static func _maybe_offer(mk: CountryMarket, rng: RandomNumberGenerator, q: float) -> void:
	if Game.year_f() < mk.tech_year("2G") + 6.0:
		return
	if Game.net.country_cov_upto(mk.cid, 3) < 0.45 or q < 0.7:
		return
	var open := mk.mvnos.filter(func(d): return d["status"] == "offer" or d["status"] == "active").size()
	if open >= 4 or rng.randf() > 0.025:
		return
	var price := _retail_price(mk)
	if price <= 0.0:
		return
	var used := mk.mvnos.map(func(d): return d["name"])
	var free: Array = NAMES.filter(func(n): return not used.has(n))
	if free.is_empty():
		return
	var kind: Array = KINDS[rng.randi() % KINDS.size()]
	var target := mk.total_subs() * rng.randf_range(0.008, 0.03) * float(kind[1])
	var d := {"id": "mv%d" % rng.randi(), "name": free[rng.randi() % free.size()], "kind": kind[0], "status": "offer",
		"subs": 0.0, "target": target, "rate": snappedf(price * rng.randf_range(0.30, 0.42), 0.01),
		"months": [36, 48, 60][rng.randi() % 3], "expires": Game.month_index() + 3, "renewal": false}
	mk.mvnos.append(d)
	if mk.entered:
		var txt := Defs.t("%s, %s, vuole lanciare un operatore virtuale sulla tua rete: punta a %s clienti in 3-4 anni e offre %s per cliente al mese per %d mesi.") % [
			d["name"], Defs.t(d["kind"]), Defs.fmt_int(target), Defs.fmt_money(d["rate"]), d["months"]]
		Game.add_log("%s — %s" % [mk.name, txt], "money")
		Game.event_popup.emit(mk.name, Defs.t("Proposta di accordo MVNO"), txt, Defs.t("Rispondi entro 3 mesi dal pannello Mercato."))


static func accept(mk: CountryMarket, d: Dictionary) -> void:
	if d["status"] != "offer":
		return
	d["status"] = "active"
	if float(d["subs"]) <= 0.0:
		d["subs"] = float(d["target"]) * 0.04
	Game.add_log(Defs.t("Accordo firmato: %s è ora ospitato sulla tua rete in %s.") % [d["name"], mk.name], "ok")


static func decline(mk: CountryMarket, d: Dictionary) -> void:
	if d["status"] != "offer":
		return
	if float(d["subs"]) > 0.0:
		Game.add_log(Defs.t("%s: %s lascia la tua rete (%s clienti).") % [mk.name, d["name"], Defs.fmt_int(d["subs"])], "warn")
	d["status"] = "ended"
	d["subs"] = 0.0
