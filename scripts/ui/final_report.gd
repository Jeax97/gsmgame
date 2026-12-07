extends Control
## Rapporto di fine partita: valore d'impresa, voto, statistiche.

signal done

var rep: Dictionary


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := UI.panel(UI.PANEL, 34)
	p.custom_minimum_size = Vector2(980, 0)
	cc.add_child(p)
	var v := UI.vbox(14)
	p.add_child(v)
	var ok: bool = rep.get("success", false)
	v.add_child(UI.label("FINE DEL MANDATO" if ok else "PARTITA TERMINATA", 13, UI.ACCENT if ok else UI.RED, UI.font_semibold))
	v.add_child(UI.title(String(rep.get("company", "")), 34))
	var why := UI.label(String(rep.get("reason", "")), 15, UI.DIM)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(why)
	v.add_child(UI.hsep())
	var top := UI.hbox(26)
	v.add_child(top)
	# voto
	var gp := UI.panel(UI.PANEL2, 18)
	gp.custom_minimum_size = Vector2(230, 0)
	top.add_child(gp)
	var gv := UI.vbox(2)
	gp.add_child(gv)
	gv.add_child(UI.caption("Valutazione"))
	var gcol := _grade_color(String(rep.get("grade", "E")))
	var gl := UI.label(String(rep.get("grade", "E")), 84, gcol, UI.font_bold)
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(gl)
	var gll := UI.label(String(rep.get("grade_label", "")), 15, gcol, UI.font_semibold)
	gll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(gll)
	# valore
	var vv := UI.vbox(6)
	vv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(vv)
	vv.add_child(UI.caption("Valore d'impresa"))
	vv.add_child(UI.mono(Defs.fmt_money(rep.get("value", 0.0)), 40, UI.TEXT))
	vv.add_child(UI.label(Defs.t("Rendimento per l'azionista: %.1f volte il capitale iniziale (valore + %s di dividendi), %s annuo%s") % [rep.get("multiple", 0.0), Defs.fmt_money(rep.get("dividends", 0.0)), Defs.fmt_pct(rep.get("cagr", 0.0)), "" if ok else ", dimezzato per la fine anticipata"], 13, UI.DIM))
	vv.add_child(UI.gap(6))
	vv.add_child(UI.label(Defs.t("%s · sede in %s · dal %d al %s · difficoltà %s") % [rep.get("company", ""), rep.get("country", ""), int(rep.get("start_year", 0)), rep.get("end", ""), rep.get("difficulty", "")], 13, UI.FAINT))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	v.add_child(g)
	var cards := [
		["Clienti", Defs.fmt_int(rep.get("subs", 0.0)), Defs.t("quota nel mercato nazionale %s") % Defs.fmt_pct(rep.get("share", 0.0))],
		["Copertura nazionale", Defs.fmt_pct(rep.get("cov", 0.0)), Defs.t("qualità del servizio %s") % Defs.fmt_pct(rep.get("quality", 0.0), 0)],
		["Rete", Defs.t("%s siti") % Defs.fmt_int(rep.get("sites", 0)), Defs.t("in %d paesi") % int(rep.get("markets", 1))],
		["Consiglio di amministrazione", "%d / 100" % int(rep.get("board", 0.0)), Defs.t("obiettivi raggiunti %d su %d") % [int(rep.get("goals_met", 0)), int(rep.get("goals_total", 0))]],
	]
	for c in cards:
		var k := UI.kpi(c[0], c[1], c[2])
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(k)
	var row := UI.hbox(10)
	v.add_child(row)
	row.add_child(UI.spacer())
	var b := UI.accent_button("Torna al menu", func(): done.emit())
	b.custom_minimum_size = Vector2(220, 44)
	row.add_child(b)


static func _grade_color(g: String) -> Color:
	match g:
		"S":
			return Color("#ffd166")
		"A", "B":
			return UI.GREEN
		"C", "D":
			return UI.AMBER
	return UI.RED
