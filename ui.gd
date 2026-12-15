extends CanvasLayer

const ItemIcons = preload("res://Scripts/item_icons.gd")
const PICKUP_SCRIPT: Script = preload("res://Scripts/pickup.gd")

const INV_WIDTH: float = 520.0
const INV_ALPHA: float = 0.8          # 20% transparent inventory card
const INV_MARGIN: float = 20.0        # gap between the card and the screen edge
const PAGE_WIDTH: float = 760.0
const TAB_W: float = 58.0
const TAB_H: float = 44.0
const SLOT_SIZE: float = 62.0
const SLOT_GAP: int = 6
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

const SETTING_TABS: Array = ["DISPLAY", "GAMEPLAY", "CONTROLS", "AUDIO", "INTERFACE"]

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

var stamina_target: float = 100.0
var bar_alpha: float = 0.0
var vig_now: float = 0.0
var fps_timer: float = 0.0
var prompt_alpha: float = 0.0

var inv_open: bool = false
var pause_open: bool = false
var current_page: String = ""
var current_tab: int = 0
var set_jumping: bool = false

var inv_tween: Tween
var pause_tween: Tween
var page_tween: Tween
var blur_tween: Tween
var toast_tween: Tween
var cat_tween: Tween
var set_jump_tween: Tween

var drag_from: int = -1
var selected_slot: int = -1
var inv_cursor: int = 0
var ctx_slot: int = -1
var active_cat: int = 0
var cat_start: Array = []    # first global slot index of each category
var cat_cursor: Array = []   # last cursor slot used in each category
var hint_mode: int = -1      # -1 none, 0 keyboard, 1 pad

var pad_mode: bool = false
var nav_active: bool = false
var nav_current = null
var nav_hold: float = 0.0
var nav_first: bool = true
var focused = null

var items: Array = []
var slot_panels: Array = []
var slot_icons: Array = []
var cat_buttons: Array = []
var cat_wraps: Array = []
var anim_nodes: Array = []
var tab_buttons: Array = []
var set_heads: Array = []
var menu_buttons: Array = []
var pages: Dictionary = {}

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
var inv_title: Label
var inv_weight: Label
var inv_cat_name: Label
var inv_cat_count: Label
var inv_cat_host: VBoxContainer
var bump_l: Label
var bump_r: Label
var hint_row: HFlowContainer
var detail_panel: PanelContainer
var detail_icon: TextureRect
var detail_name: Label
var detail_meta: Label
var detail_desc: Label
var ctx_panel: PanelContainer
var ctx_title: Label

var pause_root: Control
var menu_group: Control
var menu_head: Label
var menu_rule: ColorRect
var menu_list: VBoxContainer
var page_panel: PanelContainer
var set_scroll: ScrollContainer
var set_box: VBoxContainer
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

	if inv_open:
		# Q / LB and E / RB switch categories
		if event.is_action_pressed("lean_left"):
			_set_category(active_cat - 1, -1)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("lean_right"):
			_set_category(active_cat + 1, 1)
			get_viewport().set_input_as_handled()
			return
		if pad_mode and event.is_action_pressed("interact") and not ctx_panel.visible:
			_drop_slot(inv_cursor)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadButton and event.is_pressed():
			if (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
				if ctx_panel.visible:
					_close_ctx()
				else:
					_open_ctx_cursor()
				get_viewport().set_input_as_handled()
				return
	elif not pause_open and event.is_action_pressed("interact"):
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
	if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and drag_from >= 0:
		# let the GUI finish the drop first, then check where it landed
		call_deferred("_finish_drag", mb.position)

func _finish_drag(pos: Vector2) -> void:
	if drag_from < 0:
		return
	var from: int = drag_from
	drag_from = -1
	if not inv_panel.get_global_rect().has_point(pos):
		_drop_slot(from)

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

	if inv_open or pause_open:
		_poll_nav(delta)
	if inv_open:
		_update_hint()
	if pause_open and current_page == "settings":
		_sync_settings_tab()
	_update_prompt(delta)

	if fps_label.visible:
		fps_timer += delta
		if fps_timer >= 0.25:
			fps_timer = 0.0
			fps_label.text = "%d FPS" % int(Engine.get_frames_per_second())

# key chips at the bottom of the card; rebuilt only when pad / keyboard changes
func _update_hint() -> void:
	var m: int = 1 if pad_mode else 0
	if m == hint_mode:
		return
	hint_mode = m
	bump_l.text = "LB" if pad_mode else "Q"
	bump_r.text = "RB" if pad_mode else "E"
	for ch in hint_row.get_children():
		hint_row.remove_child(ch)
		ch.queue_free()
	var pairs: Array
	if pad_mode:
		pairs = [["A", "Grab"], ["X", "Drop"], ["Y", "Options"], ["LB", "Prev"], ["RB", "Next"], ["B", "Close"]]
	else:
		pairs = [["Drag", "Move"], ["Right-click", "Options"], ["Q", "Prev"], ["E", "Next"], ["Tab", "Close"]]
	for pr in pairs:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 5)
		pair.add_child(_key_chip(str(pr[0])))
		var l := _label(str(pr[1]), 10, MUTED)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(l)
		hint_row.add_child(pair)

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
	_place_inv()
	if page_panel != null:
		page_panel.size = Vector2(PAGE_WIDTH, vp.y)
		if current_page == "" and not page_panel.visible:
			page_panel.position.x = -PAGE_WIDTH
	_layout_menu()

# the card is as tall as its content, centred vertically, with a margin on the right
func _place_inv(set_x: bool = true) -> void:
	if inv_panel == null:
		return
	var vp: Vector2 = main_viewport.get_visible_rect().size
	var h: float = minf(inv_panel.get_combined_minimum_size().y, vp.y - INV_MARGIN * 2.0)
	inv_panel.size = Vector2(INV_WIDTH, h)
	inv_panel.position.y = maxf((vp.y - h) * 0.5, INV_MARGIN)
	if set_x:
		if inv_open:
			inv_panel.position.x = vp.x - INV_WIDTH - INV_MARGIN
		else:
			inv_panel.position.x = vp.x + 24.0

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

# same as _flat but with equal padding on all four sides
func _panel_box(bg: Color, border: Color, bw: int, m: int) -> StyleBoxFlat:
	var s := _flat(bg, border, bw)
	s.content_margin_left = m
	s.content_margin_right = m
	s.content_margin_top = m
	s.content_margin_bottom = m
	return s

# inventory slot: the padding keeps the icon off the border
func _slot_box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	return _panel_box(bg, border, bw, 7)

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

func _style_scrollbar(bar: VScrollBar) -> void:
	bar.custom_minimum_size = Vector2(3, 0)
	bar.add_theme_stylebox_override("scroll", _flat(Color(1, 1, 1, 0.03)))
	bar.add_theme_stylebox_override("grabber", _flat(Color(0.42, 0.43, 0.41)))
	bar.add_theme_stylebox_override("grabber_highlight", _flat(Color(0.7, 0.7, 0.67)))
	bar.add_theme_stylebox_override("grabber_pressed", _flat(Color(0.7, 0.7, 0.67)))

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
	var ts := _panel_box(PANEL_SOFT, Color(0, 0, 0, 0), 0, 0)
	ts.content_margin_left = 16
	ts.content_margin_right = 16
	ts.content_margin_top = 10
	ts.content_margin_bottom = 10
	ts.border_width_left = 2
	ts.border_color = ACCENT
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
	_sync_inv()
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

# ---------- INVENTARIO (TAB) ----------
func _build_inventory() -> void:
	inv_panel = PanelContainer.new()
	var s := _flat(Color(PANEL.r, PANEL.g, PANEL.b, INV_ALPHA), Color(LINE.r, LINE.g, LINE.b, 0.7), 1)
	s.shadow_size = 22
	s.shadow_offset = Vector2(0, 6)
	s.shadow_color = Color(0, 0, 0, 0.5)
	inv_panel.add_theme_stylebox_override("panel", s)
	inv_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	inv_panel.visible = false
	add_child(inv_panel)

	var m := _pad(28, 24, 28, 22)
	inv_panel.add_child(m)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	m.add_child(root)

	# title row: name left, total weight right
	var top := HBoxContainer.new()
	inv_title = _label("INVENTORY", 15, TEXT)
	inv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(inv_title)
	inv_weight = _label("0.0 kg", 12, MUTED)
	top.add_child(inv_weight)
	root.add_child(top)

	# health and shield
	var vit := VBoxContainer.new()
	vit.add_theme_constant_override("separation", 6)
	vit.add_child(_vital_row("HEALTH", HEALTH_COL, true))
	vit.add_child(_vital_row("SHIELD", SHIELD_COL, false))
	root.add_child(vit)
	root.add_child(_rule(LINE))

	# category tabs: Q [ icons ] E
	var tabs := _build_tab_bar()
	root.add_child(tabs)

	# category name and slot count
	var catrow := HBoxContainer.new()
	inv_cat_name = _label("", 11, MUTED)
	inv_cat_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catrow.add_child(inv_cat_name)
	inv_cat_count = _label("", 11, MUTED)
	catrow.add_child(inv_cat_count)
	root.add_child(catrow)

	# one grid per category; only the active one is visible
	inv_cat_host = VBoxContainer.new()
	root.add_child(inv_cat_host)
	_build_categories()

	var detail := _build_detail()
	root.add_child(detail)

	# footer: key chips
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	foot.add_child(_rule(LINE_SOFT))
	hint_row = HFlowContainer.new()
	hint_row.add_theme_constant_override("h_separation", 16)
	hint_row.add_theme_constant_override("v_separation", 6)
	hint_row.custom_minimum_size = Vector2(0, 40)
	foot.add_child(hint_row)
	root.add_child(foot)

	anim_nodes = [top, vit, tabs, catrow, detail, foot]
	_set_category(0, 0)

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

# Q [ tabs ] E, centred (LB / RB when a pad is in use)
func _build_tab_bar() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var bl := _bumper("Q")
	bump_l = bl.get_child(0) as Label
	row.add_child(bl)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for i in SECTIONS.size():
		tabs.add_child(_make_tab_button(i))
	row.add_child(tabs)
	var br := _bumper("E")
	bump_r = br.get_child(0) as Label
	row.add_child(br)
	return row

func _bumper(t: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel_box(FIELD_BG, LINE, 1, 5))
	p.custom_minimum_size = Vector2(26, 0)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(t, 10, MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

# small key cap used in the footer
func _key_chip(t: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel_box(FIELD_BG, LINE, 1, 3))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(t, 9, TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(14, 0)
	p.add_child(l)
	return p

func _make_tab_button(i: int) -> Button:
	var icon_name: String = str(SECTIONS[i]["icon"])
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(TAB_W, TAB_H)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 30)
	b.icon = ItemIcons.get_rail_icon(icon_name)
	b.tooltip_text = str(SECTIONS[i]["name"]).capitalize()
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(func() -> void: _set_category(i, 1 if i > active_cat else -1))
	b.set_meta("kind", "cat")
	b.set_meta("cat", i)
	cat_buttons.append(b)
	return b

# underline under the active tab, lighter hover
func _style_tabs() -> void:
	for k in cat_buttons.size():
		var on: bool = k == active_cat
		var b: Button = cat_buttons[k]
		var normal := _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
		normal.border_width_bottom = 2
		normal.border_color = ACCENT if on else Color(0, 0, 0, 0)
		var hover := _flat(HOVER_BG, Color(0, 0, 0, 0), 0)
		hover.border_width_bottom = 2
		hover.border_color = ACCENT if on else Color(0.5, 0.5, 0.48, 0.6)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.self_modulate = Color.WHITE if on else Color(0.6, 0.6, 0.58)

# quick scale pulse on the tab that just became active
func _pop_tab(i: int) -> void:
	var b: Button = cat_buttons[i]
	b.pivot_offset = Vector2(TAB_W, TAB_H) * 0.5
	b.scale = Vector2(1.14, 1.14)
	var tw := create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# one VBox per category; the name is shown in the row above
func _build_categories() -> void:
	# the host keeps the height of the tallest grid so the card never jumps
	var max_rows: int = 0
	for sec in SECTIONS:
		max_rows = maxi(max_rows, int(sec["rows"]))
	inv_cat_host.custom_minimum_size = Vector2(0, max_rows * SLOT_SIZE + (max_rows - 1) * SLOT_GAP)

	var start: int = 0
	for i in SECTIONS.size():
		var sec: Dictionary = SECTIONS[i]
		var count: int = int(sec["cols"]) * int(sec["rows"])
		cat_start.append(start)
		cat_cursor.append(start)

		var wrap := VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 0)
		wrap.visible = false
		inv_cat_host.add_child(wrap)
		cat_wraps.append(wrap)

		var grid := GridContainer.new()
		grid.columns = int(sec["cols"])
		grid.add_theme_constant_override("h_separation", SLOT_GAP)
		grid.add_theme_constant_override("v_separation", SLOT_GAP)
		wrap.add_child(grid)
		for k in count:
			grid.add_child(_make_slot(start + k))

		start += count

func _cat_filled(cat: int) -> int:
	var n: int = 0
	for j in _cat_ids(cat):
		if items[j] != null:
			n += 1
	return n

func _update_cat_label() -> void:
	inv_cat_name.text = str(SECTIONS[active_cat]["name"])
	inv_cat_count.text = "%d / %d" % [_cat_filled(active_cat), _cat_ids(active_cat).size()]

# dir: -1 comes from the left, 1 from the right, 0 = no animation
func _set_category(i: int, dir: int) -> void:
	var next: int = wrapi(i, 0, SECTIONS.size())
	var prev: int = active_cat
	if next == prev and cat_wraps[next].visible:
		return
	cat_cursor[prev] = inv_cursor
	active_cat = next
	inv_cursor = int(cat_cursor[next])
	selected_slot = -1
	_style_tabs()
	_pop_tab(next)
	_update_cat_label()

	var old: Control = cat_wraps[prev]
	var incoming: Control = cat_wraps[next]
	if cat_tween:
		cat_tween.kill()
	if dir == 0 or old == incoming:
		for w in cat_wraps:
			w.visible = (w == incoming)
		incoming.modulate.a = 1.0
		incoming.scale = Vector2.ONE
	else:
		cat_tween = create_tween()
		if old.visible:
			cat_tween.tween_property(old, "modulate:a", 0.0, 0.1)
		cat_tween.tween_callback(func() -> void:
			for w in cat_wraps:
				w.visible = (w == incoming)
			old.modulate.a = 1.0
			old.scale = Vector2.ONE
			incoming.modulate.a = 0.0
			incoming.pivot_offset = Vector2(incoming.get_combined_minimum_size().x * 0.5, 0.0)
			incoming.scale = Vector2(0.96, 0.96)
		)
		cat_tween.tween_property(incoming, "modulate:a", 1.0, 0.22)
		cat_tween.parallel().tween_property(incoming, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_sync_inv()
	_refresh_focus()

func _build_detail() -> PanelContainer:
	detail_panel = PanelContainer.new()
	detail_panel.add_theme_stylebox_override("panel", _panel_box(Color(0.08, 0.083, 0.08, 0.9), LINE, 1, 12))

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	detail_panel.add_child(h)

	detail_icon = TextureRect.new()
	detail_icon.custom_minimum_size = Vector2(44, 44)
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(detail_icon)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 3)
	h.add_child(v)

	var head := HBoxContainer.new()
	detail_name = _label("", 15, TEXT)
	detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(detail_name)
	detail_meta = _label("", 11, MUTED)
	head.add_child(detail_meta)
	v.add_child(head)

	detail_desc = _label("", 11, MUTED)
	detail_desc.clip_text = true
	v.add_child(detail_desc)
	return detail_panel

func _update_detail() -> void:
	if detail_name == null:
		return
	var it = items[inv_cursor]
	if it == null:
		detail_icon.texture = null
		detail_name.text = "EMPTY"
		detail_meta.text = ""
		detail_desc.text = "Nothing in this slot."
		return
	detail_icon.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
	detail_name.text = str(it["name"])
	var meta: String = "%.2f kg" % float(it["w"])
	if selected_slot == inv_cursor:
		meta = "grabbed  -  " + meta
	detail_meta.text = meta
	detail_desc.text = str(ITEM_DB[str(it["name"])].get("desc", ""))

# keeps total weight, category count and the detail card in step with the grid
func _sync_inv() -> void:
	var w: float = 0.0
	for it in items:
		if it != null:
			w += float(it["w"])
	inv_weight.text = "%.1f kg" % w
	_update_cat_label()
	_update_detail()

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

	slot_panels.append(p)
	slot_icons.append(icon)
	_draw_slot(idx)
	return p

func _hover(p: Control, on: bool) -> void:
	var tw := create_tween()
	tw.tween_property(p, "scale", Vector2(1.04, 1.04) if on else Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# the mouse shows the hovered item in the detail card
func _peek(idx: int) -> void:
	if not inv_open:
		return
	inv_cursor = idx
	_update_detail()

func _draw_slot(idx: int) -> void:
	var it = items[idx]
	var ic: TextureRect = slot_icons[idx]
	ic.visible = it != null
	if it != null:
		ic.texture = ItemIcons.get_icon(str(it["name"]), it["color"])
	_style_slot(idx)

# selected = grabbed with A / click; cursor = where the pad is pointing
func _style_slot(idx: int) -> void:
	var st: StyleBoxFlat
	if idx == selected_slot:
		st = _slot_box(Color(0.2, 0.2, 0.19, 1.0), ACCENT, 2)
	elif inv_open and nav_active and idx == inv_cursor:
		st = _slot_box(HOVER_BG, ACCENT, 2)
	else:
		st = _slot_box(SLOT_BG, LINE, 1)
	slot_panels[idx].add_theme_stylebox_override("panel", st)

func _refresh_selected() -> void:
	_refresh_slots()
	_update_detail()

func _refresh_slots() -> void:
	for i in slot_panels.size():
		_style_slot(i)

func _pop_slot(idx: int) -> void:
	var ic: TextureRect = slot_icons[idx]
	ic.pivot_offset = ic.size * 0.5
	ic.scale = Vector2(0.45, 0.45)
	var tw := create_tween()
	tw.tween_property(ic, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _wobble(idx: int) -> void:
	var ic: TextureRect = slot_icons[idx]
	ic.pivot_offset = ic.size * 0.5
	ic.rotation = 0.22
	var tw := create_tween()
	tw.tween_property(ic, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

# small bump on the cursor slot when the pad moves
func _pulse_cursor() -> void:
	var p: Control = slot_panels[inv_cursor]
	p.scale = Vector2(1.08, 1.08)
	var tw := create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _swap_slots(a: int, b: int) -> void:
	var tmp = items[a]
	items[a] = items[b]
	items[b] = tmp
	_draw_slot(a)
	_draw_slot(b)
	_wobble(a)
	_wobble(b)
	_sync_inv()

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
	_toast("Dropped (%s)" % str(it["name"]), "Pick it up again with %s" % ("X" if pad_mode else "F"))
	_flash_slot(idx)
	if selected_slot == idx:
		selected_slot = -1
	var ic: TextureRect = slot_icons[idx]
	ic.pivot_offset = ic.size * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ic, "modulate:a", 0.0, 0.14)
	tw.tween_property(ic, "scale", Vector2(0.4, 0.4), 0.14)
	tw.chain().tween_callback(func() -> void:
		items[idx] = null
		ic.scale = Vector2.ONE
		ic.modulate.a = 1.0
		_draw_slot(idx)
		_sync_inv()
	)

# brief highlight on the slot that was dropped
func _flash_slot(idx: int) -> void:
	var p: PanelContainer = slot_panels[idx]
	p.add_theme_stylebox_override("panel", _slot_box(HOVER_BG, ACCENT, 2))
	var t := get_tree().create_timer(0.5)
	t.timeout.connect(func() -> void:
		if is_instance_valid(p):
			_style_slot(idx)
	)

# ---------- MENÚ CONTEXTUAL (click derecho / Y) ----------
func _build_ctx() -> void:
	ctx_panel = PanelContainer.new()
	ctx_panel.custom_minimum_size = Vector2(150, 0)
	ctx_panel.add_theme_stylebox_override("panel", _flat(Color(0.05, 0.055, 0.055, 0.98), LINE, 1))
	ctx_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ctx_panel.visible = false
	add_child(ctx_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	ctx_panel.add_child(v)

	# item name small and muted, so the action is the main thing
	var head := _pad(10, 6, 10, 4)
	ctx_title = _label("", 9, MUTED)
	head.add_child(ctx_title)
	v.add_child(head)
	v.add_child(_rule(LINE))
	v.add_child(_flat_btn("Drop to ground", _ctx_drop, Vector2(150, 30), 12, 10))

func _open_ctx(idx: int, at: Vector2) -> void:
	if items[idx] == null:
		return
	ctx_slot = idx
	ctx_title.text = str(items[idx]["name"]).to_lower()
	var vp: Vector2 = main_viewport.get_visible_rect().size
	ctx_panel.position = Vector2(minf(at.x, vp.x - 170.0), minf(at.y, vp.y - 80.0))
	ctx_panel.visible = true
	ctx_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(ctx_panel, "modulate:a", 1.0, 0.12)

# opens the menu next to the cursor slot (controller)
func _open_ctx_cursor() -> void:
	if items[inv_cursor] == null:
		return
	var r: Rect2 = slot_panels[inv_cursor].get_global_rect()
	_open_ctx(inv_cursor, r.position + Vector2(r.size.x * 0.6, r.size.y * 0.6))

func _close_ctx() -> void:
	ctx_panel.visible = false
	ctx_slot = -1

func _ctx_drop() -> void:
	var idx: int = ctx_slot
	_close_ctx()
	_drop_slot(idx)

# ---------- CURSOR DE INVENTARIO (mando) ----------
func _cat_ids(cat: int) -> Array:
	var out: Array = []
	var start: int = int(cat_start[cat])
	var count: int = int(SECTIONS[cat]["cols"]) * int(SECTIONS[cat]["rows"])
	for j in range(start, start + count):
		out.append(j)
	return out

func _inv_move(dx: int, dy: int) -> void:
	var ids: Array = _cat_ids(active_cat)
	var pos: int = ids.find(inv_cursor)
	if pos == -1:
		pos = 0
	var cols: int = int(SECTIONS[active_cat]["cols"])
	if dx != 0:
		pos = clampi(pos + dx, 0, ids.size() - 1)
	elif dy != 0:
		pos = clampi(pos + dy * cols, 0, ids.size() - 1)
	inv_cursor = int(ids[pos])
	nav_active = true
	_pulse_cursor()
	_refresh_focus()
	_update_detail()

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

# ---------- ANIMACIÓN DEL INVENTARIO ----------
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
		nav_active = pad_mode
		_ensure_cursor()
		_sync_inv()
		_place_inv()
		inv_panel.visible = true
		inv_panel.modulate.a = 0.0
		inv_panel.position.x = vp.x + 24.0
		inv_tween.tween_property(inv_panel, "position:x", vp.x - INV_WIDTH - INV_MARGIN, 0.5).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		inv_tween.tween_property(inv_panel, "modulate:a", 1.0, 0.25)
		# header, vitals, tabs, detail and footer fade in one after another
		for i in anim_nodes.size():
			var n: Control = anim_nodes[i]
			n.modulate.a = 0.0
			inv_tween.tween_property(n, "modulate:a", 1.0, 0.25).set_delay(0.08 + i * 0.05)
		# the active category's slots fade in row by row
		var ids: Array = _cat_ids(active_cat)
		for k in ids.size():
			var sp: Control = slot_panels[ids[k]]
			sp.modulate.a = 0.0
			inv_tween.tween_property(sp, "modulate:a", 1.0, 0.2).set_delay(0.2 + k * 0.02)
		# re-measure once the chips are built (keeps the card centred)
		call_deferred("_place_inv", false)
	else:
		nav_active = false
		inv_tween.tween_property(inv_panel, "position:x", vp.x + 24.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		inv_tween.tween_property(inv_panel, "modulate:a", 0.0, 0.3)
		inv_tween.chain().tween_callback(func() -> void: inv_panel.visible = false)
	_refresh_focus()

func _ensure_cursor() -> void:
	var ids: Array = _cat_ids(active_cat)
	if not ids.has(inv_cursor):
		inv_cursor = int(ids[0])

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

# one scroll area; returns the box that holds the rows
func _scroll_box(parent: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.follow_focus = true
	_style_scrollbar(sc.get_v_scroll_bar())
	parent.add_child(sc)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	sc.add_child(box)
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

# highlights a settings tab; jump = also scroll its section to the top
func _select_tab(i: int, jump: bool = true) -> void:
	if tab_buttons.is_empty():
		return
	current_tab = wrapi(i, 0, tab_buttons.size())
	for k in tab_buttons.size():
		var on: bool = k == current_tab
		_set_base(tab_buttons[k], _tab_style(on))
		tab_buttons[k].add_theme_color_override("font_color", TEXT if on else MUTED)
	if jump:
		_scroll_to_section(current_tab)

func _scroll_to_section(i: int) -> void:
	if set_scroll == null or i >= set_heads.size():
		return
	var target: float = maxf(float(set_heads[i].position.y) - 4.0, 0.0)
	if set_jump_tween:
		set_jump_tween.kill()
	set_jumping = true
	set_jump_tween = create_tween()
	set_jump_tween.tween_method(_set_scroll_y, float(set_scroll.scroll_vertical), target, 0.35).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	set_jump_tween.tween_callback(func() -> void: set_jumping = false)

func _set_scroll_y(v: float) -> void:
	set_scroll.scroll_vertical = int(round(v))

# while scrolling by hand, the tab row follows the section on top
func _sync_settings_tab() -> void:
	if set_jumping or set_scroll == null or set_heads.is_empty():
		return
	var y: float = float(set_scroll.scroll_vertical) + 40.0
	var idx: int = 0
	for i in set_heads.size():
		if float(set_heads[i].position.y) <= y:
			idx = i
	if idx != current_tab:
		_select_tab(idx, false)

func _add_section(title: String, rows: Array) -> void:
	if set_heads.size() > 0:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 26)
		set_box.add_child(gap)
	var head := _label(title, 11, MUTED)
	head.custom_minimum_size = Vector2(0, 22)
	head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	set_box.add_child(head)
	set_heads.append(head)
	for r in rows:
		set_box.add_child(r)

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

	# ---- SETTINGS: one continuous scroll, tabs jump to their section ----
	var sp := _page_box("SETTINGS")
	m.add_child(sp)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 24)
	sp.add_child(tab_row)
	sp.add_child(_rule(LINE))

	for i in SETTING_TABS.size():
		var tb := _tab_button(str(SETTING_TABS[i]), i)
		tab_row.add_child(tb)
		tab_buttons.append(tb)

	set_box = _scroll_box(sp)
	set_scroll = set_box.get_parent() as ScrollContainer

	_add_section("DISPLAY", [
		_row("Display mode", _choice_field("display", ["Windowed", "Fullscreen", "Borderless"])),
		_row("VSync", _toggle_field("vsync")),
		_row("FPS cap", _slider_field("fps", 0.0, 240.0, 5.0)),
		_row("Show FPS", _toggle_field("show_fps")),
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
		_row("Crosshair", _toggle_field("crosshair")),
		_row("Stamina bar", _toggle_field("show_bar")),
		_row("State label", _toggle_field("show_state")),
		_row("Vignette", _slider_field("vignette", 0.0, 1.5, 0.05)),
		_row("Menu blur", _toggle_field("menu_blur")),
	])

	sp.add_child(_rule(LINE))
	sp.add_child(_flat_btn("BACK", _back_to_menu, Vector2(0, 34), 13, 0))
	pages["settings"] = sp
	_select_tab(0, false)

	# ---- GRAPHICS ----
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
	if page == "settings":
		set_scroll.scroll_vertical = 0
		_select_tab(0, false)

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
		if not ctx_panel.visible:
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
	if ctx_panel.visible:
		_ctx_drop()
		return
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
