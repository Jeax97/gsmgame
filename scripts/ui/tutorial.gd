extends PanelContainer
## Tutorial guidato: passi con condizioni di completamento verificate sullo stato di gioco.

var screen
var _step := 0
var _title: Label
var _body: Label
var _prog: Label
var _next: Button
var _steps: Array = []
var _blink := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.sb(Color(0.06, 0.10, 0.13, 0.97), UI.ACCENT, 1, 8, 16))
	custom_minimum_size = Vector2(400, 0)
	var v := UI.vbox(8)
	add_child(v)
	var h := UI.hbox(8)
	v.add_child(h)
	h.add_child(UI.label("TUTORIAL", 11, UI.ACCENT, UI.font_semibold))
	_prog = UI.mono("", 11, UI.FAINT)
	h.add_child(_prog)
	h.add_child(UI.spacer())
	var x := UI.button("Salta", _close, "Chiudi il tutorial (riattivabile dalle impostazioni)")
	x.custom_minimum_size = Vector2(0, 22)
	h.add_child(x)
	_title = UI.label("", 17, UI.TEXT, UI.font_semibold)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_body = UI.label("", 13, UI.DIM)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(368, 0)
	v.add_child(_body)
	var r := UI.hbox(8)
	v.add_child(r)
	r.add_child(UI.spacer())
	_next = UI.accent_button("Avanti", _advance)
	r.add_child(_next)
	_steps = _make_steps()
	_show()


func _make_steps() -> Array:
	var cid: int = Game.home_cid
	var mk: CountryMarket = Game.market(cid)
	return [
		{"t": Defs.t("Benvenuto in %s") % Game.company["name"], "tab": "",
			"b": Defs.t("Sei l'amministratore delegato di un nuovo operatore mobile in %s. In alto vedi cassa, debito, clienti, ricavi e la fiducia del consiglio di amministrazione. Il tempo è in pausa: lo avvii con i pulsanti velocità o con la barra spaziatrice.") % mk.name},
		{"t": "1. Acquista spettro", "tab": "spectrum",
			"b": "Senza frequenze non puoi trasmettere. Apri la scheda Spettro e acquista almeno un blocco GSM 900 (ottima copertura) o DCS 1800 (più capacità, celle più piccole).",
			"done": func(): return mk.holdings["player"].values().any(func(n): return int(n) > 0)},
		{"t": "2. Costruisci il primo sito", "tab": "map",
			"b": "Nella Mappa scegli lo strumento «Traliccio macro» e clicca su una grande città. Il segnale viene calcolato sul terreno reale: colline e montagne creano zone d'ombra. Il sito entra in servizio dopo permessi e lavori.",
			"done": func(): return Game.sites.size() > 0},
		{"t": "3. Fai scorrere il tempo", "tab": "",
			"b": "Premi ▶ (o 1, 2, 3 per le velocità). Mentre i siti si costruiscono, piazzane altri nelle città principali: la copertura della popolazione è ciò che porta clienti.",
			"done": func(): return Game.sites.any(func(s): return s["build_left"] <= 0)},
		{"t": "4. Le tue offerte", "tab": "offers",
			"b": "Nella scheda Offerte hai un piano di partenza. Ogni segmento (giovani, famiglie, business) valuta prezzo, minuti, dati, copertura, qualità e notorietà del marchio. Crea un'offerta per ciascun segmento.",
			"done": func(): return mk.player_offers().size() >= 2},
		{"t": "5. Fatti conoscere", "tab": "finance",
			"b": "Nessuno compra da un marchio sconosciuto. In Finanze imposta un budget marketing mensile: aumenta la notorietà, ma pesa sull'EBITDA.",
			"done": func(): return mk.marketing_budget > 0.0},
		{"t": "6. Capacità della rete", "tab": "network",
			"b": "Ogni settore GSM ha un numero limitato di TRX (8 canali ciascuno) dimensionati con la formula di Erlang B. Quando il carico supera il 90% le chiamate vengono bloccate e la qualità crolla. In Rete trovi «Potenzia capacità»; nella Mappa puoi aggiungere TRX o sectorizzare un singolo sito."},
		{"t": "7. Il consiglio di amministrazione", "tab": "board",
			"b": "Ogni anno il CdA fissa degli obiettivi. Raggiungerli aumenta la fiducia; se scende a zero vieni sostituito. Alla fine del mandato riceverai una valutazione basata sul valore d'impresa."},
		{"t": "Buon lavoro!", "tab": "",
			"b": "Nuove tecnologie (UMTS, LTE, 5G) e aste di frequenze arriveranno negli anni; i concorrenti reagiranno. Quando il mercato nazionale è solido, espanditi all'estero dalla scheda Espansione. Premi F1 per la guida."},
	]


func _show() -> void:
	var st: Dictionary = _steps[_step]
	_title.text = st["t"]
	_body.text = st["b"]
	_prog.text = "%d/%d" % [_step + 1, _steps.size()]
	var has_cond := st.has("done")
	_next.text = "Fine" if _step == _steps.size() - 1 else ("In attesa…" if has_cond else "Avanti")
	_next.disabled = has_cond
	_highlight(String(st.get("tab", "")))
	reset_size()


func _highlight(tab: String) -> void:
	if screen == null:
		return
	for k in screen._nav_btns:
		screen._nav_btns[k].modulate = Color.WHITE
	if tab != "" and screen._nav_btns.has(tab):
		screen._nav_btns[tab].modulate = Color(1.4, 1.4, 0.7)


func _process(delta: float) -> void:
	var par := get_parent() as Control
	if par:
		size = Vector2(400, get_combined_minimum_size().y)
		position = par.size - size - Vector2(24, 24)
	var st: Dictionary = _steps[_step]
	_blink += delta
	if screen and st.get("tab", "") != "" and screen._nav_btns.has(st["tab"]):
		var k := 0.5 + 0.5 * sin(_blink * 5.0)
		screen._nav_btns[st["tab"]].modulate = Color.WHITE.lerp(Color(1.6, 1.5, 0.6), k)
	if st.has("done") and _next.disabled and st["done"].call():
		_next.disabled = false
		_next.text = "Avanti ✓"


func _advance() -> void:
	if _step >= _steps.size() - 1:
		_close()
		return
	_step += 1
	_show()


func _close() -> void:
	_highlight("")
	queue_free()
