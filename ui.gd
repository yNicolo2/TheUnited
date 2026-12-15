extends CanvasLayer
# Core UI for the player: HUD, vitals, prompt, toast, blur and settings storage.
# The inventory (inventory.gd) and the pause / settings pages (pause_settings.gd)
# are built from here and receive this node as "ui".

const SETTINGS_FILE: String = "user://settings.cfg"
const GRAB_RANGE: float = 2.4
const BLUR_STRENGTH: float = 2.6
const TOAST_X: float = 28.0
const TOAST_HIDE_X: float = -420.0
const TOAST_Y: float = 28.0
const NAV_FIRST: float = 0.28
const NAV_REPEAT: float = 0.1
const VIT_WIDTH: float = 240.0
const LOW_HEALTH: float = 25.0
const INVENTORY_SCRIPT: String = "res://Scripts/inventory.gd"
const PAUSE_SCRIPT: String = "res://Scripts/pause_settings.gd"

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

@export_group("Versión")
@export var version_text: String = "0.0.1 ALPHA"

@export_group("Objetos al tirar")
@export var item_models: Array[ItemModelData] = []

var player
var main_viewport: Viewport
var cfg: ConfigFile = ConfigFile.new()
var settings: Dictionary = {
	"display": 0,
	"vsync": true,
	"fps": 0,
	"show_fps": false,
	"hide_fps_menus": true,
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

var inv                 # inventory.gd instance
var pause               # pause_settings.gd instance
var ready_ui: bool = false
var pad_mode: bool = false

# vitals: the values come from set_vitals(); the bars animate toward them
var health: float = 100.0
var shield: float = 62.0
var max_health: float = 100.0
var max_shield: float = 100.0
var shown_hp: float = 100.0
var shown_sh: float = 62.0
var vit_time: float = 0.0
var vit_box: VBoxContainer
var hp_bar: ProgressBar
var hp_val: Label
var sh_bar: ProgressBar
var sh_val: Label

var stamina_target: float = 100.0
var bar_alpha: float = 0.0
var vig_now: float = 0.0
var fps_timer: float = 0.0
var prompt_alpha: float = 0.0
var nav_hold: float = 0.0
var nav_first: bool = true

var blur_tween: Tween
var toast_tween: Tween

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
var version_label: Label
var world_env: WorldEnvironment
var sun: DirectionalLight3D

func setup(p) -> void:
	player = p
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5
	main_viewport = get_viewport()

	player.stamina_changed.connect(_on_stamina)
	player.state_changed.connect(_on_state)
	main_viewport.size_changed.connect(_layout)

	_load_settings()
	_build_crosshair()
	_build_hud()            # includes vitals and blur, so the blur sits above the HUD

	var inv_script = load(INVENTORY_SCRIPT)
	inv = inv_script.new()
	inv.setup(self)

	var pause_script = load(PAUSE_SCRIPT)
	pause = pause_script.new()
	pause.setup(self)

	set_vitals(health, shield)
	_find_world_nodes()
	_apply_graphics()
	_apply_hud_flags()
	_build_version()        # last, so it draws above everything
	ready_ui = true
	_layout()

# ---------- VITALS (call from the damage / regen system) ----------
# Health and shield are shown bottom-left. Bars animate; the numbers update at once.
func set_vitals(hp: float, sh: float) -> void:
	var old_hp: float = health
	var old_sh: float = shield
	health = clampf(hp, 0.0, max_health)
	shield = clampf(sh, 0.0, max_shield)
	if hp_bar == null:
		return
	if health < old_hp:
		_flash_bar(hp_bar)
	if shield < old_sh:
		_flash_bar(sh_bar)

# ---------- INPUT ----------
func _input(event: InputEvent) -> void:
	if not ready_ui:
		return
	if _pad_pressed(event):
		pad_mode = true
	elif event is InputEventKey and event.is_pressed():
		pad_mode = false
	elif event is InputEventMouseMotion:
		pad_mode = false
		if pause != null and pause.open:
			pause.on_mouse_moved()

	if event.is_action_pressed("pause_menu"):
		if inv.open:
			if inv.has_ctx():
				inv.close_ctx()
			else:
				toggle_inventory()
		elif pause.open:
			pause.back_or_close()
		else:
			pause.toggle()
		_consume()
		return

	if event.is_action_pressed("inventory") and not pause.open:
		toggle_inventory()
		_consume()
		return

	if inv.open:
		if inv.handle_input(event):
			_consume()
			return
		if event is InputEventMouseButton:
			inv.handle_mouse(event)
	elif pause.open:
		if pause.handle_input(event):
			_consume()
			return
	elif event.is_action_pressed("interact"):
		var near = _nearest_pickup()
		if near != null:
			_try_pickup(near)
			_consume()

func _consume() -> void:
	get_viewport().set_input_as_handled()

func _pad_pressed(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.is_pressed()
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.5
	return false

func toggle_inventory() -> void:
	if pause.open:
		return
	inv.toggle()

# called by inventory.gd and pause_settings.gd whenever a menu opens or closes
func menus_changed() -> void:
	var on: bool = inv.open or pause.open
	player.set_menus_open(on)
	set_blur(on)
	_update_fps_visibility()

# ---------- NAVIGATION REPEAT (shared by inventory and pause) ----------
func _poll_axes(delta: float) -> Vector2i:
	var ax: float = Input.get_axis("ui_left", "ui_right")
	var ay: float = Input.get_axis("ui_up", "ui_down")
	var dx: int = int(signf(ax)) if absf(ax) > 0.5 else 0
	var dy: int = int(signf(ay)) if absf(ay) > 0.5 else 0
	if dx == 0 and dy == 0:
		nav_hold = 0.0
		nav_first = true
		return Vector2i.ZERO
	nav_hold -= delta
	if nav_hold > 0.0:
		return Vector2i.ZERO
	nav_hold = NAV_FIRST if nav_first else NAV_REPEAT
	nav_first = false
	return Vector2i(dx, dy)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if bool(settings["mute_unfocused"]):
			AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, false)

# ---------- FRAME ----------
func _process(delta: float) -> void:
	if player == null or not ready_ui:
		return

	_update_vitals(delta)

	var want_bar: float = 1.0 if (player.is_sprinting and bool(settings["show_bar"])) else 0.0
	bar_alpha = lerpf(bar_alpha, want_bar, 8.0 * delta)
	stamina_bar.modulate.a = bar_alpha
	stamina_bar.value = lerpf(stamina_bar.value, stamina_target, 14.0 * delta)

	# silver while draining, soft grey once it is almost full
	var fullness: float = clampf(stamina_bar.value / maxf(stamina_bar.max_value, 1.0), 0.0, 1.0)
	fill_style.bg_color = BAR_FILL.lerp(BAR_FULL, smoothstep(0.92, 1.0, fullness))

	vig_now = lerpf(vig_now, float(player.fatigue) * 0.9 * float(settings["vignette"]), 3.0 * delta)
	vig_mat.set_shader_parameter("strength", clampf(vig_now, 0.0, 1.0))

	if inv.open or pause.open:
		var axis_step: Vector2i = _poll_axes(delta)
		if axis_step != Vector2i.ZERO:
			if inv.open:
				inv.step(axis_step.x, axis_step.y)
			else:
				pause.step(axis_step.x, axis_step.y)
	if pause.open:
		pause.process_frame()
	elif inv.open:
		inv.refresh_hints()

	_update_fps_visibility()
	_update_prompt(delta)

	if fps_label.visible:
		fps_timer += delta
		if fps_timer >= 0.25:
			fps_timer = 0.0
			fps_label.text = "%d FPS" % int(Engine.get_frames_per_second())

func _on_stamina(value: float, max_value: float) -> void:
	stamina_target = value
	stamina_bar.max_value = max_value

func _on_state(state_name: String) -> void:
	state_label.text = state_name
	var tw := create_tween()
	tw.tween_property(state_label, "modulate:a", 0.3, 0.08)
	tw.tween_property(state_label, "modulate:a", 1.0, 0.2)

func _layout() -> void:
	if not ready_ui:
		return
	var vp: Vector2 = main_viewport.get_visible_rect().size
	var c: Vector2 = vp / 2.0
	crosshair_h.position = Vector2(c.x - 8.0, c.y - 1.0)
	crosshair_v.position = Vector2(c.x - 1.0, c.y - 8.0)
	stamina_bar.position = Vector2(vp.x / 2.0 - 120.0, vp.y - 60.0)
	vit_box.position = Vector2(28.0, vp.y - 160.0)
	state_label.position = Vector2(28.0, vp.y - 48.0)
	fps_label.position = Vector2(vp.x - 120.0, 14.0)
	prompt_label.position = Vector2(c.x - 210.0, c.y + 70.0)
	version_label.position = Vector2(vp.x - 150.0, vp.y - 28.0)
	inv.place(vp, true)
	pause.layout(vp)

# ---------- HUD ----------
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

	_build_vitals()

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

	fill_style = flat(BAR_FILL)
	stamina_bar = ProgressBar.new()
	stamina_bar.show_percentage = false
	stamina_bar.min_value = 0.0
	stamina_bar.max_value = 100.0
	stamina_bar.value = 100.0
	stamina_bar.size = Vector2(240, 4)
	stamina_bar.add_theme_stylebox_override("fill", fill_style)
	stamina_bar.add_theme_stylebox_override("background", flat(Color(0, 0, 0, 0.5)))
	stamina_bar.modulate.a = 0.0
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stamina_bar)

	state_label = label("IDLE", 12, Color(0.85, 0.87, 0.9, 0.7))
	add_child(state_label)

	fps_label = label("0 FPS", 14, TEXT)
	fps_label.visible = false
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.custom_minimum_size = Vector2(100, 0)
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	fps_label.add_theme_constant_override("outline_size", 5)
	add_child(fps_label)

	prompt_label = label("", 17, TEXT)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.size = Vector2(420, 30)
	prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	prompt_label.add_theme_constant_override("outline_size", 6)
	prompt_label.visible = false
	add_child(prompt_label)

	toast_panel = PanelContainer.new()
	var ts := panel_box(PANEL_SOFT, Color(0, 0, 0, 0), 0, 0)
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
	toast_title = label("", 20, TEXT)
	toast_hint = label("", 12, MUTED)
	tv.add_child(toast_title)
	tv.add_child(toast_hint)

# shield above, health below, bottom-left
func _build_vitals() -> void:
	vit_box = VBoxContainer.new()
	vit_box.add_theme_constant_override("separation", 10)
	vit_box.custom_minimum_size = Vector2(VIT_WIDTH, 0)
	vit_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vit_box)

	var sh_parts: Dictionary = _vital_block("SHIELD", SHIELD_COL, 5, 13)
	vit_box.add_child(sh_parts["box"])
	sh_bar = sh_parts["bar"]
	sh_val = sh_parts["val"]

	var hp_parts: Dictionary = _vital_block("HEALTH", HEALTH_COL, 9, 18)
	vit_box.add_child(hp_parts["box"])
	hp_bar = hp_parts["bar"]
	hp_val = hp_parts["val"]

	shown_hp = health
	shown_sh = shield

# one vital: title and value on a row, bar below. returns {"box", "bar", "val"}
func _vital_block(title: String, col: Color, bar_h: int, value_size: int) -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := label(title, 10, MUTED)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var v := label("", value_size, TEXT)
	head.add_child(v)
	box.add_child(head)

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.custom_minimum_size = Vector2(VIT_WIDTH, bar_h)
	bar.add_theme_stylebox_override("background", flat(Color(0, 0, 0, 0.45), LINE, 1))
	bar.add_theme_stylebox_override("fill", flat(col))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	return {"box": box, "bar": bar, "val": v}

# short light-up on a bar when it takes damage
func _flash_bar(bar: ProgressBar) -> void:
	bar.modulate = Color(1.6, 1.6, 1.6)
	var tw: Tween = create_tween()
	tw.tween_property(bar, "modulate", Color.WHITE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# runs every frame: bars ease toward the real values, numbers jump to them
func _update_vitals(delta: float) -> void:
	if hp_bar == null:
		return
	vit_time += delta
	var k: float = 1.0 - exp(-9.0 * delta)
	shown_hp = lerpf(shown_hp, health, k)
	shown_sh = lerpf(shown_sh, shield, k)
	hp_bar.value = shown_hp / maxf(max_health, 1.0) * 100.0
	sh_bar.value = shown_sh / maxf(max_shield, 1.0) * 100.0
	hp_val.text = str(roundi(health))
	sh_val.text = str(roundi(shield))
	# low health: the number breathes slowly
	if health <= LOW_HEALTH:
		hp_val.modulate.a = 0.55 + 0.45 * absf(sin(vit_time * 5.0))
	else:
		hp_val.modulate.a = 1.0

func _build_version() -> void:
	version_label = label(version_text, 11, Color(0.85, 0.87, 0.9, 0.45))
	version_label.size = Vector2(136, 20)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version_label)

# FPS is hidden while a menu is open when hide_fps_menus is on.
# Checked every frame, so it also follows the setting right away.
func _update_fps_visibility() -> void:
	if fps_label == null or inv == null or pause == null:
		return
	var menu_on: bool = inv.open or pause.open
	fps_label.visible = bool(settings["show_fps"]) and not (bool(settings["hide_fps_menus"]) and menu_on)

func set_blur(on: bool) -> void:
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

func _set_blur_amount(v: float) -> void:
	blur_mat.set_shader_parameter("amount", v)

func toast(title: String, hint: String) -> void:
	toast_title.text = title
	toast_hint.text = hint
	if toast_tween:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_property(toast_panel, "position:x", TOAST_X, 0.45).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	toast_tween.tween_interval(2.8)
	toast_tween.tween_property(toast_panel, "position:x", TOAST_HIDE_X, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

func rumble(weak: float, strong: float, secs: float) -> void:
	if not bool(settings["rumble"]):
		return
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak, strong, secs)

# returns the 3D model entry set in the Inspector (item_models) for an item name, or null
func get_item_model(item_name: String) -> ItemModelData:
	for m in item_models:
		if m != null and m.item_name == item_name:
			return m
	return null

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
	if not (inv.open or pause.open):
		near = _nearest_pickup()
	if near != null:
		var key: String = "X" if pad_mode else "F"
		prompt_label.text = "%s - Grab (%s)" % [key, str(near.item["name"])]
	prompt_alpha = lerpf(prompt_alpha, 1.0 if near != null else 0.0, 12.0 * delta)
	prompt_label.modulate.a = prompt_alpha
	prompt_label.visible = prompt_alpha > 0.01

func _try_pickup(pk) -> void:
	var slot: int = inv.add_item(pk.item)
	if slot == -1:
		toast("Inventory full", "Drop something to make room")
		rumble(0.05, 0.1, 0.1)
		return
	pk.collect()
	toast("Picked up (%s)" % str(pk.item["name"]), "Press TAB to open inventory")
	rumble(0.2, 0.35, 0.12)

# ---------- SETTINGS (storage and apply; the pages live in pause_settings.gd) ----------
func set_option(key: String, value) -> void:
	settings[key] = value
	cfg.set_value("settings", key, value)
	cfg.save(SETTINGS_FILE)
	if pause != null:
		pause.refresh_control(key)
	_apply(key)

func _load_settings() -> void:
	if cfg.load(SETTINGS_FILE) == OK:
		for key in settings.keys():
			settings[key] = cfg.get_value("settings", key, settings[key])
	for key in settings.keys():
		_apply(key)

func _find_world_nodes() -> void:
	var root := get_parent()
	if root == null:
		return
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
	_update_fps_visibility()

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
		"show_fps", "hide_fps_menus", "crosshair", "show_state":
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

# ---------- SHARED STYLE HELPERS (used by inventory.gd and pause_settings.gd through UI.*) ----------
static func flat(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad_x: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(0)
	s.content_margin_left = pad_x
	return s

# same as flat, with equal padding on all four sides
static func panel_box(bg: Color, border: Color, bw: int, m: int) -> StyleBoxFlat:
	var s := flat(bg, border, bw)
	s.content_margin_left = m
	s.content_margin_right = m
	s.content_margin_top = m
	s.content_margin_bottom = m
	return s

# lit bar on the left edge, used for keyboard / pad focus
static func lit_box(bg: Color = HOVER_BG, pad_x: int = 14) -> StyleBoxFlat:
	var s := flat(bg, ACCENT, 0, pad_x)
	s.border_width_left = 2
	return s

static func field_style() -> StyleBoxFlat:
	return flat(FIELD_BG, LINE, 1, 10)

static func label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func rule(col: Color = LINE_SOFT) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func margin(l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	return m

static func square_tex(col: Color, w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return ImageTexture.create_from_image(img)

# Base style of a button, kept in meta so focus can put it back.
# Hover (mouse) is a separate style and never touches this.
static func set_base(b: Button, st: StyleBox) -> void:
	b.set_meta("base_style", st)
	b.add_theme_stylebox_override("normal", st)

# Keyboard / pad focus: lit bar. on = false restores the base style.
static func set_focus_visual(b: Button, on: bool) -> void:
	if on:
		b.add_theme_stylebox_override("normal", lit_box())
	elif b.has_meta("base_style"):
		b.add_theme_stylebox_override("normal", b.get_meta("base_style"))

# flat text button: no border, lit bar on the left when hovered
static func flat_btn(text: String, cb: Callable, min_size: Vector2, font_size: int, pad_x: int = 14) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = min_size
	set_base(b, flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, pad_x))
	b.add_theme_stylebox_override("hover", lit_box(HOVER_BG, pad_x))
	b.add_theme_stylebox_override("pressed", lit_box(Color(0.19, 0.2, 0.19, 1.0), pad_x))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.add_theme_font_size_override("font_size", font_size)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

# key cap: square for the keyboard, round for a pad
static func key_chip(t: String, round_keys: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var st := flat(FIELD_BG, LINE, 1, 0)
	st.content_margin_left = 6
	st.content_margin_right = 6
	st.content_margin_top = 0
	st.content_margin_bottom = 0
	st.set_corner_radius_all(13 if round_keys else 0)
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(26, 26)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(t, 9, TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_child(l)
	return p

static func style_scrollbar(bar: VScrollBar) -> void:
	bar.custom_minimum_size = Vector2(3, 0)
	bar.add_theme_stylebox_override("scroll", flat(Color(1, 1, 1, 0.03)))
	bar.add_theme_stylebox_override("grabber", flat(Color(0.42, 0.43, 0.41)))
	bar.add_theme_stylebox_override("grabber_highlight", flat(Color(0.7, 0.7, 0.67)))
	bar.add_theme_stylebox_override("grabber_pressed", flat(Color(0.7, 0.7, 0.67)))
