extends RefCounted
## MECH ARENA look: flat cel-shaded colours with ink outlines, a floodlit
## night arena. Builds the robots and poses them from the sim each frame.

const D = preload("res://scripts/mech/mech_data.gd")

const INK := Color(0.09, 0.08, 0.1)
const STEEL := Color(0.45, 0.47, 0.52)
const DARK := Color(0.24, 0.25, 0.29)
const BRASS := Color(0.82, 0.66, 0.36)
const CREAM := Color(0.93, 0.88, 0.76)
const HOT := Color(1.0, 0.55, 0.3)
const LENS := Color(0.95, 0.35, 0.32)
const HOMING := Color(1.0, 0.62, 0.25)
const PIERCE := Color(0.72, 0.5, 0.95)

const TOON := """
shader_type spatial;
render_mode unshaded;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float flash = 0.0;
void fragment() {
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(vec3(-0.45, 1.0, 0.55)), 0.0)).xyz);
	float d = dot(NORMAL, l);
	float band = d > 0.5 ? 1.0 : (d > 0.0 ? 0.74 : 0.52);
	ALBEDO = mix(albedo.rgb * band, vec3(1.0, 0.96, 0.88), flash);
}
"""
const OUTLINE := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform vec4 ink : source_color = vec4(0.09, 0.08, 0.1, 1.0);
uniform float width = 0.018;
void vertex() {
	VERTEX += normalize(VERTEX + vec3(0.0001)) * width;
}
void fragment() {
	ALBEDO = ink.rgb;
}
"""
const GLOW := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float alpha = 1.0;
void fragment() {
	ALBEDO = albedo.rgb;
	ALPHA = alpha;
}
"""

static var _toon: Shader
static var _outline: Shader
static var _glow: Shader
static var _outline_mat: ShaderMaterial
static var _glow_cache := {}


static func _shaders() -> void:
	if _toon:
		return
	_toon = Shader.new()
	_toon.code = TOON
	_outline = Shader.new()
	_outline.code = OUTLINE
	_glow = Shader.new()
	_glow.code = GLOW
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = _outline


static func toon(col: Color, outline := true) -> ShaderMaterial:
	_shaders()
	var m := ShaderMaterial.new()
	m.shader = _toon
	m.set_shader_parameter("albedo", col)
	if outline:
		m.next_pass = _outline_mat
	return m


static func glow(col: Color, alpha := 1.0) -> ShaderMaterial:
	_shaders()
	var key := [col, alpha]
	if _glow_cache.has(key):
		return _glow_cache[key]
	var m := ShaderMaterial.new()
	m.shader = _glow
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("alpha", alpha)
	if alpha < 1.0:
		m.render_priority = 1
	_glow_cache[key] = m
	return m


static func box(sx: float, sy: float, sz: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(sx, sy, sz)
	return m


static func cyl(top: float, bottom: float, h: float, seg := 12) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


static func ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	return m


## Adds a mesh. mats collects the materials that flash when this robot's hit.
static func add(parent: Node3D, mesh: Mesh, col: Color, at := Vector3.ZERO, rot := Vector3.ZERO, mats = null, outline := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	var m := toon(col, outline)
	mi.material_override = m
	if mats != null:
		mats.append(m)
	parent.add_child(mi)
	return mi


static func add_glow(parent: Node3D, mesh: Mesh, col: Color, at := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	mi.material_override = glow(col)
	parent.add_child(mi)
	return mi


# ── The arena ────────────────────────────────────────────────────────────────

static func arena() -> Node3D:
	var root := Node3D.new()
	var r := D.ARENA_R
	# the yard round it
	add(root, cyl(14.0, 14.0, 0.1, 32), Color(0.16, 0.17, 0.21), Vector3(0, -0.12, 0), Vector3.ZERO, null, false)
	# the floor and its painted rings
	add(root, cyl(r + 0.1, r + 0.1, 0.12, 48), Color(0.33, 0.38, 0.42), Vector3(0, -0.06, 0), Vector3.ZERO, null, false)
	for rr in [r - 0.25, 2.2]:
		var ring := TorusMesh.new()
		ring.inner_radius = rr - 0.05
		ring.outer_radius = rr + 0.05
		ring.rings = 48
		ring.ring_segments = 4
		var mi := add(root, ring, Color(0.86, 0.8, 0.66), Vector3(0, 0.0, 0), Vector3.ZERO, null, false)
		mi.scale = Vector3(1, 0.05, 1)
	add(root, cyl(0.35, 0.35, 0.02, 24), Color(0.86, 0.8, 0.66), Vector3(0, 0.0, 0), Vector3.ZERO, null, false)
	# start marks
	for x in [-2.6, 2.6]:
		add(root, box(0.6, 0.02, 0.08), Color(0.86, 0.8, 0.66), Vector3(x, 0.0, 0), Vector3.ZERO, null, false)
	# the low wall, in panels with posts
	var n := 28
	for i in n:
		var a := TAU * i / n
		var at := Vector3(cos(a), 0, sin(a)) * (r + 0.25)
		var col := Color(0.74, 0.42, 0.29) if i % 2 == 0 else Color(0.66, 0.36, 0.25)
		var panel := add(root, box(2.0 * PI * (r + 0.25) / n + 0.02, 0.4, 0.22), col, at + Vector3(0, 0.2, 0), Vector3(0, -a + PI * 0.5, 0))
		panel.name = "wall"
		if i % 4 == 0:
			add(root, box(0.3, 0.6, 0.3), CREAM, at * ((r + 0.3) / (r + 0.25)) + Vector3(0, 0.3, 0), Vector3(0, -a, 0))
	# floodlight towers
	for i in 4:
		var a := TAU * (i + 0.5) / 4
		var at := Vector3(cos(a), 0, sin(a)) * (r + 2.4)
		add(root, box(0.22, 4.0, 0.22), DARK, at + Vector3(0, 2.0, 0))
		var head := Node3D.new()
		head.position = at + Vector3(0, 4.1, 0)
		head.rotation.y = -a + PI * 0.5
		root.add_child(head)
		add(head, box(0.9, 0.4, 0.25), DARK)
		for k in 3:
			add_glow(head, box(0.22, 0.24, 0.05), Color(1.0, 0.92, 0.7), Vector3(-0.28 + 0.28 * k, 0, 0.14))
	return root


# ── Robots ───────────────────────────────────────────────────────────────────

const ARM_AT := {"arm_l": Vector3(-0.31, 0.74, -0.02), "arm_r": Vector3(0.31, 0.74, -0.02),
	"arm_l2": Vector3(-0.31, 0.56, 0.0), "arm_r2": Vector3(0.31, 0.56, 0.0)}
const SH_AT := {"sh_l": Vector3(-0.2, 0.9, 0.02), "sh_r": Vector3(0.2, 0.9, 0.02),
	"sh_l2": Vector3(-0.2, 0.92, 0.18), "sh_r2": Vector3(0.2, 0.92, 0.18)}


static func robot(build: Dictionary, league: String, ring_col := Color(0, 0, 0, 0)) -> Node3D:
	var root := Node3D.new()
	var mats := []
	var col: Color = build.color
	root.set_meta("mats", mats)
	var tilt := Node3D.new()
	tilt.name = "tilt"
	root.add_child(tilt)
	if ring_col.a > 0.0:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.5
		ring.outer_radius = 0.58
		ring.rings = 24
		ring.ring_segments = 4
		var mi := add_glow(root, ring, ring_col, Vector3(0, 0.01, 0))
		mi.scale = Vector3(1, 0.05, 1)
	# the spinner
	var sp := Node3D.new()
	sp.name = "spinner"
	tilt.add_child(sp)
	add(sp, cyl(0.4, 0.07, 0.26, 16), STEEL, Vector3(0, 0.15, 0), Vector3.ZERO, mats)
	add(sp, cyl(0.07, 0.07, 0.22, 8), DARK, Vector3(0, 0.38, 0), Vector3.ZERO, mats)
	_blades(sp, build.get("blade", "two"), col.lerp(BRASS, 0.6), mats)
	# the torso turns to face
	var torso := Node3D.new()
	torso.name = "torso"
	torso.position.y = 0.0
	tilt.add_child(torso)
	var fr: Dictionary = D.FRAMES[build.frame]
	var wide := 0.46 if build.frame != "no_arms" else 0.4
	add(torso, box(wide, 0.36, 0.34), col, Vector3(0, 0.66, 0), Vector3.ZERO, mats)
	add(torso, box(wide * 0.7, 0.1, 0.26), col.darkened(0.25), Vector3(0, 0.45, 0), Vector3.ZERO, mats)
	add_glow(torso, box(0.16, 0.08, 0.02), D.LEAGUES[league].glow, Vector3(0, 0.68, -0.175))
	# heads
	var heads: Array = fr.slots.filter(func(s): return D.slot_kind(s) == "head")
	for i in heads.size():
		var x := 0.0 if heads.size() == 1 else (-0.12 if i == 0 else 0.12)
		var h := Node3D.new()
		h.name = heads[i]
		h.position = Vector3(x, 0.84, 0.0)
		if heads.size() > 1:
			h.scale = Vector3.ONE * 0.8
		torso.add_child(h)
		_head(h, build.parts.get(heads[i], ""), col, mats)
	# arms
	for slot in ARM_AT:
		if not slot in fr.slots:
			continue
		var pv := Node3D.new()
		pv.name = slot
		pv.position = ARM_AT[slot]
		torso.add_child(pv)
		var side := -1.0 if slot.begins_with("arm_l") else 1.0
		add(pv, box(0.12, 0.12, 0.12), col.darkened(0.15), Vector3.ZERO, Vector3.ZERO, mats)
		add(pv, box(0.08, 0.08, 0.26), DARK, Vector3(0, -0.04, -0.14), Vector3.ZERO, mats)
		var hand := Node3D.new()
		hand.name = "hand"
		hand.position = Vector3(0, -0.04, -0.3)
		pv.add_child(hand)
		_held(hand, build.parts.get(slot, ""), side, mats)
	# shoulders
	for slot in SH_AT:
		if not slot in fr.slots:
			continue
		var s := Node3D.new()
		s.name = slot
		s.position = SH_AT[slot]
		torso.add_child(s)
		_shoulder(s, build.parts.get(slot, ""), mats)
	# back
	var backs: Array = fr.slots.filter(func(s): return D.slot_kind(s) == "back")
	for i in backs.size():
		var x := 0.0 if backs.size() == 1 else (-0.13 + 0.13 * i if backs.size() == 3 else 0.0)
		var b := Node3D.new()
		b.name = backs[i]
		b.position = Vector3(x, 0.66, 0.24)
		torso.add_child(b)
		_back(b, build.parts.get(backs[i], ""), mats, backs.size() == 3)
	return root


static func _blades(sp: Node3D, style: String, col: Color, mats: Array) -> void:
	match style:
		"ring":
			var t := TorusMesh.new()
			t.inner_radius = 0.38
			t.outer_radius = 0.5
			t.rings = 24
			t.ring_segments = 6
			var mi := add(sp, t, col, Vector3(0, 0.24, 0), Vector3.ZERO, mats)
			mi.scale = Vector3(1, 0.7, 1)
			for k in 4:
				add(sp, box(0.12, 0.06, 0.06), col.darkened(0.2), Vector3(cos(k * PI * 0.5), 0, sin(k * PI * 0.5)) * 0.48 + Vector3(0, 0.24, 0), Vector3(0, -k * PI * 0.5, 0), mats)
		"star":
			for k in 5:
				var a := TAU * k / 5
				add(sp, cyl(0.0, 0.08, 0.24, 3), col, Vector3(cos(a), 0, sin(a)) * 0.44 + Vector3(0, 0.24, 0), Vector3(0, -a, -PI * 0.5), mats)
		_:
			var n: int = {"two": 2, "three": 3, "four": 4}.get(style, 2)
			for k in n:
				var a := PI * k / n if n == 2 else TAU * k / n
				if n == 2:
					add(sp, box(1.0, 0.06, 0.13), col, Vector3(0, 0.24, 0), Vector3(0, a, 0), mats)
				else:
					add(sp, box(0.5, 0.06, 0.13), col, Vector3(cos(a), 0, -sin(a)) * 0.25 + Vector3(0, 0.24, 0), Vector3(0, a, 0), mats)


static func _head(h: Node3D, id: String, col: Color, mats: Array) -> void:
	match id:
		"sensor":
			add(h, box(0.2, 0.14, 0.18), col.lightened(0.1), Vector3(0, 0.07, 0), Vector3.ZERO, mats)
			add_glow(h, box(0.16, 0.035, 0.02), Color(1.0, 0.78, 0.35), Vector3(0, 0.08, -0.095))
		"radar":
			add(h, box(0.16, 0.12, 0.16), col.lightened(0.1), Vector3(0, 0.06, 0), Vector3.ZERO, mats)
			add(h, cyl(0.02, 0.02, 0.12, 6), DARK, Vector3(0, 0.17, 0), Vector3.ZERO, mats)
			var dish := add(h, cyl(0.14, 0.05, 0.04, 12), CREAM, Vector3(0, 0.24, 0), Vector3(-0.6, 0, 0), mats)
			dish.name = "dish"
		"laser_eye":
			add(h, ball(0.1), col.lightened(0.1), Vector3(0, 0.08, 0), Vector3.ZERO, mats)
			add_glow(h, cyl(0.045, 0.045, 0.04, 10), LENS, Vector3(0, 0.08, -0.09), Vector3(PI * 0.5, 0, 0)).name = "lens"
		"armour":
			add(h, box(0.26, 0.17, 0.24), DARK.lightened(0.15), Vector3(0, 0.085, 0), Vector3.ZERO, mats)
			add(h, box(0.2, 0.03, 0.02), INK, Vector3(0, 0.1, -0.125), Vector3.ZERO, mats)
		_:
			add(h, box(0.14, 0.11, 0.14), col.lightened(0.1), Vector3(0, 0.055, 0), Vector3.ZERO, mats)
			add_glow(h, box(0.04, 0.03, 0.02), CREAM, Vector3(0, 0.07, -0.075))


static func _drum(n: Node3D, id: String, at: Vector3, mats: Array) -> void:
	var c := HOMING if id == "homing_ammo" else PIERCE
	add(n, cyl(0.08, 0.08, 0.12, 10), DARK, at, Vector3(0, 0, PI * 0.5), mats)
	add(n, cyl(0.084, 0.084, 0.04, 10), c, at, Vector3(0, 0, PI * 0.5), mats)


static func _held(n: Node3D, id: String, side: float, mats: Array) -> void:
	var z90 := Vector3(PI * 0.5, 0, 0)
	match id:
		"rapid":
			add(n, box(0.12, 0.12, 0.2), DARK, Vector3.ZERO, Vector3.ZERO, mats)
			for k in 2:
				add(n, cyl(0.025, 0.025, 0.24, 6), STEEL, Vector3(-0.03 + 0.06 * k, 0, -0.2), z90, mats)
		"laser":
			add(n, box(0.09, 0.09, 0.4), CREAM, Vector3(0, 0, -0.1), Vector3.ZERO, mats)
			add_glow(n, box(0.06, 0.06, 0.03), LENS, Vector3(0, 0, -0.31))
		"rockets":
			add(n, box(0.18, 0.14, 0.22), DARK.lightened(0.1), Vector3.ZERO, Vector3.ZERO, mats)
			for k in 4:
				add(n, cyl(0.03, 0.03, 0.02, 6), INK, Vector3(-0.045 + 0.09 * (k % 2), -0.035 + 0.07 * (k / 2), -0.115), z90, mats, false)
		"axe":
			add(n, cyl(0.025, 0.025, 0.5, 6), BRASS.darkened(0.3), Vector3(0, 0, -0.15), z90, mats)
			add(n, box(0.04, 0.24, 0.16), STEEL.lightened(0.25), Vector3(0, 0.08, -0.36), Vector3.ZERO, mats)
		"fist":
			add(n, box(0.18, 0.18, 0.18), STEEL.lightened(0.1), Vector3(0, 0, -0.04), Vector3.ZERO, mats)
		"spear":
			add(n, cyl(0.02, 0.02, 0.9, 6), BRASS.darkened(0.3), Vector3(0, 0, -0.3), z90, mats)
			add(n, cyl(0.0, 0.055, 0.16, 6), STEEL.lightened(0.3), Vector3(0, 0, -0.82), Vector3(-PI * 0.5, 0, 0), mats)
		"shield":
			add(n, box(0.34, 0.38, 0.05), CREAM.darkened(0.15), Vector3(-side * 0.06, 0.04, -0.06), Vector3(0, side * 0.25, 0), mats)
			add(n, box(0.12, 0.12, 0.02), BRASS, Vector3(-side * 0.06, 0.04, -0.09), Vector3(0, side * 0.25, 0), mats)
		"homing_ammo", "piercing_ammo":
			_drum(n, id, Vector3.ZERO, mats)
		_:
			add(n, box(0.11, 0.11, 0.11), STEEL, Vector3.ZERO, Vector3.ZERO, mats)


static func _shoulder(n: Node3D, id: String, mats: Array) -> void:
	match id:
		"missiles":
			add(n, box(0.17, 0.13, 0.2), Color(0.42, 0.5, 0.36), Vector3(0, 0.06, 0), Vector3.ZERO, mats)
			for k in 4:
				add_glow(n, box(0.035, 0.035, 0.02), HOT, Vector3(-0.04 + 0.08 * (k % 2), 0.03 + 0.06 * (k / 2), -0.105))
		"homing_ammo", "piercing_ammo":
			_drum(n, id, Vector3(0, 0.06, 0), mats)
		_:
			add(n, box(0.12, 0.05, 0.12), DARK, Vector3(0, 0.02, 0), Vector3.ZERO, mats)


static func _back(n: Node3D, id: String, mats: Array, narrow: bool) -> void:
	var w := 0.11 if narrow else 0.22
	match id:
		"back_missile":
			var m := Node3D.new()
			m.name = "missile"
			n.add_child(m)
			add(m, cyl(0.06, 0.06, 0.34, 8), CREAM, Vector3(0, 0.22, 0.02), Vector3.ZERO, mats)
			add(m, cyl(0.0, 0.06, 0.12, 8), HOT.darkened(0.1), Vector3(0, 0.45, 0.02), Vector3.ZERO, mats)
		"power_bank":
			add(n, box(w, 0.3, 0.12), DARK.lightened(0.1), Vector3.ZERO, Vector3.ZERO, mats)
			for k in 3:
				add_glow(n, box(w * 0.7, 0.025, 0.02), Color(0.5, 0.9, 0.95), Vector3(0, -0.08 + 0.08 * k, 0.065))
		"booster":
			add(n, box(w, 0.2, 0.1), STEEL, Vector3.ZERO, Vector3.ZERO, mats)
			for k in (1 if narrow else 2):
				var x := 0.0 if narrow else -0.06 + 0.12 * k
				add(n, cyl(0.035, 0.05, 0.12, 8), DARK, Vector3(x, -0.15, 0.03), Vector3.ZERO, mats)
				var f := add_glow(n, cyl(0.04, 0.0, 0.2, 8), HOT, Vector3(x, -0.3, 0.03))
				f.name = "flame"
				f.visible = false
		"ammo_bank":
			add(n, box(w, 0.24, 0.14), Color(0.5, 0.46, 0.32), Vector3.ZERO, Vector3.ZERO, mats)
			add(n, box(w + 0.01, 0.04, 0.15), INK, Vector3(0, 0.05, 0), Vector3.ZERO, mats, false)
		"homing_ammo", "piercing_ammo":
			_drum(n, id, Vector3.ZERO, mats)
		_:
			pass


## Turns the sim's angle into a yaw for a node that faces -Z.
static func yaw(a: float) -> float:
	return -a - PI * 0.5


static func pose(node: Node3D, b, dt: float) -> void:
	node.position = Vector3(b.p.x, 0.0, b.p.y)
	var tilt: Node3D = node.get_node("tilt")
	var torso: Node3D = tilt.get_node("torso")
	tilt.get_node("spinner").rotation.y = b.spin_angle
	torso.rotation.y = lerp_angle(torso.rotation.y, yaw(b.face), 1.0 if dt == 0.0 else minf(1.0, dt * 20.0))
	for m in node.get_meta("mats"):
		m.set_shader_parameter("flash", 1.0 if b.flash > 0.0 else 0.0)
	# wobble as spin runs low, then over
	var low := 1.0 - clampf(b.spin / b.spin_max, 0.0, 1.0)
	if b.state == "toppled":
		tilt.rotation.x = move_toward(tilt.rotation.x, 0.9, dt * 2.0)
		tilt.position.y = move_toward(tilt.position.y, -0.12, dt * 0.3)
	elif b.state == "ok":
		tilt.rotation.x = sin(b.spin_angle * 0.25) * 0.1 * low * low
		tilt.rotation.z = cos(b.spin_angle * 0.25) * 0.1 * low * low
	# arms
	for slot in ARM_AT:
		if not torso.has_node(slot):
			continue
		var pv: Node3D = torso.get_node(slot)
		var id: String = b.build.parts.get(slot, "")
		var t: float = b.anim.get(slot, 9.0)
		var pd: Dictionary = D.PUNCH if id == "" else D.PARTS[id]
		var k: String = pd.kind
		pv.rotation = Vector3.ZERO
		pv.get_node("hand").position.z = -0.3
		if k == "melee":
			var w: float = pd.wind
			if t < w:   # raise
				pv.rotation.x = lerpf(0.0, 1.2, t / w)
				pv.rotation.y = 0.0
			elif t < w + 0.12:   # strike
				pv.rotation.x = lerpf(1.2, -0.5, (t - w) / 0.12)
				pv.get_node("hand").position.z = -0.42
			elif t < w + 0.45:
				pv.rotation.x = lerpf(-0.5, 0.0, (t - w - 0.12) / 0.33)
		elif k in ["gun", "rocket", "beam"]:
			pv.get_node("hand").position.z = -0.3 + 0.07 * maxf(0.0, 1.0 - t / 0.12)
		elif k == "shield" and t < 0.2:
			pv.rotation.x = -0.15
	# back missiles leave
	for slot in b.ammo:
		if D.slot_kind(slot) == "back" and torso.has_node(slot + "/missile"):
			torso.get_node(slot + "/missile").visible = b.ammo[slot] > 0
	for slot in b.anim:
		if D.slot_kind(slot) == "back" and torso.has_node(slot):
			for f in torso.get_node(slot).get_children():
				if f.name.begins_with("flame"):
					f.visible = b.anim[slot] < 0.45
	if b.state == "broken" and not node.has_meta("fell"):
		node.set_meta("fell", true)
		node.set_meta("fly", Vector3(randf_range(-1, 1), 3.2, randf_range(-1, 1)))
	if node.has_meta("fly"):
		var v: Vector3 = node.get_meta("fly")
		v.y -= 9.0 * dt
		torso.position += v * dt
		torso.rotation.z += dt * 5.0
		if torso.position.y < -0.35:
			torso.position.y = -0.35
			v = Vector3.ZERO
			node.remove_meta("fly")
		else:
			node.set_meta("fly", v)
