extends CharacterBody3D

signal stamina_changed(value: float, max_value: float)
signal state_changed(state_name: String)

# ---------- MOVIMIENTO ----------
@export var walk_speed: float = 3.2
@export var sprint_speed: float = 5.4
@export var crouch_speed: float = 1.6
@export var jump_velocity: float = 4.2
@export var gravity: float = 18.0
@export var crouch_toggle: bool = false
@export var max_stamina: float = 100.0

# ---------- MOUSE / PAD ----------
@export var mouse_sensitivity: float = 0.0018
@export var invert_y: bool = false
@export var pad_sens: float = 1.0
@export var pad_deadzone: float = 0.2

# ---------- CÁMARA ----------
@export var base_fov: float = 74.0
@export var sprint_fov_boost: float = 4.5
@export var head_bob: float = 1.0          # multiplies all footstep motion
@export var cam_shake: float = 1.0         # multiplies landing impact
@export var sway_amount: float = 0.55
@export var sway_max: float = 0.11
@export var sway_return: float = 6.5
@export var roll_amount: float = 0.02

@export_group("Bob de pasos")
@export var bob_freq: float = 2.15
@export var sprint_bob_freq_mult: float = 1.18
@export var bob_vertical: float = 0.016
@export var bob_side: float = 0.009
@export var bob_roll: float = 0.0065
@export var bob_pitch: float = 0.0038
@export var sprint_bob_mult: float = 1.25
@export var crouch_bob_mult: float = 0.55

@export_group("Respiración y cansancio")
@export var breath_freq: float = 1.85
@export var breath_vertical: float = 0.014
@export var breath_side: float = 0.005
@export var breath_pitch: float = 0.009
@export var breath_roll: float = 0.006
@export var exertion_recovery_rate: float = 0.22
@export var exhausted_breath_freq_mult: float = 1.55
@export var exhausted_breath_amp_mult: float = 3.4
@export var exhausted_pitch_mult: float = 3.2
@export var exhausted_roll_mult: float = 2.8

@export_group("Salto y aterrizaje")
@export var landing_strength: float = 0.18
@export var spring_stiffness: float = 135.0
@export var spring_damping: float = 11.5

@export_group("Inclinación Q/E")
@export var lean_angle: float = 0.12
@export var lean_side_offset: float = 0.08
@export var lean_drop_offset: float = 0.0225
@export var lean_speed: float = 9.5
@export var lean_overshoot: float = 0.12
@export var lean_wall_margin: float = 0.18
@export var lean_min_peek_ratio: float = 0.15
@export var lean_wall_bump_strength: float = 1.85

@export_group("Deslizamiento")
@export var slide_roll: float = 0.10
@export var slide_pitch: float = -0.035
@export var slide_fov_boost: float = 6.0

@export_group("Filtro PS2")
@export var ps2_grid_w: float = 384.0      # cells across the screen (lower = chunkier pixels)
@export var ps2_levels: float = 24.0       # colour steps per channel
@export var ps2_dither: float = 0.035      # strength of the ordered dither

const STAND_HEIGHT: float = 1.8
const CROUCH_HEIGHT: float = 1.0
const STAND_HEAD_Y: float = 1.6
const CROUCH_HEAD_Y: float = 0.95
const SLIDE_TIME: float = 0.9
const PAD_LOOK_RATE: float = 2.4
const PAD_CURVE: float = 1.25
const JUMP_BUFFER_TIME: float = 0.12
const COYOTE_TIME: float = 0.1

# PS2-style pass: the 3D world is pixelated and colour-stepped on a CanvasLayer at layer -1,
# so the UI (layer 5) and its menus stay sharp on top of it.
const PS2_SHADER: String = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 grid = vec2(384.0, 216.0);
uniform float levels = 24.0;
uniform float dither_amt = 0.035;

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 cell_id = floor(SCREEN_UV * grid);
	vec3 col = texture(screen_tex, (cell_id + 0.5) / grid).rgb;
	int bx = int(mod(cell_id.x, 4.0));
	int by = int(mod(cell_id.y, 4.0));
	float t = (BAYER[by * 4 + bx] + 0.5) / 16.0 - 0.5;
	col += t * dither_amt;
	col = floor(clamp(col, 0.0, 1.0) * levels + 0.5) / levels;
	COLOR = vec4(col, 1.0);
}
"""

var head: Node3D
var camera: Camera3D
var collision: CollisionShape3D
var ps2_mat: ShaderMaterial

var stamina: float = 100.0
var fatigue: float = 0.0
var exhausted: bool = false
var is_crouching: bool = false
var is_sprinting: bool = false
var sliding: bool = false
var slide_timer: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var was_on_floor: bool = true
var menus_open: bool = false
var current_state: String = ""
var moving: bool = false
var jump_buffer: float = 0.0
var coyote: float = 0.0

# estado de cámara
var sway: Vector2 = Vector2.ZERO
var bob_time: float = 0.0
var breath_phase: float = 0.0
var breath_pulse: float = 0.0
var move_factor: float = 0.0
var extra_pitch: float = 0.0
var exertion: float = 0.0
var slide_blend: float = 0.0
var land_offset: float = 0.0
var land_vel: float = 0.0
var lean_factor: float = 0.0
var lean_vel: float = 0.0
var lean_eff: float = 0.0
var lean_bump: float = 0.0
var lean_bump_vel: float = 0.0
var lean_side: Vector3 = Vector3.ZERO
var wall_blocked_prev: bool = false

func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = STAND_HEIGHT
	col.shape = cap
	col.position.y = STAND_HEIGHT / 2.0
	add_child(col)
	collision = col

	head = Node3D.new()
	head.position.y = STAND_HEAD_Y
	add_child(head)

	camera = Camera3D.new()
	camera.current = true
	camera.fov = base_fov
	head.add_child(camera)

	stamina = max_stamina
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_setup_ps2_filter()

func set_menus_open(value: bool) -> void:
	menus_open = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED

# ---------- FILTRO PS2 ----------
func _setup_ps2_filter() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	layer.name = "PS2Filter"
	add_child(layer)

	var sh := Shader.new()
	sh.code = PS2_SHADER
	ps2_mat = ShaderMaterial.new()
	ps2_mat.shader = sh
	ps2_mat.set_shader_parameter("levels", ps2_levels)
	ps2_mat.set_shader_parameter("dither_amt", ps2_dither)

	var rect := ColorRect.new()
	rect.color = Color.WHITE
	rect.material = ps2_mat
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)

	get_viewport().size_changed.connect(_fit_ps2)
	_fit_ps2()

# keeps the pixels square: the grid height follows the window's aspect ratio
func _fit_ps2() -> void:
	if ps2_mat == null:
		return
	var s: Vector2 = get_viewport().get_visible_rect().size
	var h: float = ps2_grid_w * s.y / maxf(s.x, 1.0)
	ps2_mat.set_shader_parameter("grid", Vector2(ps2_grid_w, h))

# ---------- MIRADA ----------
func _unhandled_input(event: InputEvent) -> void:
	if menus_open:
		return
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		var flip: float = -1.0 if invert_y else 1.0
		_apply_look(m.relative.x * mouse_sensitivity, m.relative.y * mouse_sensitivity * flip)

# dx / dy are already in radians for this frame
func _apply_look(dx: float, dy: float) -> void:
	rotate_y(-dx)
	head.rotation.x = clampf(head.rotation.x - dy, deg_to_rad(-85.0), deg_to_rad(85.0))
	sway.x = clampf(sway.x + dx * sway_amount, -sway_max, sway_max)
	sway.y = clampf(sway.y + dy * sway_amount, -sway_max, sway_max)

func _read_pad_look(delta: float) -> void:
	var s: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down", pad_deadzone)
	if s == Vector2.ZERO:
		return
	var curved: Vector2 = s.normalized() * pow(s.length(), PAD_CURVE)
	var flip: float = -1.0 if invert_y else 1.0
	var k: float = pad_sens * PAD_LOOK_RATE * delta
	_apply_look(curved.x * k, curved.y * flip * k)

# ---------- FÍSICA ----------
func _physics_process(delta: float) -> void:
	if menus_open:
		moving = false
		is_sprinting = false
		return

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back", pad_deadzone)
	var on_floor: bool = is_on_floor()
	moving = on_floor and input_dir.length() > 0.1
	var dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if not on_floor:
		velocity.y -= gravity * delta

	_update_stamina(delta)
	_handle_crouch(dir, on_floor)

	# jump buffer + coyote time
	if Input.is_action_just_pressed("jump"):
		jump_buffer = JUMP_BUFFER_TIME
	jump_buffer = maxf(jump_buffer - delta, 0.0)
	coyote = COYOTE_TIME if on_floor else maxf(coyote - delta, 0.0)

	if jump_buffer > 0.0 and coyote > 0.0 and not is_crouching and not sliding and stamina > 8.0:
		velocity.y = jump_velocity
		stamina -= 8.0
		jump_buffer = 0.0
		coyote = 0.0
		_trigger_jump_feedback()

	if sliding:
		_process_slide(delta, on_floor)
	else:
		_ground_move(delta, dir, on_floor)

	var prev_vel_y: float = velocity.y
	move_and_slide()

	if is_on_floor() and not was_on_floor and prev_vel_y < -1.5:
		_trigger_landing(prev_vel_y)
	was_on_floor = is_on_floor()

func _trigger_jump_feedback() -> void:
	land_vel += 0.48
	exertion = clampf(exertion + 0.22, 0.0, 1.0)

func _trigger_landing(prev_vel_y: float) -> void:
	var impact: float = minf(absf(prev_vel_y), 14.0)
	land_vel += prev_vel_y * landing_strength * cam_shake
	exertion = clampf(exertion + impact * 0.018, 0.0, 1.0)

# ---------- VISUALES (cada frame) ----------
func _process(delta: float) -> void:
	if not menus_open:
		_read_pad_look(delta)
	_update_camera(delta)
	_update_state()

# ---------- ESTAMINA Y CANSANCIO ----------
func _update_stamina(delta: float) -> void:
	var wants: bool = Input.is_action_pressed("sprint") and moving and not is_crouching and not exhausted
	is_sprinting = wants and stamina > 0.0

	if is_sprinting:
		stamina = max(stamina - 19.0 * delta, 0.0)
	elif moving:
		stamina = min(stamina + 6.0 * delta, max_stamina)
	else:
		stamina = min(stamina + 13.0 * delta, max_stamina)

	if stamina <= 0.0:
		exhausted = true
	elif exhausted and stamina >= 35.0:
		exhausted = false

	fatigue = clampf(1.0 - stamina / 40.0, 0.0, 1.0)
	stamina_changed.emit(stamina, max_stamina)

# ---------- AGACHARSE Y SLIDE ----------
func _handle_crouch(dir: Vector3, on_floor: bool) -> void:
	if sliding:
		_set_crouch(true)
		return

	if Input.is_action_just_pressed("crouch") and on_floor and is_sprinting and stamina > 15.0:
		_start_slide(dir)
		return

	if crouch_toggle:
		if Input.is_action_just_pressed("crouch"):
			_set_crouch(not is_crouching)
	else:
		_set_crouch(Input.is_action_pressed("crouch"))

func _set_crouch(state: bool) -> void:
	if state == is_crouching:
		return
	if not state and test_move(global_transform, Vector3.UP * (STAND_HEIGHT - CROUCH_HEIGHT)):
		return
	is_crouching = state
	var shape := collision.shape as CapsuleShape3D
	shape.height = CROUCH_HEIGHT if state else STAND_HEIGHT
	collision.position.y = shape.height / 2.0

func _start_slide(dir: Vector3) -> void:
	sliding = true
	slide_timer = SLIDE_TIME
	var d: Vector3 = dir if dir != Vector3.ZERO else -transform.basis.z
	d.y = 0.0
	slide_dir = d.normalized()
	stamina -= 15.0
	_set_crouch(true)

func _process_slide(delta: float, on_floor: bool) -> void:
	slide_timer -= delta
	var t: float = clampf(slide_timer / SLIDE_TIME, 0.0, 1.0)
	var spd: float = lerpf(1.8, 6.6, t)
	velocity.x = slide_dir.x * spd
	velocity.z = slide_dir.z * spd
	if slide_timer <= 0.0 or not on_floor:
		sliding = false
		exertion = clampf(exertion + 0.32, 0.0, 1.0)

# ---------- MOVIMIENTO CON PESO ----------
func _ground_move(delta: float, dir: Vector3, on_floor: bool) -> void:
	var target: float = walk_speed * (1.0 - 0.25 * fatigue)
	if is_crouching:
		target = crouch_speed
	elif is_sprinting:
		target = sprint_speed

	var rate: float
	if not on_floor:
		rate = 1.2
	elif dir != Vector3.ZERO:
		rate = 3.0 if is_sprinting else 4.2
	else:
		rate = 5.5

	velocity.x = lerpf(velocity.x, dir.x * target, rate * delta)
	velocity.z = lerpf(velocity.z, dir.z * target, rate * delta)

# ---------- LEAN: rayo para no atravesar paredes ----------
func _compute_safe_lean(raw: float) -> float:
	if absf(raw) < 0.001 or lean_side_offset <= 0.001:
		return raw
	var side: float = signf(raw)
	var right: Vector3 = global_transform.basis.x.normalized()
	var max_reach: float = absf(raw) * lean_side_offset + lean_wall_margin
	var space := get_world_3d().direct_space_state
	var origin: Vector3 = global_position + Vector3.UP * head.position.y
	var q := PhysicsRayQueryParameters3D.create(origin, origin + right * side * max_reach, collision_mask, [get_rid()])
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return raw
	var dist: float = origin.distance_to(hit["position"])
	var allowed_ratio: float = clampf(maxf(dist - lean_wall_margin, 0.0) / maxf(lean_side_offset, 0.001), 0.0, 1.0)
	if allowed_ratio < lean_min_peek_ratio:
		allowed_ratio = 0.0
	return side * minf(absf(raw), allowed_ratio)

# ---------- CÁMARA ----------
func _update_camera(delta: float) -> void:
	# altura de la cabeza: agacharse y deslizar se mezclan suave
	var target_y: float = CROUCH_HEAD_Y if is_crouching else STAND_HEAD_Y
	if sliding:
		target_y = CROUCH_HEAD_Y - 0.15
	head.position.y = lerpf(head.position.y, target_y, 1.0 - exp(-10.0 * delta))
	slide_blend = lerpf(slide_blend, 1.0 if sliding else 0.0, 1.0 - exp(-14.0 * delta))

	var speed_h: float = Vector2(velocity.x, velocity.z).length()
	var cam_moving: bool = is_on_floor() and speed_h > 0.2 and not sliding

	var mult: float = 1.0
	if is_sprinting:
		mult = sprint_bob_mult
	elif is_crouching:
		mult = crouch_bob_mult
	mult *= head_bob

	move_factor = lerpf(move_factor, 1.0 if cam_moving else 0.0, 1.0 - exp(-8.0 * delta))
	var idle_factor: float = (1.0 - move_factor) * (1.0 - slide_blend)

	# exertion: sube al correr, saltar y aterrizar; baja al estar quieto
	if sliding:
		exertion = clampf(exertion + delta * 0.25, 0.0, 1.0)
	elif is_sprinting and cam_moving:
		exertion = clampf(exertion + delta * 0.5, 0.0, 1.0)
	elif cam_moving:
		exertion = clampf(exertion + delta * 0.06 - exertion_recovery_rate * delta * 0.45, 0.0, 1.0)
	else:
		exertion = clampf(exertion - exertion_recovery_rate * delta, 0.0, 1.0)
	var combined: float = maxf(exertion, fatigue)

	# bob de pasos
	var bob_freq_now: float = bob_freq * (sprint_bob_freq_mult if is_sprinting else 1.0)
	if cam_moving:
		bob_time += delta * speed_h * bob_freq_now
	var a: float = bob_vertical * mult * move_factor
	var step_bob := Vector3(
		cos(bob_time) * bob_side * mult * move_factor,
		-absf(sin(bob_time)) * a + a * 0.5,
		0.0)

	# respiración: más rápida y fuerte con el cansancio
	breath_phase += delta * breath_freq * (1.0 + combined * exhausted_breath_freq_mult)
	var breath_wave: float = sin(breath_phase)
	var chest_wave: float = breath_wave + 0.38 * sin(breath_phase * 2.0 - 0.4)
	breath_pulse = clampf(0.5 + 0.5 * breath_wave, 0.0, 1.0)
	var breath_presence: float = clampf(idle_factor + fatigue * 0.75, 0.0, 1.0) * (1.0 - slide_blend)
	var breath_amp_mult: float = 1.0 + combined * exhausted_breath_amp_mult
	var idle_breath := Vector3(
		cos(breath_phase * 0.5) * breath_side * breath_amp_mult,
		chest_wave * breath_vertical * breath_amp_mult,
		0.0) * breath_presence

	# lean: resorte con rebote en la pared
	var lean_in: float = 0.0 if menus_open else Input.get_axis("lean_left", "lean_right")
	var stiffness: float = lean_speed * lean_speed * 2.2
	var damping: float = lean_speed * (2.6 - clampf(lean_overshoot, 0.0, 0.8))
	var lean_acc: float = (lean_in - lean_factor) * stiffness - lean_vel * damping
	lean_vel += lean_acc * delta
	lean_factor = clampf(lean_factor + lean_vel * delta, -1.25, 1.25)

	var safe_lean: float = _compute_safe_lean(lean_factor)
	var wall_blocked: bool = absf(lean_factor) > 0.2 and absf(safe_lean) < absf(lean_factor) - 0.08
	if wall_blocked and not wall_blocked_prev:
		var hit_sign: float = signf(lean_factor)
		lean_bump_vel -= hit_sign * lean_wall_bump_strength
		lean_vel *= 0.35
		exertion = clampf(exertion + 0.08, 0.0, 1.0)
	wall_blocked_prev = wall_blocked

	lean_eff = lerpf(lean_eff, safe_lean, 1.0 - exp(-18.0 * delta))
	var bump_acc: float = -180.0 * lean_bump - 14.0 * lean_bump_vel
	lean_bump_vel += bump_acc * delta
	lean_bump = clampf(lean_bump + lean_bump_vel * delta, -0.06, 0.06)

	var abs_lean: float = absf(lean_eff)
	var target_lean_side := Vector3(
		lean_eff * lean_side_offset + lean_bump * 0.45,
		-abs_lean * lean_drop_offset - absf(lean_bump) * 0.15,
		0.0)
	lean_side = lean_side.lerp(target_lean_side, 1.0 - exp(-14.0 * delta))

	# resorte de aterrizaje
	var land_acc: float = -spring_stiffness * land_offset - spring_damping * land_vel
	land_vel += land_acc * delta
	land_offset = clampf(land_offset + land_vel * delta, -0.25, 0.1)

	# posición de la cámara
	camera.position = step_bob + idle_breath + lean_side + Vector3(0.0, land_offset, 0.0)

	# inclinación de la cámara
	var air_pitch: float = 0.0
	if not is_on_floor():
		air_pitch = clampf(velocity.y * 0.015, -0.09, 0.05)
	var sprint_lean_pitch: float = -0.036 if is_sprinting else -0.018 * fatigue
	var slide_pitch_now: float = slide_pitch * slide_blend
	var bump_pitch: float = -absf(lean_bump) * 0.45
	extra_pitch = lerpf(extra_pitch, air_pitch + sprint_lean_pitch + slide_pitch_now + bump_pitch, 1.0 - exp(-6.0 * delta))

	var pitch_mult: float = 1.0 + combined * exhausted_pitch_mult
	var roll_mult: float = 1.0 + combined * exhausted_roll_mult
	var idle_pitch: float = (sin(breath_phase - PI * 0.35) + 0.25 * sin(breath_phase * 2.0)) * breath_pitch * pitch_mult * breath_presence
	var idle_roll: float = cos(breath_phase * 0.5) * breath_roll * roll_mult * breath_presence

	var rot_x: float = sway.y + extra_pitch + land_offset * 1.5 \
		+ sin(bob_time * 2.0) * bob_pitch * mult * move_factor + idle_pitch
	var rot_y: float = sway.x

	var local_vel: Vector3 = global_transform.basis.inverse() * velocity
	var peek_roll: float = -lean_eff * lean_angle - lean_bump * 1.4
	var slide_roll_now: float = slide_roll * slide_blend
	var target_roll: float = -local_vel.x * roll_amount - sway.x * 0.5 \
		+ cos(bob_time) * bob_roll * mult * move_factor + idle_roll + peek_roll + slide_roll_now
	var rot_z: float = lerpf(camera.rotation.z, target_roll, 1.0 - exp(-8.0 * delta))
	camera.rotation = Vector3(rot_x, rot_y, rot_z)

	# FOV: sube al correr, se abre al deslizar, respira con el cansancio
	var fatigue_fov_pulse: float = -1.6 * fatigue * breath_pulse
	var target_fov: float = base_fov + (sprint_fov_boost if is_sprinting else 0.0) + fatigue_fov_pulse + slide_fov_boost * slide_blend
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-10.0 * delta))

	sway = sway.lerp(Vector2.ZERO, 1.0 - exp(-sway_return * delta))

# ---------- ESTADO (para el HUD) ----------
func _update_state() -> void:
	var s: String = "IDLE"
	if sliding:
		s = "SLIDING"
	elif not is_on_floor():
		s = "AIRBORNE"
	elif is_crouching:
		s = "CROUCHED"
	elif is_sprinting:
		s = "SPRINTING"
	elif exhausted and moving:
		s = "EXHAUSTED"
	elif moving:
		s = "WALKING"

	if s != current_state:
		current_state = s
		state_changed.emit(s)
