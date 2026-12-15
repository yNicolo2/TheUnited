extends CanvasLayer

const ItemIcons = preload("res://Scripts/item_icons.gd")
const PICKUP_SCRIPT: Script = preload("res://Scripts/pickup.gd")

const INV_WIDTH: float = 460.0
const PAGE_WIDTH: float = 760.0
const SETTINGS_FILE: String = "user://settings.cfg"
const VERSION_TEXT: String = "0.0.1 ALPHA"
const GRAB_RANGE: float = 2.4
const BLUR_STRENGTH: float = 2.6
const TOAST_X: float = 28.0
const TOAST_HIDE_X: float = -420.0
const TOAST_Y: float = 28.0

# muted field palette: dark olive-grey, paper-white text, no glow
const PANEL: Color = Color(0.055, 0.058, 0.056, 0.97)
const PANEL_SOFT: Color = Color(0.075, 0.078, 0.075, 0.96)
const SLOT_BG: Color = Color(0.09, 0.093, 0.09, 0.95)
const HOVER_BG: Color = Color(0.14, 0.145, 0.135, 1.0)
const FIELD_BG: Color = Color(0.075, 0.078, 0.075, 1.0)
const LINE: Color = Color(0.26, 0.27, 0.25, 1.0)
const LINE_SOFT: Color = Color(1, 1, 1, 0.07)
const TEXT: Color = Color(0.9, 0.9, 0.87)
const MUTED: Color = Color(0.52, 0.53, 0.5)
const ACCENT: Color = Color(0.8, 0.78, 0.7)
const BAR_FILL: Color = Color(0.78, 0.78, 0.75)
const BAR_FULL: Color = Color(0.5, 0.5, 0.48)
const HEALTH_COL: Color = Color(0.62, 0.36, 0.33)
const SHIELD_COL: Color = Color(0.42, 0.56, 0.62)

const VIG_SHADER: String = """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float v = smoothstep(0.25, 0.85, length(d) * 1.5);
	COLOR = vec4(0.0, 0.0, 0.0, v * strength);
}
"""

const DIM_SHADER: String = """
shader_type canvas_item;
void fragment() {
	float a = mix(0.82, 0.5, UV.x);
	COLOR = vec4(0.02, 0.022, 0.02, a);
}
"""

const BLUR_SHADER: String = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 4.0) = 0.0;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * amount * 2.0;
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float w = exp(-float(x * x + y * y) * 0.35);
			acc += texture(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * px).rgb * w;
			wsum += w;
		}
	}
	float a = clamp(amount * 0.5, 0.0, 1.0);
	COLOR = vec4(acc / wsum * 0.9, a);
}
"""

const ITEM_DB: Dictionary = {
	"WATER": {"color": Color(0.5, 0.3, 0.15), "w": 0.5},
	"BOTTLE": {"color": Color(0.25, 0.4, 0.55), "w": 0.3},
	"RATION": {"color": Color(0.45, 0.45, 0.3), "w": 0.4},
	"BAG": {"color": Color(0.35, 0.3, 0.22), "w": 1.2},
	"HERBS": {"color": Color(0.2, 0.42, 0.2), "w": 0.1},
	"MAG": {"color": Color(0.22, 0.26, 0.18), "w": 0.3},
	"KIT": {"color": Color(0.5, 0.5, 0.55), "w": 0.6},
	"KNIFE": {"color": Color(0.62, 0.62, 0.62), "w": 0.2},
	"LIGHTER": {"color": Color(0.25, 0.25, 0.25), "w": 0.02},
}

const SECTIONS: Array = [
	{"name": "CAMPING BACKPACK", "cols": 6, "rows": 3},
	{"name": "TACTICAL RIG", "cols": 4, "rows": 2},
	{"name": "POCKETS", "cols": 4, "rows": 1},
	{"name": "POUCH", "cols": 4, "rows": 1},
]

const START_ITEMS: Dictionary = {
	0: "WATER", 1: "BOTTLE", 2: "RATION", 6: "BAG", 7: "HERBS",
	18: "MAG", 19: "MAG", 22: "KIT",
	26: "KNIFE", 27: "LIGHTER",
}

var player
var cfg: ConfigFile = ConfigFile.new()
var settings: Dictionary = {
	"display": 0,
	"vsync": true,
	"fps": 0,
	"show_fps": false,
	"fov": 74.0,
	"sens": 1.0,
	"invert_y": false,
	"crouch_toggle": false,
	"head_bob": 1.0,
	"cam_shake": 1.0,
	"pad_sens": 1.0,
	"pad_deadzone": 0.2,
	"rumble": true,
	"volume": 1.0,
	"mute_unfocused": false,
	"crosshair": true,
	"show_bar": true,
	"show_state": true,
	"vignette": 1.0,
	"menu_blur": true,
	"quality": 2,
	"shadows": 2,
	"msaa": 0,
	"render_scale": 1.0,
	"ssao": true,
	"glow": true,
	"brightness": 1.0,
}
var value_labels: Dictionary = {}   # key -> Label
var ctl_refs: Dictionary = {}       # key -> Control (button or slider)

var health: float = 100.0
var shield: float = 62.0
var max_health: float = 100.0
var max_shield: float = 100.0
var vit_hp_bar: ProgressBar
var vit_hp_val: Label
var vit_sh_bar: ProgressBar
var vit_sh_val: Label
var hint_label: Label

var stamina_target: float = 100.0
var bar_alpha: float = 0.0
var vig_now: float = 0.0
var fps_timer: float = 0.0
var prompt_alpha: float = 0.0
var scroll_f: float = 0.0
var scroll_target: float = 0.0
var bar_drag: bool = false

var inv_open: bool = false
var pause_open: bool = false
var current_page: String = ""
var current_tab: int = 0

var inv_tween: Tween
var pause_tween: Tween
var page_tween: Tween
var blur_tween: Tween
var toast_tween: Tween

var drag_from: int = -1
var selected_slot: int = -1
var inv_cursor: int = 0
var ctx_slot: int = -1

var pad_mode: bool = false
var nav_active: bool = false
var nav_current = null
var nav_hold: float = 0.0
var nav_first: bool = true
var focused = null

var items: Array = []
var slot_panels: Array = []
var slot_icons: Array = []
var slot_labels: Array = []
var sec_info: Array = []
var tab_buttons: Array = []
var tab_bodies: Array = []
var menu_buttons: Array = []

var crosshair_h: ColorRect
var crosshair_v: ColorRect
var stamina_bar: ProgressBar
var fill_style: StyleBoxFlat
var state_label: Label
var fps_label: Label
var vignette: ColorRect
var vig_mat: ShaderMaterial
var blur_rect: ColorRect
var blur_mat: ShaderMaterial
var prompt_label: Label
var toast_panel: PanelContainer
var toast_title: Label
var toast_hint: Label
var inv_panel: PanelContainer
var inv_scroll: ScrollContainer
var ctx_panel: PanelContainer
var ctx_title: Label
var pause_root: Control
var menu_group: Control
var menu_head: Label
var menu_rule: ColorRect
var menu_list: VBoxContainer
var page_panel: PanelContainer
var pages: Dictionary = {}
var version_label: Label
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var main_viewport: Viewport

func setup(p) -> void:
	player = p
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5
	main_viewport = get_viewport()

	items.resize(_total_slots())
	for k in START_ITEMS.keys():
		items[k] = _make_item(START_ITEMS[k])

	player.stamina_changed.connect(_on_stamina)
	player.state_changed.connect(_on_state)
	main_viewport.size_changed.connect(_layout)

	_load_settings()
	_build_crosshair()
	_build_hud()
	_build_inventory()
	set_vitals(health, shield)
	_build_pause()
	_build_ctx()
	_find_world_nodes()
	_apply_graphics()
	_apply_hud_flags()
	_build_version()   # added last so it draws above everything
	_layout()

# ---------- VITALS (llamar desde el sistema de vida) ----------
func set_vitals(hp: float, sh: float) -> void:
	health = clampf(hp, 0.0, max_health)
	shield = clampf(sh, 0.0, max_shield)
	if vit_hp_bar == null:
		return
	vit_hp_bar.value = health / max_health * 100.0
	vit_sh_bar.value = shield / max_shield * 100.0
	vit_hp_val.text = "%d / %d" % [roundi(health), int(max_health)]
	vit_sh_val.text = "%d / %d" % [roundi(shield), int(max_shield)]

# ---------- INPUT ----------
func _input(event: InputEvent) -> void:
	if _pad_pressed(event):
		pad_mode = true
	elif event is InputEventKey and event.is_pressed():
		pad_mode = false
	if event is InputEventMouseMotion and nav_active:
		nav_active = false
		_refresh_focus()

	if event.is_action_pressed("pause_menu"):
		if ctx_panel.visible:
			_close_ctx()
		elif inv_open:
			_toggle_inventory()
		elif current_page != "":
			_back_to_menu()
		else:
			_toggle_pause()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("inventory") and not pause_open:
		_toggle_inventory()
		get_viewport().set_input_as_handled()
		return

	if inv_open or pause_open:
		if event.is_action_pressed("ui_accept"):
			_nav_accept()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			_nav_cancel()
			get_viewport().set_input_as_handled()
			return
		if inv_open and pad_mode and event.is_action_pressed("interact"):
			_drop_slot(inv_cursor)
			get_viewport().set_input_as_handled()
			return
		if inv_open and event is InputEventJoypadButton and event.is_pressed():
			if (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
				_toggle_section(_section_of(inv_cursor))
				get_viewport().set_input_as_handled()
				return
	elif event.is_action_pressed("interact"):
		var near = _nearest_pickup()
		if near != null:
			_try_pickup(near)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		_mouse_button(event as InputEventMouseButton)

func _pad_pressed(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.is_pressed()
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.5
	return false

func _mouse_button(mb: InputEventMouseButton) -> void:
	if ctx_panel.visible and mb.pressed and not ctx_panel.get_global_rect().has_point(mb.position):
		_close_ctx()
	if not inv_open:
		return
	if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if inv_panel.get_global_rect().has_point(mb.position):
			var dir: float = -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			scroll_target = clampf(scroll_target + dir * 90.0, 0.0, _max_scroll())
			get_viewport().set_input_as_handled()
	elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		bar_drag = false
		scroll_f = float(inv_scroll.scroll_vertical)
		scroll_target = scroll_f
		if drag_from >= 0:
			# let the GUI finish the drop first, then check where it landed
			call_deferred("_finish_drag", mb.position)

func _finish_drag(pos: Vector2) -> void:
	if drag_from < 0:
		return
	var from: int = drag_from
	drag_from = -1
	if not inv_panel.get_global_rect().has_point(pos):
		_drop_slot(from)

func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			bar_drag = true

func _max_scroll() -> float:
	var bar: VScrollBar = inv_scroll.get_v_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if bool(settings["mute_unfocused"]):
			AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, false)

func _process(delta: float) -> void:
	if player == null:
		return
	var want_bar: float = 1.0 if (player.is_sprinting and bool(settings["show_bar"])) else 0.0
	bar_alpha = lerpf(bar_alpha, want_bar, 8.0 * delta)
	stamina_bar.modulate.a = bar_alpha
	stamina_bar.value = lerpf(stamina_bar.value, stamina_target, 14.0 * delta)

	# silver while draining, soft grey once it is almost full
	var fullness: float = clampf(stamina_bar.value / maxf(stamina_bar.max_value, 1.0), 0.0, 1.0)
	fill_style.bg_color = BAR_FILL.lerp(BAR_FULL, smoothstep(0.92, 1.0, fullness))

	vig_now = lerpf(vig_now, float(player.fatigue) * 0.9 * float(settings["vignette"]), 3.0 * delta)
	vig_mat.set_shader_parameter("strength", clampf(vig_now, 0.0, 1.0))

	if inv_open and not bar_drag:
		scroll_f = lerpf(scroll_f, scroll_target, minf(1.0, 14.0 * delta))
		inv_scroll.scroll_vertical = int(round(scroll_f))

	if inv_open or pause_open:
		_poll_nav(delta)
	if inv_open:
		_update_hint()
	_update_prompt(delta)

	if fps_label.visible:
		fps_timer += delta
		if fps_timer >= 0.25:
			fps_timer = 0.0
			fps_label.text = "%d FPS" % int(Engine.get_frames_per_second())

func _update_hint() -> void:
	var t: String = "A  select      B  back      X  drop      Y  fold" if pad_mode \
		else "Drag to move     Drag outside to drop     Right-click for options"
	if hint_label.text != t:
		hint_label.text = t

func _on_stamina(value: float, max_value: float) -> void:
	stamina_target = value
	stamina_bar.max_value = max_value

func _on_state(state_name: String) -> void:
	state_label.text = state_name
	var tw := create_tween()
	tw.tween_property(state_label, "modulate:a", 0.3, 0.08)
	tw.tween_property(state_label, "modulate:a", 1.0, 0.2)

func _layout() -> void:
	var vp: Vector2 = main_viewport.get_visible_rect().size
	var c: Vector2 = vp / 2.0
	crosshair_h.position = Vector2(c.x - 8.0, c.y - 1.0)
	crosshair_v.position = Vector2(c.x - 1.0, c.y - 8.0)
	stamina_bar.position = Vector2(vp.x / 2.0 - 120.0, vp.y - 60.0)
	state_label.position = Vector2(28.0, vp.y - 48.0)
	fps_label.position = Vector2(vp.x - 120.0, 14.0)
	prompt_label.position = Vector2(c.x - 210.0, c.y + 70.0)
	version_label.position = Vector2(vp.x - 150.0, vp.y - 28.0)
	inv_panel.size = Vector2(INV_WIDTH, vp.y)
	inv_panel.position.y = 0.0
	if not inv_open:
		inv_panel.position.x = vp.x
	if page_panel != null:
		page_panel.size = Vector2(PAGE_WIDTH, vp.y)
		if current_page == "" and not page_panel.visible:
			page_panel.position.x = -PAGE_WIDTH
	_layout_menu()

func _refresh_mouse() -> void:
	player.set_menus_open(pause_open or inv_open)

# ---------- ESTILOS (cuadrados, sin esquinas) ----------
func _flat(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(0)
	s.content_margin_left = pad
	return s

func _lit_box(bg: Color = HOVER_BG, pad: int = 14) -> StyleBoxFlat:
	var s := _flat(bg, ACCENT, 0, pad)
	s.border_width_left = 2
	return s

func _field_style() -> StyleBoxFlat:
	return _flat(FIELD_BG, LINE, 1, 10)

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _rule(col: Color = LINE_SOFT) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _pad(l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	return m

func _square_tex(col: Color, w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return ImageTexture.create_from_image(img)

# flat text button: no border, lit bar on the left when hovered or focused
func _flat_btn(text: String, cb: Callable, min_size: Vector2, font_size: int, pad: int = 14) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = min_size
	b.add_theme_stylebox_override("normal", _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, pad))
	b.add_theme_stylebox_override("hover", _lit_box(HOVER_BG, pad))
	b.add_theme_stylebox_override("pressed", _lit_box(Color(0.19, 0.2, 0.19, 1.0), pad))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.add_theme_font_size_override("font_size", font_size)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

func _set_base(b: Button, st: StyleBox) -> void:
	if b.has_meta("base_normal"):
		b.set_meta("base_normal", st)
	else:
		b.add_theme_stylebox_override("normal", st)

func _total_slots() -> int:
	var t: int = 0
	for s in SECTIONS:
		t += int(s["cols"]) * int(s["rows"])
	return t

func _make_item(n: String) -> Dictionary:
	var d: Dictionary = ITEM_DB[n].duplicate()
	d["name"] = n
	return d

# ---------- MIRA ----------
func _build_crosshair() -> void:
	crosshair_h = ColorRect.new()
	crosshair_h.size = Vector2(16, 2)
	crosshair_h.color = Color.WHITE
	crosshair_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair_h)

	crosshair_v = ColorRect.new()
	crosshair_v.size = Vector2(2, 16)
	crosshair_v.color = Color.WHITE
	crosshair_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair_v)

# ---------- HUD ----------
func _build_hud() -> void:
	vig_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = VIG_SHADER
	vig_mat.shader = sh

	vignette = ColorRect.new()
	vignette.color = Color.WHITE
	vignette.material = vig_mat
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	# blur sits above the world and HUD, below the menus
	blur_mat = ShaderMaterial.new()
	var bsh := Shader.new()
	bsh.code = BLUR_SHADER
	blur_mat.shader = bsh
	blur_mat.set_shader_parameter("amount", 0.0)
	blur_rect = ColorRect.new()
	blur_rect.color = Color.WHITE
	blur_rect.material = blur_mat
	blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_rect.visible = false
	add_child(blur_rect)

	fill_style = _flat(BAR_FILL)
	stamina_bar = ProgressBar.new()
	stamina_bar.show_percentage = false
	stamina_bar.min_value = 0.0
	stamina_bar.max_value = 100.0
	stamina_bar.value = 100.0
	stamina_bar.size = Vector2(240, 4)
	stamina_bar.add_theme_stylebox_override("fill", fill_style)
	stamina_bar.add_theme_stylebox_override("background", _flat(Color(0, 0, 0, 0.5)))
	stamina_bar.modulate.a = 0.0
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stamina_bar)

	state_label = _label("IDLE", 12, Color(0.85, 0.87, 0.9, 0.7))
	add_child(state_label)

	fps_label = _label("0 FPS", 14, TEXT)
	fps_label.visible = false
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.custom_minimum_size = Vector2(100, 0)
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	fps_label.add_theme_constant_override("outline_size", 5)
	add_child(fps_label)

	prompt_label = _label("", 17, TEXT)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.size = Vector2(420, 30)
	prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	prompt_label.add_theme_constant_override("outline_size", 6)
	prompt_label.visible = false
	add_child(prompt_label)

	toast_panel = PanelContainer.new()
	var ts := _flat(PANEL_SOFT, Color(0, 0, 0, 0), 0, 16)
	ts.border_width_left = 2
	ts.border_color = ACCENT
	ts.content_margin_right = 16
	ts.content_margin_top = 10
	ts.content_margin_bottom = 10
	toast_panel.add_theme_stylebox_override("panel", ts)
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.position = Vector2(TOAST_HIDE_X, TOAST_Y)
	add_child(toast_panel)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	toast_panel.add_child(tv)
	toast_title = _label("", 20, TEXT)
	toast_hint = _label("", 12, MUTED)
	tv.add_child(toast_title)
	tv.add_child(toast_hint)

# ---------- PICKUPS Y PROMPT ----------
func _nearest_pickup():
	if player == null:
		return null
	var best = null
	var best_d: float = GRAB_RANGE
	for n in get_tree().get_nodes_in_group("pickups"):
		var pk = n
		if pk.collected or pk.is_queued_for_deletion():
			continue
		var d: float = pk.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = pk
	return best

func _update_prompt(delta: float) -> void:
	var near = null
	if not (inv_open or pause_open):
		near = _nearest_pickup()
	if near != null:
		var key: String = "X" if pad_mode else "F"
		prompt_label.text = "%s - Grab (%s)" % [key, str(near.item["name"])]
	prompt_alpha = lerpf(prompt_alpha, 1.0 if near != null else 0.0, 12.0 * delta)
	prompt_label.modulate.a = prompt_alpha
	prompt_label.visible = prompt_alpha > 0.01

func _try_pickup(pk) -> void:
	var slot: int = items.find(null)
	if slot == -1:
		_toast("Inventory full", "Drop something to make room")
		_rumble(0.05, 0.1, 0.1)
		return
	items[slot] = pk.item.duplicate()
	_draw_slot(slot)
	_pop_slot(slot)
	_update_headers()
	pk.collect()
	_toast("Picked up (%s)" % [pk.item["name"]], "Press TAB to open inventory")
	_rumble(0.2, 0.35, 0.12)

func _toast(title: String, hint: String) -> void:
	toast_title.text = title
	toast_hint.text = hint
	if toast_tween:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_property(toast_panel, "position:x", TOAST_X, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	toast_tween.tween_interval(2.8)
	toast_tween.tween_property(toast_panel, "position:x", TOAST_HIDE_X, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

func _spawn_drop(it: Dictionary) -> void:
	if player == null:
		return
	var pk = RigidBody3D.new()
	pk.set_script(PICKUP_SCRIPT)
	get_parent().add_child(pk)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	pk.setup(it.duplicate(), player.global_position + fwd * 0.9 + Vector3.UP * 0.9, fwd * 1.4 + Vector3.UP * 1.2)

func _rumble(weak: float, strong: float, secs: float) -> void:
	if not bool(settings["rumble"]):
		return
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak, strong, secs)

# ---------- INVENTARIO ----------
func _build_inventory() -> void:
	inv_panel = PanelContainer.new()
	var s := _flat(PANEL, LINE, 0)
	s.border_width_left = 1
	inv_panel.add_theme_stylebox_override("panel", s)
	inv_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	inv_panel.visible = false
	add_child(inv_panel)

	var m := _pad(24, 22, 22, 18)
	inv_panel.add_child(m)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	m.add_child(root)

	var top := HBoxContainer.new()
	var title := _label("INVENTORY", 15, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_label("TAB", 11, MUTED))
	root.add_child(top)

	root.add_child(_vital_row("HEALTH", HEALTH_COL, true))
	root.add_child(_vital_row("SHIELD", SHIELD_COL, false))
	root.add_child(_rule(LINE))

	inv_scroll = ScrollContainer.new()
	inv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar: VScrollBar = inv_scroll.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(3, 0)
	bar.add_theme_stylebox_override("scroll", _flat(Color(1, 1, 1, 0.03)))
	bar.add_theme_stylebox_override("grabber", _flat(Color(0.42, 0.43, 0.41)))
	bar.add_theme_stylebox_override("grabber_highlight", _flat(Color(0.7, 0.7, 0.67)))
	bar.add_theme_stylebox_override("grabber_pressed", _flat(Color(0.7, 0.7, 0.67)))
	bar.gui_input.connect(_on_bar_input)
	root.add_child(inv_scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_scroll.add_child(vbox)

	var index: int = 0
	for i in SECTIONS.size():
		var sec: Dictionary = SECTIONS[i]
		var wrap := VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 6)

		var header := _flat_btn("", Callable(), Vector2(0, 26), 12, 0)
		header.pressed.connect(func() -> void: _toggle_section(i))
		wrap.add_child(header)

		var grid := GridContainer.new()
		grid.columns = int(sec["cols"])
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		wrap.add_child(grid)

		var start: int = index
		var count: int = int(sec["cols"]) * int(sec["rows"])
		for k in count:
			grid.add_child(_make_slot(index))
			index += 1

		sec_info.append({"name": sec["name"], "header": header, "grid": grid, "wrap": wrap, "start": start, "count": count})
		vbox.add_child(wrap)
		_update_header(i)

	hint_label = _label("", 11, MUTED)
	root.add_child(hint_label)

func _vital_row(title: String, col: Color, is_hp: bool) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var l := _label(title, 11, MUTED)
	l.custom_minimum_size = Vector2(64, 0)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.custom_minimum_size = Vector2(0, 6)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _flat(Color(0.12, 0.125, 0.12)))
	bar.add_theme_stylebox_override("fill", _flat(col))
	var v := _label("", 11, TEXT)
	v.custom_minimum_size = Vector2(76, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l)
	h.add_child(bar)
	h.add_child(v)
	if is_hp:
		vit_hp_bar = bar
		vit_hp_val = v
	else:
		vit_sh_bar = bar
		vit_sh_val = v
	return h

func _toggle_section(i: int) -> void:
	var info: Dictionary = sec_info[i]
	var grid: GridContainer = info["grid"]
	var target: bool = not grid.visible
	grid.visible = true
	grid.modulate.a = 0.0 if target else 1.0
	_update_header(i)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(grid, "modulate:a", 1.0 if target else 0.0, 0.2)
	if not target:
		tw.chain().tween_callback(func() -> void:
			grid.visible = false
			_ensure_cursor()
			_refresh_focus()
		)
	_ensure_cursor()
	_refresh_focus()

func _update_header(i: int) -> void:
	var info: Dictionary = sec_info[i]
	var w: float = 0.0
	for j in range(info["start"], info["start"] + info["count"]):
		if items[j] != null:
			w += float(items[j]["w"])
	var grid: GridContainer = info["grid"]
	var header: Button = info["header"]
	header.text = ("-   " if grid.visible else "+   ") + str(info["name"]) + "     %.1f kg" % w

func _update_headers() -> void:
	for i in sec_info.size():
		_update_header(i)

func _make_slot(idx: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(60, 60)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.pivot_offset = Vector2(30, 30)

	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.pivot_offset = Vector2(30, 30)
	p.add_child(icon)

	var lbl := _label("", 9, MUTED)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	p.add_child(lbl)

	p.set_drag_forwarding(
		Callable(self, "_slot_get_drag").bind(idx),
		Callable(self, "_slot_can_drop").bind(idx),
		Callable(self, "_slot_drop").bind(idx))

	p.mouse_entered.connect(func() -> void: _hover(p, true))
	p.mouse_exited.connect(func() -> void: _hover(p, false))
	p.gui_input.connect(_slot_gui.bind(idx))

	slot_panels.append(p)
	slot_icons.append(icon)
	slot_labels.append(lbl)
	_draw_slot(idx)
	return p

func _hover(p: Control, on: bool) -> void:
	var tw := create_tween()
	tw.tween_property(p, "modulate", Color(1.08, 1.08, 1.08) if on else Color.WHITE, 0.12)

func _draw_slot(idx: int) -> void:
	var it = items[idx]
	var ic: TextureRect = slot_icons[idx]
	var lb: Label = slot_labels[idx]
	ic.visible = it != null
	lb.visible = it != null
	if it != null:
		ic.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
		lb.text = str(it["name"])
	_style_slot(idx)

# selected = grabbed with A / click; cursor = where the pad is pointing
func _style_slot(idx: int) -> void:
	var st: StyleBoxFlat
	if idx == selected_slot:
		st = _flat(Color(0.2, 0.2, 0.19, 1.0), ACCENT, 2)
	elif inv_open and nav_active and idx == inv_cursor:
		st = _flat(HOVER_BG, ACCENT, 2)
	else:
		st = _flat(SLOT_BG, LINE, 1)
	slot_panels[idx].add_theme_stylebox_override("panel", st)

func _refresh_selected() -> void:
	for i in slot_panels.size():
		_style_slot(i)

func _pop_slot(idx: int) -> void:
	var ic: TextureRect = slot_icons[idx]
	ic.scale = Vector2(0.45, 0.45)
	var tw := create_tween()
	tw.tween_property(ic, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _wobble(idx: int) -> void:
	var ic: TextureRect = slot_icons[idx]
	ic.rotation = 0.22
	var tw := create_tween()
	tw.tween_property(ic, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _swap_slots(a: int, b: int) -> void:
	var tmp = items[a]
	items[a] = items[b]
	items[b] = tmp
	_draw_slot(a)
	_draw_slot(b)
	_wobble(a)
	_wobble(b)
	_update_headers()

func _slot_get_drag(_at_pos: Vector2, idx: int) -> Variant:
	if items[idx] == null:
		return null
	drag_from = idx
	var prev := TextureRect.new()
	prev.texture = ItemIcons.get_icon(str(items[idx]["name"]), items[idx]["color"])
	prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prev.custom_minimum_size = Vector2(56, 56)
	slot_panels[idx].set_drag_preview(prev)
	return {"from": idx}

func _slot_can_drop(_at_pos: Vector2, data: Variant, _idx: int) -> bool:
	return data is Dictionary and data.has("from")

func _slot_drop(_at_pos: Vector2, data: Variant, idx: int) -> void:
	var from: int = int(data["from"])
	drag_from = -1
	if from != idx:
		_swap_slots(from, idx)

func _slot_gui(ev: InputEvent, idx: int) -> void:
	if ev is InputEventMouseButton and ev.is_pressed():
		if (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			_open_ctx(idx, get_viewport().get_mouse_position())

func _drop_slot(idx: int) -> void:
	if idx < 0 or items[idx] == null:
		return
	var it: Dictionary = items[idx]
	_spawn_drop(it)
	_rumble(0.1, 0.18, 0.1)
	if selected_slot == idx:
		selected_slot = -1
		_refresh_selected()
	var ic: TextureRect = slot_icons[idx]
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ic, "modulate:a", 0.0, 0.14)
	tw.tween_property(ic, "scale", Vector2(0.4, 0.4), 0.14)
	tw.chain().tween_callback(func() -> void:
		items[idx] = null
		ic.scale = Vector2.ONE
		ic.modulate.a = 1.0
		_draw_slot(idx)
		_update_headers()
	)

# ---------- MENÚ CONTEXTUAL (click derecho) ----------
func _build_ctx() -> void:
	ctx_panel = PanelContainer.new()
	ctx_panel.custom_minimum_size = Vector2(170, 0)
	ctx_panel.add_theme_stylebox_override("panel", _flat(Color(0.05, 0.055, 0.055, 0.98), LINE, 1))
	ctx_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ctx_panel.visible = false
	add_child(ctx_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	ctx_panel.add_child(v)

	var head := _pad(12, 9, 12, 7)
	ctx_title = _label("", 11, MUTED)
	head.add_child(ctx_title)
	v.add_child(head)
	v.add_child(_rule(LINE))
	v.add_child(_flat_btn("Drop", _ctx_drop, Vector2(170, 34), 13, 12))

func _open_ctx(idx: int, at: Vector2) -> void:
	if items[idx] == null:
		return
	ctx_slot = idx
	ctx_title.text = str(items[idx]["name"]).to_lower()
	var vp: Vector2 = main_viewport.get_visible_rect().size
	ctx_panel.position = Vector2(minf(at.x, vp.x - 180.0), minf(at.y, vp.y - 80.0))
	ctx_panel.visible = true
	ctx_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(ctx_panel, "modulate:a", 1.0, 0.12)

func _close_ctx() -> void:
	ctx_panel.visible = false
	ctx_slot = -1

func _ctx_drop() -> void:
	var idx: int = ctx_slot
	_close_ctx()
	_drop_slot(idx)

# ---------- CURSOR DE INVENTARIO (mando) ----------
func _visible_slot_ids() -> Array:
	var out: Array = []
	for info in sec_info:
		if info["grid"].visible:
			for j in range(info["start"], info["start"] + info["count"]):
				out.append(j)
	return out

func _section_of(idx: int) -> int:
	for i in sec_info.size():
		var info: Dictionary = sec_info[i]
		if idx >= info["start"] and idx < info["start"] + info["count"]:
			return i
	return 0

func _cols_of(idx: int) -> int:
	return int(SECTIONS[_section_of(idx)]["cols"])

func _ensure_cursor() -> void:
	var ids: Array = _visible_slot_ids()
	if ids.is_empty():
		return
	if not ids.has(inv_cursor):
		inv_cursor = ids[0]

func _inv_move(dx: int, dy: int) -> void:
	var ids: Array = _visible_slot_ids()
	if ids.is_empty():
		return
	var pos: int = ids.find(inv_cursor)
	if pos == -1:
		pos = 0
	if dx != 0:
		pos = clampi(pos + dx, 0, ids.size() - 1)
	elif dy != 0:
		pos = clampi(pos + dy * _cols_of(ids[pos]), 0, ids.size() - 1)
	inv_cursor = ids[pos]
	nav_active = true
	_refresh_focus()

func _inv_accept() -> void:
	if selected_slot == -1:
		if items[inv_cursor] != null:
			selected_slot = inv_cursor
			_pop_slot(inv_cursor)
	elif selected_slot == inv_cursor:
		selected_slot = -1
	else:
		_swap_slots(selected_slot, inv_cursor)
		selected_slot = -1
	_refresh_selected()

func _reveal_slot() -> void:
	if not inv_open or inv_cursor >= slot_panels.size():
		return
	var slot: Control = slot_panels[inv_cursor]
	if not is_instance_valid(slot):
		return
	inv_scroll.ensure_control_visible(slot)
	# keep the smooth scroll from fighting the jump
	scroll_target = float(inv_scroll.scroll_vertical)
	scroll_f = scroll_target

# ---------- MENÚ PAUSA ----------
func _build_pause() -> void:
	pause_root = Control.new()
	pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_root.visible = false
	add_child(pause_root)

	var dim_mat := ShaderMaterial.new()
	var dim_sh := Shader.new()
	dim_sh.code = DIM_SHADER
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

	menu_head = _label("PAUSED", 18, TEXT)
	menu_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_group.add_child(menu_head)

	menu_rule = ColorRect.new()
	menu_rule.color = LINE
	menu_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_group.add_child(menu_rule)

	menu_list = VBoxContainer.new()
	menu_list.add_theme_constant_override("separation", 2)
	menu_group.add_child(menu_list)

	var entries: Array = [
		["RESUME", _toggle_pause],
		["SETTINGS", func() -> void: _show_page("settings")],
		["GRAPHICS", func() -> void: _show_page("graphics")],
		["QUIT", func() -> void: get_tree().quit()],
	]
	for e in entries:
		var b := _flat_btn(str(e[0]), e[1], Vector2(300, 40), 15, 16)
		menu_list.add_child(b)
		menu_buttons.append(b)

	_build_pages()

func _layout_menu() -> void:
	if menu_head == null:
		return
	var vp: Vector2 = main_viewport.get_visible_rect().size
	var cy: float = vp.y * 0.5
	menu_head.position = Vector2(80.0, cy - 150.0)
	menu_rule.position = Vector2(64.0, cy - 116.0)
	menu_rule.size = Vector2(300.0, 1.0)
	menu_list.position = Vector2(64.0, cy - 104.0)

func _play_menu_intro() -> void:
	_layout_menu()
	menu_head.modulate.a = 0.0
	menu_rule.modulate.a = 0.0
	menu_list.position.x = 52.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(menu_head, "modulate:a", 1.0, 0.4)
	tw.tween_property(menu_rule, "modulate:a", 1.0, 0.4)
	tw.tween_property(menu_list, "position:x", 64.0, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	for i in menu_buttons.size():
		var b: Button = menu_buttons[i]
		b.modulate.a = 0.0
		tw.tween_property(b, "modulate:a", 1.0, 0.25).set_delay(0.05 + i * 0.05)

# ---------- PÁGINAS: SETTINGS / GRAPHICS ----------
func _page_box(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.visible = false
	v.add_child(_label(title, 13, MUTED))
	return v

# one scrollable area per tab (or per page); only the visible one scrolls
func _new_tab(parent: Control, register: bool = true) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.follow_focus = true
	var bar: VScrollBar = sc.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(3, 0)
	bar.add_theme_stylebox_override("scroll", _flat(Color(1, 1, 1, 0.03)))
	bar.add_theme_stylebox_override("grabber", _flat(Color(0.42, 0.43, 0.41)))
	bar.add_theme_stylebox_override("grabber_highlight", _flat(Color(0.7, 0.7, 0.67)))
	bar.add_theme_stylebox_override("grabber_pressed", _flat(Color(0.7, 0.7, 0.67)))
	parent.add_child(sc)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	sc.add_child(box)
	if register:
		tab_bodies.append(sc)
	return box

func _tab_style(on: bool) -> StyleBoxFlat:
	var s := _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0)
	if on:
		s.border_width_bottom = 2
		s.border_color = ACCENT
	return s

func _tab_button(text: String, i: int) -> Button:
	var b := _flat_btn(text, Callable(), Vector2(0, 30), 13, 0)
	b.set_meta("kind", "tab")
	b.set_meta("tab", i)
	b.pressed.connect(func() -> void: _select_tab(i))
	return b

func _select_tab(i: int) -> void:
	if tab_bodies.is_empty():
		return
	current_tab = wrapi(i, 0, tab_bodies.size())
	for k in tab_bodies.size():
		var on: bool = k == current_tab
		tab_bodies[k].visible = on
		_set_base(tab_buttons[k], _tab_style(on))
		tab_buttons[k].add_theme_color_override("font_color", TEXT if on else MUTED)
	_nav_focus_refresh()

# ---- rows and controls ----
func _row(title: String, field: Control) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, 46)
	h.add_theme_constant_override("separation", 16)
	var l := _label(title, 14, TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	h.add_child(field)
	wrap.add_child(h)
	wrap.add_child(_rule(LINE_SOFT))
	return wrap

func _choice_field(key: String, options: Array) -> Button:
	var b := _flat_btn("", Callable(), Vector2(250, 30), 13, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_color_override("font_color", TEXT)
	b.set_meta("kind", "choice")
	b.set_meta("key", key)
	b.set_meta("options", options)
	_set_base(b, _field_style())
	b.pressed.connect(func() -> void: _cycle(key, options, 1))
	ctl_refs[key] = b
	return b

func _toggle_field(key: String) -> Button:
	var b := _flat_btn("", Callable(), Vector2(90, 30), 13, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_color_override("font_color", TEXT)
	b.set_meta("kind", "toggle")
	b.set_meta("key", key)
	_set_base(b, _field_style())
	b.pressed.connect(func() -> void: _set_option(key, not bool(settings[key])))
	ctl_refs[key] = b
	return b

func _slider_field(key: String, mn: float, mx: float, step: float) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.custom_minimum_size = Vector2(340, 0)

	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step
	sl.value = float(settings[key])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(200, 16)
	sl.focus_mode = Control.FOCUS_NONE
	var track := _flat(Color(0.14, 0.145, 0.14))
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", _flat(ACCENT))
	sl.add_theme_stylebox_override("grabber_area_highlight", _flat(Color(0.95, 0.94, 0.9)))
	sl.add_theme_icon_override("grabber", _square_tex(Color(0.9, 0.9, 0.86), 8, 14))
	sl.add_theme_icon_override("grabber_highlight", _square_tex(Color.WHITE, 8, 14))
	sl.add_theme_icon_override("grabber_disabled", _square_tex(MUTED, 8, 14))

	var vl := _label(_fmt(key, settings[key]), 12, TEXT)
	vl.custom_minimum_size = Vector2(70, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_labels[key] = vl
	ctl_refs[key] = sl

	sl.value_changed.connect(func(v: float) -> void: _set_option(key, v))
	h.add_child(sl)
	h.add_child(vl)
	return h

func _cycle(key: String, options: Array, dir: int) -> void:
	var idx: int = wrapi(int(settings[key]) + dir, 0, options.size())
	_set_option(key, idx)

func _refresh_control(key: String) -> void:
	var c = ctl_refs.get(key)
	if c == null or not is_instance_valid(c):
		return
	if c is Button and c.has_meta("kind"):
		match str(c.get_meta("kind")):
			"choice":
				c.text = "<    %s    >" % str(c.get_meta("options")[int(settings[key])])
			"toggle":
				c.text = "ON" if bool(settings[key]) else "OFF"
	elif c is Range:
		c.set_value_no_signal(float(settings[key]))
	if value_labels.has(key):
		value_labels[key].text = _fmt(key, settings[key])

func _build_pages() -> void:
	page_panel = PanelContainer.new()
	var ps := _flat(PANEL, LINE, 0)
	ps.border_width_right = 1
	page_panel.add_theme_stylebox_override("panel", ps)
	page_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	page_panel.visible = false
	pause_root.add_child(page_panel)

	var m := _pad(48, 40, 40, 30)
	page_panel.add_child(m)

	# ---- SETTINGS ----
	var sp := _page_box("SETTINGS")
	sp.visible = false
	m.add_child(sp)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 24)
	sp.add_child(tab_row)
	sp.add_child(_rule(LINE))

	var names: Array = ["DISPLAY", "GAMEPLAY", "CONTROLS", "AUDIO", "INTERFACE"]
	for i in names.size():
		var tb := _tab_button(str(names[i]), i)
		tab_row.add_child(tb)
		tab_buttons.append(tb)

	var disp := _new_tab(sp)
	disp.add_child(_row("Display mode", _choice_field("display", ["Windowed", "Fullscreen", "Borderless"])))
	disp.add_child(_row("VSync", _toggle_field("vsync")))
	disp.add_child(_row("FPS cap", _slider_field("fps", 0.0, 240.0, 5.0)))
	disp.add_child(_row("Show FPS", _toggle_field("show_fps")))
	disp.add_child(_row("Field of view", _slider_field("fov", 60.0, 100.0, 1.0)))

	var game := _new_tab(sp)
	game.add_child(_row("Mouse sensitivity", _slider_field("sens", 0.2, 3.0, 0.05)))
	game.add_child(_row("Invert mouse Y", _toggle_field("invert_y")))
	game.add_child(_row("Toggle crouch", _toggle_field("crouch_toggle")))
	game.add_child(_row("Head bob", _slider_field("head_bob", 0.0, 1.5, 0.05)))
	game.add_child(_row("Camera shake", _slider_field("cam_shake", 0.0, 1.5, 0.05)))

	var ctl := _new_tab(sp)
	ctl.add_child(_row("Stick look speed", _slider_field("pad_sens", 0.2, 3.0, 0.05)))
	ctl.add_child(_row("Stick deadzone", _slider_field("pad_deadzone", 0.05, 0.5, 0.01)))
	ctl.add_child(_row("Controller rumble", _toggle_field("rumble")))

	var aud := _new_tab(sp)
	aud.add_child(_row("Master volume", _slider_field("volume", 0.0, 1.0, 0.01)))
	aud.add_child(_row("Mute when unfocused", _toggle_field("mute_unfocused")))

	var ifc := _new_tab(sp)
	ifc.add_child(_row("Crosshair", _toggle_field("crosshair")))
	ifc.add_child(_row("Stamina bar", _toggle_field("show_bar")))
	ifc.add_child(_row("State label", _toggle_field("show_state")))
	ifc.add_child(_row("Vignette", _slider_field("vignette", 0.0, 1.5, 0.05)))
	ifc.add_child(_row("Menu blur", _toggle_field("menu_blur")))

	sp.add_child(_rule(LINE))
	sp.add_child(_flat_btn("BACK", _back_to_menu, Vector2(0, 34), 13, 0))
	pages["settings"] = sp
	_select_tab(0)

	# ---- GRAPHICS ----
	var gp := _page_box("GRAPHICS")
	m.add_child(gp)
	var gbody := _new_tab(gp, false)
	gbody.add_child(_row("Quality", _choice_field("quality", ["Low", "Medium", "High", "Ultra"])))
	gbody.add_child(_row("Shadows", _choice_field("shadows", ["Off", "Low", "High"])))
	gbody.add_child(_row("Anti-aliasing", _choice_field("msaa", ["Off", "MSAA 2x", "MSAA 4x"])))
	gbody.add_child(_row("Render scale", _slider_field("render_scale", 0.5, 1.0, 0.05)))
	gbody.add_child(_row("SSAO", _toggle_field("ssao")))
	gbody.add_child(_row("Glow / bloom", _toggle_field("glow")))
	gbody.add_child(_row("Brightness", _slider_field("brightness", 0.6, 1.6, 0.05)))
	gp.add_child(_rule(LINE))
	gp.add_child(_flat_btn("BACK", _back_to_menu, Vector2(0, 34), 13, 0))
	pages["graphics"] = gp

	for k in settings.keys():
		_refresh_control(k)

func _show_page(page: String) -> void:
	current_page = page
	menu_group.visible = false
	for k in pages.keys():
		pages[k].visible = (k == page)

	var vp: Vector2 = main_viewport.get_visible_rect().size
	page_panel.size = Vector2(PAGE_WIDTH, vp.y)
	page_panel.visible = true
	page_panel.position = Vector2(-PAGE_WIDTH, 0.0)
	page_panel.modulate.a = 0.0

	if page_tween:
		page_tween.kill()
	page_tween = create_tween().set_parallel(true)
	page_tween.tween_property(page_panel, "position:x", 0.0, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	page_tween.tween_property(page_panel, "modulate:a", 1.0, 0.2)
	pages[page].modulate.a = 1.0
	_nav_focus_refresh()

func _back_to_menu() -> void:
	if current_page == "":
		return
	current_page = ""
	if page_tween:
		page_tween.kill()
	page_tween = create_tween().set_parallel(true)
	page_tween.tween_property(page_panel, "position:x", -PAGE_WIDTH, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	page_tween.tween_property(page_panel, "modulate:a", 0.0, 0.25)
	page_tween.chain().tween_callback(func() -> void: page_panel.visible = false)
	menu_group.visible = true
	_play_menu_intro()
	_nav_focus_refresh()

func _toggle_pause() -> void:
	if inv_open:
		return
	pause_open = not pause_open
	get_tree().paused = pause_open
	_refresh_mouse()
	_set_blur(pause_open)
	ctx_panel.visible = false

	if pause_tween:
		pause_tween.kill()
	pause_tween = create_tween()

	if pause_open:
		current_page = ""
		page_panel.visible = false
		menu_group.visible = true
		pause_root.visible = true
		pause_root.modulate.a = 0.0
		pause_tween.tween_property(pause_root, "modulate:a", 1.0, 0.25)
		_play_menu_intro()
		nav_current = null
		nav_active = pad_mode
		_nav_focus_refresh()
	else:
		nav_current = null
		nav_active = false
		_refresh_focus()
		pause_tween.tween_property(pause_root, "modulate:a", 0.0, 0.2)
		pause_tween.tween_callback(func() -> void:
			pause_root.visible = false
			page_panel.visible = false
			current_page = ""
		)

# ---------- MANDO / TECLADO EN MENÚS ----------
func _nav_items() -> Array:
	var out: Array = []
	if current_page == "":
		for b in menu_buttons:
			if b.is_visible_in_tree():
				out.append(b)
	else:
		_collect_focus(page_panel, out)
	return out

func _collect_focus(node: Node, out: Array) -> void:
	for ch in node.get_children():
		var c := ch as Control
		if c and c.is_visible_in_tree():
			if c is BaseButton or c is Range:
				out.append(c)
			_collect_focus(c, out)

func _nav_focus_refresh() -> void:
	if inv_open or not pause_open:
		return
	var list: Array = _nav_items()
	if list.is_empty():
		nav_current = null
	elif not list.has(nav_current):
		nav_current = list[0]
	_refresh_focus()

func _refresh_focus() -> void:
	if inv_open:
		_refresh_slots()
		if nav_active:
			call_deferred("_reveal_slot")
		return
	var target = null
	if pause_open and nav_active:
		target = nav_current
	if target == focused:
		return
	if focused != null and is_instance_valid(focused):
		_set_focus(focused, false)
	focused = target
	if focused != null:
		_set_focus(focused, true)
		call_deferred("_reveal", focused)

func _refresh_slots() -> void:
	for i in slot_panels.size():
		_style_slot(i)

# keeps the focused row visible inside its ScrollContainer
func _reveal(c) -> void:
	if current_page == "" or c == null or not is_instance_valid(c):
		return
	var p: Node = c.get_parent()
	while p != null:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			return
		p = p.get_parent()

func _set_focus(c, on: bool) -> void:
	if c is BaseButton:
		if on:
			if not c.has_meta("base_normal"):
				c.set_meta("base_normal", c.get_theme_stylebox("normal"))
			c.add_theme_stylebox_override("normal", _lit_box())
		elif c.has_meta("base_normal"):
			c.add_theme_stylebox_override("normal", c.get_meta("base_normal"))
			c.remove_meta("base_normal")
	else:
		c.self_modulate = Color(1.25, 1.25, 1.22) if on else Color.WHITE

func _poll_nav(delta: float) -> void:
	var ax: float = Input.get_axis("ui_left", "ui_right")
	var ay: float = Input.get_axis("ui_up", "ui_down")
	var dx: int = int(signf(ax)) if absf(ax) > 0.5 else 0
	var dy: int = int(signf(ay)) if absf(ay) > 0.5 else 0
	if dx == 0 and dy == 0:
		nav_hold = 0.0
		nav_first = true
		return
	nav_hold -= delta
	if nav_hold > 0.0:
		return
	nav_hold = 0.28 if nav_first else 0.1
	nav_first = false
	_nav_step(dx, dy)

func _nav_step(dx: int, dy: int) -> void:
	nav_active = true
	if inv_open:
		_inv_move(dx, dy)
		return
	if dy != 0:
		var list: Array = _nav_items()
		if list.is_empty():
			return
		var i: int = list.find(nav_current)
		i = 0 if i == -1 else wrapi(i + dy, 0, list.size())
		nav_current = list[i]
		_refresh_focus()
		return
	if dx != 0 and nav_current != null:
		_nav_adjust(nav_current, dx)

func _nav_adjust(c, dir: int) -> void:
	if c is Range:
		c.value = clampf(c.value + dir * c.step, c.min_value, c.max_value)
	elif c is BaseButton and c.has_meta("kind"):
		match str(c.get_meta("kind")):
			"tab":
				_select_tab(int(c.get_meta("tab")) + dir)
				nav_current = tab_buttons[current_tab]
				_refresh_focus()
			"choice":
				_cycle(str(c.get_meta("key")), c.get_meta("options"), dir)
			"toggle":
				c.pressed.emit()

func _nav_accept() -> void:
	if inv_open:
		_inv_accept()
		return
	var c = nav_current
	if c == null or not is_instance_valid(c):
		return
	nav_active = true
	if c is BaseButton:
		c.pressed.emit()

func _nav_cancel() -> void:
	if ctx_panel.visible:
		_close_ctx()
		return
	if inv_open:
		if selected_slot != -1:
			selected_slot = -1
			_refresh_selected()
			return
		_toggle_inventory()
		return
	if current_page != "":
		_back_to_menu()
	elif pause_open:
		_toggle_pause()

# ---------- BLUR ----------
func _set_blur_amount(v: float) -> void:
	blur_mat.set_shader_parameter("amount", v)

func _set_blur(on: bool) -> void:
	if blur_tween:
		blur_tween.kill()
	if on and not bool(settings["menu_blur"]):
		blur_rect.visible = false
		return
	if on:
		blur_rect.visible = true
	var from: float = float(blur_mat.get_shader_parameter("amount"))
	var target: float = BLUR_STRENGTH if on else 0.0
	blur_tween = create_tween()
	blur_tween.tween_method(_set_blur_amount, from, target, 0.35)
	if not on:
		blur_tween.tween_callback(func() -> void: blur_rect.visible = false)

# ---------- VERSIÓN ----------
func _build_version() -> void:
	version_label = _label(VERSION_TEXT, 11, Color(0.85, 0.87, 0.9, 0.45))
	version_label.size = Vector2(136, 20)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version_label)

# ---------- INVENTARIO (TAB) ----------
func _toggle_inventory() -> void:
	if pause_open:
		return
	inv_open = not inv_open
	_refresh_mouse()
	_close_ctx()
	selected_slot = -1
	_set_blur(inv_open)
	var vp: Vector2 = main_viewport.get_visible_rect().size
	if inv_tween:
		inv_tween.kill()
	inv_tween = create_tween().set_parallel(true)

	if inv_open:
		_ensure_cursor()
		nav_active = pad_mode
		inv_panel.visible = true
		inv_panel.modulate.a = 0.0
		inv_panel.position.x = vp.x
		scroll_f = 0.0
		scroll_target = 0.0
		inv_scroll.scroll_vertical = 0
		inv_tween.tween_property(inv_panel, "position:x", vp.x - INV_WIDTH, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		inv_tween.tween_property(inv_panel, "modulate:a", 1.0, 0.25)
		for i in sec_info.size():
			var w: Control = sec_info[i]["wrap"]
			w.modulate.a = 0.0
			inv_tween.tween_property(w, "modulate:a", 1.0, 0.25).set_delay(0.12 + i * 0.07)
	else:
		nav_active = false
		inv_tween.tween_property(inv_panel, "position:x", vp.x, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		inv_tween.tween_property(inv_panel, "modulate:a", 0.0, 0.3)
		inv_tween.chain().tween_callback(func() -> void: inv_panel.visible = false)
	_refresh_focus()

# ---------- GUARDAR Y APLICAR ----------
func _fmt(key: String, v) -> String:
	match key:
		"fps":
			return "Unlimited" if int(v) == 0 else str(int(v))
		"sens", "pad_sens", "pad_deadzone", "head_bob", "cam_shake", "vignette":
			return "%.2f" % float(v)
		"fov":
			return str(int(v))
		"volume":
			return "%d%%" % int(float(v) * 100.0)
		"render_scale", "brightness":
			return "%.2f" % float(v)
	return str(v)

func _set_option(key: String, value) -> void:
	settings[key] = value
	cfg.set_value("settings", key, value)
	cfg.save(SETTINGS_FILE)
	_refresh_control(key)
	_apply(key)

func _load_settings() -> void:
	if cfg.load(SETTINGS_FILE) == OK:
		for key in settings.keys():
			settings[key] = cfg.get_value("settings", key, settings[key])
	for key in settings.keys():
		_apply(key)

func _find_world_nodes() -> void:
	var root := get_parent()
	for c in root.get_children():
		if c is WorldEnvironment:
			world_env = c
		elif c is DirectionalLight3D:
			sun = c

func _apply_graphics() -> void:
	if world_env and world_env.environment:
		var env: Environment = world_env.environment
		env.ssao_enabled = bool(settings["ssao"]) and int(settings["quality"]) >= 1
		env.glow_enabled = bool(settings["glow"]) and int(settings["quality"]) >= 2
		env.adjustment_enabled = true
		env.adjustment_brightness = float(settings["brightness"])
	if sun:
		sun.shadow_enabled = int(settings["shadows"]) > 0
		if int(settings["shadows"]) == 2:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 80.0
		else:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 40.0
	if main_viewport:
		var modes: Array = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
		main_viewport.msaa_3d = modes[int(settings["msaa"])]
		main_viewport.scaling_3d_scale = float(settings["render_scale"])

func _apply_hud_flags() -> void:
	if crosshair_h == null:
		return
	var on: bool = bool(settings["crosshair"])
	crosshair_h.visible = on
	crosshair_v.visible = on
	state_label.visible = bool(settings["show_state"])
	fps_label.visible = bool(settings["show_fps"])

func _apply(key: String) -> void:
	match key:
		"display":
			match int(settings["display"]):
				0:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				1:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
				2:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(settings["vsync"]) else DisplayServer.VSYNC_DISABLED)
		"fps":
			Engine.max_fps = int(settings["fps"])
		"show_fps", "crosshair", "show_state":
			_apply_hud_flags()
		"sens":
			if player:
				player.mouse_sensitivity = float(settings["sens"]) * 0.0018
		"invert_y":
			if player:
				player.invert_y = bool(settings["invert_y"])
		"fov":
			if player:
				player.base_fov = float(settings["fov"])
		"crouch_toggle":
			if player:
				player.crouch_toggle = bool(settings["crouch_toggle"])
		"head_bob":
			if player:
				player.head_bob = float(settings["head_bob"])
		"cam_shake":
			if player:
				player.cam_shake = float(settings["cam_shake"])
		"pad_sens":
			if player:
				player.pad_sens = float(settings["pad_sens"])
		"pad_deadzone":
			if player:
				player.pad_deadzone = float(settings["pad_deadzone"])
		"volume":
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(settings["volume"]), 0.0001)))
		"quality", "shadows", "msaa", "render_scale", "ssao", "glow", "brightness":
			_apply_graphics()
