extends RefCounted
# Item icons painted in code: 64x64, two-tone shading, thin dark outline.
# get_icon: colored, used for items.
# get_rail_icon: black and white, inset, 90% opacity, used for the category rail.

const N: int = 64
static var cache: Dictionary = {}
const INK: Color = Color(0.04, 0.035, 0.03, 0.9)
const PAPER: Color = Color(0.86, 0.85, 0.8)
const STEEL: Color = Color(0.72, 0.74, 0.77)
const WOOD: Color = Color(0.3, 0.2, 0.13)
const RAIL_ALPHA: float = 0.9

static func get_icon(item_name: String, base: Color) -> ImageTexture:
	if cache.has(item_name):
		return cache[item_name]
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_paint(img, item_name, base.lightened(0.08))
	_outline(img)
	var tex := ImageTexture.create_from_image(img)
	cache[item_name] = tex
	return tex

# black and white, inset from the edges, 10% transparent
static func get_rail_icon(item_name: String) -> ImageTexture:
	var key: String = "rail:" + item_name
	if cache.has(key):
		return cache[key]
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_paint_rail(img, item_name)
	_outline(img)
	_fade(img, RAIL_ALPHA)
	var tex := ImageTexture.create_from_image(img)
	cache[key] = tex
	return tex

# light on the left, shadow on the right (t = 0 left, 1 right)
static func _tone(c: Color, t: float) -> Color:
	return c.lightened(0.16 * (1.0 - t)).darkened(0.3 * t)

# rectangle with side shading and a darker bottom edge
static func _body(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for i in range(maxi(x, 0), mini(x + w, N)):
		var c: Color = _tone(col, float(i - x) / float(maxi(w - 1, 1)))
		for j in range(maxi(y, 0), mini(y + h, N)):
			var k: Color = c
			if j == y + h - 1:
				k = c.darkened(0.25)
			img.set_pixel(i, j, k)

# flat rectangle (labels, straps, details)
static func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for i in range(maxi(x, 0), mini(x + w, N)):
		for j in range(maxi(y, 0), mini(y + h, N)):
			img.set_pixel(i, j, col)

# shaded disc
static func _ball(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for i in range(maxi(cx - r, 0), mini(cx + r + 1, N)):
		for j in range(maxi(cy - r, 0), mini(cy + r + 1, N)):
			var d := Vector2(i - cx, j - cy)
			if d.length() <= r + 0.3:
				var t: float = clampf((d.x / float(r) + 1.0) * 0.5, 0.0, 1.0)
				img.set_pixel(i, j, _tone(col, t))

static func _paint(img: Image, n: String, c: Color) -> void:
	var dark: Color = c.darkened(0.35)
	var light: Color = c.lightened(0.3)
	var red: Color = Color(0.7, 0.16, 0.14)
	match n:
		"WATER":
			_ball(img, 32, 40, 18, c)
			_body(img, 24, 16, 16, 16, dark)
			_body(img, 25, 8, 14, 9, Color(0.2, 0.2, 0.22))
			_rect(img, 20, 33, 24, 10, PAPER)
		"BOTTLE":
			_body(img, 24, 22, 16, 36, c)
			_ball(img, 32, 24, 8, c)
			_body(img, 28, 9, 8, 15, c)
			_body(img, 27, 4, 10, 6, STEEL)
			_rect(img, 24, 38, 16, 10, PAPER)
		"RATION":
			_body(img, 18, 16, 28, 36, c)
			_body(img, 18, 16, 28, 5, STEEL)
			_body(img, 18, 46, 28, 6, dark)
			_rect(img, 18, 28, 28, 10, Color(0.6, 0.22, 0.18))
		"BAG":
			_body(img, 15, 14, 34, 40, c)
			_body(img, 17, 9, 30, 10, dark)
			_body(img, 21, 36, 22, 12, dark)
			_body(img, 19, 50, 5, 8, dark)
			_body(img, 40, 50, 5, 8, dark)
			_rect(img, 29, 26, 6, 5, Color(0.75, 0.65, 0.35))
		"HERBS":
			_rect(img, 31, 32, 3, 24, Color(0.3, 0.45, 0.22))
			_ball(img, 23, 28, 9, c)
			_ball(img, 41, 22, 9, c)
			_ball(img, 29, 46, 8, light)
		"MAG":
			_body(img, 14, 10, 36, 46, c)
			_body(img, 14, 10, 36, 9, light)
			for y in [24, 31, 38, 45]:
				_rect(img, 20, y, 24, 2, PAPER)
		"KIT":
			_body(img, 12, 20, 40, 32, PAPER)
			_rect(img, 27, 24, 10, 24, red)
			_rect(img, 20, 31, 24, 8, red)
			_body(img, 26, 13, 12, 7, Color(0.5, 0.5, 0.53))
			_rect(img, 14, 46, 36, 3, Color(0.6, 0.6, 0.62))
		"KNIFE":
			_body(img, 28, 8, 8, 32, STEEL)
			_ball(img, 32, 9, 4, STEEL)
			_rect(img, 29, 10, 2, 24, Color(1, 1, 1, 0.45))
			_body(img, 20, 40, 24, 4, Color(0.3, 0.3, 0.32))
			_body(img, 28, 44, 8, 15, WOOD)
		"LIGHTER":
			_body(img, 20, 24, 24, 30, c)
			_body(img, 20, 20, 24, 6, STEEL)
			_ball(img, 32, 13, 5, Color(1.0, 0.6, 0.15))
			_rect(img, 28, 33, 8, 4, dark)
		_:
			_ball(img, 32, 32, 18, c)

# black and white versions, kept inside a margin of about 10 px
static func _paint_rail(img: Image, n: String) -> void:
	var dark: Color = Color(0.28, 0.28, 0.27)
	var mid: Color = Color(0.56, 0.56, 0.54)
	var light: Color = Color(0.86, 0.86, 0.84)
	var white: Color = Color(0.96, 0.96, 0.94)
	match n:
		"BAG":
			_body(img, 18, 14, 28, 36, mid)
			_body(img, 20, 10, 24, 7, dark)
			_body(img, 22, 32, 20, 12, dark)
			_rect(img, 12, 22, 3, 22, dark)
			_rect(img, 47, 22, 3, 22, dark)
			_rect(img, 26, 28, 12, 2, INK)
		"KIT":
			_body(img, 12, 20, 40, 30, mid)
			_body(img, 12, 20, 40, 5, light)
			_rect(img, 28, 26, 8, 18, white)
			_rect(img, 22, 31, 20, 8, white)
		"MAG":
			_body(img, 20, 13, 24, 38, mid)
			_body(img, 20, 13, 24, 8, dark)
			for y in [26, 32, 38, 44]:
				_rect(img, 24, y, 16, 2, dark)
		"BOTTLE":
			_body(img, 24, 22, 16, 32, mid)
			_ball(img, 32, 24, 8, mid)
			_body(img, 28, 11, 8, 14, mid)
			_body(img, 27, 7, 10, 6, dark)
			_rect(img, 24, 36, 16, 11, light)
		_:
			_ball(img, 32, 32, 16, mid)

# thin dark outline around every opaque pixel
static func _outline(img: Image) -> void:
	var src := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, img.get_data())
	for x in N:
		for y in N:
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < N and ny < N and src.get_pixel(nx, ny).a > 0.5:
					img.set_pixel(x, y, INK)
					break

# multiplies the alpha of every painted pixel by k
static func _fade(img: Image, k: float) -> void:
	for x in N:
		for y in N:
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				c.a *= k
				img.set_pixel(x, y, c)
