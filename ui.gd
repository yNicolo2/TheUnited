extends CanvasLayer
# Core UI for the player: stamina, state, prompt, toast, FPS, blur, crosshair,
# grab / pick up of floor items, settings storage and the shared style helpers.
# Subsystems are built from here and receive this node as "ui":
#   health_hud.gd      health and shield (bottom-left)            -> ui.health_hud
#   hotbar.gd          six hotbar slots (bottom-centre), keys 1-6 -> ui.hotbar
#   inventory.gd       backpack, crafting, drop                   -> ui.inv
#   pause_settings.gd  pause menu, settings, graphics             -> ui.pause
#   crosshair.gd       crosshair drawn in code                    -> ui.crosshair

const SETTINGS_FILE: String = "user://settings.cfg"
const GRAB_RANGE: float = 2.4          # F picks up the nearest item within this range
const GRAB_AIM_RANGE: float = 3.0      # how far the crosshair reaches a floor item to carry it
const GRAB_DIST_MIN: float = 0.7       # closest a carried item can be held
const GRAB_DIST_MAX: float = 2.6       # farthest a carried item can be held
const GRAB_STEP: float = 0.12          # distance change per wheel notch or D-pad press
const STOW_RANGE: float = 1.0          # releasing this close to your eyes puts it in the backpack
const BLUR_STRENGTH: float = 2.6
const TOAST_X: float = 28.0
const TOAST_HIDE_X: float = -420.0
const TOAST_Y: float = 28.0
const NAV_FIRST: float = 0.28
const NAV_REPEAT: float = 0.1
const INVENTORY_SCRIPT: String = "res://Scripts/inventory.gd"
const PAUSE_SCRIPT: String = "res://Scripts/pause_settings.gd"
const HEALTH_SCRIPT: String = "res://Scripts/health_hud.gd"
const HOTBAR_SCRIPT: String = "res://Scripts/hotbar.gd"
const CROSSHAIR_SCRIPT: String = "res://Scripts/crosshair.gd"

# hotbar modes, same values as MODE_* in hotbar.gd (kept here to avoid a cyclic preload)
const HB_GAME: int = 0
const HB_INVENTORY: int = 1
const HB_PAUSE: int = 2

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

# ---- 3D models for dropped items. One group per item, set them in the Inspector ----
@export_group("WATER")
@export var water_model: PackedScene
@export var water_scale: float = 1.0
@export var water_offset: Vector3 = Vector3.ZERO

@export_group("BOTTLE")
@export var bottle_model: PackedScene
@export var bottle_scale: float = 1.0
@export var bottle_offset: Vector3 = Vector3.ZERO

@export_group("RATION")
@export var ration_model: PackedScene
@export var ration_scale: float = 1.0
@export var ration_offset: Vector3 = Vector3.ZERO

@export_group("BAG (backpack)")
@export var bag_model: PackedScene
@export var bag_scale: float = 1.0
@export var bag_offset: Vector3 = Vector3.ZERO

@export_group("HERBS")
@export var herbs_model: PackedScene
@export var herbs_scale: float = 1.0
@export var herbs_offset: Vector3 = Vector3.ZERO

@export_group("MAG")
@export var mag_model: PackedScene
@export var mag_scale: float = 1.0
@export var mag_offset: Vector3 = Vector3.ZERO

@export_group("KIT")
@export var kit_model: PackedScene
@export var kit_scale: float = 1.0
@export var kit_offset: Vector3 = Vector3.ZERO

@export_group("KNIFE")
@export var knife_model: PackedScene
@export var knife_scale: float = 1.0
@export var knife_offset: Vector3 = Vector3.ZERO

@export_group("LIGHTER")
@export var lighter_model: PackedScene
@export var lighter_scale: float = 1.0
@export var lighter_offset: Vector3 = Vector3.ZERO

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
	"xh_style": 0,
	"xh_color": 0,
	"xh_length": 6.0,
	"xh_thick": 2.0,
	"xh_gap": 3.0,
	"xh_opacity": 1.0,
	"xh_outline": true,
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

var inv                 # inventory.gd
var pause               # pause_settings.gd
var health_hud          # health_hud.gd
var hotbar              # hotbar.gd
var crosshair           # the in-game crosshair (crosshair.gd)
var crosshair_views: Array = []   # every crosshair drawn from settings (game + preview)
var ready_ui: bool = false
var pad_mode: bool = false

var stamina_target: float = 100.0
var bar_alpha: float = 0.0
var vig_now: float = 0.0
var fps_timer: float = 0.0
var prompt_alpha: float = 0.0
var nav_hold: float = 0.0
var nav_first: bool = true

# grab state: a floor item carried in front of the camera
var grab_target = null        # RigidBody3D in group "pickups" being carried
var grab_dist: float = 1.3    # how far in front of the camera it is held
var grab_prev: bool = false   # was the grab button held last frame
var aim_pickup = null         # floor item under the crosshair, within reach

var blur_tween: Tween
var toast_tween: Tween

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
	_build_hud()

	health_hud = load(HEALTH_SCRIPT).new()
	health_hud.setup(self)

	hotbar = load(HOTBAR_SCRIPT).new()
	hotbar.setup(self)

	# the inventory binds the hotbar cells, so it is built after the hotbar
	inv = load(INVENTORY_SCRIPT).new()
	inv.setup(self)
	hotbar.bind_inventory(inv)

	pause = load(PAUSE_SCRIPT).new()
	pause.setup(self)

	_find_world_nodes()
	_apply_graphics()
	_apply_hud_flags()
	_build_version()          # last, so it draws above everything
	ready_ui = true
	_layout()

# ---------- VITALS (call from the damage / regen system) ----------
func set_vitals(hp: float, sh: float) -> void:
	if health_hud != null:
		health_hud.set_vitals(hp, sh)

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
		if pause.open:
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
	else:
		# carrying a floor item: the wheel moves it instead of switching hotbar slots
		if grab_target != null and event is InputEventMouseButton and event.is_pressed():
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				grab_dist += GRAB_STEP
				_consume()
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				grab_dist -= GRAB_STEP
				_consume()
				return
		if hotbar.handle_input(event):
			_consume()
			return
		# F / X: pick up the item in the crosshair (or the nearest one) straight into the inventory
		if event.is_action_pressed("interact") and grab_target == null:
			var near = aim_pickup if aim_pickup != null else _nearest_pickup()
			if near != null:
				_try_pickup(near)
				_consume()
				return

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
	var mode: int = HB_GAME
	if pause.open:
		mode = HB_PAUSE
	elif inv.open:
		mode = HB_INVENTORY
	hotbar.set_mode(mode)
	health_hud.set_compact(inv.open)
	_apply_hud_flags()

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

	health_hud.update(delta)
	hotbar.update(delta)
	_place_stamina()

	var want_bar: float = 1.0 if (player.is_sprinting and bool(settings["show_bar"])) else 0.0
	bar_alpha = lerpf(bar_alpha, want_bar, 8.0 * delta)
	stamina_bar.modulate.a = bar_alpha
	stamina_bar.value = lerpf(stamina_bar.value, stamina_target, 14.0 * delta)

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

	_grab_frame(delta)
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
	state_label.position = Vector2(28.0, vp.y - 48.0)
	fps_label.position = Vector2(vp.x - 120.0, 14.0)
	prompt_label.position = Vector2(vp.x / 2.0 - 210.0, vp.y / 2.0 + 70.0)
	version_label.position = Vector2(vp.x - 150.0, vp.y - 28.0)
	health_hud.layout(vp)
	hotbar.layout(vp)
	_place_stamina()
	inv.place(vp, true)
	pause.layout(vp)

# the sprint bar sits just above the hotbar and follows it when it slides
func _place_stamina() -> void:
	if hotbar == null or hotbar.bar == null:
		return
	var cx: float = hotbar.bar.position.x + hotbar.bar_size.x * 0.5
	stamina_bar.position = Vector2(cx - stamina_bar.size.x * 0.5, hotbar.bar.position.y - 14.0)

# ---------- GRAB AND PICKUP ----------
# F / X: picks up the item in the crosshair (or the nearest one) into the backpack at once.
# Hold click (or R3 on a pad) on an item on the floor: carry it in front of you.
# Release: it drops. Release close to your eyes: it goes back into the backpack.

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

func _try_pickup(pk) -> void:
	var slot: int = inv.add_item(pk.item)
	if slot == -1:
		toast("Inventory full", "Drop something to make room")
		rumble(0.05, 0.1, 0.1)
		return
	pk.collect()
	toast("Picked up (%s)" % str(pk.item["name"]), "Press TAB to open inventory")
	rumble(0.2, 0.35, 0.12)

# called every frame from _process
func _grab_frame(delta: float) -> void:
	var menu_on: bool = inv.open or pause.open
	var hold_now: bool = not menu_on and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("grab"))
	var pressed_now: bool = hold_now and not grab_prev
	var released_now: bool = grab_prev and not hold_now
	grab_prev = hold_now

	if menu_on:
		if grab_target != null:
			_grab_release()
		aim_pickup = null
		return

	if grab_target != null and (not is_instance_valid(grab_target) or grab_target.collected):
		grab_target = null

	if grab_target == null:
		aim_pickup = _aim_pickup()
		if pressed_now and aim_pickup != null:
			_grab_start(aim_pickup)
		return

	aim_pickup = null
	if released_now:
		_grab_release()
		return

	# D-pad up and down also change the distance
	if Input.is_action_just_pressed("ui_up"):
		grab_dist += GRAB_STEP
	if Input.is_action_just_pressed("ui_down"):
		grab_dist -= GRAB_STEP
	grab_dist = clampf(grab_dist, GRAB_DIST_MIN, GRAB_DIST_MAX)

	# the item follows the crosshair at grab_dist, and stops in front of walls
	var cam: Camera3D = player.camera
	var origin: Vector3 = cam.global_position
	var goal: Vector3 = _clamp_to_wall(origin, origin - cam.global_transform.basis.z * grab_dist, grab_target)
	grab_target.global_position = grab_target.global_position.lerp(goal, 1.0 - exp(-18.0 * delta))

func _grab_start(pk) -> void:
	grab_target = pk
	pk.freeze = true
	pk.linear_velocity = Vector3.ZERO
	pk.angular_velocity = Vector3.ZERO
	var d: float = pk.global_position.distance_to(player.camera.global_position)
	grab_dist = clampf(d, GRAB_DIST_MIN, GRAB_DIST_MAX)

# let go: close to your eyes = back into the backpack (if there is room); otherwise it falls
func _grab_release() -> void:
	var pk = grab_target
	grab_target = null
	if pk == null or not is_instance_valid(pk):
		return
	var eyes: Vector3 = player.camera.global_position
	if pk.global_position.distance_to(eyes) < STOW_RANGE and inv.has_room():
		inv.add_item(pk.item)
		pk.collect()
		toast("Picked up (%s)" % str(pk.item["name"]), "Press TAB to open inventory")
		rumble(0.2, 0.35, 0.12)
		return
	pk.freeze = false

# raycast from the camera centre: returns the floor item in reach, or null
func _aim_pickup():
	var cam: Camera3D = player.camera
	var from: Vector3 = cam.global_position
	var to: Vector3 = from - cam.global_transform.basis.z * GRAB_AIM_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to, player.collision_mask, [player.get_rid()])
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var col = hit["collider"]
	if col is RigidBody3D and col.is_in_group("pickups") and not col.collected:
		return col
	return null

# stops the carried item before walls. The player and the item itself are ignored.
func _clamp_to_wall(from: Vector3, goal: Vector3, body) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, goal, player.collision_mask, [player.get_rid(), body.get_rid()])
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return goal
	var p: Vector3 = hit["position"]
	return p - (goal - from).normalized() * 0.18

func _update_prompt(delta: float) -> void:
	var text: String = ""
	if grab_target != null:
		text = "Release R3 to drop   D-pad up / down to move" if pad_mode else "Release to drop   Scroll to move"
	elif aim_pickup != null:
		var nm: String = str(aim_pickup.item["name"])
		var take: String = ("X - Pick up (%s)" if pad_mode else "F - Pick up (%s)") % nm
		var carry: String = "   Hold R3 - Carry" if pad_mode else "   Hold click - Carry"
		text = take + carry
	elif not (inv.open or pause.open):
		var near = _nearest_pickup()
		if near != null:
			var key: String = "X" if pad_mode else "F"
			text = "%s - Pick up (%s)" % [key, str(near.item["name"])]
	if text != "":
		prompt_label.text = text
	var want: float = 1.0 if text != "" else 0.0
	prompt_alpha = lerpf(prompt_alpha, want, 12.0 * delta)
	prompt_label.modulate.a = prompt_alpha
	prompt_label.visible = prompt_alpha > 0.01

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

# runs before the HUD exists too, so it must check each node
func _apply_hud_flags() -> void:
	if crosshair == null or inv == null or pause == null or state_label == null:
		return
	var menu_on: bool = inv.open or pause.open
	crosshair.visible = bool(settings["crosshair"]) and not menu_on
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
		"show_fps", "hide_fps_menus", "show_state", "crosshair":
			_apply_hud_flags()
		"xh_style", "xh_color", "xh_length", "xh_thick", "xh_gap", "xh_opacity", "xh_outline":
			_redraw_crosshairs()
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

# ---------- HUD ----------
func _build_crosshair() -> void:
	crosshair = new_crosshair()
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(crosshair)

# a crosshair that follows the shared settings. Used in-game and in the pause preview.
func new_crosshair() -> Control:
	var c = load(CROSSHAIR_SCRIPT).new()
	c.setup(settings)
	crosshair_views.append(c)
	return c

func _redraw_crosshairs() -> void:
	var alive: Array = []
	for c in crosshair_views:
		if is_instance_valid(c):
			c.redraw()
			alive.append(c)
	crosshair_views = alive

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
	prompt_label.size = Vector2(480, 30)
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

func _build_version() -> void:
	version_label = label(version_text, 11, Color(0.85, 0.87, 0.9, 0.45))
	version_label.size = Vector2(136, 20)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version_label)

# FPS hides while a menu is open when hide_fps_menus is on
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

# model for an item, from the groups in the Inspector. Empty dictionary if none is set.
# keys: "model" (PackedScene), "scale" (float), "offset" (Vector3)
func get_item_model(item_name: String) -> Dictionary:
	var key: String = item_name.to_lower()
	var scene = get(key + "_model")
	if scene == null:
		return {}
	return {"model": scene, "scale": float(get(key + "_scale")), "offset": get(key + "_offset")}

# ---------- SHARED STYLE HELPERS (used by inventory.gd, hotbar.gd, pause_settings.gd, health_hud.gd) ----------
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
