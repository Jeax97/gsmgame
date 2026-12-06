extends Control
## Notiziario: registro eventi.

var screen
var _v: VBoxContainer
var _filter := "all"

const FILTERS := [["all", "Tutto"], ["market", "Mercato e concorrenza"], ["net", "Rete"], ["money", "Finanza"], ["alert", "Avvisi"]]
const CAT := {"comp": "market", "tech": "market", "spectrum": "market", "info": "market", "build": "net", "ok": "net",
	"money": "money", "warn": "alert", "danger": "alert", "hint": "alert"}


func _ready() -> void:
	_v = UI.page(self)


func refresh() -> void:
	UI.clear(_v)
	UI.header(_v, "Notizie e registro eventi", "Gli ultimi 400 eventi della tua società e del settore")
	var fh := UI.hbox(6)
	_v.add_child(fh)
	for f in FILTERS:
		var b := Button.new()
		b.text = f[1]
		b.toggle_mode = true
		b.button_pressed = f[0] == _filter
		b.pressed.connect(func():
			_filter = f[0]
			refresh())
		fh.add_child(b)
	var p := UI.panel(UI.PANEL2, 14)
	_v.add_child(p)
	var v := UI.vbox(6)
	p.add_child(v)
	var colors := {"danger": UI.RED, "warn": UI.AMBER, "ok": UI.GREEN, "spectrum": UI.VIOLET, "tech": UI.VIOLET, "hint": UI.ACCENT, "money": UI.BLUE, "build": UI.TEXT, "info": UI.TEXT, "comp": Color("#ff8fab")}
	var n := 0
	for e in Game.logs:
		if _filter != "all" and CAT.get(e["kind"], "market") != _filter:
			continue
		n += 1
		if n > 150:
			break
		var h := UI.hbox(14)
		var d := UI.mono(e["date"], 12, UI.FAINT)
		d.custom_minimum_size = Vector2(100, 0)
		h.add_child(d)
		var dot := UI.label("●", 10, colors.get(e["kind"], UI.TEXT))
		h.add_child(dot)
		var t := UI.label(e["text"], 13, colors.get(e["kind"], UI.TEXT))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		v.add_child(h)
