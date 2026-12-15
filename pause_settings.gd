extends RefCounted
# Pause menu (RESUME / SETTINGS / GRAPHICS / QUIT), the settings pages and the graphics page.
# Built by ui.gd. Values come from ui.settings and are written with ui.set_option().
# Focus (the lit bar for arrows / pad) only appears after a nav input.
# Moving the mouse clears it, so the mouse hover stays clean.

const UI := preload("res://Scripts/ui.gd")

const SCROLL_GUTTER: int = 22
const MIN_PAGE_WIDTH: float = 480.0
const PAGE_SHARE: float = 0.5
const SETTING_TABS: Array = ["DISPLAY", "GAMEPLAY", "CONTROLS", "AUDIO", "INTERFACE", "CROSSHAIR"]
const CROSSHAIR_STYLES: Array = ["Plus", "Dot", "Circle", "Plus + Dot"]
const CROSSHAIR_COLORS: Array = ["White", "Green", "Cyan", "Yellow", "Red"]

var ui
var open: bool = false
var page: String = ""
var current_tab: int = 0
var set_jumping: bool = false
var focused = null

var pause_root: Control
var menu_group: Control
var menu_head: Label
var menu_rule: ColorRect
var menu_list: VBoxContainer
var menu_buttons: Array = []
var page_panel: PanelContainer
var pages: Dictionary = {}
var set_scroll: ScrollContainer
var set_box: VBoxContainer
var set_heads: Array = []
var tab_buttons: Array = []
var ctl_refs: Dictionary = {}
var value_labels: Dictionary = {}
var pause_tween: Tween
var page_tween: Tween
var set_jump_tween: Tween
var _last_scroll: ScrollContainer

func setup(owner) -> void:
	ui = owner
	pause_root = Control.new()
	pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_root.visible = false
	ui.add_child(pause_root)

	var dim_mat := ShaderMaterial.new()
	var dim_sh := Shader.new()
	dim_sh.code = UI.DIM_SHADER
	dim_mat.shader = dim_sh
	var dim := ColorRect.new()
	dim.color = Color.WHITE
	dim.material = dim_mat
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(dim)

	menu_group = Control.new()
	menu_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(menu_group)

	menu_head = UI.label("PAUSED", 18, UI.TEXT)
	menu_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_group.add_child(menu_head)

	menu_rule = ColorRect.new()
	menu_rule.color = UI.LINE
	menu_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_group.add_child(menu_rule)

	menu_list = VBoxContainer.new()
	menu_list.add_theme_constant_override("separation", 2)
	menu_group.add_child(menu_list)

	var entries: Array = [
		["RESUME", func() -> void: toggle()],
		["SETTINGS", func() -> void: show_page("settings")],
		["GRAPHICS", func() -> void: show_page("graphics")],
		["QUIT", func() -> void: ui.get_tree().quit()],
	]
	for e in entries:
		var b := UI.flat_btn(str(e[0]), e[1], Vector2(300, 40), 15, 16)
		menu_list.add_child(b)
		menu_buttons.append(b)

	_build_pages()
	for k in ui.settings.keys():
		refresh_control(k)

func page_w() -> float:
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	return maxf(MIN_PAGE_WIDTH, vp.x * PAGE_SHARE)

# ---------- PAGES ----------
func _build_pages() -> void:
	page_panel = PanelContainer.new()
	var ps := UI.flat(UI.PANEL, UI.LINE, 0)
	ps.border_width_right = 1
	page_panel.add_theme_stylebox_override("panel", ps)
	page_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	page_panel.visible = false
	pause_root.add_child(page_panel)

	var m := UI.margin(36, 36, 8, 24)
	page_panel.add_child(m)

	# SETTINGS: one continuous scroll, the tabs jump to their section
	var sp := _page_box("SETTINGS")
	m.add_child(sp)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 16)
	sp.add_child(tab_row)
	sp.add_child(UI.rule(UI.LINE))
	for i in SETTING_TABS.size():
		var tb := _tab_button(str(SETTING_TABS[i]), i)
		tab_row.add_child(tb)
		tab_buttons.append(tb)

	set_box = _scroll_box(sp)
	set_scroll = _last_scroll

	_add_section("DISPLAY", [
		_row("Display mode", _choice_field("display", ["Windowed", "Fullscreen", "Borderless"])),
		_row("VSync", _toggle_field("vsync")),
		_row("FPS cap", _slider_field("fps", 0.0, 240.0, 5.0)),
		_row("Show FPS", _toggle_field("show_fps")),
		_row("Hide FPS in menus", _toggle_field("hide_fps_menus")),
		_row("Field of view", _slider_field("fov", 60.0, 100.0, 1.0)),
	])
	_add_section("GAMEPLAY", [
		_row("Mouse sensitivity", _slider_field("sens", 0.2, 3.0, 0.05)),
		_row("Invert mouse Y", _toggle_field("invert_y")),
		_row("Toggle crouch", _toggle_field("crouch_toggle")),
		_row("Head bob", _slider_field("head_bob", 0.0, 1.5, 0.05)),
		_row("Camera shake", _slider_field("cam_shake", 0.0, 1.5, 0.05)),
	])
	_add_section("CONTROLS", [
		_row("Stick look speed", _slider_field("pad_sens", 0.2, 3.0, 0.05)),
		_row("Stick deadzone", _slider_field("pad_deadzone", 0.05, 0.5, 0.01)),
		_row("Controller rumble", _toggle_field("rumble")),
	])
	_add_section("AUDIO", [
		_row("Master volume", _slider_field("volume", 0.0, 1.0, 0.01)),
		_row("Mute when unfocused", _toggle_field("mute_unfocused")),
	])
	_add_section("INTERFACE", [
		_row("Stamina bar", _toggle_field("show_bar")),
		_row("State label", _toggle_field("show_state")),
		_row("Vignette", _slider_field("vignette", 0.0, 1.5, 0.05)),
		_row("Menu blur", _toggle_field("menu_blur")),
	])

	# CROSSHAIR: live preview on top, then the controls. Works with the pad (D-pad / stick).
	var xh_box := PanelContainer.new()
	xh_box.add_theme_stylebox_override("panel", UI.flat(Color(0.04, 0.042, 0.04, 1.0), UI.LINE, 1))
	var xh_view: Control = ui.new_crosshair()
	xh_view.custom_minimum_size = Vector2(0, 150)
	xh_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xh_box.add_child(xh_view)
	_add_section("CROSSHAIR", [
		xh_box,
		_row("Show crosshair", _toggle_field("crosshair")),
		_row("Style", _choice_field("xh_style", CROSSHAIR_STYLES)),
		_row("Color", _choice_field("xh_color", CROSSHAIR_COLORS)),
		_row("Length", _slider_field("xh_length", 0.0, 20.0, 0.5)),
		_row("Thickness", _slider_field("xh_thick", 1.0, 8.0, 0.5)),
		_row("Gap", _slider_field("xh_gap", 0.0, 15.0, 0.5)),
		_row("Opacity", _slider_field("xh_opacity", 0.1, 1.0, 0.05)),
		_row("Outline", _toggle_field("xh_outline")),
	])

	sp.add_child(UI.rule(UI.LINE))
	sp.add_child(UI.flat_btn("BACK", back_to_menu, Vector2(0, 34), 13, 0))
	pages["settings"] = sp
	select_tab(0, false)

	# GRAPHICS
	var gp := _page_box("GRAPHICS")
	m.add_child(gp)
	var gbody := _scroll_box(gp)
	gbody.add_child(_row("Quality", _choice_field("quality", ["Low", "Medium", "High", "Ultra"])))
	gbody.add_child(_row("Shadows", _choice_field("shadows", ["Off", "Low", "High"])))
	gbody.add_child(_row("Anti-aliasing", _choice_field("msaa", ["Off", "MSAA 2x", "MSAA 4x"])))
	gbody.add_child(_row("Render scale", _slider_field("render_scale", 0.5, 1.0, 0.05)))
	gbody.add_child(_row("SSAO", _toggle_field("ssao")))
	gbody.add_child(_row("Glow / bloom", _toggle_field("glow")))
	gbody.add_child(_row("Brightness", _slider_field("brightness", 0.6, 1.6, 0.05)))
	gp.add_child(UI.rule(UI.LINE))
	gp.add_child(UI.flat_btn("BACK", back_to_menu, Vector2(0, 34), 13, 0))
	pages["graphics"] = gp

func _page_box(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.visible = false
	v.add_child(UI.label(title, 13, UI.MUTED))
	return v

# one scroll area; returns the box that holds the rows, and remembers the scroll in _last_scroll
func _scroll_box(parent: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.follow_focus = true
	UI.style_scrollbar(sc.get_v_scroll_bar())
	parent.add_child(sc)
	_last_scroll = sc

	var gutter := UI.margin(0, 0, SCROLL_GUTTER, 0)
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(gutter)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	gutter.add_child(box)
	return box

func _tab_style(on: bool) -> StyleBoxFlat:
	var s := UI.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0)
	if on:
		s.border_width_bottom = 2
		s.border_color = UI.ACCENT
	return s

func _tab_button(text: String, i: int) -> Button:
	var b := UI.flat_btn(text, Callable(), Vector2(0, 30), 12, 0)
	b.set_meta("kind", "tab")
	b.set_meta("tab", i)
	b.pressed.connect(func() -> void: select_tab(i))
	return b

func _apply_base(b: Button, st: StyleBox) -> void:
	UI.set_base(b, st)
	if b == focused:
		UI.set_focus_visual(b, true)

# highlights a settings tab; jump = also scroll its section to the top
func select_tab(i: int, jump: bool = true) -> void:
	if tab_buttons.is_empty():
		return
	current_tab = wrapi(i, 0, tab_buttons.size())
	for k in tab_buttons.size():
		var on: bool = k == current_tab
		_apply_base(tab_buttons[k], _tab_style(on))
		tab_buttons[k].add_theme_color_override("font_color", UI.TEXT if on else UI.MUTED)
	if jump:
		scroll_to_section(current_tab)

func scroll_to_section(i: int) -> void:
	if set_scroll == null or i >= set_heads.size():
		return
	var target: float = maxf(float(set_heads[i].position.y) - 4.0, 0.0)
	if set_jump_tween:
		set_jump_tween.kill()
	set_jumping = true
	set_jump_tween = ui.create_tween()
	set_jump_tween.tween_method(_set_scroll_y, float(set_scroll.scroll_vertical), target, 0.35).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	set_jump_tween.tween_callback(func() -> void: set_jumping = false)

func _set_scroll_y(v: float) -> void:
	set_scroll.scroll_vertical = int(round(v))

func sync_settings_tab() -> void:
	if set_jumping or set_scroll == null or set_heads.is_empty():
		return
	var y: float = float(set_scroll.scroll_vertical) + 40.0
	var idx: int = 0
	for i in set_heads.size():
		if float(set_heads[i].position.y) <= y:
			idx = i
	if idx != current_tab:
		select_tab(idx, false)

func process_frame() -> void:
	if page == "settings":
		sync_settings_tab()

func _add_section(title: String, rows: Array) -> void:
	if set_heads.size() > 0:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 26)
		set_box.add_child(gap)
	var head := UI.label(title, 11, UI.MUTED)
	head.custom_minimum_size = Vector2(0, 22)
	head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	set_box.add_child(head)
	set_heads.append(head)
	for r in rows:
		set_box.add_child(r)

# ---------- ROWS AND FIELDS ----------
func _row(title: String, field: Control) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, 46)
	h.add_theme_constant_override("separation", 16)
	var l := UI.label(title, 14, UI.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	h.add_child(field)
	wrap.add_child(h)
	wrap.add_child(UI.rule(UI.LINE_SOFT))
	return wrap

func _choice_field(key: String, options: Array) -> Button:
	var b := UI.flat_btn("", Callable(), Vector2(250, 30), 13, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_color_override("font_color", UI.TEXT)
	b.set_meta("kind", "choice")
	b.set_meta("key", key)
	b.set_meta("options", options)
	UI.set_base(b, UI.field_style())
	b.pressed.connect(func() -> void: cycle(key, options, 1))
	ctl_refs[key] = b
	return b

func _toggle_field(key: String) -> Button:
	var b := UI.flat_btn("", Callable(), Vector2(90, 30), 13, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_color_override("font_color", UI.TEXT)
	b.set_meta("kind", "toggle")
	b.set_meta("key", key)
	UI.set_base(b, UI.field_style())
	b.pressed.connect(func() -> void: ui.set_option(key, not bool(ui.settings[key])))
	ctl_refs[key] = b
	return b

func _slider_field(key: String, mn: float, mx: float, step_size: float) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.custom_minimum_size = Vector2(340, 0)

	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step_size
	sl.value = float(ui.settings[key])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(200, 16)
	sl.focus_mode = Control.FOCUS_NONE
	var track := UI.flat(Color(0.14, 0.145, 0.14))
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", UI.flat(UI.ACCENT))
	sl.add_theme_stylebox_override("grabber_area_highlight", UI.flat(Color(0.95, 0.94, 0.9)))
	sl.add_theme_icon_override("grabber", UI.square_tex(Color(0.9, 0.9, 0.86), 8, 14))
	sl.add_theme_icon_override("grabber_highlight", UI.square_tex(Color.WHITE, 8, 14))
	sl.add_theme_icon_override("grabber_disabled", UI.square_tex(UI.MUTED, 8, 14))

	var vl := UI.label(fmt(key, ui.settings[key]), 12, UI.TEXT)
	vl.custom_minimum_size = Vector2(70, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_labels[key] = vl
	ctl_refs[key] = sl

	sl.value_changed.connect(func(v: float) -> void: ui.set_option(key, v))
	h.add_child(sl)
	h.add_child(vl)
	return h

func cycle(key: String, options: Array, dir: int) -> void:
	var idx: int = wrapi(int(ui.settings[key]) + dir, 0, options.size())
	ui.set_option(key, idx)

# called by ui.gd after a setting changes, so the control shows the new value
func refresh_control(key: String) -> void:
	var c = ctl_refs.get(key)
	if c == null or not is_instance_valid(c):
		return
	if c is Button and c.has_meta("kind"):
		match str(c.get_meta("kind")):
			"choice":
				c.text = "<    %s    >" % str(c.get_meta("options")[int(ui.settings[key])])
			"toggle":
				c.text = "ON" if bool(ui.settings[key]) else "OFF"
	elif c is Range:
		c.set_value_no_signal(float(ui.settings[key]))
	if value_labels.has(key):
		value_labels[key].text = fmt(key, ui.settings[key])

func fmt(key: String, v) -> String:
	match key:
		"fps":
			return "Unlimited" if int(v) == 0 else str(int(v))
		"sens", "pad_sens", "pad_deadzone", "head_bob", "cam_shake", "vignette":
			return "%.2f" % float(v)
		"fov":
			return str(int(v))
		"volume":
			return "%d%%" % int(float(v) * 100.0)
		"xh_length", "xh_thick", "xh_gap":
			return "%.1f" % float(v)
		"xh_opacity":
			return "%d%%" % int(float(v) * 100.0)
		"render_scale", "brightness":
			return "%.2f" % float(v)
	return str(v)

# ---------- MENU, PAGES AND OPEN / CLOSE ----------
func layout(vp: Vector2) -> void:
	if menu_head == null:
		return
	var cy: float = vp.y * 0.5
	menu_head.position = Vector2(80.0, cy - 150.0)
	menu_rule.position = Vector2(64.0, cy - 116.0)
	menu_rule.size = Vector2(300.0, 1.0)
	menu_list.position = Vector2(64.0, cy - 104.0)
	if page_panel != null:
		var pw: float = page_w()
		page_panel.size = Vector2(pw, vp.y)
		if page == "" and not page_panel.visible:
			page_panel.position.x = -pw

func play_intro() -> void:
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	layout(vp)
	menu_head.modulate.a = 0.0
	menu_rule.modulate.a = 0.0
	menu_list.position.x = 52.0
	var tw: Tween = ui.create_tween().set_parallel(true)
	tw.tween_property(menu_head, "modulate:a", 1.0, 0.4)
	tw.tween_property(menu_rule, "modulate:a", 1.0, 0.4)
	tw.tween_property(menu_list, "position:x", 64.0, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	for i in menu_buttons.size():
		var b: Button = menu_buttons[i]
		b.modulate.a = 0.0
		tw.tween_property(b, "modulate:a", 1.0, 0.25).set_delay(0.05 + i * 0.05)

func toggle() -> void:
	if ui.inv.open:
		return
	open = not open
	ui.get_tree().paused = open
	clear_focus()
	ui.menus_changed()

	if pause_tween:
		pause_tween.kill()
	pause_tween = ui.create_tween()

	if open:
		page = ""
		page_panel.visible = false
		menu_group.visible = true
		pause_root.visible = true
		pause_root.modulate.a = 0.0
		pause_tween.tween_property(pause_root, "modulate:a", 1.0, 0.25)
		play_intro()
	else:
		pause_tween.tween_property(pause_root, "modulate:a", 0.0, 0.2)
		pause_tween.tween_callback(func() -> void:
			pause_root.visible = false
			page_panel.visible = false
			page = ""
		)

func back_or_close() -> void:
	if page != "":
		back_to_menu()
	else:
		toggle()

func show_page(p: String) -> void:
	clear_focus()
	page = p
	menu_group.visible = false
	for k in pages.keys():
		pages[k].visible = (k == p)
	if p == "settings":
		set_scroll.scroll_vertical = 0
		select_tab(0, false)

	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	var pw: float = page_w()
	page_panel.size = Vector2(pw, vp.y)
	page_panel.visible = true
	page_panel.position = Vector2(-pw, 0.0)
	page_panel.modulate.a = 0.0

	if page_tween:
		page_tween.kill()
	page_tween = ui.create_tween().set_parallel(true)
	page_tween.tween_property(page_panel, "position:x", 0.0, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	page_tween.tween_property(page_panel, "modulate:a", 1.0, 0.2)
	pages[p].modulate.a = 1.0

func back_to_menu() -> void:
	if page == "":
		return
	clear_focus()
	page = ""
	var pw: float = page_w()
	if page_tween:
		page_tween.kill()
	page_tween = ui.create_tween().set_parallel(true)
	page_tween.tween_property(page_panel, "position:x", -pw, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	page_tween.tween_property(page_panel, "modulate:a", 0.0, 0.25)
	page_tween.chain().tween_callback(func() -> void: page_panel.visible = false)
	menu_group.visible = true
	play_intro()

# ---------- INPUT AND FOCUS ----------
func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_accept"):
		return accept()
	if event.is_action_pressed("ui_cancel"):
		back_or_close()
		return true
	return false

func accept() -> bool:
	if focused is BaseButton and is_instance_valid(focused):
		focused.pressed.emit()
		return true
	return false

func step(dx: int, dy: int) -> void:
	if dy != 0:
		var list: Array = nav_items()
		if list.is_empty():
			return
		var i: int = list.find(focused)
		i = 0 if i == -1 else wrapi(i + dy, 0, list.size())
		set_focus_item(list[i])
		return
	if dx != 0 and focused != null and is_instance_valid(focused):
		nav_adjust(focused, dx)

func on_mouse_moved() -> void:
	clear_focus()

func clear_focus() -> void:
	if focused != null and is_instance_valid(focused):
		set_focus(focused, false)
	focused = null

func nav_items() -> Array:
	var out: Array = []
	if not open:
		return out
	if page == "":
		for b in menu_buttons:
			if b.is_visible_in_tree():
				out.append(b)
	else:
		collect_focus(page_panel, out)
	return out

func collect_focus(node: Node, out: Array) -> void:
	for ch in node.get_children():
		var c := ch as Control
		if c and c.is_visible_in_tree():
			if c is BaseButton or c is Range:
				out.append(c)
			collect_focus(c, out)

func set_focus_item(c) -> void:
	if c == focused:
		return
	clear_focus()
	focused = c
	set_focus(c, true)
	call_deferred("reveal", c)

func set_focus(c, on: bool) -> void:
	if c is BaseButton:
		UI.set_focus_visual(c, on)
	elif c is Range:
		c.self_modulate = Color(1.25, 1.25, 1.22) if on else Color.WHITE

func reveal(c) -> void:
	if page == "" or c == null or not is_instance_valid(c):
		return
	var p: Node = c.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			return
		p = p.get_parent()

func nav_adjust(c, dir: int) -> void:
	if c is Range:
		c.value = clampf(c.value + dir * c.step, c.min_value, c.max_value)
	elif c is BaseButton and c.has_meta("kind"):
		match str(c.get_meta("kind")):
			"tab":
				select_tab(int(c.get_meta("tab")) + dir)
				set_focus_item(tab_buttons[current_tab])
			"choice":
				cycle(str(c.get_meta("key")), c.get_meta("options"), dir)
			"toggle":
				c.pressed.emit()
