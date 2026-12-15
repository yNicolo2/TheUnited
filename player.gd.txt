extends CharacterBody3D

signal stamina_changed(value: float, max_value: float)
signal state_changed(state_name: String)

@export var walk_speed: float = 3.2
@export var sprint_speed: float = 5.4
@export var crouch_speed: float = 1.6
@export var jump_velocity: float = 4.2
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0018
@export var crouch_toggle: bool = false
@export var max_stamina: float = 100.0
@export var base_fov: float = 74.0
@export var sprint_fov_extra: float = 5.0
@export var invert_y: bool = false
@export var head_bob: float = 1.0
@export var cam_shake: float = 1.0
@export var pad_sens: float = 1.0
@export var pad_deadzone: float = 0.2

const STAND_HEIGHT: float = 1.8
const CROUCH_HEIGHT: float = 1.0
const STAND_HEAD_Y: float = 1.6
const CROUCH_HEAD_Y: float = 0.95
const SLIDE_TIME: float = 0.9
const LOOK_SMOOTH: float = 38.0
const PAD_LOOK_RATE: float = 2.8
const JUMP_BUFFER_TIME: float = 0.12
const COYOTE_TIME: float = 0.1
const LEAN_DIST: float = 0.32     # how far the head moves sideways when leaning
const LEAN_ROLL: float = 0.1      # how much the camera rolls when leaning
const LEAN_SPEED: float = 11.0    # how fast the lean reacts

var head: Node3D
var camera: Camera3D
var collision: CollisionShape3D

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
var strafe: float = 0.0
var jump_buffer: float = 0.0
var coyote: float = 0.0

var look_target: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var bob_t: float = 0.0
var bob_weight: float = 0.0
var breath_t: float = 0.0
var fov_now: float = 74.0
var cam_offset: Vector3 = Vector3.ZERO
var cam_vel: Vector3 = Vector3.ZERO
var sway: Vector2 = Vector2.ZERO
var sway_vel: Vector2 = Vector2.ZERO
var tilt: float = 0.0
var roll_now: float = 0.0
var lean_now: float = 0.0
var land_off: float = 0.0
var land_vel: float = 0.0
var accel_sm: Vector3 = Vector3.ZERO
var last_vel: Vector3 = Vector3.ZERO
var sprint_pitch: float = 0.0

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
	fov_now = base_fov
	head.add_child(camera)

	stamina = max_stamina
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_menus_open(value: bool) -> void:
	menus_open = value
	look_target = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if menus_open:
		return
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		var flip: float = -1.0 if invert_y else 1.0
		look_delta += m.relative
		look_target += Vector2(m.relative.x, m.relative.y * flip) * mouse_sensitivity

# ---------- FÍSICA ----------
func _physics_process(delta: float) -> void:
	if menus_open:
		moving = false
		is_sprinting = false
		strafe = 0.0
		return

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back", pad_deadzone)
	var on_floor: bool = is_on_floor()
	moving = on_floor and input_dir.length() > 0.1
	strafe = input_dir.x
	var dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if not on_floor:
		velocity.y -= gravity * delta

	_update_stamina(delta)
	_handle_crouch(dir, on_floor)
	_update_lean(delta)

	# jump buffer + coyote time: a press a few frames early or late still counts
	if Input.is_action_just_pressed("jump"):
		jump_buffer = JUMP_BUFFER_TIME
	jump_buffer = maxf(jump_buffer - delta, 0.0)
	coyote = COYOTE_TIME if on_floor else maxf(coyote - delta, 0.0)

	if jump_buffer > 0.0 and coyote > 0.0 and not is_crouching and not sliding and stamina > 8.0:
		velocity.y = jump_velocity
		stamina -= 8.0
		jump_buffer = 0.0
		coyote = 0.0
		cam_vel.y += 0.3

	if sliding:
		_process_slide(delta, on_floor)
	else:
		_ground_move(delta, dir, on_floor)

	var fall_speed: float = velocity.y
	move_and_slide()

	if is_on_floor() and not was_on_floor:
		var impact: float = clampf(-fall_speed / 14.0, 0.0, 1.0)
		land_vel -= 2.2 * impact
		sway_vel.y += 0.25 * impact
	was_on_floor = is_on_floor()

# ---------- VISUALES (cada frame, más fluido) ----------
func _process(delta: float) -> void:
	if not menus_open:
		_read_pad_look(delta)
		_apply_look(delta)
	_update_camera(delta)
	_update_state()
	look_delta = Vector2.ZERO

func _read_pad_look(delta: float) -> void:
	var s: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down", pad_deadzone)
	if s == Vector2.ZERO:
		return
	var flip: float = -1.0 if invert_y else 1.0
	look_target += Vector2(s.x, s.y * flip) * pad_sens * PAD_LOOK_RATE * delta
	look_delta += s * 6.0

func _apply_look(delta: float) -> void:
	var k: float = 1.0 - exp(-delta * LOOK_SMOOTH)
	var step: Vector2 = look_target * k
	look_target -= step
	rotate_y(-step.x)
	head.rotation.x = clamp(head.rotation.x - step.y, deg_to_rad(-85.0), deg_to_rad(85.0))

# ---------- LEAN (Q / E, LB / RB) ----------
func _update_lean(delta: float) -> void:
	var want: float = Input.get_axis("lean_left", "lean_right")
	if sliding or is_sprinting or not is_on_floor():
		want = 0.0

	var goal: float = 0.0
	if want > 0.01:
		goal = want * _lean_clearance(1.0)
	elif want < -0.01:
		goal = want * _lean_clearance(-1.0)

	lean_now = lerpf(lean_now, goal, 1.0 - exp(-LEAN_SPEED * delta))

# how much room there is to lean to one side (1 = open, 0 = wall right there)
func _lean_clearance(side: float) -> float:
	var space := get_world_3d().direct_space_state
	var from: Vector3 = head.global_position
	var dir: Vector3 = head.global_transform.basis.x * side
	var to: Vector3 = from + dir * (LEAN_DIST + 0.2)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return 1.0
	var dist: float = from.distance_to(hit["position"])
	return clampf((dist - 0.25) / LEAN_DIST, 0.0, 1.0)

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

	fatigue = clamp(1.0 - stamina / 40.0, 0.0, 1.0)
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
	var t: float = clamp(slide_timer / SLIDE_TIME, 0.0, 1.0)
	var spd: float = lerp(1.8, 6.6, t)
	velocity.x = slide_dir.x * spd
	velocity.z = slide_dir.z * spd
	if slide_timer <= 0.0 or not on_floor:
		sliding = false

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

	velocity.x = lerp(velocity.x, dir.x * target, rate * delta)
	velocity.z = lerp(velocity.z, dir.z * target, rate * delta)

# ---------- CÁMARA ----------
func _update_camera(delta: float) -> void:
	var d: float = minf(delta, 0.033)

	# height: crouch and slide blend smoothly
	var target_y: float = CROUCH_HEAD_Y if is_crouching else STAND_HEAD_Y
	if sliding:
		target_y = CROUCH_HEAD_Y - 0.15
	head.position.y = lerpf(head.position.y, target_y, 1.0 - exp(-10.0 * d))

	var horiz: float = Vector2(velocity.x, velocity.z).length()
	var speed_ratio: float = clampf(horiz / sprint_speed, 0.0, 1.0)

	# footsteps: one vertical bump per step, one lateral sway per pair of steps.
	# the phase wraps at 2*TAU so the lateral term stays continuous
	bob_weight = lerpf(bob_weight, 1.0 if moving else 0.0, 1.0 - exp(-6.0 * d))
	if moving:
		var step_rate: float = 5.2 + 3.6 * speed_ratio + 2.0 * fatigue
		if is_crouching:
			step_rate *= 0.65
		bob_t = fmod(bob_t + d * step_rate, TAU * 2.0)

	var bob_amp: float = (0.011 + 0.028 * speed_ratio) * (1.0 + 0.7 * fatigue)
	if is_crouching:
		bob_amp *= 0.6
	bob_amp *= head_bob * bob_weight
	var bob := Vector3(cos(bob_t * 0.5) * bob_amp * 0.55, -absf(sin(bob_t)) * bob_amp, 0.0)

	# breathing gets heavier when tired
	breath_t += d * (1.2 + 3.2 * fatigue)
	var breath_amp: float = 0.002 + 0.02 * fatigue * fatigue
	var breath := Vector3(cos(breath_t * 0.5) * breath_amp * 0.3, sin(breath_t) * breath_amp, 0.0)

	var shake := Vector3.ZERO
	if fatigue > 0.5:
		shake = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * 0.003 * fatigue * cam_shake

	# spring that follows bob + breath + shake (jump pop lives here too)
	var target: Vector3 = bob + breath + shake
	var acc: Vector3 = (target - cam_offset) * 90.0 - cam_vel * 14.0
	cam_vel += acc * d
	cam_offset += cam_vel * d

	# landing: damped spring, so hard falls sink the camera and it recovers
	var land_acc: float = -land_off * 210.0 - land_vel * 22.0
	land_vel += land_acc * d
	land_off = clampf(land_off + land_vel * d, -0.22, 0.08)

	# weight: the body leans into acceleration (back on takeoff, forward on stop)
	var dv: Vector3 = ((velocity - last_vel) / maxf(delta, 0.001)).limit_length(40.0)
	last_vel = velocity
	var local_acc: Vector3 = transform.basis.inverse() * dv
	accel_sm = accel_sm.lerp(local_acc, 1.0 - exp(-9.0 * d))
	var weight_pitch: float = clampf(-accel_sm.z * 0.0016, -0.03, 0.03)
	var weight_roll: float = clampf(-accel_sm.x * 0.0012, -0.02, 0.02)

	# look sway from mouse / stick
	var sway_target := Vector2(
		clamp(-look_delta.x * 0.0008, -0.03, 0.03),
		clamp(-look_delta.y * 0.0008, -0.03, 0.03))
	var sacc: Vector2 = (sway_target - sway) * 60.0 - sway_vel * 12.0
	sway_vel += sacc * d
	sway += sway_vel * d

	# pitch from vertical speed (rising / falling)
	var target_tilt: float = clampf(-velocity.y / 35.0, -0.05, 0.05)
	tilt = lerpf(tilt, target_tilt, 1.0 - exp(-6.0 * d))

	sprint_pitch = lerpf(sprint_pitch, -0.025 if is_sprinting else 0.0, 1.0 - exp(-5.0 * d))

	var target_fov: float = base_fov + (sprint_fov_extra if is_sprinting else 0.0)
	if not is_on_floor():
		target_fov += 1.5
	fov_now = lerpf(fov_now, target_fov, 1.0 - exp(-4.5 * d))
	camera.fov = fov_now

	# roll: strafing and running, plus the slide tilt
	var target_roll: float = -strafe * 0.02
	if moving:
		target_roll += sin(bob_t) * 0.01 * speed_ratio * bob_weight
	if sliding:
		target_roll += 0.05
	roll_now = lerpf(roll_now, target_roll, 1.0 - exp(-7.0 * d))

	# lean: sideways move, a little drop, and a roll toward the lean
	var lean_roll: float = -lean_now * LEAN_ROLL
	camera.position = cam_offset + Vector3(lean_now * LEAN_DIST, land_off - absf(lean_now) * 0.035, 0.0)
	camera.rotation = Vector3(
		sway.y + tilt + weight_pitch + sprint_pitch,
		sway.x,
		roll_now + lean_roll + weight_roll)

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
