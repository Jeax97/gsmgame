extends Control
## Pannello espansione: mercati del mondo e licenze di operatore.

var screen
var _v: VBoxContainer
var _q := ""
var _list: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	UI.clear(_v)
	UI.header(_v, "Espansione internazionale", "Ottieni la licenza di operatore in altri paesi. Ogni mercato ha economia, regolatore, spettro e concorrenti propri.")
	var mine := Game.entered_markets()
	var hp := UI.hbox(12)
	_v.add_child(hp)
	for m in mine:
		var k := UI.kpi(m.name, Defs.fmt_int(m.op_subs("player")), Defs.t("clienti · quota %s · %d siti") % [Defs.fmt_pct(m.market_share("player"), 1), Game.sites_in(m.cid).size()], Game.company["color"])
		k.custom_minimum_size = Vector2(260, 0)
		hp.add_child(k)
	var s := LineEdit.new()
	s.placeholder_text = "Cerca paese…"
	s.text = _q
	s.custom_minimum_size = Vector2(320, 0)
	s.text_changed.connect(func(t):
		_q = t
		_fill())
	_v.add_child(s)
	var p := UI.panel(UI.PANEL2, 14)
	_v.add_child(p)
	_list = UI.vbox(3)
	p.add_child(_list)
	_fill()


func _fill() -> void:
	UI.clear(_list)
	var w := [210, 130, 110, 110, 120, 150, 160]
	_list.add_child(UI.table_row(["Paese", "Popolazione", "PIL/ab.", "Prezzi", "Ritardo tecn.", "Licenza", ""], w, true))
	_list.add_child(UI.hsep())
	var cs: Array = Game.geo.countries.filter(func(c): return float(c.get("pop_ghsl", 0)) > 300000.0 and float(c.get("gdp_md", 0)) > 0.0)
	cs.sort_custom(func(a, b): return float(a["pop_ghsl"]) > float(b["pop_ghsl"]))
	var q := _q.strip_edges().to_lower()
	var n := 0
	for c in cs:
		if q != "" and not String(c["name"]).to_lower().contains(q):
			continue
		n += 1
		if n > 60:
			break
		var cid: int = c["id"]
		var gdppc := float(c["gdp_md"]) * 1e6 / maxf(float(c["pop_est"]), 1.0)
		var pl := pow(clampf(gdppc / 42000.0, 0.03, 2.0), 0.72)
		var inc := String(c.get("income", "3"))
		var gi := int(inc.substr(0, 1)) if inc.length() > 0 else 3
		var delay: float = [0.0, 0.0, 0.5, 2.5, 4.5, 6.5][clampi(gi, 0, 5)]
		var mk: CountryMarket = Game.market(cid)
		var entered := mk != null and mk.entered
		var fee := maxf(250000.0, 2.5e6 * (float(c["pop_ghsl"]) / 59e6) * pl)
		var row := UI.table_row([c["name"], Defs.fmt_int(c["pop_ghsl"]), "$ " + Defs.fmt_int(gdppc), "%.0f%%" % (pl * 100.0),
			"—" if delay < 0.25 else Defs.t("%.1f anni") % delay, Defs.t("attiva") if entered else Defs.fmt_money(fee)], w.slice(0, 6), false,
			[null, null, null, null, null, UI.GREEN if entered else null])
		var b: Button
		if entered:
			b = UI.button("Vai al mercato", func():
				screen.set_country(cid)
				screen.show_tab("map"))
		else:
			b = UI.accent_button("Ottieni licenza", func():
				if Game.enter_country(cid):
					screen.set_country(cid)
					refresh())
		b.custom_minimum_size = Vector2(150, 0)
		row.add_child(b)
		_list.add_child(row)
