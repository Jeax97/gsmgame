class_name IndustryEvents
extends RefCounted
## Eventi storici e casuali del settore, con effetti temporanei o permanenti sul mercato.
## Gli anni sono quelli dei mercati avanzati; nei paesi in ritardo tecnologico slittano di conseguenza.

## mods: chiave -> moltiplicatore. dur: mesi (0 = permanente).
## chiavi: churn, adopt, price_sens, data, power, permits, rate (punti di tasso), arpu
const TIMELINE := [
	{"id": "prepaid", "year": 1996.3, "delay": true, "kind": "info", "title": "Boom delle ricaricabili",
		"text": "Le schede prepagate conquistano il mercato di massa: niente contratto, niente canone. L'adozione accelera.",
		"mods": {"adopt": 1.35}, "dur": 30},
	{"id": "sms", "year": 1998.0, "delay": true, "kind": "info", "title": "Esplode la moda degli SMS",
		"text": "I giovani scoprono i messaggi di testo: il traffico SMS cresce del 300% in un anno.",
		"mods": {}, "dur": 0},
	{"id": "mnp", "year": 2002.0, "delay": true, "kind": "warn", "title": "Portabilità del numero",
		"text": "L'autorità introduce la portabilità del numero mobile: cambiare operatore ora è facile e il churn aumenta per tutti.",
		"mods": {"churn": 1.22}, "dur": 0},
	{"id": "dotcom", "year": 2001.3, "delay": false, "kind": "danger", "title": "Scoppia la bolla delle dot-com",
		"text": "I mercati finanziari crollano: le banche rincarano il credito alle telecomunicazioni dopo le aste miliardarie del 3G.",
		"mods": {"rate": 1.8}, "dur": 24},
	{"id": "term_cut", "year": 2006.0, "delay": true, "kind": "warn", "title": "Taglio delle tariffe di terminazione",
		"text": "Il regolatore impone un glide path sulle tariffe di terminazione mobile: i ricavi da interconnessione scenderanno anno dopo anno.",
		"mods": {}, "dur": 0},
	{"id": "smartphone", "year": 2007.5, "delay": true, "kind": "tech", "title": "Arriva lo smartphone touch",
		"text": "Un nuovo telefono con schermo multitouch e app store cambia tutto: la domanda di dati mobili esplode.",
		"mods": {"data": 1.3}, "dur": 0},
	{"id": "crisis08", "year": 2008.75, "delay": false, "kind": "danger", "title": "Crisi finanziaria globale",
		"text": "Il fallimento di una grande banca d'affari scatena la recessione: i clienti diventano molto più attenti al prezzo e il credito costa di più.",
		"mods": {"price_sens": 1.25, "adopt": 0.8, "rate": 1.5}, "dur": 24},
	{"id": "emf", "year": 2010.5, "delay": false, "kind": "warn", "title": "Nuove norme sui campi elettromagnetici",
		"text": "Comitati locali e nuove regole sulle emissioni rallentano i permessi per le antenne.",
		"mods": {"permits": 1.35}, "dur": 24},
	{"id": "lowcost", "year": 2016.0, "delay": true, "kind": "warn", "title": "Guerra dei prezzi",
		"text": "Le offerte low-cost con giga illimitati costringono tutti a rivedere i listini: i clienti confrontano i prezzi come mai prima.",
		"mods": {"price_sens": 1.15, "churn": 1.1}, "dur": 36},
	{"id": "pandemic", "year": 2020.2, "delay": false, "kind": "danger", "title": "Pandemia globale",
		"text": "Confinamento e lavoro da casa: il traffico dati sale del 40%, i cantieri si fermano e i negozi chiudono.",
		"mods": {"data": 1.4, "permits": 1.6, "adopt": 0.7}, "dur": 15},
	{"id": "energy", "year": 2022.2, "delay": false, "kind": "danger", "title": "Crisi energetica",
		"text": "Il prezzo dell'elettricità quadruplica: la bolletta della rete radio pesa sui conti.",
		"mods": {"power": 2.2, "rate": 2.0}, "dur": 20},
]

## Eventi casuali (probabilità mensile per mercato).
const RANDOM := [
	{"id": "strike", "p": 0.004, "kind": "warn", "title": "Sciopero degli installatori",
		"text": "Le ditte di installazione incrociano le braccia: i cantieri dei siti rallentano.", "mods": {"permits": 1.5}, "dur": 3},
	{"id": "storm", "p": 0.003, "kind": "danger", "title": "Ondata di maltempo",
		"text": "Tempeste e alluvioni danneggiano diversi siti radio.", "mods": {}, "dur": 0, "outage": 6},
	{"id": "handset", "p": 0.004, "kind": "info", "title": "Nuovo telefono di successo",
		"text": "Un modello economico conquista i negozi: più persone acquistano il primo cellulare.", "mods": {"adopt": 1.25}, "dur": 6},
	{"id": "scandal", "p": 0.002, "kind": "warn", "title": "Inchiesta sulle tariffe",
		"text": "Un'inchiesta giornalistica sui costi nascosti delle tariffe rende i clienti diffidenti.", "mods": {"churn": 1.15}, "dur": 6},
]


static func check(mk: CountryMarket, rng: RandomNumberGenerator) -> void:
	var yf := Game.year_f()
	var mi := Game.month_index()
	for ev in TIMELINE:
		if mk.events_done.has(ev["id"]):
			continue
		var y: float = ev["year"] + (mk.tech_delay if ev["delay"] else 0.0)
		if yf < y:
			continue
		mk.events_done[ev["id"]] = true
		# eventi già trascorsi all'inizio della partita: applica solo gli effetti permanenti
		if yf - y > 0.5:
			if int(ev["dur"]) == 0:
				_apply(mk, ev, mi)
			continue
		_apply(mk, ev, mi)
		_announce(mk, ev)
	for ev in RANDOM:
		if rng.randf() < float(ev["p"]):
			_apply(mk, ev, mi)
			_announce(mk, ev)
			if ev.has("outage"):
				var mine := Game.sites_in(mk.cid).filter(func(s): return s["build_left"] <= 0)
				for i in mini(int(ev["outage"]), mine.size()):
					var s: Dictionary = mine[rng.randi() % mine.size()]
					s["down"] = 3 + rng.randi() % 6
					Game.net.touch_site(s)


static func _apply(mk: CountryMarket, ev: Dictionary, mi: int) -> void:
	var dur := int(ev["dur"])
	for k in ev["mods"]:
		mk.mods.append({"k": k, "v": float(ev["mods"][k]), "until": -1 if dur == 0 else mi + dur, "id": ev["id"]})


static func _announce(mk: CountryMarket, ev: Dictionary) -> void:
	if not mk.entered:
		return
	var eff := effects_text(ev)
	Game.add_log("%s — %s: %s%s" % [mk.name, Defs.t(ev["title"]), Defs.t(ev["text"]), "" if eff == "" else " (%s)" % eff], ev["kind"])
	Game.event_popup.emit(mk.name, Defs.t(ev["title"]), Defs.t(ev["text"]), eff)


static func effects_text(ev: Dictionary) -> String:
	const NAMES := {"churn": "abbandoni", "adopt": "nuovi clienti", "price_sens": "sensibilità al prezzo", "data": "traffico dati",
		"power": "costo energia", "permits": "tempi dei permessi", "rate": "tasso d'interesse", "arpu": "ricavi per cliente"}
	var parts: Array = []
	for k in ev["mods"]:
		var v: float = ev["mods"][k]
		if k == "rate":
			parts.append(Defs.t("%s +%.1f punti") % [Defs.t(NAMES[k]), v])
		else:
			parts.append("%s %s%d%%" % [Defs.t(NAMES[k]), "+" if v >= 1.0 else "−", int(round(absf(v - 1.0) * 100.0))])
	var d := int(ev["dur"])
	var s := ", ".join(parts)
	if s != "" and d > 0:
		s += Defs.t(" per %d mesi") % d
	return s
