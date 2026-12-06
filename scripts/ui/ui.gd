class_name UI
extends RefCounted
## Tema grafico e costruttori di widget.

const BG := Color("#0d1117")
const PANEL := Color("#131a23")
const PANEL2 := Color("#18212c")
const PANEL3 := Color("#1e2935")
const BORDER := Color("#263243")
const TEXT := Color("#d6dde6")
const DIM := Color("#8592a3")
const FAINT := Color("#5a6676")
const ACCENT := Color("#3fd0c9")
const AMBER := Color("#f0b429")
const RED := Color("#e5484d")
const GREEN := Color("#46a758")
const VIOLET := Color("#c77dff")
const BLUE := Color("#4fa3e0")

static var font_regular: Font
static var font_semibold: Font
static var font_bold: Font
static var font_mono: Font
static var font_mono_medium: Font
static var _theme: Theme


static func _load_font(path: String) -> Font:
	# il font importato è l'unico presente nelle build esportate (il .woff2 grezzo non viene incluso)
	var res := load(path) as FontFile
	if res == null:
		return ThemeDB.fallback_font
	var f := res.duplicate() as FontFile
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


static func sb(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 4, pad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	font_regular = _load_font("res://assets/fonts/ibm-plex-sans-latin-400-normal.woff2")
	font_semibold = _load_font("res://assets/fonts/ibm-plex-sans-latin-600-normal.woff2")
	font_bold = _load_font("res://assets/fonts/ibm-plex-sans-latin-700-normal.woff2")
	font_mono = _load_font("res://assets/fonts/ibm-plex-mono-latin-400-normal.woff2")
	font_mono_medium = _load_font("res://assets/fonts/ibm-plex-mono-latin-500-normal.woff2")
	var t := Theme.new()
	t.default_font = font_regular
	t.default_font_size = 14
	# Label
	t.set_color("font_color", "Label", TEXT)
	# Panel
	t.set_stylebox("panel", "Panel", sb(PANEL, BORDER, 1, 6))
	t.set_stylebox("panel", "PanelContainer", sb(PANEL, BORDER, 1, 6, 12))
	# Button
	t.set_stylebox("normal", "Button", sb(PANEL3, BORDER, 1, 5, 12))
	t.set_stylebox("hover", "Button", sb(Color("#253345"), Color("#34465c"), 1, 5, 12))
	t.set_stylebox("pressed", "Button", sb(Color("#1b3b40"), ACCENT, 1, 5, 12))
	t.set_stylebox("hover_pressed", "Button", sb(Color("#1f4549"), ACCENT, 1, 5, 12))
	t.set_stylebox("disabled", "Button", sb(Color("#151c25"), Color("#1e2733"), 1, 5, 12))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_hover_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", FAINT)
	t.set_font("font", "Button", font_semibold)
	t.set_font_size("font_size", "Button", 13)
	# LineEdit / SpinBox
	t.set_stylebox("normal", "LineEdit", sb(Color("#0f151d"), BORDER, 1, 4, 8))
	t.set_stylebox("focus", "LineEdit", sb(Color("#0f151d"), ACCENT, 1, 4, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.3))
	t.set_font("font", "LineEdit", font_mono)
	# OptionButton
	t.set_stylebox("normal", "OptionButton", sb(PANEL3, BORDER, 1, 5, 10))
	t.set_stylebox("hover", "OptionButton", sb(Color("#253345"), Color("#34465c"), 1, 5, 10))
	t.set_stylebox("pressed", "OptionButton", sb(Color("#1b3b40"), ACCENT, 1, 5, 10))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	# PopupMenu
	t.set_stylebox("panel", "PopupMenu", sb(PANEL2, BORDER, 1, 4, 6))
	t.set_stylebox("hover", "PopupMenu", sb(Color("#1f3442"), Color(0, 0, 0, 0), 0, 3, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", ACCENT)
	# CheckBox
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_pressed_color", "CheckBox", ACCENT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	# Slider
	var grab := sb(ACCENT, Color(0, 0, 0, 0), 0, 7)
	t.set_stylebox("slider", "HSlider", sb(Color("#0f151d"), BORDER, 1, 3, 2))
	t.set_stylebox("grabber_area", "HSlider", sb(Color(ACCENT, 0.55), Color(0, 0, 0, 0), 0, 3, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", sb(Color(ACCENT, 0.75), Color(0, 0, 0, 0), 0, 3, 2))
	# ScrollContainer / ScrollBar
	t.set_stylebox("scroll", "VScrollBar", sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 2))
	t.set_stylebox("grabber", "VScrollBar", sb(Color("#2a3646"), Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", sb(Color("#36465a"), Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber_pressed", "VScrollBar", sb(ACCENT, Color(0, 0, 0, 0), 0, 3, 3))
	# Tooltip
	t.set_stylebox("panel", "TooltipPanel", sb(Color("#0b1016"), ACCENT, 1, 4, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	# Separator
	var sep := StyleBoxLine.new()
	sep.color = BORDER
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	var sepv := StyleBoxLine.new()
	sepv.color = BORDER
	sepv.thickness = 1
	sepv.vertical = true
	t.set_stylebox("separator", "VSeparator", sepv)
	# RichTextLabel
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font_regular)
	t.set_font("bold_font", "RichTextLabel", font_semibold)
	t.set_font("mono_font", "RichTextLabel", font_mono)
	t.set_font_size("normal_font_size", "RichTextLabel", 13)
	t.set_font_size("bold_font_size", "RichTextLabel", 13)
	t.set_font_size("mono_font_size", "RichTextLabel", 12)
	_theme = t
	return t


# ------------------------------------------------------------------ builders

static func label(text: String, size := 14, color := TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	return l


static func title(text: String, size := 20) -> Label:
	return label(text, size, TEXT, font_semibold)


static func caption(text: String) -> Label:
	var l := label(Defs.t(text).to_upper(), 11, DIM, font_semibold)
	return l


static func mono(text: String, size := 14, color := TEXT) -> Label:
	return label(text, size, color, font_mono_medium)


static func hbox(sep := 8) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


static func vbox(sep := 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


static func panel(bg := PANEL, pad := 12, border := BORDER, radius := 6) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, border, 1 if border.a > 0.0 else 0, radius, pad))
	return p


static func button(text: String, cb: Callable = Callable(), tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(func(): Game.play_sfx("click"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func accent_button(text: String, cb: Callable = Callable(), color := ACCENT) -> Button:
	var b := button(text, cb)
	b.add_theme_stylebox_override("normal", sb(Color(color, 0.18), color, 1, 5, 14))
	b.add_theme_stylebox_override("hover", sb(Color(color, 0.30), color, 1, 5, 14))
	b.add_theme_stylebox_override("pressed", sb(Color(color, 0.45), color, 1, 5, 14))
	b.add_theme_color_override("font_color", color.lightened(0.25))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	return b


static func spacer(h := true) -> Control:
	var c := Control.new()
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func gap(px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	return c


static func hsep() -> HSeparator:
	return HSeparator.new()


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## Riquadro KPI: etichetta piccola + valore grande + sottotesto.
static func kpi(caption_text: String, value: String, sub := "", color := TEXT) -> PanelContainer:
	var p := panel(PANEL2, 12)
	var v := vbox(2)
	p.add_child(v)
	v.add_child(caption(caption_text))
	var val := mono(value, 22, color)
	val.name = "Value"
	v.add_child(val)
	if sub != "":
		var s := label(sub, 12, DIM)
		s.name = "Sub"
		v.add_child(s)
	return p


static func dbm_color(v: float) -> Color:
	if v >= -70.0:
		return Color("#1a9850")
	if v >= -80.0:
		return Color("#66bd63")
	if v >= -90.0:
		return Color("#d9ef8b")
	if v >= -100.0:
		return Color("#fee08b")
	if v >= -106.0:
		return Color("#fc8d59")
	return Color("#d73027")


static func util_color(u: float) -> Color:
	if u < 0.5:
		return GREEN
	if u < 0.75:
		return Color("#a3c94a")
	if u < 0.9:
		return AMBER
	return RED


## Pagina scorrevole con margini: restituisce il contenitore verticale del contenuto.
static func page(parent: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, 22)
	sc.add_child(m)
	var v := vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(v)
	return v


## Intestazione di pagina: titolo + sottotitolo.
static func header(parent: Control, t: String, sub: String) -> void:
	var v := vbox(2)
	v.add_child(title(t, 24))
	if sub != "":
		v.add_child(label(sub, 13, DIM))
	parent.add_child(v)


## Riga di tabella con colonne a larghezza fissa.
static func table_row(cells: Array, widths: Array, header_row := false, colors: Array = []) -> HBoxContainer:
	var h := hbox(10)
	for i in cells.size():
		var l: Label
		if header_row:
			l = label(Defs.t(String(cells[i])).to_upper(), 10, FAINT, font_semibold)
		else:
			var col: Color = colors[i] if i < colors.size() and colors[i] != null else TEXT
			l = label(str(cells[i]), 13, col, font_mono if i > 0 else font_regular)
		l.custom_minimum_size = Vector2(widths[i], 0)
		l.clip_text = true
		if i > 0 and i < cells.size() - 1 or (i > 0 and str(cells[i]).length() < 14):
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)
	return h
