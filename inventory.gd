extends RefCounted
# Backpack inventory: categories, CRAFT tab, context menu and dropping.
# The six hotbar slots are NOT drawn in this card. They are the cells of hotbar.gd,
# which sit on the left of the screen while the inventory is open. Their global indices
# are hot_start..hot_start+5, so the same drag / swap / cursor code works for both.
# Slides in from the right. Built by ui.gd, which passes itself in as "ui".

const UI := preload("res://Scripts/ui.gd")
const ItemIcons := preload("res://Scripts/item_icons.gd")
const PICKUP_SCRIPT := preload("res://Scripts/pickup.gd")

const INV_WIDTH: float = 400.0
const INV_ALPHA: float = 0.8          # 20% transparent card
const INV_MARGIN: float = 20.0
const SLOT_SIZE: float = 52.0
const SLOT_GAP: int = 6
const HOT_COUNT: int = 6              # must match COUNT in hotbar.gd
const TAB_W: float = 50.0
const TAB_H: float = 38.0
const BODY_H: float = 250.0
const CRAFT_TAB: int = 4
const TAB_COUNT: int = 5
const GHOST_SIZE: float = 46.0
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

# icon = item drawn on the category tab
const SECTIONS: Array = [
	{"name": "CAMPING BACKPACK", "cols": 6, "rows": 3, "icon": "BAG"},
	{"name": "TACTICAL RIG", "cols": 4, "rows": 2, "icon": "KIT"},
	{"name": "POCKETS", "cols": 4, "rows": 1, "icon": "MAG"},
	{"name": "POUCH", "cols": 4, "rows": 1, "icon": "BOTTLE"},
]

const START_ITEMS: Dictionary = {
	0: "WATER", 1: "BOTTLE", 2: "RATION", 6: "BAG", 7: "HERBS",
	18: "MAG", 19: "MAG", 22: "KIT",
	26: "KNIFE", 27: "LIGHTER",
}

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
var hot_start: int = 0
var panel: PanelContainer
var weight_label: Label
var tab_buttons: Array = []
var tab_bumper_l: Label
var tab_bumper_r: Label
var items_view: VBoxContainer
var cat_name: Label
var cat_count: Label
var grid_host: VBoxContainer
var cat_wraps: Array = []
var info_name: Label
var info_meta: Label
var info_desc: Label
var craft_view: HBoxContainer
var recipe_btns: Array = []
var craft_title: Label
var craft_desc: Label
var craft_needs: VBoxContainer
var craft_btn: Button
var footer: HFlowContainer
var footer_key: String = ""
var ctx_panel: PanelContainer
var ctx_title: Label
var ctx_slot: int = -1
var slide_tween: Tween
var fade_tween: Tween

var items: Array = []
var slot_panels: Array = []
var slot_icons: Array = []
var cat_start: Array = []
var cat_cursor: Array = []
var tab: int = 0
var cursor: int = 0
var selected_slot: int = -1
var drag_from: int = -1
var drop_hi: int = -1
var recipe_idx: int = 0

func setup(owner) -> void:
	ui = owner
	hot_start = _grid_total()
	var total: int = hot_start + HOT_COUNT
	items.resize(total)
	slot_panels.resize(total)
	slot_icons.resize(total)
	for k in START_ITEMS.keys():
		items[k] = make_item(str(START_ITEMS[k]))
	_build_panel()
	_bind_hotbar()
	_build_ctx()
	_set_tab(0, 0)

# ---------- DATA HELPERS ----------
func make_item(n: String) -> Dictionary:
	var d: Dictionary = ITEM_DB[n].duplicate()
	d["name"] = n
	return d

func _grid_total() -> int:
	var t: int = 0
	for s in SECTIONS:
		t += int(s["cols"]) * int(s["rows"])
	return t

func _is_hot(idx: int) -> bool:
	return idx >= hot_start

func _cat_ids(cat: int) -> Array:
	var out: Array = []
	var start: int = int(cat_start[cat])
	var count: int = int(SECTIONS[cat]["cols"]) * int(SECTIONS[cat]["rows"])
	for j in range(start, start + count):
		out.append(j)
	return out

func _cat_filled(cat: int) -> int:
	var n: int = 0
	for j in _cat_ids(cat):
		if items[j] != null:
			n += 1
	return n

func _count(n: String) -> int:
	var c: int = 0
	for it in items:
		if it != null and str(it["name"]) == n:
			c += 1
	return c

func _free_slots() -> int:
	var c: int = 0
	for it in items:
		if it == null:
			c += 1
	return c

# hotbar access used by hotbar.gd
func hot_item(i: int) -> Variant:
	return items[hot_start + i]

func hot_count() -> int:
	return HOT_COUNT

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

	var m := UI.margin(24, 18, 24, 16)
	panel.add_child(m)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	m.add_child(root)

	var top := HBoxContainer.new()
	var title := UI.label("INVENTORY", 14, UI.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	weight_label = UI.label("0.0 kg", 11, UI.MUTED)
	top.add_child(weight_label)
	root.add_child(top)

	root.add_child(_build_tab_row())
	root.add_child(UI.rule(UI.LINE))

	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(0, BODY_H)
	root.add_child(body)
	items_view = _build_items_view()
	body.add_child(items_view)
	craft_view = _build_craft_view()
	craft_view.visible = false
	body.add_child(craft_view)

	root.add_child(UI.rule(UI.LINE_SOFT))
	footer = HFlowContainer.new()
	footer.add_theme_constant_override("h_separation", 16)
	footer.add_theme_constant_override("v_separation", 6)
	root.add_child(footer)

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
		p.mouse_entered.connect(func() -> void:
			_hover(p, true)
			_peek(idx)
		)
		p.mouse_exited.connect(func() -> void: _hover(p, false))
		p.gui_input.connect(_slot_gui.bind(idx))
		_draw_slot(idx)

func _build_tab_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	tab_bumper_l = UI.label("Q", 10, UI.MUTED)
	row.add_child(tab_bumper_l)
	for i in SECTIONS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(TAB_W, TAB_H)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 28)
		b.icon = ItemIcons.get_rail_icon(str(SECTIONS[i]["icon"]))
		b.tooltip_text = str(SECTIONS[i]["name"]).capitalize()
		b.pressed.connect(func() -> void: _set_tab(i, 1 if i > tab else -1))
		row.add_child(b)
		tab_buttons.append(b)
	var cb := Button.new()
	cb.focus_mode = Control.FOCUS_NONE
	cb.text = "CRAFT"
	cb.custom_minimum_size = Vector2(TAB_W + 30, TAB_H)
	cb.add_theme_font_size_override("font_size", 11)
	cb.pressed.connect(func() -> void: _set_tab(CRAFT_TAB, 1 if CRAFT_TAB > tab else -1))
	row.add_child(cb)
	tab_buttons.append(cb)
	tab_bumper_r = UI.label("E", 10, UI.MUTED)
	row.add_child(tab_bumper_r)
	return row

func _build_items_view() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)

	var catrow := HBoxContainer.new()
	cat_name = UI.label("", 11, UI.MUTED)
	cat_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catrow.add_child(cat_name)
	cat_count = UI.label("", 11, UI.MUTED)
	catrow.add_child(cat_count)
	v.add_child(catrow)

	grid_host = VBoxContainer.new()
	var max_rows: int = 0
	for sec in SECTIONS:
		max_rows = maxi(max_rows, int(sec["rows"]))
	grid_host.custom_minimum_size = Vector2(0, max_rows * SLOT_SIZE + (max_rows - 1) * SLOT_GAP)
	v.add_child(grid_host)
	_build_grids()

	v.add_child(_build_info())
	return v

func _build_grids() -> void:
	var start: int = 0
	for i in SECTIONS.size():
		var sec: Dictionary = SECTIONS[i]
		var count: int = int(sec["cols"]) * int(sec["rows"])
		cat_start.append(start)
		cat_cursor.append(start)

		var wrap := VBoxContainer.new()
		wrap.visible = false
		grid_host.add_child(wrap)
		cat_wraps.append(wrap)

		var grid := GridContainer.new()
		grid.columns = int(sec["cols"])
		grid.add_theme_constant_override("h_separation", SLOT_GAP)
		grid.add_theme_constant_override("v_separation", SLOT_GAP)
		wrap.add_child(grid)
		for k in count:
			grid.add_child(_make_slot(start + k))
		start += count

func _build_info() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	info_name = UI.label("", 14, UI.TEXT)
	info_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info_name)
	info_meta = UI.label("", 11, UI.MUTED)
	head.add_child(info_meta)
	v.add_child(head)
	info_desc = UI.label("", 11, UI.MUTED)
	info_desc.clip_text = true
	v.add_child(info_desc)
	return v

func _build_craft_view() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)

	var recipe_list := VBoxContainer.new()
	recipe_list.custom_minimum_size = Vector2(150, 0)
	recipe_list.add_theme_constant_override("separation", 4)
	h.add_child(recipe_list)
	for i in RECIPES.size():
		var b := UI.flat_btn(str(RECIPES[i]["result"]), Callable(self, "_select_recipe").bind(i), Vector2(150, 30), 12, 10)
		recipe_list.add_child(b)
		recipe_btns.append(b)

	var det := VBoxContainer.new()
	det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det.add_theme_constant_override("separation", 8)
	h.add_child(det)

	craft_title = UI.label("", 14, UI.TEXT)
	det.add_child(craft_title)
	craft_desc = UI.label("", 11, UI.MUTED)
	craft_desc.clip_text = true
	det.add_child(craft_desc)
	det.add_child(UI.rule(UI.LINE_SOFT))

	craft_needs = VBoxContainer.new()
	craft_needs.add_theme_constant_override("separation", 6)
	det.add_child(craft_needs)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det.add_child(spacer)

	craft_btn = Button.new()
	craft_btn.focus_mode = Control.FOCUS_NONE
	craft_btn.text = "CRAFT"
	craft_btn.custom_minimum_size = Vector2(0, 34)
	craft_btn.add_theme_stylebox_override("normal", UI.field_style())
	craft_btn.add_theme_stylebox_override("hover", UI.lit_box(UI.HOVER_BG, 10))
	craft_btn.add_theme_stylebox_override("disabled", UI.flat(UI.FIELD_BG, UI.LINE_SOFT, 1, 10))
	craft_btn.add_theme_color_override("font_color", UI.TEXT)
	craft_btn.add_theme_color_override("font_disabled_color", UI.MUTED)
	craft_btn.add_theme_font_size_override("font_size", 12)
	craft_btn.pressed.connect(_craft_selected)
	det.add_child(craft_btn)
	return h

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
	if tab < CRAFT_TAB and not _is_hot(cursor):
		cat_cursor[tab] = cursor
	tab = next
	selected_slot = -1

	var craft: bool = tab == CRAFT_TAB
	items_view.visible = not craft
	craft_view.visible = craft
	if craft:
		_refresh_craft()
	else:
		cursor = int(cat_cursor[tab])
		for k in cat_wraps.size():
			cat_wraps[k].visible = (k == tab)

	_style_tabs()
	if dir != 0:
		_pop_tab(tab)
		_fade_view()
	_refresh_slots()
	_sync()
	_update_footer()

func _style_tabs() -> void:
	for k in tab_buttons.size():
		var on: bool = k == tab
		var b: Button = tab_buttons[k]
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
	var b: Button = tab_buttons[i]
	b.pivot_offset = Vector2(TAB_W, TAB_H) * 0.5
	b.scale = Vector2(1.12, 1.12)
	var tw: Tween = b.create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fade_view() -> void:
	var v: Control = craft_view if tab == CRAFT_TAB else items_view
	v.modulate.a = 0.0
	if fade_tween:
		fade_tween.kill()
	fade_tween = ui.create_tween()
	fade_tween.tween_property(v, "modulate:a", 1.0, 0.2)

func _update_cat_label() -> void:
	if cat_name == null or tab >= CRAFT_TAB:
		return
	cat_name.text = str(SECTIONS[tab]["name"])
	cat_count.text = "%d / %d" % [_cat_filled(tab), _cat_ids(tab).size()]

# keeps weight, category count and the info line in step with the items
func _sync() -> void:
	if weight_label == null:
		return
	var w: float = 0.0
	for it in items:
		if it != null:
			w += float(it["w"])
	weight_label.text = "%.1f kg" % w
	_update_cat_label()
	_update_info()

func _update_info() -> void:
	if info_name == null or tab >= CRAFT_TAB:
		return
	var it = items[cursor]
	if it == null:
		info_name.text = "EMPTY"
		info_meta.text = ""
		info_desc.text = "Nothing in this slot."
		return
	info_name.text = str(it["name"])
	var meta: String = "%.2f kg" % float(it["w"])
	if selected_slot == cursor:
		meta = "grabbed  -  " + meta
	info_meta.text = meta
	info_desc.text = str(ITEM_DB[str(it["name"])].get("desc", ""))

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

# ---------- GRID SLOTS (the hotbar cells are bound in _bind_hotbar) ----------
func _make_slot(idx: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.pivot_offset = Vector2(SLOT_SIZE, SLOT_SIZE) * 0.5

	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.add_child(icon)

	p.set_drag_forwarding(
		Callable(self, "_slot_get_drag").bind(idx),
		Callable(self, "_slot_can_drop").bind(idx),
		Callable(self, "_slot_drop").bind(idx))

	p.mouse_entered.connect(func() -> void:
		_hover(p, true)
		_peek(idx)
	)
	p.mouse_exited.connect(func() -> void: _hover(p, false))
	p.gui_input.connect(_slot_gui.bind(idx))

	slot_panels[idx] = p
	slot_icons[idx] = icon
	_draw_slot(idx)
	return p

const SLOT_SIZE_CONST: float = SLOT_SIZE

func _hover(p: Control, on: bool) -> void:
	var tw: Tween = p.create_tween()
	tw.tween_property(p, "scale", Vector2(1.04, 1.04) if on else Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# hovering a slot shows its item in the info line
func _peek(idx: int) -> void:
	if not open or tab >= CRAFT_TAB:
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
	_style_slot(idx)

# selected = grabbed; drop_hi = drag target; cursor = pad position (only while a pad is in use)
# hotbar cells keep their own look while the inventory is closed
func _style_slot(idx: int) -> void:
	if _is_hot(idx) and not open:
		ui.hotbar.restyle(idx - hot_start)
		return
	var st: StyleBoxFlat
	if idx == selected_slot:
		st = UI.panel_box(Color(0.2, 0.2, 0.19, 1.0), UI.ACCENT, 2, 7)
	elif idx == drop_hi:
		st = UI.panel_box(UI.HOVER_BG, UI.ACCENT, 2, 7)
	elif ui.pad_mode and open and tab < CRAFT_TAB and idx == cursor:
		st = UI.panel_box(UI.HOVER_BG, UI.ACCENT, 2, 7)
	else:
		st = UI.panel_box(UI.SLOT_BG, UI.LINE, 1, 7)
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

func _pulse_cursor() -> void:
	var p: Control = slot_panels[cursor]
	p.scale = Vector2(1.08, 1.08)
	var tw: Tween = p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# brief highlight on the slot that was just dropped
func _flash_slot(idx: int) -> void:
	var p: Control = slot_panels[idx]
	p.add_theme_stylebox_override("panel", UI.panel_box(UI.HOVER_BG, UI.ACCENT, 2, 7))
	var t: SceneTreeTimer = ui.get_tree().create_timer(0.5)
	t.timeout.connect(func() -> void:
		if is_instance_valid(p):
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
	ghost.scale = Vector2(1.15, 1.15)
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

	# drag preview: small card with the icon and the name, pops in
	var prev := PanelContainer.new()
	prev.add_theme_stylebox_override("panel", UI.panel_box(Color(0.1, 0.105, 0.1, 0.92), UI.ACCENT, 1, 6))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	prev.add_child(v)
	var ic := TextureRect.new()
	ic.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(44, 44)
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

# D-pad / arrows. Moves through the grid, and from the top row up into the hotbar cells.
func _move(dx: int, dy: int) -> void:
	if _is_hot(cursor):
		var hi: int = cursor - hot_start
		if dx != 0:
			hi = clampi(hi + dx, 0, HOT_COUNT - 1)
			cursor = hot_start + hi
		elif dy > 0:
			cursor = int(_cat_ids(tab)[0])
	else:
		var ids: Array = _cat_ids(tab)
		var pos: int = ids.find(cursor)
		if pos == -1:
			pos = 0
		var cols: int = int(SECTIONS[tab]["cols"])
		if dx != 0:
			pos = clampi(pos + dx, 0, ids.size() - 1)
			cursor = int(ids[pos])
		elif dy < 0 and pos < cols:
			cursor = hot_start + mini(pos, HOT_COUNT - 1)
		elif dy != 0:
			pos = clampi(pos + dy * cols, 0, ids.size() - 1)
			cursor = int(ids[pos])
	_pulse_cursor()
	_refresh_slots()
	_update_info()

func _ensure_cursor() -> void:
	if tab >= CRAFT_TAB or _is_hot(cursor):
		return
	var ids: Array = _cat_ids(tab)
	if not ids.has(cursor):
		cursor = int(ids[0])

# ---------- CRAFTING ----------
func _select_recipe(i: int) -> void:
	recipe_idx = i
	_refresh_craft()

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
		ui.toast("Missing ingredients", "Check the list on the right")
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
	if recipe_btns.is_empty():
		return
	for k in recipe_btns.size():
		var on: bool = k == recipe_idx
		var b: Button = recipe_btns[k]
		var st: StyleBoxFlat = UI.lit_box(UI.HOVER_BG, 10) if on else UI.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_color_override("font_color", UI.TEXT if on else UI.MUTED)

	var r: Dictionary = RECIPES[recipe_idx]
	craft_title.text = str(r["result"])
	craft_desc.text = str(r.get("desc", ""))

	for c in craft_needs.get_children():
		craft_needs.remove_child(c)
		c.queue_free()
	for need in r["needs"]:
		var n: String = str(need[0])
		var want: int = int(need[1])
		var have: int = _count(n)
		var met: bool = have >= want
		var tag: String = "" if bool(need[2]) else "  tool"
		var row := HBoxContainer.new()
		var nm := UI.label(n, 11, UI.TEXT if met else UI.MUTED)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		row.add_child(UI.label("%d / %d%s" % [have, want, tag], 11, UI.TEXT if met else UI.MUTED))
		craft_needs.add_child(row)

	var can: bool = _can_craft(r)
	craft_btn.disabled = not can
	craft_btn.text = "CRAFT" if can else "MISSING"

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
		_fade_in(craft_view, 0.12)
		return
	var ids: Array = _cat_ids(tab)
	for k in ids.size():
		_fade_in(slot_panels[ids[k]], 0.14 + k * 0.015)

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

# pad Y: opens the menu next to the cursor slot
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
	if ui.pad_mode and event.is_action_pressed("interact") and tab < CRAFT_TAB:
		drop_slot(cursor)
		return true
	if _is_y(event):
		if tab < CRAFT_TAB:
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
