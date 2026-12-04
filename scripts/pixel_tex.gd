class_name PixelTex
## Procedural pixel-art textures for a crisp full-resolution 3D scene, all
## nearest-filtered: felt, wood, a dithered table gradient,
## leather, and a 3x5 pixel font for the numbers on dice faces.

const TEXELS_PER_UNIT := 18.0  # = the table's pixels per unit: a texel is one pixel of the 2D art

const GLYPHS := {
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "011", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "001", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
}


## Material for a pixel texture. World triplanar for static scenery, object
## triplanar for things that move (the cup), plain UVs otherwise (dice).
## Texels stay hard-edged up close; mipmaps stop far-off texture shimmering.
static func material(tex: Texture2D, mapping := "uv") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	if mapping != "uv":
		m.uv1_triplanar = true
		m.uv1_world_triplanar = mapping == "world"
		m.uv1_scale = Vector3.ONE * TEXELS_PER_UNIT / tex.get_width()
	return m


static func _speckle(img: Image, base: Color, rng: RandomNumberGenerator, dark := 0.12, light := 0.06) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var r := rng.randf()
			var c := base
			if r < dark:
				c = base.darkened(0.12)
			elif r < dark + light:
				c = base.lightened(0.08)
			img.set_pixel(x, y, c)


static func felt() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	_speckle(img, Color(0.13, 0.31, 0.33), rng, 0.18, 0.08)
	return texture(img)


## Horizontal planks 8 texels tall with a dark seam, staggered plank ends and
## short grain streaks.
static func wood(base: Color, seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for plank in 8:
		var tone := base.darkened(rng.randf_range(-0.06, 0.08))
		var end_x := rng.randi_range(0, 63)
		for y in range(plank * 8, plank * 8 + 8):
			for x in 64:
				var c := tone
				if y == plank * 8 or x == end_x:
					c = base.darkened(0.45)
				elif rng.randf() < 0.05:
					c = tone.darkened(0.1)
				img.set_pixel(x, y, c)
		for i in 5:
			var gy := plank * 8 + rng.randi_range(2, 6)
			var gx := rng.randi_range(0, 63)
			for k in rng.randi_range(4, 12):
				img.set_pixel((gx + k) % 64, gy, tone.darkened(0.2))
	return texture(img)


## Solid wood, no planks: each row's tone drifts slowly, with long darker
## grain streaks running along it.
static func wood_grain(base: Color, seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var drift := 0.0
	for y in 64:
		drift = clampf(drift + rng.randf_range(-0.03, 0.03), -0.06, 0.06)
		var tone := base.darkened(drift)
		for x in 64:
			img.set_pixel(x, y, tone.darkened(0.06) if rng.randf() < 0.04 else tone)
	for i in 14:
		var gy := rng.randi_range(0, 63)
		var gx := rng.randi_range(0, 63)
		for k in rng.randi_range(14, 40):
			img.set_pixel((gx + k) % 64, gy, base.darkened(0.16))
	return texture(img)


## 4x4 ordered-dither thresholds.
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


## A radial gradient from `inner` (centre) to `outer` (edge and beyond) in
## `shades` flat colours, blended with 4x4 ordered dithering. Flat `inner` out
## to `start` (fraction of the radius), the fade happens beyond it.
static func dither_gradient(inner: Color, outer: Color, size: int, shades: int, start := 0.0) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var mid := size * 0.5
	for y in size:
		for x in size:
			var t := clampf((Vector2(x + 0.5 - mid, y + 0.5 - mid).length() / mid - start) / (1.0 - start), 0.0, 1.0)
			var v: float = t * (shades - 1) + (BAYER[(y % 4) * 4 + x % 4] + 0.5) / 16.0 - 0.5
			var level := clampi(roundi(v), 0, shades - 1)
			img.set_pixel(x, y, inner.lerp(outer, level / float(shades - 1)))
	return texture(img)


## Dark leather with two stitched bands, for the dice cup.
static func leather(base: Color) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	_speckle(img, base, rng, 0.2, 0.05)
	for band in [3, 28]:
		for x in 32:
			img.set_pixel(x, band - 1, base.darkened(0.35))
			img.set_pixel(x, band + 1, base.darkened(0.35))
			if x % 4 < 2:
				img.set_pixel(x, band, Color(0.86, 0.7, 0.42))
	return texture(img)


## Rows of "0"/"1" for text in the 3x5 font, one blank column between digits,
## plus an underline (for 6 and 9) when asked.
static func text_rows(text: String, underline := false) -> Array[String]:
	var rows: Array[String] = ["", "", "", "", ""]
	for i in text.length():
		var g: Array = GLYPHS[text[i]]
		for r in 5:
			rows[r] += ("0" if i > 0 else "") + g[r]
	if underline:
		rows.append("0".repeat(rows[0].length()))
		rows.append("1".repeat(rows[0].length()))
	return rows


## Draws text centred on `center`, each font pixel s texels big, with the top
## of the text facing `up` (screen coords, y down). Sampled per texel, so a
## turned number is still drawn on the texel grid.
static func draw_text(img: Image, text: String, center: Vector2, s: int, up: Vector2, ink: Color, underline := false) -> void:
	var rows := text_rows(text, underline)
	var h := rows.size()
	var w := rows[0].length()
	var u := up.normalized()
	var r := Vector2(-u.y, u.x)
	var reach := int(ceil(maxf(w, h) * s * 0.75)) + 1
	var cx := int(floor(center.x))
	var cy := int(floor(center.y))
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var px := cx + dx
			var py := cy + dy
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
				continue
			var q := Vector2(px + 0.5, py + 0.5) - center
			var gx := q.dot(r) / s + w * 0.5
			var gy := -q.dot(u) / s + h * 0.5
			if gx >= 0.0 and gy >= 0.0 and gx < w and gy < h and rows[int(gy)][int(gx)] == "1":
				img.set_pixel(px, py, ink)


static func texture(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
