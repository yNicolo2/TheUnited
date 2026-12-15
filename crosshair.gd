extends Control
# Crosshair drawn in code. It reads the shared settings dictionary (ui.settings),
# so the in-game crosshair and the preview in pause -> CROSSHAIR always match.

const COLORS: Array = [
	Color(1.0, 1.0, 1.0),
	Color(0.55, 0.95, 0.6),
	Color(0.5, 0.9, 1.0),
	Color(1.0, 0.92, 0.45),
	Color(1.0, 0.45, 0.42),
]
const OUTLINE_PAD: float = 1.5

var cfg: Dictionary = {}

func setup(settings: Dictionary) -> void:
	cfg = settings
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func redraw() -> void:
	queue_redraw()

func _draw() -> void:
	if cfg.is_empty():
		return
	var center: Vector2 = size * 0.5
	var style: int = int(cfg["xh_style"])
	var length: float = float(cfg["xh_length"])
	var thick: float = float(cfg["xh_thick"])
	var gap: float = float(cfg["xh_gap"])
	var alpha: float = float(cfg["xh_opacity"])
	var col: Color = COLORS[clampi(int(cfg["xh_color"]), 0, COLORS.size() - 1)]
	col.a = alpha
	if bool(cfg["xh_outline"]):
		_shape(center, style, length, thick, gap, Color(0, 0, 0, alpha * 0.85), OUTLINE_PAD)
	_shape(center, style, length, thick, gap, col, 0.0)

# style: 0 plus, 1 dot, 2 circle, 3 plus + dot
func _shape(c: Vector2, style: int, length: float, thick: float, gap: float, col: Color, pad: float) -> void:
	var t: float = thick + pad * 2.0
	var show_plus: bool = style == 0 or style == 3
	var show_dot: bool = style == 1 or style == 3
	var show_circle: bool = style == 2
	if show_plus:
		var lx: float = c.x - gap - length - pad
		var ly: float = c.y - t * 0.5
		draw_rect(Rect2(lx, ly, length + pad * 2.0, t), col)
		var rx: float = c.x + gap - pad
		draw_rect(Rect2(rx, ly, length + pad * 2.0, t), col)
		var ty: float = c.y - gap - length - pad
		var tx: float = c.x - t * 0.5
		draw_rect(Rect2(tx, ty, t, length + pad * 2.0), col)
		var by: float = c.y + gap - pad
		draw_rect(Rect2(tx, by, t, length + pad * 2.0), col)
	if show_dot:
		draw_rect(Rect2(c.x - t * 0.5, c.y - t * 0.5, t, t), col)
	if show_circle:
		draw_arc(c, gap + length, 0.0, TAU, 64, col, t, true)
