extends Control
## Consiglio di amministrazione: fiducia, obiettivi dell'anno, storico.

var screen
var _v: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func _mood_color(c: float) -> Color:
	if c >= 60.0:
		return UI.GREEN
	if c >= 35.0:
		return UI.AMBER
	return UI.RED


func refresh() -> void:
	UI.clear(_v)
	var b: Board = Game.board
	UI.header(_v, "Consiglio di amministrazione", "Gli azionisti fissano obiettivi annuali: raggiungerli aumenta la fiducia, mancarli la riduce. A zero vieni sostituito.")
	# fiducia
	var p := UI.panel(UI.PANEL2, 16)
	_v.add_child(p)
	var pv := UI.vbox(10)
	p.add_child(pv)
	var h := UI.hbox(16)
	pv.add_child(h)
	var col := _mood_color(b.confidence)
	var lv := UI.vbox(0)
	lv.add_child(UI.caption("Fiducia nel management"))
	lv.add_child(UI.mono("%d / 100" % int(round(b.confidence)), 30, col))
	h.add_child(lv)
	h.add_child(UI.gap(20))
	var mv := UI.vbox(0)
	mv.add_child(UI.caption("Umore del CdA"))
	mv.add_child(UI.label(b.mood(), 22, col, UI.font_semibold))
	h.add_child(mv)
	h.add_child(UI.spacer())
	var met := b.past.filter(func(g): return g["met"]).size()
	var sv := UI.vbox(0)
	sv.add_child(UI.caption("Obiettivi raggiunti / mancati"))
	sv.add_child(UI.mono("%d / %d" % [met, b.past.size() - met], 22))
	h.add_child(sv)
	pv.add_child(_bar(b.confidence / 100.0, col, 14))
	# obiettivi aperti
	var gp := UI.panel(UI.PANEL2, 16)
	_v.add_child(gp)
	var gv := UI.vbox(12)
	gp.add_child(gv)
	gv.add_child(UI.caption(Defs.t("Obiettivi per il %d (scadenza 31 dicembre)") % Game.year))
	if b.goals.is_empty():
		gv.add_child(UI.label("Tutti gli obiettivi dell'anno sono stati raggiunti. Il CdA ne fisserà di nuovi a gennaio.", 13, UI.GREEN))
	for g in b.goals:
		var row := UI.vbox(4)
		var top := UI.hbox(10)
		top.add_child(UI.label(g["label"], 15, UI.TEXT, UI.font_semibold))
		top.add_child(UI.spacer())
		var cur := Board.metric(g["kind"])
		top.add_child(UI.mono("%s  →  %s" % [Board.fmt_metric(g["kind"], cur), Board.fmt_metric(g["kind"], g["target"])], 13, UI.DIM))
		row.add_child(top)
		var pr := b.progress(g)
		row.add_child(_bar(pr, UI.ACCENT if pr < 1.0 else UI.GREEN, 8))
		gv.add_child(row)
	gv.add_child(UI.label(Defs.t("Ogni obiettivo raggiunto: +%d fiducia.  Ogni obiettivo mancato: −%d.  Perdite operative dopo il terzo anno erodono la fiducia ogni mese.") % [int(Board.MET_BONUS), int(Board.MISS_PENALTY * Game.diff("board"))], 12, UI.FAINT))
	# storico
	if b.past.size() > 0:
		var hp := UI.panel(UI.PANEL2, 14)
		_v.add_child(hp)
		var hv := UI.vbox(4)
		hp.add_child(hv)
		hv.add_child(UI.caption("Storico obiettivi"))
		var w := [560, 80, 180, 160]
		hv.add_child(UI.table_row(["Obiettivo", "Anno", "Risultato", "Esito"], w, true))
		for g in b.past.slice(0, 20):
			var esito := "Raggiunto" if g["met"] else ("Mancato di poco" if g.get("near", false) else "Mancato")
			hv.add_child(UI.table_row([Defs.t(g["label"]), str(int(g["year"])), Board.fmt_metric(g["kind"], g["final"]), esito],
				w, false, [UI.TEXT, UI.FAINT, UI.DIM, UI.GREEN if g["met"] else (UI.AMBER if g.get("near", false) else UI.RED)]))


func _bar(frac: float, col: Color, hgt: int) -> Control:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, hgt)
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color("#0f151d"))
		bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * clampf(frac, 0.0, 1.0), bar.size.y)), col))
	return bar
