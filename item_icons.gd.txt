extends RefCounted
# Little pictures for the backpack, painted straight into an Image.

const N: int = 64
static var cache: Dictionary = {}

static func get_icon(item_name: String, base: Color) -> ImageTexture:
	if cache.has(item_name):
		return cache[item_name]
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_paint(img, item_name, base.lightened(0.2))
	_outline(img)
	var tex := ImageTexture.create_from_image(img)
	cache[item_name] = tex
	return tex

static func _paint(img: Image, n: String, c: Color) -> void:
	var dark: Color = c.darkened(0.35)
	var light: Color = c.lightened(0.3)
	var steel := Color(0.78, 0.8, 0.84)
	var red := Color(0.8, 0.12, 0.12)
	match n:
		"WATER":
			_disc(img, 32, 40, 18, c)
			_rect(img, 24, 16, 16, 14, dark)
			_rect(img, 26, 9, 12, 8, Color(0.18, 0.18, 0.2))
			_rect(img, 22, 34, 3, 9, light)
		"BOTTLE":
			_rect(img, 24, 22, 16, 36, c)
			_disc(img, 32, 24, 8, c)
			_rect(img, 28, 10, 8, 14, c)
			_rect(img, 27, 5, 10, 6, steel)
			_rect(img, 24, 38, 16, 10, Color(0.9, 0.9, 0.85))
			_rect(img, 26, 26, 3, 10, light)
		"RATION":
			_rect(img, 18, 16, 28, 36, c)
			_rect(img, 18, 16, 28, 5, steel)
			_rect(img, 18, 46, 28, 6, dark)
			_rect(img, 18, 28, 28, 10, Color(0.75, 0.25, 0.2))
			_rect(img, 22, 22, 3, 6, light)
		"BAG":
			_rect(img, 15, 14, 34, 40, c)
			_rect(img, 17, 9, 30, 10, dark)
			_rect(img, 21, 36, 22, 12, dark)
			_rect(img, 19, 50, 5, 8, dark)
			_rect(img, 40, 50, 5, 8, dark)
			_rect(img, 29, 26, 6, 5, Color(0.75, 0.65, 0.35))
			_rect(img, 18, 18, 3, 14, light)
		"HERBS":
			_rect(img, 31, 32, 3, 24, Color(0.3, 0.45, 0.22))
			_disc(img, 23, 28, 9, c)
			_disc(img, 41, 22, 9, c)
			_disc(img, 29, 46, 8, light)
		"MAG":
			_rect(img, 14, 10, 36, 46, c)
			_rect(img, 14, 10, 36, 9, light)
			for y in [24, 31, 38, 45]:
				_rect(img, 20, y, 24, 2, Color(0.85, 0.85, 0.8))
		"KIT":
			_rect(img, 12, 20, 40, 32, Color(0.93, 0.93, 0.92))
			_rect(img, 27, 24, 10, 24, red)
			_rect(img, 20, 31, 24, 8, red)
			_rect(img, 26, 13, 12, 7, Color(0.55, 0.55, 0.58))
			_rect(img, 14, 46, 36, 3, Color(0.7, 0.7, 0.72))
		"KNIFE":
			_rect(img, 28, 8, 8, 32, steel)
			_disc(img, 32, 9, 4, steel)
			_rect(img, 29, 10, 2, 24, Color(1, 1, 1, 0.5))
			_rect(img, 20, 40, 24, 4, Color(0.3, 0.3, 0.32))
			_rect(img, 28, 44, 8, 15, Color(0.25, 0.16, 0.1))
		"LIGHTER":
			_rect(img, 20, 24, 24, 30, c)
			_rect(img, 20, 20, 24, 6, steel)
			_disc(img, 32, 13, 5, Color(1.0, 0.6, 0.15))
			_rect(img, 28, 33, 8, 4, dark)
		_:
			_disc(img, 32, 32, 18, c)

static func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for i in range(maxi(x, 0), mini(x + w, N)):
		for j in range(maxi(y, 0), mini(y + h, N)):
			img.set_pixel(i, j, col)

static func _disc(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for i in range(maxi(cx - r, 0), mini(cx + r + 1, N)):
		for j in range(maxi(cy - r, 0), mini(cy + r + 1, N)):
			if Vector2(i - cx, j - cy).length() <= r + 0.3:
				img.set_pixel(i, j, col)

static func _outline(img: Image) -> void:
	var src := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, img.get_data())
	var ink := Color(0.05, 0.03, 0.03, 0.95)
	for x in N:
		for y in N:
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < N and ny < N and src.get_pixel(nx, ny).a > 0.5:
					img.set_pixel(x, y, ink)
					break
