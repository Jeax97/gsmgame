class_name Board
extends RefCounted
## Consiglio di amministrazione: obiettivi annuali, fiducia nel management, sfiducia.

const START_CONFIDENCE := 60.0
const MET_BONUS := 10.0
const MISS_PENALTY := 14.0

var confidence := START_CONFIDENCE
var goals: Array = []      # obiettivi aperti dell'anno
var past: Array = []       # storico obiettivi chiusi (più recenti in testa)
var warned_low := false


## Valore corrente della metrica di un obiettivo.
static func metric(kind: String) -> float:
	var cid: int = Game.home_cid
	match kind:
		"subs":
			return Game.player_subs()
		"coverage":
			return Game.net.country_cov_upto(cid, 3)
		"share":
			return Game.market(cid).market_share("player") if Game.markets.has(cid) else 0.0
		"quality":
			return Game.net.country_quality(cid)
		"ebitda":
			return float(Game.last_pl.get("ebitda", 0.0))
		"markets":
			return float(Game.entered_markets().size())
	return 0.0


static func fmt_metric(kind: String, v: float) -> String:
	match kind:
		"subs":
			return Defs.fmt_int(v)
		"coverage", "share", "quality":
			return Defs.fmt_pct(v, 1)
		"ebitda":
			return Defs.fmt_money(v)
		"markets":
			return str(int(v))
	return str(v)


func progress(g: Dictionary) -> float:
	var cur := metric(g["kind"])
	var base: float = g["base"]
	var tgt: float = g["target"]
	if tgt <= base:
		return 1.0 if cur >= tgt else 0.0
	return clampf((cur - base) / (tgt - base), 0.0, 1.0)


## Genera gli obiettivi dell'anno in base allo stato dell'azienda.
func new_year_goals() -> void:
	goals.clear()
	var years_in := Game.year - Game.start_year
	var deadline: int = (Game.year + 1) * 12  # 1 gennaio dell'anno successivo
	var cid: int = Game.home_cid
	var pop: float = Game.market_pop(cid)
	var cands: Array = []
	var cov := metric("coverage")
	var subs := metric("subs")
	var share := metric("share")
	var eb := metric("ebitda")
	var q := metric("quality")
	if years_in == 0 or cov < 0.6:
		var t := clampf(cov + (0.10 if years_in == 0 else 0.07), 0.08, 0.95)
		cands.append({"kind": "coverage", "label": Defs.t("Copri il %s della popolazione di %s") % [Defs.fmt_pct(t, 0), Game.market(cid).name], "target": t})
	# crescita richiesta: segue la crescita attesa del mercato (penetrazione) più un premio
	var mk0: CountryMarket = Game.market(cid)
	var pen_now: float = mk0.sim_penetration(Game.year_f())
	var pen_next: float = mk0.sim_penetration(Game.year_f() + 1.0)
	var mgrowth := clampf(pen_next / maxf(pen_now, 0.01) - 1.0, 0.0, 0.6)
	var st := pop * 0.0008 if years_in == 0 else maxf(subs * (1.04 + mgrowth * 0.9), pop * 0.0008 * minf(years_in, 4))
	cands.append({"kind": "subs", "label": Defs.t("Raggiungi %s clienti") % Defs.fmt_int(snappedf(st, 1000.0)), "target": snappedf(st, 1000.0)})
	if years_in >= 1:
		if eb < 0.0:
			cands.append({"kind": "ebitda", "label": "Porta l'EBITDA mensile in positivo", "target": 0.0})
		else:
			var et := maxf(eb * (1.25 if years_in < 6 else 1.08), 1e5)
			cands.append({"kind": "ebitda", "label": Defs.t("EBITDA mensile di almeno %s") % Defs.fmt_money(et), "target": et})
	if years_in >= 2 and share > 0.0:
		var sh := share + maxf(0.004, share * 0.07)
		cands.append({"kind": "share", "label": Defs.t("Quota di mercato in %s del %s") % [Game.market(cid).name, Defs.fmt_pct(sh, 1)], "target": sh})
	if years_in >= 1 and q < 0.76 and subs > 0.0:
		var qt := clampf(snappedf(q + 0.08, 0.01), 0.6, 0.8)
		cands.append({"kind": "quality", "label": Defs.t("Qualità del servizio almeno %s") % Defs.fmt_pct(qt, 0), "target": qt})
	if years_in >= 4 and metric("markets") < 1.0 + floor(years_in / 4.0):
		var m := metric("markets") + 1.0
		cands.append({"kind": "markets", "label": Defs.t("Opera in %d paesi") % int(m), "target": m})
	# priorità: qualità e copertura se critiche, poi il resto, massimo 3
	var picked := cands.slice(0, 3)
	for c in cands:
		if c["kind"] == "quality" and not picked.has(c):
			picked[picked.size() - 1] = c
	for g in picked:
		g["base"] = metric(g["kind"])
		g["deadline"] = deadline
		g["year"] = Game.year
		goals.append(g)
	Game.add_log(Defs.t("Il CdA ha fissato gli obiettivi per il %d: %s.") % [Game.year, ", ".join(goals.map(func(x): return x["label"].to_lower()))], "hint")


## Controllo mensile: obiettivi raggiunti in anticipo, scadenze, fiducia.
## Ritorna una stringa non vuota se il CdA sfiducia il management.
func monthly() -> String:
	var mi: int = Game.month_index()
	for g in goals.duplicate():
		var done := metric(g["kind"]) >= float(g["target"])
		if done:
			_close(g, true)
		elif mi >= int(g["deadline"]):
			_close(g, false)
	# deriva: perdite prolungate erodono la fiducia
	if Game.year - Game.start_year >= 3 and float(Game.last_pl.get("ebitda", 0.0)) < 0.0:
		confidence -= 0.8 * Game.diff("board")
	# andamento: utile operativo in crescita rispetto a un anno prima rassicura gli azionisti
	var h: Array = Game.history
	if h.size() > 13:
		var e_now := float(h[h.size() - 1].get("ebitda", 0.0))
		var e_old := float(h[h.size() - 13].get("ebitda", 0.0))
		if e_now > 0.0 and e_now > e_old * 1.03:
			confidence += 0.6
		elif e_now < e_old * 0.9:
			confidence -= 0.3 * Game.diff("board")
	confidence = clampf(confidence, 0.0, 100.0)
	if confidence < 25.0 and not warned_low:
		warned_low = true
		Game.add_log(Defs.t("Il CdA è molto insoddisfatto (fiducia %d/100). Raggiungi gli obiettivi o verrai sostituito.") % int(confidence), "danger")
	elif confidence >= 35.0:
		warned_low = false
	if confidence <= 0.0:
		return "Il consiglio di amministrazione ti ha sfiduciato: obiettivi mancati e risultati insufficienti."
	return ""


func _close(g: Dictionary, met: bool) -> void:
	goals.erase(g)
	g["met"] = met
	g["final"] = metric(g["kind"])
	past.push_front(g)
	if past.size() > 40:
		past.pop_back()
	if met:
		confidence += MET_BONUS
		Game.add_log(Defs.t("Obiettivo raggiunto: %s. Fiducia del CdA +%d.") % [g["label"], int(MET_BONUS)], "ok")
	else:
		# credito parziale se ci si è andati vicino
		var near := progress_final(g) >= 0.6
		var pen := MISS_PENALTY * (0.5 if near else 1.0) * Game.diff("board")
		# un'azienda molto redditizia viene perdonata di più
		var rev := float(Game.last_pl.get("revenue", 0.0))
		if rev > 0.0 and float(Game.last_pl.get("ebitda", 0.0)) / rev > 0.25:
			pen *= 0.6
		g["near"] = near
		confidence -= pen
		Game.add_log(Defs.t("Obiettivo mancato%s: %s (%s). Fiducia del CdA −%d.") % [Defs.t(" di poco") if g["near"] else "", g["label"], fmt_metric(g["kind"], g["final"]), int(pen)], "warn" if g["near"] else "danger")


func progress_final(g: Dictionary) -> float:
	var base: float = g["base"]
	var tgt: float = g["target"]
	if tgt <= base:
		return 0.0
	return clampf((float(g["final"]) - base) / (tgt - base), 0.0, 1.0)


func mood() -> String:
	if confidence >= 80.0:
		return "Entusiasta"
	if confidence >= 60.0:
		return "Soddisfatto"
	if confidence >= 40.0:
		return "Prudente"
	if confidence >= 20.0:
		return "Insoddisfatto"
	return "Ostile"


func to_dict() -> Dictionary:
	return {"confidence": confidence, "goals": goals, "past": past}


func from_dict(d: Dictionary) -> void:
	confidence = float(d.get("confidence", START_CONFIDENCE))
	goals = d.get("goals", [])
	past = d.get("past", [])
