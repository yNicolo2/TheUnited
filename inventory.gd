extends RefCounted
# Backpack: a clean list on the left, a preview of the selected item on the right, and a CRAFT tab.
# The six hotbar cells (hotbar.gd) are inventory slots hot_start..hot_start+5, so drag,
# swap, shift + click and the pad cursor use one code path for both.
# Built by ui.gd, which passes itself in as "ui".

const UI := preload("res://Scripts/ui.gd")
const ItemIcons := preload("res://Scripts/item_icons.gd")
const PICKUP_SCRIPT := preload("res://Scripts/pickup.gd")

const INV_WIDTH: float = 400.0        # must match CARD_W in hotbar.gd
const INV_ALPHA: float = 0.8          # 20% transparent card
const INV_MARGIN: float = 20.0
const BACKPACK_SLOTS: int = 10
const HOT_COUNT: int = 6              # must match COUNT in hotbar.gd
const ROW_H: float = 30.0
const ROW_GAP: int = 3
const BODY_H: float = 327.0           # 10 rows: 10 * 30 + 9 * 3
const LIST_W: float = 196.0
const PREVIEW_W: float = 146.0
const ROW_ICON: float = 18.0
const PREVIEW_ICON: float = 84.0
const TAB_W: float = 96.0
const TAB_H: float = 28.0
const BACKPACK_TAB: int = 0
const CRAFT_TAB: int = 1
const TAB_COUNT: int = 2
const GHOST_SIZE: float = 40.0
const FLY_TIME: float = 0.34

const ITEM_DB: Dictionary = {
	"WATER": {"color": Color(0.5, 0.3, 0.15), "w": 0.5, "desc": "Water in a metal canteen."},
	"BOTTLE": {"color": Color(0.25, 0.4, 0.55), "w": 0.3, "desc": "Glass bottle. Empty."},
	"RATION": {"color": Color(0.45, 0.45, 0.3), "w": 0.4, "desc": "Sealed food pack."},
	"BAG": {"color": Color(0.35, 0.3, 0.22), "w": 1.2, "desc": "Canvas backpack."},
	"HERBS": {"color": Color(0.2, 0.42, 0.2), "w": 0.1, "desc": "A bundle of dried herbs."},
	"MAG": {"color": Color(0.22, 0.26, 0.18), "w": 0.3, "desc": "Spare magazine."},
	"KIT": {"color": Color(0.5, 0.5, 0.55), "w": 0.6, "desc": "First aid kit."},
	"KNIFE": {"color": Color(0.62, 0.62, 0.62), "w": 0.2, "desc": "Folding knife."},
	"LIGHTER": {"color": Color(0.25, 0.25, 0.25), "w": 0.02, "desc": "Metal lighter."},
}

# items placed in the backpack when the game starts (the first slots, in order)
const START_ITEMS: Array = ["WATER", "BOTTLE", "RATION", "HERBS", "MAG", "KIT", "KNIFE", "LIGHTER"]

# needs: [item name, amount, consumed]. consumed = false means a tool (not used up).
const RECIPES: Array = [
	{"result": "KIT", "desc": "Herbs wrapped tight, with a strip cut from the cloth.",
		"needs": [["HERBS", 2, true], ["KNIFE", 1, false]]},
	{"result": "WATER", "desc": "Boil the bottle over a small fire.",
		"needs": [["BOTTLE", 1, true], ["LIGHTER", 1, false]]},
	{"result": "RATION", "desc": "A warm meal from what you have.",
		"needs": [["HERBS", 2, true], ["WATER", 1, true]]},
]

var ui
var open: bool = false
var hot_start: int = BACKPACK_SLOTS     # first hotbar index in items / slot_panels
var panel: PanelContainer
var weight_label: Label
var tab_btns: Array = []
var tab_bumper_l: Label
var tab_bumper_r: Label
var body: HBoxContainer
var list_box: VBoxContainer             # backpack rows
var craft_list: VBoxContainer           # recipe buttons
var recipe_btns: Array = []
var preview_icon: TextureRect
var preview_name: Label
var preview_meta: Label
var preview_desc: Label
var preview_btn: Button
var footer: HFlowContainer
var footer_key: String = ""
var ctx_panel: PanelContainer
var ctx_title: Label
var ctx_slot: int = -1
var slide_tween: Tween
var fade_tween: Tween

var items: Array = []           # item dictionary or null, backpack then hotbar
var slot_panels: Array = []     # Control per index (rows, then hotbar panels)
var slot_icons: Array = []      # TextureRect per index
var slot_names: Array = []      # Label per backpack row (null for hotbar cells)
var slot_weights: Array = []    # Label per backpack row (null for hotbar cells)
var tab: int = BACKPACK_TAB
var cursor: int = 0
var selected_slot: int = -1
var drag_from: int = -1
var drop_hi: int = -1
var flash_idx: int = -1
var recipe_idx: int = 0

func setup(owner) -> void:
	ui = owner
	hot_start = BACKPACK_SLOTS
	var total: int = hot_start + HOT_COUNT
	items.resize(total)
	slot_panels.resize(total)
	slot_icons.resize(total)
	slot_names.resize(total)
	slot_weights.resize(total)
	for i in START_ITEMS.size():
		items[i] = make_item(str(START_ITEMS[i]))
	_build_panel()
	_bind_hotbar()
	_build_ctx()
	_set_tab(BACKPACK_TAB, 0)

# ---------- DATA HELPERS ----------
func make_item(n: String) -> Dictionary:
	var d: Dictionary = ITEM_DB[n].duplicate()
	d["name"] = n
	return d

func _is_hot(idx: int) -> bool:
	return idx >= hot_start

func _free_slots() -> int:
	var c: int = 0
	for it in items:
		if it == null:
			c += 1
	return c

func _count(n: String) -> int:
	var c: int = 0
	for it in items:
		if it != null and str(it["name"]) == n:
			c += 1
	return c

# hotbar access used by hotbar.gd
func hot_item(i: int) -> Variant:
	return items[hot_start + i]

# true when at least one slot is free (ui.gd checks it before stowing a carried item)
func has_room() -> bool:
	return _free_slots() > 0

# returns the slot index used, or -1 when the inventory is full
func add_item(it: Dictionary) -> int:
	var slot: int = items.find(null)
	if slot == -1:
		return -1
	items[slot] = it.duplicate()
	_draw_slot(slot)
	_pop_slot(slot)
	_sync()
	return slot

# ---------- BUILD ----------
func _build_panel() -> void:
	panel = PanelContainer.new()
	var s := UI.flat(Color(UI.PANEL.r, UI.PANEL.g, UI.PANEL.b, INV_ALPHA), Color(UI.LINE.r, UI.LINE.g, UI.LINE.b, 0.7), 1)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 5)
	s.shadow_color = Color(0, 0, 0, 0.45)
	panel.add_theme_stylebox_override("panel", s)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.visible = false
	ui.add_child(panel)

	var m := UI.margin(18, 16, 18, 14)
	panel.add_child(m)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	m.add_child(root)

	var top := HBoxContainer.new()
	var title := UI.label("INVENTORY", 13, UI.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	weight_label = UI.label("0.0 kg", 11, UI.MUTED)
	top.add_child(weight_label)
	root.add_child(top)

	root.add_child(_build_tab_row())
	root.add_child(UI.rule(UI.LINE))

	body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.custom_minimum_size = Vector2(0, BODY_H)
	root.add_child(body)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(LIST_W, 0)
	left.add_theme_constant_override("separation", ROW_GAP)
	body.add_child(left)

	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", ROW_GAP)
	left.add_child(list_box)
	for i in BACKPACK_SLOTS:
		list_box.add_child(_make_row(i))

	craft_list = VBoxContainer.new()
	craft_list.add_theme_constant_override("separation", ROW_GAP)
	craft_list.visible = false
	left.add_child(craft_list)
	for i in RECIPES.size():
		var b := UI.flat_btn("", Callable(self, "_craft_index").bind(i), Vector2(LIST_W, ROW_H), 12, 8)
		craft_list.add_child(b)
		recipe_btns.append(b)

	body.add_child(_build_preview())

	root.add_child(UI.rule(UI.LINE_SOFT))
	footer = HFlowContainer.new()
	footer.add_theme_constant_override("h_separation", 14)
	footer.add_theme_constant_override("v_separation", 6)
	root.add_child(footer)

func _build_tab_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	tab_bumper_l = UI.label("Q", 10, UI.MUTED)
	row.add_child(tab_bumper_l)
	var names: Array = ["BACKPACK", "CRAFT"]
	for i in TAB_COUNT:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = str(names[i])
		b.custom_minimum_size = Vector2(TAB_W, TAB_H)
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func() -> void: _set_tab(i, 1 if i > tab else -1))
		row.add_child(b)
		tab_btns.append(b)
	tab_bumper_r = UI.label("E", 10, UI.MUTED)
	row.add_child(tab_bumper_r)
	return row

# right side: big icon, name, weight, description and (craft tab only) the CRAFT button
func _build_preview() -> PanelContainer:
	var pv := PanelContainer.new()
	pv.custom_minimum_size = Vector2(PREVIEW_W, 0)
	pv.add_theme_stylebox_override("panel", UI.panel_box(UI.PANEL_SOFT, UI.LINE_SOFT, 1, 12))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pv.add_child(v)

	preview_icon = TextureRect.new()
	preview_icon.custom_minimum_size = Vector2(PREVIEW_ICON, PREVIEW_ICON)
	preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(preview_icon)

	preview_name = UI.label("", 13, UI.TEXT)
	preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(preview_name)

	preview_meta = UI.label("", 10, UI.MUTED)
	preview_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(preview_meta)

	preview_desc = UI.label("", 10, UI.MUTED)
	preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(preview_desc)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	preview_btn = Button.new()
	preview_btn.focus_mode = Control.FOCUS_NONE
	preview_btn.custom_minimum_size = Vector2(0, 30)
	preview_btn.add_theme_stylebox_override("normal", UI.field_style())
	preview_btn.add_theme_stylebox_override("hover", UI.lit_box(UI.HOVER_BG, 10))
	preview_btn.add_theme_stylebox_override("disabled", UI.flat(UI.FIELD_BG, UI.LINE_SOFT, 1, 10))
	preview_btn.add_theme_color_override("font_color", UI.TEXT)
	preview_btn.add_theme_color_override("font_disabled_color", UI.MUTED)
	preview_btn.add_theme_font_size_override("font_size", 11)
	preview_btn.pressed.connect(_craft_selected)
	v.add_child(preview_btn)
	return pv

# one backpack row: icon, name, weight. Empty rows are just a faint dash.
func _make_row(idx: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(LIST_W, ROW_H)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set_drag_forwarding(
		Callable(self, "_slot_get_drag").bind(idx),
		Callable(self, "_slot_can_drop").bind(idx),
		Callable(self, "_slot_drop").bind(idx))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(ROW_ICON, ROW_ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)

	var nm := UI.label("", 12, UI.TEXT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(nm)

	var wl := UI.label("", 10, UI.MUTED)
	wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(wl)

	p.mouse_entered.connect(func() -> void: _peek(idx))
	p.gui_input.connect(_slot_gui.bind(idx))

	slot_panels[idx] = p
	slot_icons[idx] = icon
	slot_names[idx] = nm
	slot_weights[idx] = wl
	_draw_slot(idx)
	return p

# the hotbar cells on screen become inventory slots hot_start..hot_start+5
func _bind_hotbar() -> void:
	var hb = ui.hotbar
	for i in HOT_COUNT:
		var idx: int = hot_start + i
		var p: Panel = hb.panel_at(i)
		slot_panels[idx] = p
		slot_icons[idx] = hb.icon_at(i)
		p.set_drag_forwarding(
			Callable(self, "_slot_get_drag").bind(idx),
			Callable(self, "_slot_can_drop").bind(idx),
			Callable(self, "_slot_drop").bind(idx))
		p.mouse_entered.connect(func() -> void: _peek(idx))
		p.gui_input.connect(_slot_gui.bind(idx))
		_draw_slot(idx)

func _build_ctx() -> void:
	ctx_panel = PanelContainer.new()
	ctx_panel.custom_minimum_size = Vector2(150, 0)
	ctx_panel.add_theme_stylebox_override("panel", UI.flat(Color(0.05, 0.055, 0.055, 0.98), UI.LINE, 1))
	ctx_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ctx_panel.visible = false
	ui.add_child(ctx_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	ctx_panel.add_child(v)

	var head := UI.margin(10, 6, 10, 4)
	ctx_title = UI.label("", 9, UI.MUTED)
	head.add_child(ctx_title)
	v.add_child(head)
	v.add_child(UI.rule(UI.LINE))
	v.add_child(UI.flat_btn("Drop to ground", _ctx_drop, Vector2(150, 30), 12, 10))

# ---------- TABS ----------
# dir: -1 comes from the left, 1 from the right, 0 = no animation (first build)
func _set_tab(i: int, dir: int) -> void:
	var next: int = wrapi(i, 0, TAB_COUNT)
	if next == tab and dir != 0:
		return
	tab = next
	selected_slot = -1

	var craft: bool = tab == CRAFT_TAB
	list_box.visible = not craft
	craft_list.visible = craft
	if craft:
		_refresh_craft()
	else:
		_ensure_cursor()

	_style_tabs()
	if dir != 0:
		_pop_tab(tab)
		_fade_view()
	_refresh_slots()
	_sync()
	_update_footer()

func _style_tabs() -> void:
	for k in tab_btns.size():
		var on: bool = k == tab
		var b: Button = tab_btns[k]
		var base := UI.flat(Color(0, 0, 0, 0))
		base.border_width_bottom = 2
		base.border_color = UI.ACCENT if on else Color(0, 0, 0, 0)
		var hov := UI.flat(UI.HOVER_BG)
		hov.border_width_bottom = 2
		hov.border_color = UI.ACCENT if on else Color(0.5, 0.5, 0.48, 0.6)
		b.add_theme_stylebox_override("normal", base)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", hov)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.self_modulate = Color.WHITE if on else Color(0.6, 0.6, 0.58)

func _pop_tab(i: int) -> void:
	var b: Button = tab_btns[i]
	b.pivot_offset = b.size * 0.5
	b.scale = Vector2(1.08, 1.08)
	var tw: Tween = b.create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fade_view() -> void:
	var v: Control = craft_list if tab == CRAFT_TAB else list_box
	v.modulate.a = 0.0
	if fade_tween:
		fade_tween.kill()
	fade_tween = ui.create_tween()
	fade_tween.tween_property(v, "modulate:a", 1.0, 0.2)

# ---------- WEIGHT AND PREVIEW ----------
# keeps the weight and the preview in step with the items
func _sync() -> void:
	if weight_label == null:
		return
	var w: float = 0.0
	for it in items:
		if it != null:
			w += float(it["w"])
	weight_label.text = "%.1f kg" % w
	_update_info()

func _update_info() -> void:
	if preview_name == null:
		return
	if tab == CRAFT_TAB:
		var r: Dictionary = RECIPES[recipe_idx]
		preview_icon.texture = ItemIcons.get_icon(str(r["result"]), ITEM_DB[str(r["result"])]["color"])
		preview_name.text = str(r["result"])
		preview_meta.text = "craft"
		var lines: Array = [str(r.get("desc", "")), ""]
		for need in r["needs"]:
			var s: String = "%s   %d / %d" % [str(need[0]), _count(str(need[0])), int(need[1])]
			if not bool(need[2]):
				s += "   (tool)"
			lines.append(s)
		preview_desc.text = "\n".join(PackedStringArray(lines))
		var can: bool = _can_craft(r)
		preview_btn.visible = true
		preview_btn.disabled = not can
		preview_btn.text = "CRAFT" if can else "MISSING"
		return

	preview_btn.visible = false
	var it = items[cursor]
	if it == null:
		preview_icon.texture = null
		preview_name.text = "EMPTY"
		preview_meta.text = ""
		preview_desc.text = "Nothing in this slot."
		return
	preview_icon.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
	preview_name.text = str(it["name"])
	var meta: String = "%.2f kg" % float(it["w"])
	if selected_slot == cursor:
		meta = "grabbed  -  " + meta
	preview_meta.text = meta
	preview_desc.text = str(ITEM_DB[str(it["name"])].get("desc", ""))

# ---------- FOOTER (key caps: square for keyboard, round for pad) ----------
# rebuilt only when the input mode or the tab changes
func _update_footer() -> void:
	if footer == null:
		return
	var pad: bool = ui.pad_mode
	tab_bumper_l.text = "LB" if pad else "Q"
	tab_bumper_r.text = "RB" if pad else "E"
	var key: String = "%s|%d" % ["pad" if pad else "kb", tab]
	if key == footer_key:
		return
	footer_key = key
	for c in footer.get_children():
		footer.remove_child(c)
		c.queue_free()
	var pairs: Array
	if tab == CRAFT_TAB:
		if pad:
			pairs = [["D-pad", "Choose"], ["A", "Craft"], ["LB / RB", "Tabs"], ["B", "Close"]]
		else:
			pairs = [["Up/Down", "Choose"], ["Enter", "Craft"], ["Q / E", "Tabs"], ["Tab", "Close"]]
	elif pad:
		pairs = [["D-pad", "Move"], ["A", "Grab"], ["X", "Drop"], ["Y", "Options"], ["LB / RB", "Tabs"], ["B", "Close"]]
	else:
		pairs = [["Drag", "Move"], ["Right-click", "Options"], ["Q / E", "Tabs"], ["1-6", "Hotbar"], ["Tab", "Close"]]
	for pr in pairs:
		footer.add_child(_chip_pair(str(pr[0]), str(pr[1])))

func _chip_pair(key_text: String, action: String) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 6)
	pair.add_child(UI.key_chip(key_text, ui.pad_mode))
	var l := UI.label(action, 10, UI.MUTED)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pair.add_child(l)
	return pair

func refresh_hints() -> void:
	_update_footer()

# ---------- SLOTS ----------
# hovering a slot (mouse) moves the cursor there and shows it in the preview
func _peek(idx: int) -> void:
	if not open or tab != BACKPACK_TAB:
		return
	cursor = idx
	_refresh_slots()
	_update_info()

func _draw_slot(idx: int) -> void:
	var it = items[idx]
	var ic: TextureRect = slot_icons[idx]
	ic.visible = it != null
	if it != null:
		ic.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
	if slot_names[idx] != null:
		var nm: Label = slot_names[idx]
		var wl: Label = slot_weights[idx]
		if it == null:
			nm.text = "-"
			nm.add_theme_color_override("font_color", Color(UI.MUTED.r, UI.MUTED.g, UI.MUTED.b, 0.4))
			wl.text = ""
		else:
			nm.text = str(it["name"])
			nm.add_theme_color_override("font_color", UI.TEXT)
			wl.text = "%.1f kg" % float(it["w"])
	_style_slot(idx)

# selected = grabbed; drop_hi / flash = drag target or just-dropped; cursor = where the pointer or pad is
func _style_slot(idx: int) -> void:
	if _is_hot(idx) and not open:
		ui.hotbar.restyle(idx - hot_start)
		return
	var on_cursor: bool = open and tab == BACKPACK_TAB and idx == cursor
	var lit: bool = idx == drop_hi or idx == flash_idx or on_cursor
	var st: StyleBox
	if _is_hot(idx):
		var fill: Color = UI.SLOT_BG
		var border: Color = UI.LINE
		var bw: int = 1
		if lit:
			fill = UI.HOVER_BG
			border = UI.ACCENT
			bw = 2
		if idx == selected_slot:
			fill = Color(0.2, 0.2, 0.19, 1.0)
			border = UI.ACCENT
			bw = 2
		st = UI.panel_box(fill, border, bw, 0)
	else:
		if idx == selected_slot:
			st = UI.lit_box(Color(0.2, 0.2, 0.19, 1.0), 8)
		elif lit:
			st = UI.lit_box(UI.HOVER_BG, 8)
		else:
			st = UI.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8)
	slot_panels[idx].add_theme_stylebox_override("panel", st)

func _refresh_slots() -> void:
	for i in slot_panels.size():
		_style_slot(i)

func _pop_slot(idx: int) -> void:
	var ic: TextureRect = slot_icons[idx]
	ic.pivot_offset = ic.size * 0.5
	ic.scale = Vector2(0.45, 0.45)
	var tw: Tween = ic.create_tween()
	tw.tween_property(ic, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _wobble(idx: int) -> void:
	var ic: TextureRect = slot_icons[idx]
	ic.pivot_offset = ic.size * 0.5
	ic.rotation = 0.22
	var tw: Tween = ic.create_tween()
	tw.tween_property(ic, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

# brief highlight on the slot that was just dropped
func _flash_slot(idx: int) -> void:
	flash_idx = idx
	_style_slot(idx)
	var t: SceneTreeTimer = ui.get_tree().create_timer(0.5)
	t.timeout.connect(func() -> void:
		if flash_idx == idx:
			flash_idx = -1
			_style_slot(idx)
	)

func _set_drop_hi(idx: int) -> void:
	if idx == drop_hi:
		return
	var old: int = drop_hi
	drop_hi = idx
	if old >= 0:
		_style_slot(old)
	if idx >= 0:
		_style_slot(idx)

func _clear_drop_hi() -> void:
	var old: int = drop_hi
	drop_hi = -1
	if old >= 0:
		_style_slot(old)

func _swap(a: int, b: int) -> void:
	var tmp = items[a]
	items[a] = items[b]
	items[b] = tmp
	_draw_slot(a)
	_draw_slot(b)
	_wobble(a)
	_wobble(b)
	_sync()

# swap plus a ghost icon that flies from the source slot to the target
func _fly_swap(from: int, to: int) -> void:
	var moving = items[from]
	var start_pos: Vector2 = slot_panels[from].get_global_rect().get_center()
	var end_pos: Vector2 = slot_panels[to].get_global_rect().get_center()
	_swap(from, to)
	if moving == null:
		return

	var ghost := TextureRect.new()
	ghost.texture = ItemIcons.get_icon(str(moving["name"]), moving["color"])
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ghost.size = Vector2(GHOST_SIZE, GHOST_SIZE)
	ghost.pivot_offset = ghost.size * 0.5
	ghost.scale = Vector2(1.1, 1.1)
	ghost.position = start_pos - ghost.size * 0.5
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(ghost)

	slot_icons[to].modulate.a = 0.0
	var tw: Tween = ghost.create_tween().set_parallel(true)
	tw.tween_property(ghost, "position", end_pos - ghost.size * 0.5, FLY_TIME).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "scale", Vector2.ONE, FLY_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(ghost):
			ghost.queue_free()
		if is_instance_valid(slot_icons[to]):
			slot_icons[to].modulate.a = 1.0
			_pop_slot(to)
	)

func _slot_get_drag(_at_pos: Vector2, idx: int) -> Variant:
	if items[idx] == null:
		return null
	drag_from = idx
	var it: Dictionary = items[idx]

	# drag preview: small card with the icon and the name
	var prev := PanelContainer.new()
	prev.add_theme_stylebox_override("panel", UI.panel_box(Color(0.1, 0.105, 0.1, 0.92), UI.ACCENT, 1, 6))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	prev.add_child(v)
	var ic := TextureRect.new()
	ic.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(36, 36)
	v.add_child(ic)
	var nm := UI.label(str(it["name"]), 9, UI.TEXT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	slot_panels[idx].set_drag_preview(prev)
	call_deferred("_pop_preview", prev)
	return {"from": idx}

func _pop_preview(prev: Control) -> void:
	if not is_instance_valid(prev):
		return
	prev.pivot_offset = prev.size * 0.5
	prev.scale = Vector2(0.8, 0.8)
	var tw: Tween = prev.create_tween()
	tw.tween_property(prev, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _slot_can_drop(_at_pos: Vector2, data: Variant, idx: int) -> bool:
	var ok: bool = data is Dictionary and (data as Dictionary).has("from")
	if ok:
		_set_drop_hi(idx)
	return ok

func _slot_drop(_at_pos: Vector2, data: Variant, idx: int) -> void:
	var from: int = int((data as Dictionary)["from"])
	drag_from = -1
	_clear_drop_hi()
	if from != idx:
		_fly_swap(from, idx)

func _slot_gui(ev: InputEvent, idx: int) -> void:
	if not (ev is InputEventMouseButton) or not ev.is_pressed():
		return
	var mb := ev as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		open_ctx(idx, ui.get_viewport().get_mouse_position())
	elif mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed:
		_quick_move(idx)

# shift + click: move to the first free slot of the other section (backpack <-> hotbar)
func _quick_move(idx: int) -> void:
	if items[idx] == null:
		return
	var lo: int = 0
	var hi: int = hot_start - 1
	if not _is_hot(idx):
		lo = hot_start
		hi = hot_start + HOT_COUNT - 1
	var target: int = -1
	for j in range(lo, hi + 1):
		if items[j] == null:
			target = j
			break
	if target == -1:
		ui.toast("No room", "That section is full")
		ui.rumble(0.05, 0.1, 0.1)
		return
	if selected_slot == idx:
		selected_slot = -1
	_fly_swap(idx, target)
	_refresh_slots()
	_update_info()

# ---------- ITEM ACTIONS ----------
func drop_slot(idx: int) -> void:
	if idx < 0 or items[idx] == null:
		return
	var it: Dictionary = items[idx]
	_spawn_drop(it)
	ui.rumble(0.1, 0.18, 0.1)
	ui.toast("Dropped (%s)" % str(it["name"]), "Pick it up again with %s" % ("X" if ui.pad_mode else "F"))
	_flash_slot(idx)
	if selected_slot == idx:
		selected_slot = -1
	var ic: TextureRect = slot_icons[idx]
	ic.pivot_offset = ic.size * 0.5
	var tw: Tween = ic.create_tween().set_parallel(true)
	tw.tween_property(ic, "modulate:a", 0.0, 0.14)
	tw.tween_property(ic, "scale", Vector2(0.4, 0.4), 0.14)
	tw.chain().tween_callback(func() -> void:
		items[idx] = null
		ic.scale = Vector2.ONE
		ic.modulate.a = 1.0
		_draw_slot(idx)
		_sync()
	)

func _spawn_drop(it: Dictionary) -> void:
	var player = ui.player
	if player == null:
		return
	var pk = RigidBody3D.new()
	pk.set_script(PICKUP_SCRIPT)
	ui.get_parent().add_child(pk)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	pk.setup(it.duplicate(), player.global_position + fwd * 0.9 + Vector3.UP * 0.9, fwd * 1.4 + Vector3.UP * 1.2)
	_swap_pickup_model(pk, str(it["name"]))

# uses the model set for this item in the Inspector (UI node, groups per item)
func _swap_pickup_model(pk: Node, item_name: String) -> void:
	var info: Dictionary = ui.get_item_model(item_name)
	if info.is_empty():
		return
	var scene: PackedScene = info["model"]
	for c in pk.get_children():
		if c is MeshInstance3D:
			c.queue_free()
	var model: Node3D = scene.instantiate() as Node3D
	if model == null:
		return
	model.scale = Vector3.ONE * float(info["scale"])
	model.position = info["offset"]
	pk.add_child(model)
	_fit_collision(pk, model)

# the collision box follows the real size of the model, not the default cube
func _fit_collision(pk: Node, model: Node3D) -> void:
	var box: AABB = _model_aabb(model, model.transform)
	if box.size.length() <= 0.0001:
		return
	for c in pk.get_children():
		if c is CollisionShape3D:
			var shape := BoxShape3D.new()
			shape.size = Vector3(maxf(box.size.x, 0.04), maxf(box.size.y, 0.04), maxf(box.size.z, 0.04))
			c.shape = shape
			c.position = box.get_center()

# box that holds every mesh under node, in the pickup's coordinates
func _model_aabb(node: Node3D, xf: Transform3D) -> AABB:
	var box := AABB()
	var has: bool = false
	if node is MeshInstance3D:
		box = xf * (node as MeshInstance3D).get_aabb()
		has = true
	for c in node.get_children():
		if c is Node3D:
			var child := c as Node3D
			var sub: AABB = _model_aabb(child, xf * child.transform)
			if sub.size.length() > 0.0:
				box = box.merge(sub) if has else sub
				has = true
	return box

# A / Enter: grab, place or swap. On the CRAFT tab, craft the selected recipe.
func _accept() -> void:
	if tab == CRAFT_TAB:
		_craft_selected()
		return
	if selected_slot == -1:
		if items[cursor] != null:
			selected_slot = cursor
			_pop_slot(cursor)
	elif selected_slot == cursor:
		selected_slot = -1
	else:
		_fly_swap(selected_slot, cursor)
		selected_slot = -1
	_refresh_slots()
	_update_info()

# keys 1-6 while an item is grabbed: put it into that hotbar slot
func _place_in_hot(i: int) -> void:
	if selected_slot == -1:
		return
	var target: int = hot_start + i
	if selected_slot != target:
		_fly_swap(selected_slot, target)
	selected_slot = -1
	cursor = target
	_refresh_slots()
	_update_info()

# D-pad / arrows: move down and up the list, and step between the list and the hotbar
func _move(dx: int, dy: int) -> void:
	if _is_hot(cursor):
		var hi: int = cursor - hot_start
		if dx > 0 and hi == HOT_COUNT - 1:
			cursor = 0
		elif dx != 0:
			cursor = hot_start + clampi(hi + dx, 0, HOT_COUNT - 1)
		elif dy > 0:
			cursor = 0
	else:
		if dx < 0:
			cursor = hot_start + mini(cursor, HOT_COUNT - 1)
		elif dy != 0:
			if dy < 0 and cursor == 0:
				cursor = hot_start
			else:
				cursor = clampi(cursor + dy, 0, BACKPACK_SLOTS - 1)
	_pulse_cursor()
	_refresh_slots()
	_update_info()

func _pulse_cursor() -> void:
	var p: Control = slot_panels[cursor]
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(1.02, 1.02)
	var tw: Tween = p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _ensure_cursor() -> void:
	if tab != BACKPACK_TAB:
		return
	if cursor < 0 or cursor >= hot_start + HOT_COUNT:
		cursor = 0

# ---------- CRAFTING ----------
func _select_recipe(i: int) -> void:
	recipe_idx = i
	_refresh_craft()

# clicking a recipe selects it and crafts it straight away
func _craft_index(i: int) -> void:
	recipe_idx = i
	_craft_selected()

func _can_craft(r: Dictionary) -> bool:
	for need in r["needs"]:
		if _count(str(need[0])) < int(need[1]):
			return false
	return true

func _take(n: String, amount: int) -> void:
	var left: int = amount
	for i in items.size():
		if left <= 0:
			break
		if items[i] != null and str(items[i]["name"]) == n:
			items[i] = null
			_draw_slot(i)
			left -= 1

func _craft_selected() -> void:
	var r: Dictionary = RECIPES[recipe_idx]
	if not _can_craft(r):
		ui.toast("Missing ingredients", "Check the preview")
		ui.rumble(0.05, 0.1, 0.1)
		return
	var consumed: int = 0
	for need in r["needs"]:
		if bool(need[2]):
			consumed += int(need[1])
	if _free_slots() + consumed < 1:
		ui.toast("Inventory full", "Drop something to make room")
		ui.rumble(0.05, 0.1, 0.1)
		return
	for need in r["needs"]:
		if bool(need[2]):
			_take(str(need[0]), int(need[1]))
	add_item(make_item(str(r["result"])))
	ui.toast("Crafted (%s)" % str(r["result"]), "Added to your inventory")
	ui.rumble(0.15, 0.25, 0.1)
	_refresh_craft()

func _refresh_craft() -> void:
	for k in recipe_btns.size():
		var r: Dictionary = RECIPES[k]
		var b: Button = recipe_btns[k]
		var can: bool = _can_craft(r)
		b.text = str(r["result"])
		b.add_theme_color_override("font_color", UI.TEXT if can else UI.MUTED)
		UI.set_base(b, UI.lit_box(UI.HOVER_BG, 8) if k == recipe_idx else UI.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8))
	_update_info()

# ---------- PLACEMENT AND ANIMATION ----------
func place(vp: Vector2, set_x: bool = true) -> void:
	if panel == null:
		return
	var h: float = minf(panel.get_combined_minimum_size().y, vp.y - INV_MARGIN * 2.0)
	panel.size = Vector2(INV_WIDTH, h)
	panel.position.y = maxf((vp.y - h) * 0.5, INV_MARGIN)
	if set_x:
		panel.position.x = (vp.x - INV_WIDTH - INV_MARGIN) if open else (vp.x + 24.0)

func _settle(vp: Vector2) -> void:
	place(vp, false)

func _fade_in(c: Control, delay: float) -> void:
	c.modulate.a = 0.0
	var tw: Tween = c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay)

func _cascade() -> void:
	if tab == CRAFT_TAB:
		_fade_in(craft_list, 0.12)
		return
	for k in BACKPACK_SLOTS:
		_fade_in(slot_panels[k], 0.12 + k * 0.02)
	for k in HOT_COUNT:
		_fade_in(slot_panels[hot_start + k], 0.08 + k * 0.03)

func toggle() -> void:
	open = not open
	close_ctx()
	selected_slot = -1
	ui.menus_changed()

	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	if slide_tween:
		slide_tween.kill()
	slide_tween = ui.create_tween()

	if open:
		_ensure_cursor()
		_refresh_slots()
		_sync()
		_update_footer()
		panel.visible = true
		place(vp, true)
		panel.position.x = vp.x + 24.0
		panel.modulate.a = 0.0
		slide_tween.tween_property(panel, "position:x", vp.x - INV_WIDTH - INV_MARGIN, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		slide_tween.parallel().tween_property(panel, "modulate:a", 1.0, 0.22)
		_cascade()
		call_deferred("_settle", vp)
	else:
		_refresh_slots()
		slide_tween.tween_property(panel, "position:x", vp.x + 24.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		slide_tween.parallel().tween_property(panel, "modulate:a", 0.0, 0.28)
		slide_tween.tween_callback(func() -> void: panel.visible = false)

# ---------- CONTEXT MENU ----------
func has_ctx() -> bool:
	return ctx_panel != null and ctx_panel.visible

func open_ctx(idx: int, at: Vector2) -> void:
	if items[idx] == null:
		return
	ctx_slot = idx
	ctx_title.text = str(items[idx]["name"]).to_lower()
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	ctx_panel.position = Vector2(minf(at.x, vp.x - 170.0), minf(at.y, vp.y - 80.0))
	ctx_panel.visible = true
	ctx_panel.modulate.a = 0.0
	var tw: Tween = ctx_panel.create_tween()
	tw.tween_property(ctx_panel, "modulate:a", 1.0, 0.12)

# pad Y: opens the menu next to the cursor row
func open_ctx_cursor() -> void:
	if items[cursor] == null:
		return
	var r: Rect2 = slot_panels[cursor].get_global_rect()
	open_ctx(cursor, r.position + Vector2(r.size.x * 0.6, r.size.y * 0.6))

func close_ctx() -> void:
	if ctx_panel == null:
		return
	ctx_panel.visible = false
	ctx_slot = -1

func _ctx_drop() -> void:
	var idx: int = ctx_slot
	close_ctx()
	drop_slot(idx)

# ---------- INPUT ----------
func _is_y(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.is_pressed() and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y

# returns true when the event was used
func handle_input(event: InputEvent) -> bool:
	if has_ctx():
		if event.is_action_pressed("ui_accept"):
			_ctx_drop()
			return true
		if event.is_action_pressed("ui_cancel") or _is_y(event):
			close_ctx()
			return true
		return false

	if event.is_action_pressed("tab_prev"):
		_set_tab(tab - 1, -1)
		return true
	if event.is_action_pressed("tab_next"):
		_set_tab(tab + 1, 1)
		return true
	if event.is_action_pressed("ui_accept"):
		_accept()
		return true
	if event.is_action_pressed("ui_cancel"):
		if selected_slot != -1:
			selected_slot = -1
			_refresh_slots()
			_update_info()
			return true
		ui.toggle_inventory()
		return true
	for i in HOT_COUNT:
		if event.is_action_pressed("hotbar_%d" % (i + 1)) and selected_slot != -1:
			_place_in_hot(i)
			return true
	if ui.pad_mode and event.is_action_pressed("interact") and tab == BACKPACK_TAB:
		drop_slot(cursor)
		return true
	if _is_y(event) and tab == BACKPACK_TAB:
		open_ctx_cursor()
		return true
	return false

func handle_mouse(mb: InputEventMouseButton) -> void:
	if has_ctx() and mb.pressed and not ctx_panel.get_global_rect().has_point(mb.position):
		close_ctx()
	if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and drag_from >= 0:
		# let the GUI finish the drop first (a drop on a slot clears drag_from already)
		call_deferred("_finish_drag", mb.position)

# released somewhere that is not a slot: outside the card means drop to the world
func _finish_drag(pos: Vector2) -> void:
	_clear_drop_hi()
	if drag_from < 0:
		return
	var from: int = drag_from
	drag_from = -1
	if not panel.get_global_rect().has_point(pos):
		drop_slot(from)

# arrows / D-pad: move the cursor, or pick a recipe on the CRAFT tab
func step(dx: int, dy: int) -> void:
	if has_ctx():
		return
	if tab == CRAFT_TAB:
		if dy != 0:
			_select_recipe(wrapi(recipe_idx + dy, 0, RECIPES.size()))
		return
	if dx != 0 or dy != 0:
		_move(dx, dy)
