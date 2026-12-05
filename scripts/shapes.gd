extends RefCounted
## Meshes built in code for the tops: the bladed ring (one solid piece: a
## raised hub, blades sloping down to their edges, walls, a flat underside),
## tapered blades, and a helper for flat-shaded triangles. Model units: a top
## at scale 1 is about 1.3 wide.

const STYLES := ["hook", "fang", "round"]


## How far out a blade's edge is, t from 0 to 1 across one blade.
static func blade_r(style: String, t: float) -> float:
	match style:
		"fang":  # pointed, concave sides
			return 0.40 + 0.25 * pow(1.0 - absf(2.0 * t - 1.0), 1.8)
		"round":  # round lobes
			return 0.42 + 0.15 * pow(sin(PI * t), 0.7)
	# hook: swept back, a sharp drop at its front edge
	if t < 0.8:
		return 0.40 + 0.24 * pow(t / 0.8, 1.6)
	return 0.64 - 0.24 * (t - 0.8) / 0.2


## The bladed ring: `blades` blades in `style`, each its colour from `cols`
## (in turn), the hub `hub`. Centred on 0: hub top at +0.08, blade edges at
## +0.01, underside at -0.07.
static func ring(style: String, blades: int, cols: Array, hub: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var per := 16
	var n := blades * per
	var hub_r := 0.33
	var y_hub := 0.08
	var y_edge := 0.01
	var y_bot := -0.07
	var pts := []
	var col := []
	for i in n:
		var a := TAU * i / n
		pts.append(Vector2(cos(a), sin(a)) * blade_r(style, float(i % per) / per))
		col.append(cols[(i / per) % cols.size()])
	for i in n:
		var j := (i + 1) % n
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[j]
		var h0 := p0.normalized() * hub_r
		var h1 := p1.normalized() * hub_r
		var c: Color = col[i]
		# hub top (a slight dome in the middle)
		tri(st, Vector3(0, y_hub + 0.015, 0), _v(h0, y_hub), _v(h1, y_hub), hub, Vector3.UP)
		# the blade's top, sloping down to its edge
		tri(st, _v(h0, y_hub), _v(p0, y_edge), _v(p1, y_edge), c, Vector3.UP)
		tri(st, _v(h0, y_hub), _v(p1, y_edge), _v(h1, y_hub), c, Vector3.UP)
		# its wall, facing out
		var out := Vector3(p0.x + p1.x, 0, p0.y + p1.y).normalized()
		var wall := c.darkened(0.25)
		tri(st, _v(p0, y_edge), _v(p0, y_bot), _v(p1, y_bot), wall, out)
		tri(st, _v(p0, y_edge), _v(p1, y_bot), _v(p1, y_edge), wall, out)
		# underneath
		tri(st, Vector3(0, y_bot, 0), _v(p0, y_bot), _v(p1, y_bot), c.darkened(0.5), Vector3.DOWN)
	return st.commit()


## A flat blade lying along +x: long `length`, `width` at its root, pointed,
## `thick` thick with a ridge down the middle.
static func blade(length: float, width: float, thick: float, c: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := [Vector2(0, -width * 0.5), Vector2(length * 0.6, -width * 0.42), Vector2(length, 0.0),
		Vector2(length * 0.65, width * 0.3), Vector2(0, width * 0.5)]
	var ridge_y := thick
	var spine := [Vector3(0, ridge_y, 0), Vector3(length * 0.92, ridge_y * 0.4, 0)]
	for k in outline.size():
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[(k + 1) % outline.size()]
		var mid := (a + b) * 0.5
		var top: Vector3 = spine[0].lerp(spine[1], clampf(mid.x / length, 0.0, 1.0))
		tri(st, top, Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), c, Vector3.UP)
		tri(st, Vector3(top.x, -ridge_y * 0.5, top.z), Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), c.darkened(0.3), Vector3.DOWN)
	return st.commit()


## A flat-shaded triangle, its corners put in the order that faces `facing`.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, facing: Vector3) -> void:
	var nrm := (c - a).cross(b - a)  # the side this order faces
	if nrm.dot(facing) < 0.0:
		var tmp := b
		b = c
		c = tmp
		nrm = -nrm
	nrm = nrm.normalized() if nrm.length() > 0.0 else facing
	for v in [a, b, c]:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(v)


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)
