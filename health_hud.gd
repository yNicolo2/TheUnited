extends RefCounted
# Health and shield HUD. Two thin bars and their numbers, bottom-left in game.
# In inventory mode it moves to the top-left and shrinks, so the hotbar keeps the bottom.
# Built by ui.gd (ui.health_hud).

const UI := preload("res://Scripts/ui.gd")

const HP_COL: Color = Color(0.86, 0.36, 0.32)
const SH_COL: Color = Color(0.36, 0.66, 0.92)
const LOW_HEALTH: float = 25.0
const TEXT: Color = Color(0.92, 0.92, 0.9)
const MUTED: Color = Color(0.55, 0.56, 0.52)
const COMPACT_SCALE: float = 0.8
const BOTTOM_GAP: float = 70.0    # keeps it clear of the state label and the stamina bar
const TOP_GAP: float = 24.0       # distance from the top edge while the inventory is open
const LEFT_GAP: float = 24.0
const OUTLINE_COL: Color = Color(0, 0, 0, 0.85)
const OUTLINE_SIZE: int = 4

# a thin bar that eases toward its target
class VitalBar extends Control:
	var col: Color = Color.WHITE
	var target: float = 1.0
	var shown: float = 1.0

	func _init(c: Color) -> void:
		col = c
		custom_minimum_size = Vector2(190.0, 5.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		shown = lerpf(shown, target, 1.0 - exp(-10.0 * delta))
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * shown, size.y)), col)

var ui
var root: VBoxContainer
var hp_bar: VitalBar
var sh_bar: VitalBar
var hp_val: Label
var sh_val: Label
var health: float = 100.0
var shield: float = 62.0
var max_health: float = 100.0
var max_shield: float = 100.0
var low_time: float = 0.0
var compact: bool = false
var last_vp: Vector2 = Vector2.ZERO
var compact_tween: Tween

func setup(owner) -> void:
	ui = owner
	root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	var sh_row: Dictionary = _row("SHIELD", SH_COL)
	root.add_child(sh_row["box"])
	sh_bar = sh_row["bar"]
	sh_val = sh_row["val"]

	var hp_row: Dictionary = _row("HEALTH", HP_COL)
	root.add_child(hp_row["box"])
	hp_bar = hp_row["bar"]
	hp_val = hp_row["val"]

	set_vitals(health, shield)
	hp_bar.shown = hp_bar.target
	sh_bar.shown = sh_bar.target

	root.modulate.a = 0.0
	var tw: Tween = root.create_tween()
	tw.tween_property(root, "modulate:a", 1.0, 0.6).set_delay(0.3)

func _row(title: String, col: Color) -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = UI.label(title, 9, MUTED)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)

	var v: Label = UI.label("", 14, TEXT)
	v.add_theme_color_override("font_outline_color", OUTLINE_COL)
	v.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	head.add_child(v)
	box.add_child(head)

	var bar := VitalBar.new(col)
	box.add_child(bar)
	return {"box": box, "bar": bar, "val": v}

# called by ui.gd when health or shield changes
func set_vitals(hp: float, sh: float) -> void:
	var old_hp: float = health
	var old_sh: float = shield
	health = clampf(hp, 0.0, max_health)
	shield = clampf(sh, 0.0, max_shield)
	if root == null:
		return
	hp_bar.target = health / maxf(max_health, 1.0)
	sh_bar.target = shield / maxf(max_shield, 1.0)
	if health < old_hp:
		_punch(hp_val)
	if shield < old_sh:
		_punch(sh_val)
	hp_val.text = str(roundi(health))
	sh_val.text = str(roundi(shield))

func _punch(l: Label) -> void:
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2(1.25, 1.25)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# runs every frame from ui.gd: the health number pulses when it is low
func update(delta: float) -> void:
	if root == null:
		return
	low_time += delta
	if health <= LOW_HEALTH and health > 0.0:
		var pulse: float = 0.5 + 0.5 * sin(low_time * 6.0)
		hp_val.add_theme_color_override("font_color", TEXT.lerp(HP_COL, pulse))
	else:
		hp_val.add_theme_color_override("font_color", TEXT)

# inventory open: shrink and move to the top-left. Closed: back to the bottom-left.
func set_compact(on: bool) -> void:
	compact = on
	if root == null:
		return
	if compact_tween:
		compact_tween.kill()
	compact_tween = root.create_tween().set_parallel(true)
	var s: float = COMPACT_SCALE if on else 1.0
	compact_tween.tween_property(root, "scale", Vector2.ONE * s, 0.4).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	compact_tween.tween_property(root, "position", _target_pos(), 0.4).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

func _target_pos() -> Vector2:
	if compact:
		return Vector2(LEFT_GAP, TOP_GAP)
	var h: float = root.get_combined_minimum_size().y
	return Vector2(LEFT_GAP, last_vp.y - BOTTOM_GAP - h)

func layout(vp: Vector2) -> void:
	last_vp = vp
	if root == null:
		return
	root.pivot_offset = Vector2.ZERO
	root.position = _target_pos()
