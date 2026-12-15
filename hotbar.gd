extends RefCounted
# Hotbar: six slots at the bottom centre of the screen. Keys 1-6, mouse wheel and LB / RB.
# Pressing the key of the active slot unequips it (active = -1, nothing held).
# The items live in inventory.gd (hot_item(i)). This script draws the cells and selects them.
# Modes (set by ui.gd through set_mode):
#   game       bar at the bottom centre, selectable
#   inventory  bar slides left so the inventory card fits on the right.
#              Its cells are inventory slots: drag onto / from them, the pad cursor reaches them.
#   pause      bar hidden
# Built by ui.gd (ui.hotbar). Bound to the inventory with bind_inventory().

const UI := preload("res://Scripts/ui.gd")
const ItemIcons := preload("res://Scripts/item_icons.gd")

const COUNT: int = 6              # must match HOT_COUNT in inventory.gd
const CELL: float = 46.0
const GAP: float = 6.0
const LIFT: float = 8.0           # how far the unselected cells sit below the selected one
const NAME_HOLD: float = 1.6
const BOTTOM_GAP: float = 34.0
const BAR_ALPHA: float = 0.7      # 30% transparent
const CARD_W: float = 400.0       # must match INV_WIDTH in inventory.gd
const CARD_MARGIN: float = 20.0   # must match INV_MARGIN in inventory.gd
const CARD_GAP: float = 24.0      # space between the bar and the card
const SLIDE_TIME: float = 0.42
const ICON_INSET: float = 7.0
const MODE_GAME: int = 0
const MODE_INVENTORY: int = 1
const MODE_PAUSE: int = 2
const NONE: int = -1              # no slot equipped

var ui
var inv
var bar: Control
var bar_size: Vector2 = Vector2.ZERO
var cells: Array = []
var panels: Array = []
var icons: Array = []
var name_label: Label
var active: int = NONE
var mode: int = MODE_GAME
var last_names: Array = []
var name_timer: float = 0.0
var move_tween: Tween

func setup(owner) -> void:
	ui = owner
	var w: float = COUNT * CELL + (COUNT - 1) * GAP
	bar_size = Vector2(w, CELL + LIFT)

	bar = Control.new()
	bar.size = bar_size
	bar.custom_minimum_size = bar_size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.modulate.a = BAR_ALPHA
	ui.add_child(bar)

	for i in COUNT:
		var cell := Control.new()
		cell.size = Vector2(CELL, CELL)
		cell.position = Vector2(i * (CELL + GAP), LIFT)
		cell.pivot_offset = Vector2(CELL, CELL) * 0.5
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(cell)

		# the panel is the part the inventory drags onto / from; it only takes mouse input in inventory mode
		var panel := Panel.new()
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel.pivot_offset = Vector2(CELL, CELL) * 0.5
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(panel)

		var icon := TextureRect.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = ICON_INSET
		icon.offset_top = ICON_INSET
		icon.offset_right = -ICON_INSET
		icon.offset_bottom = -ICON_INSET
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.visible = false
		cell.add_child(icon)

		var key := UI.label(str(i + 1), 9, UI.MUTED)
		key.position = Vector2(4.0, 1.0)
		cell.add_child(key)

		cells.append(cell)
		panels.append(panel)
		icons.append(icon)
		last_names.append("")

	name_label = UI.label("", 12, UI.TEXT)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.custom_minimum_size = Vector2(240, 0)
	name_label.modulate.a = 0.0
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(name_label)

	set_active(NONE, false)

# the inventory calls this once, after it has built its own state
func bind_inventory(inventory) -> void:
	inv = inventory
	refresh()

# ---------- ACCESS FOR inventory.gd ----------
func panel_at(i: int) -> Panel:
	return panels[i]

func icon_at(i: int) -> TextureRect:
	return icons[i]

# inventory.gd calls this when a cell needs its normal look back (game / pause)
func restyle(i: int) -> void:
	_style_cell(i)

# ---------- SELECTION ----------
# i = NONE (-1) means nothing is equipped
func set_active(i: int, animate: bool = true) -> void:
	active = NONE if i == NONE else wrapi(i, 0, COUNT)
	for k in COUNT:
		var on: bool = k == active
		var target_y: float = 0.0 if on else LIFT
		var target_s: Vector2 = Vector2(1.08, 1.08) if on else Vector2.ONE
		if animate:
			var tw: Tween = cells[k].create_tween().set_parallel(true)
			tw.tween_property(cells[k], "position:y", target_y, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(cells[k], "scale", target_s, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			cells[k].position.y = target_y
			cells[k].scale = target_s
		if mode != MODE_INVENTORY:
			_style_cell(k)

# pressing the key of the equipped slot again unequips it
func select(i: int) -> void:
	if active == i:
		set_active(NONE, true)
		_announce()
		return
	set_active(i, true)
	_announce()

func _style_cell(k: int) -> void:
	var on: bool = k == active
	var fill: Color = UI.HOVER_BG if on else UI.SLOT_BG
	var border: Color = UI.ACCENT if on else UI.LINE
	panels[k].add_theme_stylebox_override("panel", UI.panel_box(fill, border, 2 if on else 1, 0))

# ---------- MODES ----------
func set_mode(m: int) -> void:
	mode = m
	var interactive: bool = m == MODE_INVENTORY
	for p in panels:
		p.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	if not interactive:
		for k in COUNT:
			_style_cell(k)
	if bar == null:
		return
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	if move_tween:
		move_tween.kill()
	move_tween = ui.create_tween().set_parallel(true)
	move_tween.tween_property(bar, "position:x", _x_for_mode(vp), SLIDE_TIME).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	move_tween.tween_property(bar, "modulate:a", 0.0 if m == MODE_PAUSE else BAR_ALPHA, 0.25)

func _x_for_mode(vp: Vector2) -> float:
	if mode == MODE_INVENTORY:
		var space: float = vp.x - CARD_W - CARD_MARGIN - CARD_GAP
		return maxf((space - bar_size.x) * 0.5, 12.0)
	return (vp.x - bar_size.x) * 0.5

func layout(vp: Vector2) -> void:
	if bar == null:
		return
	bar.position.y = vp.y - BOTTOM_GAP - bar_size.y
	if move_tween == null or not move_tween.is_running():
		bar.position.x = _x_for_mode(vp)
	name_label.position.y = bar.position.y - 34.0

# ---------- FRAME ----------
func update(delta: float) -> void:
	if bar == null:
		return
	if inv != null:
		refresh()
	name_timer = maxf(name_timer - delta, 0.0)
	var want: float = 1.0 if (name_timer > 0.0 and mode == MODE_GAME) else 0.0
	name_label.modulate.a = lerpf(name_label.modulate.a, want, 1.0 - exp(-8.0 * delta))
	name_label.position.x = bar.position.x + bar_size.x * 0.5 - 120.0

# keeps the icons in step with the inventory items
func refresh() -> void:
	if inv == null:
		return
	for i in COUNT:
		var it = inv.hot_item(i)
		var nm: String = "" if it == null else str(it["name"])
		if nm != last_names[i]:
			last_names[i] = nm
			icons[i].visible = it != null
			if it != null:
				icons[i].texture = ItemIcons.get_icon(nm, it["color"])
				_pop(icons[i])

func _pop(icon: Control) -> void:
	icon.pivot_offset = icon.size * 0.5
	icon.scale = Vector2(0.4, 0.4)
	var tw: Tween = icon.create_tween()
	tw.tween_property(icon, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# the name shows only when something is equipped
func _announce() -> void:
	if active == NONE:
		name_timer = 0.0
		return
	var it = null
	if inv != null:
		it = inv.hot_item(active)
	name_label.text = "" if it == null else str(it["name"])
	name_timer = NAME_HOLD

# ---------- INPUT (game mode only; the inventory handles its own keys) ----------
# returns true when the event was used
# returns true when the event was used
func handle_input(event: InputEvent) -> bool:
	# G / Y: drop the equipped item, same as dropping it from the inventory
	if event.is_action_pressed("drop") and active != NONE and inv != null:
		inv.drop_slot(inv.hot_start + active)
		set_active(NONE, true)
		return true
	for i in COUNT:
		if event.is_action_pressed("hotbar_%d" % (i + 1)):
			select(i)
			return true
	if event.is_action_pressed("hotbar_prev"):
		select(_step_index(-1))
		return true
	if event.is_action_pressed("hotbar_next"):
		select(_step_index(1))
		return true
	if event is InputEventMouseButton and event.is_pressed():
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			select(_step_index(-1))
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select(_step_index(1))
			return true
	return false

# previous / next slot. From "nothing equipped" the first press goes to slot 1 or 6.
func _step_index(dir: int) -> int:
	if active == NONE:
		return 0 if dir > 0 else COUNT - 1
	return wrapi(active + dir, 0, COUNT)
