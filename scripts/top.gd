extends Node3D
## One spinning top: its parts (ring, weight, tip), what they add up to, how
## it moves on the bowl by itself (the slope, its tip's grip and drive, its
## spin running down) and how it looks (spinning, wobbling as it slows,
## toppling, flying out, bursting apart).

const Data = preload("res://scripts/data.gd")

var parts := {}
var color := Color.WHITE
var p := Vector2.ZERO  # where it is on the bowl (x, z)
var v := Vector2.ZERO
var spin := 0.0
var max_spin := 100.0
var burst := Data.BURST
var state := "idle"  # idle, spinning, out, toppled, broken
var rush_time := 0.0  # rushing: hits harder for a moment
var mass := 1.0
var atk := 1.0
var def := 1.0
var bounce := 0.6
var grip := 1.0
var drive := 1.0
var drain := 1.0
var stamina := 1.0

var _body: Node3D  # turns with the spin
var _tilt: Node3D  # leans as it wobbles
var _angle := 0.0
var _wobble := 0.0
var _fly := Vector3.ZERO  # flying out / falling
var _y := 0.0
var _pieces: Array = []  # bursting: [node, velocity, spin]


func build(p_parts: Dictionary, p_color: Color) -> void:
	parts = p_parts.duplicate()
	color = p_color
	var ring: Dictionary = Data.RINGS[parts.ring]
	var weight: Dictionary = Data.WEIGHTS[parts.weight]
	var tip: Dictionary = Data.TIPS[parts.tip]
	mass = weight.mass
	stamina = weight.stamina
	atk = ring.atk
	def = ring.def
	bounce = ring.bounce
	grip = tip.grip
	drive = tip.drive
	drain = tip.drain
	for c in get_children():
		c.free()
	_tilt = Node3D.new()
	_tilt.scale = Vector3.ONE * Data.TOP_SCALE
	add_child(_tilt)
	_body = Node3D.new()
	_tilt.add_child(_body)
	_pieces.clear()
	# the tip, the weight disc, the ring, a cap
	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.16
	tip_mesh.bottom_radius = {"needle": 0.01, "ball": 0.07, "flat": 0.13, "rubber": 0.15}[parts.tip]
	tip_mesh.height = 0.24
	_add(tip_mesh, Vector3(0, 0.12, 0), Color(0.15, 0.15, 0.17) if parts.tip == "rubber" else Color(0.75, 0.75, 0.8))
	if parts.tip == "ball":
		var ball := SphereMesh.new()
		ball.radius = 0.08
		ball.height = 0.16
		_add(ball, Vector3(0, 0.06, 0), Color(0.75, 0.75, 0.8))
	var disc := CylinderMesh.new()
	disc.top_radius = weight.size
	disc.bottom_radius = weight.size
	disc.height = weight.thick
	_add(disc, Vector3(0, 0.24 + weight.thick * 0.5, 0), Color(0.55, 0.56, 0.6))
	var ring_y: float = 0.26 + weight.thick + 0.07
	match ring.shape:
		"spiky":
			var core := CylinderMesh.new()
			core.top_radius = 0.42
			core.bottom_radius = 0.46
			core.height = 0.14
			_add(core, Vector3(0, ring_y, 0), color)
			for k in int(ring.spikes):
				var spike := BoxMesh.new()
				spike.size = Vector3(0.2, 0.12, 0.12 if ring.spikes > 6 else 0.16)
				var a := TAU * k / float(ring.spikes)
				var node := _add(spike, Vector3(cos(a) * 0.5, ring_y, sin(a) * 0.5), color.darkened(0.35) if k % 2 == 0 else color.lightened(0.25))
				node.rotation.y = -a
		"smooth":
			var shell := SphereMesh.new()
			shell.radius = 0.55
			shell.height = 0.3
			_add(shell, Vector3(0, ring_y, 0), color)
			for k in 3:
				var bump := BoxMesh.new()
				bump.size = Vector3(0.12, 0.08, 0.12)
				var a2 := TAU * k / 3.0
				_add(bump, Vector3(cos(a2) * 0.42, ring_y + 0.08, sin(a2) * 0.42), color.darkened(0.4))
		"dome":
			var dome := SphereMesh.new()
			dome.radius = 0.52
			dome.height = 0.62
			_add(dome, Vector3(0, ring_y + 0.02, 0), color)
			for k in 4:
				var stripe := BoxMesh.new()
				stripe.size = Vector3(0.08, 0.1, 0.3)
				var a3 := TAU * k / 4.0
				var sn := _add(stripe, Vector3(cos(a3) * 0.38, ring_y + 0.18, sin(a3) * 0.38), color.darkened(0.4))
				sn.rotation.y = -a3
	var cap := CylinderMesh.new()
	cap.top_radius = 0.17
	cap.bottom_radius = 0.19
	cap.height = 0.06
	_add(cap, Vector3(0, ring_y + 0.12, 0), Color(0.95, 0.93, 0.88))
	var dot := BoxMesh.new()
	dot.size = Vector3(0.1, 0.03, 0.04)
	_add(dot, Vector3(0.06, ring_y + 0.16, 0), color.darkened(0.3))
	state = "idle"
	spin = 0.0
	burst = Data.BURST
	_fly = Vector3.ZERO
	visible = true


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


## How its parts add up, 0-1 each, for the garage's bars.
static func stats_of(p_parts: Dictionary) -> Dictionary:
	var ring: Dictionary = Data.RINGS[p_parts.ring]
	var weight: Dictionary = Data.WEIGHTS[p_parts.weight]
	var tip: Dictionary = Data.TIPS[p_parts.tip]
	return {
		"ATTACK": clampf(ring.atk * (0.6 + tip.drive * 0.15) / 1.8, 0.05, 1.0),
		"DEFENCE": clampf(ring.def * weight.mass / 2.4, 0.05, 1.0),
		"STAMINA": clampf(weight.stamina / tip.drain / 2.0, 0.05, 1.0),
		"SPEED": clampf((0.4 + tip.drive) / 4.4, 0.05, 1.0),
	}


func spinning() -> bool:
	return state == "spinning"


## Its own motion for dt: the bowl's slope, its tip's drive and grip, the air,
## spin running down (faster the faster it goes), a wobble when it's slow.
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
	v *= exp(-(grip * 0.8 + Data.AIR) * dt)
	p += v * dt
	spin -= (Data.SPIN_DRAIN * drain / stamina + v.length() * Data.SPEED_DRAIN) * dt
	rush_time = maxf(0.0, rush_time - dt)
	if spin <= 0.0:
		spin = 0.0
		state = "toppled"


## How it looks this frame.
func show_frame(dt: float) -> void:
	match state:
		"out":
			_fly.y -= Data.GRAVITY * dt
			position += _fly * dt
			_tilt.rotation.x += dt * 4.0
			_body.rotation.y += dt * 8.0
			return
		"broken":
			for pc in _pieces:
				pc[1].y -= Data.GRAVITY * dt
				pc[0].position += pc[1] * dt
				pc[0].rotation.x += pc[2] * dt
				if pc[0].position.y < -2.0:
					pc[0].visible = false
			return
	var sf := spin / max_spin
	position = Vector3(p.x, Data.bowl_height(p.length()), p.y)
	# spinning: turned fast (capped, so it doesn't strobe backwards), leaning more as it slows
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


## Burst apart: its pieces fly off.
func burst_apart() -> void:
	state = "broken"
	position = Vector3(p.x, Data.bowl_height(p.length()), p.y)
	for c in _body.get_children():
		var gp: Vector3 = c.global_position
		_body.remove_child(c)
		add_child(c)
		c.global_position = gp
		var out := Vector3(c.position.x, 0, c.position.z)
		if out.length() < 0.05:
			out = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		_pieces.append([c, out.normalized() * randf_range(2.0, 4.0) + Vector3(0, randf_range(3.0, 5.0), 0), randf_range(-12, 12)])
