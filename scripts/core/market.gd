class_name Market
extends RefCounted
## Modello di mercato: scelta logit multinomiale per segmento con inerzia (churn) e adozione progressiva.

const TECH_GB_CAP := {"2G": 0.05, "3G": 4.0, "4G": 80.0, "5G": 600.0}
const SEG_DATA_MULT := {"giovani": 1.6, "famiglie": 0.85, "business": 1.1}
const CONTRACT_PREF := {
	"giovani": {"prepaid": 0.45, "postpaid": 0.0},
	"famiglie": {"prepaid": 0.15, "postpaid": 0.15},
	"business": {"prepaid": -0.6, "postpaid": 0.6},
}
const BASE_CHURN := {"prepaid": 0.026, "postpaid": 0.012}
const ADOPTION_RATE := 0.30
const COV_UTIL_W := 0.45


static func offer_gen(offer: Dictionary) -> int:
	return Defs.gen_index(offer["tech"])


static func utility(mk, offer: Dictionary, seg_id: String, year_f: float) -> float:
	var seg: Dictionary = Defs.SEGMENTS[seg_id]
	var need: float = mk.data_demand_gb(year_f) * SEG_DATA_MULT[seg_id]
	var tech: String = offer["tech"]
	var gb: float = offer["gb"] if offer["gb"] >= 0.0 else 9999.0
	var eff_gb := minf(minf(gb, TECH_GB_CAP[tech]), maxf(need, 0.001) * 4.0)
	var dv := 0.0
	if need > 0.0005:
		dv = float(seg["data_w"]) * log(1.0 + eff_gb / need) * clampf(need / 0.25, 0.0, 1.0) * 1.6
		# penalità se il bundle è molto sotto il fabbisogno
		if eff_gb < need * 0.5:
			dv -= float(seg["data_w"]) * (1.0 - eff_gb / (need * 0.5)) * clampf(need / 0.25, 0.0, 1.0)
	var vneed := Defs.voice_demand_min(year_f)
	var mins: float = offer["minutes"] if offer["minutes"] >= 0.0 else vneed * 3.0
	var vv := float(seg["voice_w"]) * log(1.0 + minf(mins, vneed * 3.0) / vneed) * 1.4
	var op: String = offer["op"]
	var cov: float = mk.op_coverage(op, offer_gen(offer))
	var q: float = mk.op_quality(op)
	var aw: float = mk.op_awareness(op)
	# sensibilità al prezzo relativa al potere d'acquisto locale
	var u: float = -float(seg["price_w"]) * mk.mod("price_sens") * float(offer["price"]) / maxf(mk.price_level, 0.03) + dv + vv
	# la copertura conta qui solo per la mobilità (fuori casa): la raggiungibilità
	# del cliente è già nel fattore di disponibilità di step_month.
	u += COV_UTIL_W * float(seg["cov_w"]) * cov + float(seg["q_w"]) * q + float(seg["brand_w"]) * aw
	u += CONTRACT_PREF[seg_id][offer["contract"]]
	return u


## Un passo mensile del mercato. Aggiorna offer["subs"][seg] per tutte le offerte.
## Ritorna {gross_adds: {offer_id: n}, churn: {offer_id: n}}
static func step_month(mk) -> Dictionary:
	var year_f: float = mk.year_f()
	var pen: float = mk.sim_penetration(year_f)
	var total_pop: float = mk.total_pop
	var gross := {}
	var churned := {}
	var churn_mult: float = mk.mod("churn")
	var adopt_mult: float = clampf(mk.mod("adopt"), 0.2, 3.0)
	var active: Array = []
	for o in mk.offers:
		if o["active"] and mk.op_active(o["op"]):
			active.append(o)
	for seg_id in Defs.SEGMENTS:
		var seg: Dictionary = Defs.SEGMENTS[seg_id]
		var M: float = total_pop * pen * float(seg["share"])
		var S := 0.0
		for o in mk.offers:
			S += float(o["subs"].get(seg_id, 0.0))
		# utilità e quote di scelta
		var utils := {}
		var best_u := -1e9
		for o in active:
			var u := utility(mk, o, seg_id, year_f)
			utils[o["id"]] = u
			best_u = maxf(best_u, u)
		var denom := 0.0
		var expw := {}
		for o in active:
			var avail: float = clampf(mk.op_coverage(o["op"], offer_gen(o)), 0.0, 1.0)
			var e: float = exp(clampf(float(utils[o["id"]]) - best_u, -40.0, 0.0)) * avail
			expw[o["id"]] = e
			denom += e
		# churn
		var pool := 0.0
		for o in mk.offers:
			var subs: float = o["subs"].get(seg_id, 0.0)
			if subs <= 0.0:
				continue
			var c: float = BASE_CHURN[o["contract"]] * churn_mult
			if not o["active"] or not mk.op_active(o["op"]):
				c = 0.08  # offerte ritirate: migrazione forzata
			else:
				var gap: float = best_u - float(utils.get(o["id"], best_u))
				c += clampf(gap * 0.006, 0.0, 0.03)
				var q: float = mk.op_quality(o["op"])
				c += clampf((0.8 - q) * 0.08, 0.0, 0.04)
				c += float(o.get("price_shock", 0.0))
			var lost := subs * c
			o["subs"][seg_id] = subs - lost
			churned[o["id"]] = float(churned.get(o["id"], 0.0)) + lost
			pool += lost
		# nuovi clienti dal mercato non ancora servito
		var gap_m := M - S
		if gap_m > 0.0:
			pool += gap_m * ADOPTION_RATE * adopt_mult
		elif gap_m < 0.0:
			# mercato in contrazione: rimozione proporzionale
			var f := clampf(M / maxf(S, 1.0), 0.0, 1.0)
			for o in mk.offers:
				o["subs"][seg_id] = float(o["subs"].get(seg_id, 0.0)) * f
		if denom <= 0.0:
			continue
		for o in active:
			var share: float = float(expw[o["id"]]) / denom
			var add := pool * share
			o["subs"][seg_id] = float(o["subs"].get(seg_id, 0.0)) + add
			gross[o["id"]] = float(gross.get(o["id"], 0.0)) + add
	for o in mk.offers:
		o["price_shock"] = maxf(0.0, float(o.get("price_shock", 0.0)) * 0.5 - 0.001)
	return {"gross_adds": gross, "churn": churned}


static func offer_subs(o: Dictionary) -> float:
	var t := 0.0
	for k in o["subs"]:
		t += o["subs"][k]
	return t
