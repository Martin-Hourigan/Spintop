extends Node3D
## One spinning top: how it's built (its look: mass, spin, size, colour; its
## gear), how it moves on the bowl by itself (the slope, its drive, grip, spin
## running down), and how it looks (spinning, wobbling as it slows, toppling,
## flying out) - its gear on it.

const Data = preload("res://scripts/data.gd")

var team := 0  # 0 yours, 1 theirs
var nick := ""
var gear := {}  # id -> level
var p := Vector2.ZERO  # where it is on the bowl (x, z)
var v := Vector2.ZERO
var spin := 0.0
var max_spin := 100.0
var state := "idle"  # idle, spinning, out, toppled
var mass := 1.0
var drain := 4.0
var drive := 1.0
var size := 1.0
var color := Color.WHITE
var atk := 1.0  # blades: hits harder
var reach := 0.0  # blades: reaches further
var guard := 0.0  # guard: this much less spin lost to hits
var charge := {}  # aimed gear and DASH -> seconds till ready (0: ready)
var mine_wait := 1.5
var dash_lv := 1  # yours: DASH's level
var aim_wait := 0.0  # theirs: a moment between seeing a shot ready and taking it
var warn := {}  # theirs, a laser about to fire: {at: where it's aimed, time}

var _tilt: Node3D  # leans as it wobbles
var _body: Node3D  # turns with the spin
var _angle := 0.0
var _wobble := 0.0
var _fly := Vector3.ZERO


func radius() -> float:
	return Data.TOP_R * size + reach


func lv(id: String) -> int:
	return int(gear.get(id, 0))


func spinning() -> bool:
	return state == "spinning"


## Built from a look and gear.
func setup(look: Dictionary, p_gear: Dictionary, p_team: int, p_nick := "") -> void:
	team = p_team
	nick = p_nick
	mass = look.mass
	drain = look.drain
	drive = look.drive
	max_spin = look.spin
	size = look.scale
	color = look.color
	gear = p_gear.duplicate()
	atk = Data.gear_val("blades", "atk", lv("blades")) if lv("blades") > 0 else 1.0
	reach = Data.gear_val("blades", "reach", lv("blades")) if lv("blades") > 0 else 0.0
	guard = Data.gear_val("guard", "cut", lv("guard")) if lv("guard") > 0 else 0.0
	charge = {}
	for id in Data.AIMED:
		if lv(id) > 0:
			charge[id] = charge_time(id) * randf_range(0.4, 0.8)
	charge["dash"] = 0.0
	mine_wait = randf_range(1.0, 2.0)
	warn = {}
	aim_wait = randf_range(0.2, 0.8)
	_build(int(look.get("spikes", 6)))
	state = "idle"
	spin = 0.0
	v = Vector2.ZERO
	_fly = Vector3.ZERO
	visible = true


func _build(spikes: int) -> void:
	for c in get_children():
		c.free()
	_tilt = Node3D.new()
	_tilt.scale = Vector3.ONE * Data.TOP_SCALE * size
	add_child(_tilt)
	_body = Node3D.new()
	_tilt.add_child(_body)
	var steel := Color(0.75, 0.75, 0.8)
	var tip := CylinderMesh.new()
	tip.top_radius = 0.16
	tip.bottom_radius = 0.05
	tip.height = 0.24
	_add(tip, Vector3(0, 0.12, 0), steel)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.42
	disc.height = 0.1
	_add(disc, Vector3(0, 0.29, 0), Color(0.55, 0.56, 0.6))
	var ring_y := 0.43
	var core := CylinderMesh.new()
	core.top_radius = 0.42
	core.bottom_radius = 0.46
	core.height = 0.14
	_add(core, Vector3(0, ring_y, 0), color)
	for k in spikes:
		var spike := BoxMesh.new()
		spike.size = Vector3(0.2, 0.12, 0.15)
		var a := TAU * k / float(spikes)
		var node := _add(spike, Vector3(cos(a) * 0.5, ring_y, sin(a) * 0.5), color.darkened(0.35) if k % 2 == 0 else color.lightened(0.25))
		node.rotation.y = -a
	var cap := CylinderMesh.new()
	cap.top_radius = 0.17
	cap.bottom_radius = 0.19
	cap.height = 0.06
	_add(cap, Vector3(0, ring_y + 0.1, 0), Color(0.95, 0.93, 0.88))
	var dot := BoxMesh.new()
	dot.size = Vector3(0.1, 0.03, 0.04)
	_add(dot, Vector3(0.06, ring_y + 0.14, 0), color.darkened(0.3))
	# its gear, on top
	var unit := Data.TOP_SCALE * size  # world units to model units
	var dark := Color(0.2, 0.2, 0.24)
	if lv("blades") > 0:
		for k in 3:
			var blade := BoxMesh.new()
			var long := 0.3 + reach / unit
			blade.size = Vector3(long, 0.05, 0.1)
			var a2 := TAU * k / 3.0 + 0.5
			var bn := _add(blade, Vector3(cos(a2), 0, sin(a2)) * (0.42 + long * 0.5) + Vector3(0, ring_y + 0.04, 0), Color(0.88, 0.9, 0.95))
			bn.rotation.y = -a2
	if lv("guard") > 0:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.5
		ring.outer_radius = 0.6
		_add(ring, Vector3(0, ring_y - 0.08, 0), Color(0.6, 0.62, 0.68))
	if lv("missiles") > 0:
		for side in [-1, 1]:
			var pod := BoxMesh.new()
			pod.size = Vector3(0.12, 0.1, 0.24)
			_add(pod, Vector3(side * 0.27, ring_y + 0.13, 0), dark)
			var nose := BoxMesh.new()
			nose.size = Vector3(0.08, 0.07, 0.06)
			_add(nose, Vector3(side * 0.27, ring_y + 0.13, 0.14), Color(1.0, 0.55, 0.2))
	if lv("laser") > 0:
		var eye := SphereMesh.new()
		eye.radius = 0.09
		eye.height = 0.18
		_add(eye, Vector3(0, ring_y + 0.2, 0), Color(1.0, 0.2, 0.2))
	if lv("rifle") > 0:
		var barrel := BoxMesh.new()
		barrel.size = Vector3(0.06, 0.06, 0.34)
		_add(barrel, Vector3(0.0, ring_y + 0.12, 0.2), dark)
		var stock := BoxMesh.new()
		stock.size = Vector3(0.12, 0.08, 0.12)
		_add(stock, Vector3(0.0, ring_y + 0.12, 0.02), Color(0.45, 0.32, 0.2))
	if lv("magnet") > 0:
		for side in [-1, 1]:
			var arm := BoxMesh.new()
			arm.size = Vector3(0.07, 0.18, 0.07)
			_add(arm, Vector3(side * 0.12, ring_y + 0.22, 0.2), Color(0.85, 0.2, 0.2) if side < 0 else Color(0.85, 0.85, 0.9))
		var bar := BoxMesh.new()
		bar.size = Vector3(0.31, 0.06, 0.07)
		_add(bar, Vector3(0, ring_y + 0.13, 0.2), dark)
	if lv("mines") > 0:
		var hopper := BoxMesh.new()
		hopper.size = Vector3(0.2, 0.14, 0.2)
		_add(hopper, Vector3(0, ring_y + 0.14, -0.26), dark)
		var light := BoxMesh.new()
		light.size = Vector3(0.06, 0.04, 0.06)
		_add(light, Vector3(0, ring_y + 0.23, -0.26), Color(1.0, 0.2, 0.2))


func _add(mesh: Mesh, at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.55
	m.metallic = 0.2 if col.s < 0.2 else 0.0
	mi.material_override = m
	mi.position = at
	_body.add_child(mi)
	return mi


## Its own motion for dt: the bowl's slope, its drive, grip and air, spin
## running down (faster the faster it goes), a wobble when it's slow.
func step(dt: float) -> void:
	if state != "spinning":
		return
	var sf := spin / max_spin
	var acc := -p * (2.0 * Data.BOWL_K * Data.GRAVITY)
	if v.length() > 0.05:
		acc += v.normalized() * drive * sf
	elif p.length() > 0.01:
		acc += Vector2(-p.y, p.x).normalized() * drive * sf * 0.5
	if sf < 0.3:  # slow: it wobbles about
		acc += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (0.3 - sf) * 14.0
	v += acc * dt
	v *= exp(-(Data.GRIP * 0.8 + Data.AIR) * dt)
	p += v * dt
	spin -= (drain + v.length() * Data.SPEED_DRAIN) * dt
	if spin <= 0.0:
		spin = 0.0
		state = "toppled"


## How long its aimed gear (or DASH) takes to charge.
func charge_time(id: String) -> float:
	if id == "dash":
		return Data.DASH.charge[dash_lv - 1]
	return Data.gear_val(id, "charge", lv(id)) * (Data.FOE_CHARGE if team == 1 else 1.0)


## Its aimed gear and DASH charging (theirs too).
func recharge(dt: float) -> void:
	for id in charge:
		charge[id] = maxf(0.0, charge[id] - dt)


func ready(id: String) -> bool:
	return charge.has(id) and charge[id] <= 0.0 and spinning()


## How it looks this frame.
func show_frame(dt: float) -> void:
	if state == "out":
		_fly.y -= Data.GRAVITY * dt
		position += _fly * dt
		_tilt.rotation.x += dt * 4.0
		_body.rotation.y += dt * 8.0
		return
	var sf := spin / max_spin
	position = Vector3(p.x, Data.bowl_height(p.length()), p.y)
	_angle += minf(spin * 0.45, 22.0) * dt
	_body.rotation.y = _angle
	_wobble += dt * (4.0 + sf * 6.0)
	var lean := 0.04 + pow(1.0 - sf, 2.0) * 0.45
	if state == "toppled":
		lean = minf(_tilt.rotation.length() + dt * 2.0, 1.25)
		_tilt.rotation = Vector3(lean, 0, 0)
		return
	if state == "idle":
		lean = 0.0
	_tilt.rotation = Vector3(sin(_wobble) * lean, 0, cos(_wobble) * lean)


## Knocked out over the rim: flies off outward and falls.
func fly_out() -> void:
	state = "out"
	var out := Vector3(v.x, 0, v.y)
	_fly = out.normalized() * maxf(4.0, out.length()) + Vector3(0, 4.0, 0)
