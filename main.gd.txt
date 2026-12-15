extends Node3D

const PLAYER_SCRIPT: Script = preload("res://Scripts/player.gd")
const UI_SCRIPT: Script = preload("res://Scripts/ui.gd")

var player

func _ready() -> void:
	_setup_input_map()
	_setup_baseplate()
	_setup_lighting()
	_setup_player()
	_setup_ui()

func _setup_input_map() -> void:
	var actions: Dictionary = {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"sprint": KEY_SHIFT,
		"crouch": KEY_CTRL,
		"pause_menu": KEY_ESCAPE,
		"inventory": KEY_TAB,
	}
	for action in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = actions[action]
		InputMap.action_add_event(action, ev)

# Usa tu nodo Baseplate; si no tiene colisión, se la añade
func _setup_baseplate() -> void:
	var base: Node = get_node_or_null("Baseplate")
	if base == null:
		return
	if base.find_children("*", "CollisionShape3D", true, false).size() > 0:
		return

	var mesh_node: MeshInstance3D = null
	if base is MeshInstance3D:
		mesh_node = base as MeshInstance3D
	else:
		var found: Array = base.find_children("*", "MeshInstance3D", true, false)
		if found.is_empty():
			return
		mesh_node = found[0] as MeshInstance3D

	if mesh_node.mesh == null:
		return

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var aabb: AABB = mesh_node.get_aabb()
	box.size = aabb.size
	cs.shape = box
	cs.position = aabb.get_center()
	sb.add_child(cs)
	mesh_node.add_child(sb)

func _setup_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _setup_player() -> void:
	player = CharacterBody3D.new()
	player.set_script(PLAYER_SCRIPT)
	player.name = "Player"
	player.position = Vector3(0, 2, 0)
	add_child(player)

func _setup_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.set_script(UI_SCRIPT)
	add_child(ui)
	ui.call("setup", player)
	
	var binds: Dictionary = {
		"move_forward": [_key(KEY_W), _stick(JOY_AXIS_LEFT_Y, -1.0)],
		"move_back": [_key(KEY_S), _stick(JOY_AXIS_LEFT_Y, 1.0)],
		"interact": [_key(KEY_F), _button(JOY_BUTTON_X)],
		"lean_left": [_key(KEY_Q), _button(JOY_BUTTON_LEFT_SHOULDER)],
		"lean_right": [_key(KEY_E), _button(JOY_BUTTON_RIGHT_SHOULDER)],
		"move_left": [_key(KEY_A), _stick(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [_key(KEY_D), _stick(JOY_AXIS_LEFT_X, 1.0)],
		"look_left": [_stick(JOY_AXIS_RIGHT_X, -1.0)],
		"look_right": [_stick(JOY_AXIS_RIGHT_X, 1.0)],
		"look_up": [_stick(JOY_AXIS_RIGHT_Y, -1.0)],
		"look_down": [_stick(JOY_AXIS_RIGHT_Y, 1.0)],
		"jump": [_key(KEY_SPACE), _button(JOY_BUTTON_A)],
		"sprint": [_key(KEY_SHIFT), _button(JOY_BUTTON_LEFT_STICK)],
		"crouch": [_key(KEY_CTRL), _button(JOY_BUTTON_B)],
		"pause_menu": [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)],
		"inventory": [_key(KEY_TAB), _button(JOY_BUTTON_BACK)],
		
	}
	for action in binds:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for ev in binds[action]:
			InputMap.action_add_event(action, ev)

func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	return ev

func _button(b: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	return ev

func _stick(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev
