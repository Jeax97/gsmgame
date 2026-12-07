extends Control
## Pannello spettro: bande disponibili, assegnazioni, aste.

var screen
var _v: VBoxContainer


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	UI.clear(_v)
	var cid: int = screen.cid
	var mk: CountryMarket = Game.ensure_market(cid)
	UI.header(_v, Defs.t("Spettro radio — %s") % mk.name, "Licenze per banda: i blocchi FDD sono coppie downlink/uplink, i blocchi TDD sono condivisi.")
	if not mk.entered:
		var p := UI.panel(Color("#2a2112"), 12, UI.AMBER)
		p.add_child(UI.label(Defs.t("Non hai la licenza di operatore in %s: puoi consultare lo spettro ma non acquistarlo (vedi Espansione).") % mk.name, 13, UI.AMBER))
		_v.add_child(p)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	_v.add_child(g)
	for b in Defs.BANDS:
		var bd: Dictionary = Defs.BANDS[b]
		g.add_child(_band_card(mk, b, bd))


func _band_card(mk: CountryMarket, b: String, bd: Dictionary) -> Control:
	var p := UI.panel(UI.PANEL2, 14)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.vbox(6)
	p.add_child(v)
	var t: String = bd["tech"]
	var h := UI.hbox(8)
	h.add_child(UI.label(t, 13, Defs.TECHS[t]["color"], UI.font_bold))
	h.add_child(UI.title(bd["label"], 17))
	h.add_child(UI.spacer())
	var yr := mk.band_year(b)
	var status := ""
	var sc := UI.DIM
	if Game.year < yr:
		status = Defs.t("disponibile dal %d") % yr
	elif mk.auctions.has(b):
		status = "ASTA IN CORSO"
		sc = UI.VIOLET
	else:
		status = Defs.t("assegnata")
	h.add_child(UI.label(status, 11, sc, UI.font_semibold))
	v.add_child(h)
	var mhz: float = bd["mhz"]
	var info := Defs.t("%s MHz · %s · blocchi da %s MHz") % [Defs.fmt_int(mhz), bd["duplex"], Defs.fmt_int(bd["block_mhz"])]
	if bd.has("refarm"):
		info = Defs.t("Refarming: usa lo spettro %s già posseduto") % Defs.BANDS[bd["refarm"]]["label"]
	v.add_child(UI.label(info, 12, UI.DIM))
	if bd.has("refarm"):
		var own := int(mk.holdings["player"].get(bd["refarm"], 0))
		v.add_child(UI.label(Defs.t("Tuoi blocchi utilizzabili: %d (%s MHz)") % [own, Defs.fmt_int(own * float(Defs.BANDS[bd["refarm"]]["block_mhz"]))], 12, UI.TEXT))
		return p
	# barra di occupazione per operatore
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 22)
	var total := mk.band_blocks(b)
	var segs := []
	for op in mk.holdings:
		var n := int(mk.holdings[op].get(b, 0))
		if n > 0:
			segs.append([n, mk.op_color(op), mk.op_name(op)])
	bar.draw.connect(func():
		var w := bar.size.x
		var x := 0.0
		for i in total:
			bar.draw_rect(Rect2(i * w / total + 1, 0, w / total - 2, 22), Color("#0f151d"))
		for s in segs:
			var sw: float = w * s[0] / total
			for i in s[0]:
				bar.draw_rect(Rect2(x + i * w / total + 1, 0, w / total - 2, 22), s[1])
			x += sw)
	v.add_child(bar)
	var leg := UI.hbox(10)
	for s in segs:
		leg.add_child(UI.label("■ %s %d" % [s[2], s[0]], 11, s[1]))
	leg.add_child(UI.spacer())
	leg.add_child(UI.label(Defs.t("liberi: %d/%d") % [mk.blocks_free(b), total], 11, UI.DIM, UI.font_mono))
	v.add_child(leg)
	if Game.year >= yr and mk.blocks_free(b) > 0:
		var row := UI.hbox(8)
		var price := mk.band_price(b, Game.year_f())
		row.add_child(UI.label("Prezzo per blocco", 12, UI.DIM))
		row.add_child(UI.mono(Defs.fmt_money(price), 14, UI.TEXT))
		row.add_child(UI.spacer())
		var btn := UI.accent_button("Acquista 1 blocco", func():
			Game.buy_spectrum(mk.cid, b, 1)
			refresh())
		btn.disabled = not mk.entered
		row.add_child(btn)
		v.add_child(row)
	return p
