extends Node3D
## One spinning top: how it's built (its look: mass, spin, size, colour; its
## gear), how it moves on the bowl by itself (the slope, its drive, grip, spin
## running down), and how it looks (spinning, wobbling as it slows) - its gear
## on it. Once it's stopped or knocked out it's a real physics body: it falls
## over onto the bowl, slides, flies over the rim, bounces on the table. While
## it spins, an invisible block moves with it, shoving the fallen ones aside.

const Data = preload("res://scripts/data.gd")
const Shapes = preload("res://scripts/shapes.gd")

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
var guard := 0.0  # guard (and a round shape): this much less spin lost to hits
var ring_reach := 1.0  # its blades' length: how far out it reaches (x its size)
var steady := 1.0  # how much it's thrown by hits (weight at the centre: less)
var charge := {}  # aimed gear and DASH -> seconds till ready (0: ready)
var mine_wait := 1.5
var dash_lv := 1  # yours: DASH's level
var charge_scale := 1.0  # its aimed gear's charge times, x this
var aim_wait := 0.0  # theirs: a moment between seeing a shot ready and taking it
var warn := {}  # theirs, a laser about to fire: {at: where it's aimed, time}

var _tilt: Node3D  # leans as it wobbles
var _body: Node3D  # turns with the spin
var _hub: Node3D  # the middle on top: doesn't spin (its decal, its weapons); turns to face what it fires at
var _into: Node3D  # where _add puts things (the body or the hub)
var hub_yaw := 0.0
var face_yaw := 0.0  # where the hub's turning to
var _angle := 0.0
var _blur: MeshInstance3D  # a see-through ring over the spikes, stronger the faster it turns
const ROBOT_SCALE := 1.35  # a robot, x its built size
const TURN := 0.9  # how fast it's drawn turning for its spin (radians a second each)
const TURN_MOST := 44.0
var _wobble := 0.0
var hover := 0.0  # held up over the bowl (before the launch, dropping in)
var drop_v := 0.0
var drop_wait := 0.0
var ground = null  # what it spins on (height / slope / normal at a point); none: the bowl
var slope_pull := 1.0  # how hard slopes pull it (x gravity)
var grip := Data.GRIP  # its tip's grip on the bowl (slows it)
var spin_loss := Data.SPIN_LOSS  # spin lost over time, x its drain (0: only hits take spin)
var centre_pull := 0.0  # a pull to the middle of the bowl (THE PIT: so tops always meet)
var tip_kind := "ball"
var spin_dir := 1.0  # 1: counterclockwise (seen from above), -1: clockwise
var _edge_style = 1.0  # its blades' outline (for where they hit): shape, how many, how long
var _edge_blades := 4
var _edge_length := 0.5
var _edge_thick := 0.5
const EDGE_N := 128  # its outline, looked up: how far out, how steeply it changes, at so many angles round
var _edge_r := PackedFloat32Array()
var _edge_dr := PackedFloat32Array()
var edge_max := 0.7  # its outline's furthest reach
var base_mass := 1.0  # its weight without what it's carrying
var ammo := {}  # weapon (a robot: its slot) -> shots left (empty: no limit)
var ammo_w := {}  # a robot's slot -> what each of its shots weighs
var robot := {}  # POWERED: a robot on the hub - slot -> [part, level]
var swing := {}  # a robot's slot -> 1 just used, down to 0 (its arm's swing / kick)
var _arms := {}  # a robot's arm slot -> its shoulder joint
var _arm_base := {}  # ...where that sits
var _back_rounds := {}  # a back slot -> the missile standing in it (gone once fired)
var frame := ""  # ROBOT PIT: its frame (none: THE PIT's robot)
var glow := Color(0.4, 0.75, 1.0)  # ROBOT PIT: its reactor's colour (its league's)
static var ps1 := false  # ROBOT PIT's look: low-poly, gritty pixel textures, lit per vertex
static var _grit: ImageTexture
var live := false  # TRUE SIM: a real 3D body the whole fight (its blades, hub, disc, tip), spun for real
var _shadow: MeshInstance3D  # straight under it while it's up in the air
var _casting := true  # the sun's shadow on (off while it's up: the one under it shows where it lands)
var _rb: RigidBody3D  # stopped / knocked out: the body physics moves
var _push: AnimatableBody3D  # spinning: shoves the fallen tops
const WORLD_LAYER := 1
const FALLEN_LAYER := 2
const PUSH_LAYER := 4


func radius() -> float:
	return Data.TOP_R * size * ring_reach + reach


func lv(id: String) -> int:
	return int(gear.get(id, 0))


func spinning() -> bool:
	return state == "spinning"


## A robot's slots that do something: what's in them, and arms with nothing
## in them (they punch).
func robot_slots() -> Array:
	if robot.is_empty():
		return []
	var out := []
	for slot in (Data.FRAMES[frame].slots if frame != "" else Data.ROBOT_SLOTS.keys()):
		if robot.has(slot) or Data.slot_kind(slot) == "arm":
			out.append(slot)
	return out


## Whether it carries a part (anywhere); the best level of it; that part's
## value, added up over every slot it's in.
func has_part(id: String) -> bool:
	for slot in robot:
		if robot[slot][0] == id:
			return true
	return false


func best_part_val(id: String, key: String) -> float:
	var best := 0.0
	for slot in robot:
		if robot[slot][0] == id:
			best = maxf(best, part_val(slot, key))
	return best


func sum_part_val(id: String, key: String) -> float:
	var n := 0.0
	for slot in robot:
		if robot[slot][0] == id:
			n += part_val(slot, key)
	return n


## What's in a robot's slot (an empty arm: a punch).
func part(slot: String) -> String:
	if robot.has(slot):
		return robot[slot][0]
	return "punch" if Data.slot_kind(slot) == "arm" else ""


func part_lv(slot: String) -> int:
	return int(robot[slot][1]) if robot.has(slot) else 1


func part_val(slot: String, key: String) -> float:
	return Data.part_val(part(slot), key, part_lv(slot))


func part_charge(slot: String) -> float:
	if not Data.ROBOT_PARTS.get(part(slot), {}).has("charge"):  # (carried gear: nothing to charge)
		return 0.0
	return part_val(slot, "charge") * charge_scale


## Which way its hub faces (in the bowl's plane).
func facing() -> Vector2:
	return Vector2(sin(face_yaw), cos(face_yaw))


## Whether a SHIELD it holds stops something coming at it from `from_dir`
## (the way it's travelling); the shield's arm jolts.
func shield_blocks(travel: Vector2) -> bool:
	var best := 2.0
	var arm := ""
	for slot in robot:
		if robot[slot][0] == "shield" and part_val(slot, "cone") < best:
			best = part_val(slot, "cone")
			arm = slot
	if arm == "" or travel.length() < 0.001 or facing().dot(-travel.normalized()) < best:
		return false
	swing[arm] = 1.0
	return true


## Built from a look and gear.
func setup(look: Dictionary, p_gear: Dictionary, p_team: int, p_nick := "") -> void:
	team = p_team
	nick = p_nick
	mass = look.mass
	base_mass = mass
	grip = look.get("grip", Data.GRIP)
	ammo = {}
	drain = look.drain
	drive = look.drive
	max_spin = look.spin
	size = look.scale
	color = look.color
	gear = p_gear.duplicate()
	atk = look.get("atk", 1.0) * (Data.gear_val("blades", "atk", lv("blades")) if lv("blades") > 0 else 1.0)
	reach = Data.gear_val("blades", "reach", lv("blades")) if lv("blades") > 0 else 0.0
	guard = minf(0.75, look.get("guard", 0.0) + (Data.gear_val("guard", "cut", lv("guard")) if lv("guard") > 0 else 0.0))
	ring_reach = look.get("reach", 1.0)
	steady = look.get("steady", 1.0)
	charge = {}
	for id in Data.AIMED:
		if lv(id) > 0:
			charge[id] = charge_time(id) * randf_range(0.4, 0.8)
	charge["dash"] = 0.0
	robot = look.get("robot", {}).duplicate(true)
	frame = look.get("frame", "")
	if look.has("league"):
		glow = Data.ROBO_LEAGUES[look.league].glow
	if has_part("armour"):  # (an ARMOUR head: takes less of a hit)
		guard = minf(0.75, guard + sum_part_val("armour", "guard"))
	if has_part("power_bank"):  # (POWER BANKS: more spin)
		max_spin *= 1.0 + sum_part_val("power_bank", "spin_up")
	swing = {}
	ammo_w = {}
	for slot in robot_slots():
		charge[slot] = part_charge(slot) * randf_range(0.4, 0.8)
	mine_wait = randf_range(1.0, 2.0)
	warn = {}
	aim_wait = randf_range(0.2, 0.8)
	_build(look)
	state = "idle"
	spin = 0.0
	v = Vector2.ZERO
	hover = 0.0
	_casting = true
	visible = true


func _build(look: Dictionary) -> void:
	var spikes := int(look.get("spikes", 6))
	var pattern: String = look.get("pattern", "classic")
	var color2: Color = look.get("color2", color.darkened(0.35))
	for c in get_children():
		c.free()
	_rb = null
	_shadow = MeshInstance3D.new()
	var sh := CylinderMesh.new()
	sh.top_radius = Data.TOP_R * size * 0.9
	sh.bottom_radius = Data.TOP_R * size * 0.9
	sh.height = 0.01
	_shadow.mesh = sh
	var shm := StandardMaterial3D.new()
	shm.albedo_color = Color(0, 0, 0, 0.45)
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow.material_override = shm
	_shadow.visible = false
	add_child(_shadow)
	_push = AnimatableBody3D.new()
	_push.top_level = true
	_push.collision_layer = PUSH_LAYER
	_push.collision_mask = 0
	var ps := CollisionShape3D.new()
	var pc := CylinderShape3D.new()
	pc.radius = Data.TOP_R * size * 0.85
	pc.height = 0.5 * Data.TOP_SCALE * size
	ps.shape = pc
	_push.add_child(ps)
	add_child(_push)
	_tilt = Node3D.new()
	_tilt.scale = Vector3.ONE * Data.TOP_SCALE * size
	add_child(_tilt)
	_body = Node3D.new()
	_tilt.add_child(_body)
	_hub = Node3D.new()
	_tilt.add_child(_hub)
	_into = _body
	hub_yaw = randf() * TAU
	face_yaw = hub_yaw
	var steel := Color(0.78, 0.79, 0.84)
	var dark := Color(0.16, 0.16, 0.19)
	# the tip: a cone, a ball on the end
	tip_kind = look.get("tip", "ball")
	var tip := CylinderMesh.new()  # the tip: sharp (a point), ball (a ball on the end), flat (a wide flat end)
	tip.top_radius = 0.15
	tip.bottom_radius = {"sharp": 0.008, "ball": 0.035, "flat": 0.11}.get(tip_kind, 0.035)
	tip.height = 0.22
	_add(tip, Vector3(0, 0.13, 0), steel, true)
	if tip_kind == "ball":
		var ball := SphereMesh.new()
		ball.radius = 0.045
		ball.height = 0.09
		_add(ball, Vector3(0, 0.035, 0), steel, true)
	elif tip_kind == "flat":
		var pad := CylinderMesh.new()
		pad.top_radius = 0.11
		pad.bottom_radius = 0.12
		pad.height = 0.03
		_add(pad, Vector3(0, 0.015, 0), Color(0.15, 0.15, 0.17))
	# the weight: a metal disc with a rounded edge
	var disc := CylinderMesh.new()
	var rim: float = look.get("rim", 0.5)  # weight out at the rim: a wider, thinner disc
	disc.top_radius = 0.3 + 0.18 * rim
	disc.bottom_radius = 0.25 + 0.16 * rim
	disc.height = 0.08
	_add(disc, Vector3(0, 0.29, 0), Color(0.6, 0.62, 0.67), true)
	var lip := TorusMesh.new()
	lip.inner_radius = 0.25 + 0.18 * rim
	lip.outer_radius = 0.33 + 0.2 * rim
	lip.rings = 32
	_add(lip, Vector3(0, 0.3, 0), Color(0.68, 0.7, 0.75), true)
	# the ring: one bladed piece
	var ring_y := 0.43
	var blades := int(look.get("spikes", 6))
	var cols := []
	for k in blades:
		var bc: Color = color.darkened(0.2) if k % 2 == 0 else color.lightened(0.15)
		match pattern:
			"solid", "band", "dots":
				bc = color
			"two-tone":
				bc = color2
			"stripes":
				bc = color if k % 2 == 0 else color2
		if pattern in Data.PAINTED_PATTERNS or look.get("material", "") != "":  # (its colour's in its texture)
			bc = Color(1, 1, 1) if k % 2 == 0 else Color(0.93, 0.93, 0.93)
		cols.append(bc)
	var rm := MeshInstance3D.new()
	var length: float = look.get("length", 0.5)
	var textured: bool = pattern in Data.PAINTED_PATTERNS or look.get("material", "") != ""
	rm.mesh = Shapes.ring(look.get("style", "hook"), blades, cols, Color(1, 1, 1) if textured else color, length, look.get("thick", 0.5))
	_edge_style = Shapes.style_value(look.get("style", "hook"))
	_edge_blades = blades
	_edge_length = length
	_edge_thick = look.get("thick", 0.5)
	_make_edge_table()
	var ringmat := StandardMaterial3D.new()
	ringmat.vertex_color_use_as_albedo = true
	ringmat.roughness = 0.4
	ringmat.metallic = 0.1
	# its surface: what it's made of or painted (a pattern), worn (scratches,
	# dents, chips, rust), its finish
	ringmat.albedo_texture = ring_texture(look)
	ringmat.uv1_triplanar = true
	ringmat.uv1_scale = Vector3(1.6, 1.6, 1.6)
	ringmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var wear: float = look.get("wear", 0.3)
	match look.get("material", ""):
		"wood":
			ringmat.roughness = 0.75 + wear * 0.15
		"stone":
			ringmat.roughness = 0.95
		"metal":
			ringmat.metallic = 0.75 - (look.get("rust", 0.0) * 0.45 if Data.RUST else 0.0)
			ringmat.roughness = 0.22 + wear * 0.35
		_:
			match look.get("finish", "satin"):
				"matte":
					ringmat.roughness = 0.88
				"satin":
					ringmat.roughness = 0.45
				"gloss":
					ringmat.roughness = 0.15
					ringmat.clearcoat_enabled = true
					ringmat.clearcoat = 1.0
					ringmat.clearcoat_roughness = 0.08
				"metallic":
					ringmat.metallic = 0.55
					ringmat.roughness = 0.3
	rm.material_override = ringmat
	rm.position = Vector3(0, ring_y, 0)
	_body.add_child(rm)
	# its edges worn where it gets hit (the tips, the leading edges): paint
	# chipped to the metal; wood rubbed pale; metal scuffed bright
	var edge_wear: float = look.get("wear", 0.0)
	if edge_wear > 0.05:
		var wmesh := Shapes.ring_wear(look.get("style", "hook"), blades, length, look.get("thick", 0.5), edge_wear, int(look.get("seed", 1)) + 7)
		if wmesh != null:
			var wm := MeshInstance3D.new()
			wm.mesh = wmesh
			var wmat := StandardMaterial3D.new()
			match look.get("material", ""):
				"wood":
					wmat.albedo_color = color.lightened(0.3)
					wmat.roughness = 0.9
				"metal":
					wmat.albedo_color = Color(0.86, 0.87, 0.9)
					wmat.metallic = 0.9
					wmat.roughness = 0.18
				_:
					wmat.albedo_color = Color(0.6, 0.61, 0.65)
					wmat.metallic = 0.6
					wmat.roughness = 0.35
			wm.material_override = wmat
			wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wm.position = Vector3(0, ring_y, 0)
			_body.add_child(wm)
	if pattern == "band":
		var band := TorusMesh.new()
		band.inner_radius = 0.24
		band.outer_radius = 0.3
		band.rings = 32
		_add(band, Vector3(0, ring_y + 0.08, 0), color2)
	if pattern == "dots":
		for k in 6:
			var dotm := SphereMesh.new()
			dotm.radius = 0.04
			dotm.height = 0.05
			var a4 := TAU * (k + 0.5) / 6.0
			_add(dotm, Vector3(cos(a4) * 0.27, ring_y + 0.085, sin(a4) * 0.27), color2)
	if pattern == "two-tone":
		var skirt := TorusMesh.new()
		skirt.inner_radius = 0.38
		skirt.outer_radius = 0.46
		skirt.rings = 32
		_add(skirt, Vector3(0, ring_y - 0.06, 0), color2)
	_blur = MeshInstance3D.new()
	var bl := CylinderMesh.new()
	bl.top_radius = Shapes.outer_r(length) + 0.02
	bl.bottom_radius = Shapes.outer_r(length) + 0.02
	bl.height = 0.12
	_blur.mesh = bl
	var blm := StandardMaterial3D.new()
	blm.albedo_color = Color(color, 0.0)
	blm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blur.material_override = blm
	_blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blur.position = Vector3(0, ring_y + 0.01, 0)
	_tilt.add_child(_blur)
	# the hub (doesn't spin): a raised disc, a white dome, the decal on top
	_into = _hub
	var hub_disc := CylinderMesh.new()
	hub_disc.top_radius = 0.22
	hub_disc.bottom_radius = 0.24
	hub_disc.height = 0.05
	_add(hub_disc, Vector3(0, ring_y + 0.085, 0), Color(0.3, 0.31, 0.35), true)
	_arms = {}
	_arm_base = {}
	_back_rounds = {}
	if not robot.is_empty():
		_build_robot(look, ring_y + 0.11, color2)
		_into = _body
		return
	var cap := SphereMesh.new()
	cap.radius = 0.2
	cap.height = 0.08
	cap.is_hemisphere = true
	_add(cap, Vector3(0, ring_y + 0.11, 0), Color(0.96, 0.94, 0.9))
	var icon: String = look.get("icon", "")
	if Data.ICONS.has(icon):
		var quad := QuadMesh.new()
		quad.size = Vector2(0.28, 0.28)
		var qi := MeshInstance3D.new()
		qi.mesh = quad
		qi.material_override = icon_material(icon, Color(0.12, 0.1, 0.1))
		qi.rotation.x = -PI * 0.5
		qi.position = Vector3(0, ring_y + 0.195, 0)
		_hub.add_child(qi)
	elif not look.has("icon"):
		var dot := SphereMesh.new()
		dot.radius = 0.04
		dot.height = 0.05
		_add(dot, Vector3(0.0, ring_y + 0.17, 0.1), color.darkened(0.3))
	_into = _body
	# its gear: blades and a guard on the ring (they spin); the rest on the hub
	var unit := Data.TOP_SCALE * size  # world units to model units
	var top_y := ring_y + 0.11
	if lv("blades") > 0:
		var long := 0.34 + reach / unit
		for k in 3:
			var a2 := TAU * k / 3.0 + 0.5
			var bm := MeshInstance3D.new()
			bm.mesh = Shapes.blade(long, 0.16, 0.035, Color(0.9, 0.92, 0.96))
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.metallic = 0.6
			mat.roughness = 0.25
			bm.material_override = mat
			bm.position = Vector3(cos(a2), 0, sin(a2)) * 0.36 + Vector3(0, ring_y + 0.03, 0)
			bm.rotation.y = -a2
			_body.add_child(bm)
	if lv("guard") > 0:
		var gr := TorusMesh.new()
		gr.inner_radius = 0.5
		gr.outer_radius = 0.6
		gr.rings = 48
		_add(gr, Vector3(0, ring_y - 0.06, 0), Color(0.62, 0.64, 0.7), true)
	_into = _hub
	# the weapons and combos on the hub (it faces its target, +z): mortar tubes
	# either side, angled up (barrage: one at the back too); the gun out the
	# front; the laser's lens front left (pulse: three across the front); the
	# homing dish at the back. Markers where things come out.
	var has := func(ids: Array) -> bool:
		for id in ids:
			if lv(id) > 0:
				return true
		return false
	if has.call(["missiles", "hunters", "skylaser", "barrage"]):
		for side in [-1, 1]:
			_mortar(Vector3(side * 0.27, top_y, 0.0), side, dark, "tube_l" if side < 0 else "tube_r")
	if has.call(["barrage"]):
		_mortar(Vector3(0, top_y, -0.27), 0, dark, "tube_b")
	if has.call(["skylaser"]):
		_lens(Vector3(0, top_y + 0.1, 0.12), 0.045)
	if has.call(["rapid", "seekers"]):
		_gun(Vector3(0.0, top_y + 0.04, 0.2), dark)
		_mark("muzzle", Vector3(0.0, top_y + 0.04, 0.47))
	if has.call(["homing", "seekers", "hunters", "chain"]):
		_dish(Vector3(0.0, top_y + 0.02, -0.25), dark)
		_mark("dish", Vector3(0.0, top_y + 0.15, -0.23))
	if has.call(["laser", "chain"]):
		var house := CylinderMesh.new()
		house.top_radius = 0.06
		house.bottom_radius = 0.075
		house.height = 0.1
		var hn := _add(house, Vector3(-0.15, top_y + 0.04, 0.2), dark, true)
		hn.rotation.x = PI * 0.5
		_lens(Vector3(-0.15, top_y + 0.04, 0.26), 0.05)
		_mark("lens", Vector3(-0.15, top_y + 0.04, 0.3))
	if has.call(["chain"]):
		var coil := TorusMesh.new()
		coil.inner_radius = 0.07
		coil.outer_radius = 0.1
		var cn := _add(coil, Vector3(-0.15, top_y + 0.04, 0.17), Color(1.0, 0.45, 0.9))
		cn.rotation.x = PI * 0.5
	if has.call(["pulse"]):  # three small lenses across the front
		for k in 3:
			var at := Vector3(-0.12 + k * 0.12, top_y + 0.03, 0.22)
			var house2 := CylinderMesh.new()
			house2.top_radius = 0.04
			house2.bottom_radius = 0.05
			house2.height = 0.08
			var h2 := _add(house2, at, dark, true)
			h2.rotation.x = PI * 0.5
			_lens(at + Vector3(0, 0, 0.05), 0.032)
		_mark("lens", Vector3(0.0, top_y + 0.03, 0.3))
	if lv("magnet") > 0:
		var arch := TorusMesh.new()  # stood on end, half in the hub: a horseshoe
		arch.inner_radius = 0.06
		arch.outer_radius = 0.11
		arch.rings = 24
		var an := _add(arch, Vector3(-0.22, top_y, 0.24), Color(0.85, 0.2, 0.2))
		an.rotation.z = PI * 0.5
		for side in [-1, 1]:
			var tipm := CylinderMesh.new()
			tipm.top_radius = 0.028
			tipm.bottom_radius = 0.028
			tipm.height = 0.04
			_add(tipm, Vector3(-0.22, top_y + 0.01, 0.24 + side * 0.085), Color(0.88, 0.88, 0.92), true)
	if lv("mines") > 0:
		var can := CylinderMesh.new()
		can.top_radius = 0.09
		can.bottom_radius = 0.1
		can.height = 0.1
		_add(can, Vector3(0.22, top_y + 0.02, -0.22), dark, true)
		var lid := SphereMesh.new()
		lid.radius = 0.09
		lid.height = 0.06
		lid.is_hemisphere = true
		_add(lid, Vector3(0.22, top_y + 0.07, -0.22), Color(0.3, 0.3, 0.34), true)
		var light := SphereMesh.new()
		light.radius = 0.025
		light.height = 0.05
		var lt := _add(light, Vector3(0.22, top_y + 0.13, -0.22), Color(1.0, 0.2, 0.2))
		var ltm: StandardMaterial3D = lt.material_override
		ltm.emission_enabled = true
		ltm.emission = Color(1.0, 0.1, 0.1)


## A robot standing on the hub (facing +z, its target): a waist, a chest in
## its paint (its icon on the front), a head (one of a few shapes), pods on
## its shoulders, a pack and a missile on its back, two arms reaching forward
## with what they hold. Markers where things come out (named for the slot).
func _build_robot(look: Dictionary, base_y: float, color2: Color) -> void:
	var dark := Color(0.2, 0.2, 0.24)
	var joint := Color(0.42, 0.43, 0.48)
	var eye := Color(0.45, 0.9, 1.0)
	var rr := Node3D.new()  # (the whole robot, a little bigger than built)
	rr.name = "robot"
	rr.position = Vector3(0, base_y, 0)
	rr.scale = Vector3.ONE * ROBOT_SCALE
	_hub.add_child(rr)
	_into = rr
	base_y = 0.0
	var waist := CylinderMesh.new()
	waist.top_radius = 0.07
	waist.bottom_radius = 0.1
	waist.height = 0.07
	_add(waist, Vector3(0, base_y + 0.035, 0), joint, true)
	var chest_y := base_y + 0.17
	var chest := BoxMesh.new()
	chest.size = Vector3(0.3, 0.2, 0.18)
	_add(chest, Vector3(0, chest_y, 0), color)
	var plate := BoxMesh.new()
	plate.size = Vector3(0.2, 0.13, 0.02)
	_add(plate, Vector3(0, chest_y + 0.01, 0.095), color2)
	var icon: String = look.get("icon", "")
	if Data.ICONS.has(icon):
		var quad := QuadMesh.new()
		quad.size = Vector2(0.12, 0.12)
		var qi := MeshInstance3D.new()
		qi.mesh = quad
		qi.material_override = icon_material(icon, Color(0.12, 0.1, 0.1))
		qi.position = Vector3(0, chest_y + 0.01, 0.107)
		rr.add_child(qi)
	if frame != "":  # (ROBOT PIT: its reactor glowing along the chest's top)
		var core := BoxMesh.new()
		core.size = Vector3(0.26, 0.025, 0.025)
		_glow_part(_add(core, Vector3(0, chest_y + 0.09, 0.08), glow), glow)
	var neck := CylinderMesh.new()
	neck.top_radius = 0.03
	neck.bottom_radius = 0.035
	neck.height = 0.05
	_add(neck, Vector3(0, chest_y + 0.12, 0), joint, true)
	var heads: Array = robot.keys().filter(func(sl): return Data.slot_kind(sl) == "head")
	if heads.is_empty():
		_head("", Vector3(0, chest_y + 0.17, 0), look, eye, joint, "")
	for sl in heads:
		var hx := 0.0 if heads.size() == 1 else (-0.075 if sl == "head" else 0.075)
		_head(part(sl), Vector3(hx, chest_y + 0.17, 0), look, eye, joint, sl, 1.0 if heads.size() == 1 else 0.8)
	# shoulders: what's on each (two rows on a GUNNER)
	for slot in SH_AT:
		var pid := part(slot)
		if pid == "":
			continue
		var at: Vector3 = SH_AT[slot] + Vector3(0, chest_y, 0)
		if pid == "missiles":
			var pod := BoxMesh.new()
			pod.size = Vector3(0.1, 0.08, 0.13)
			_add(pod, at, dark, true)
			for k in 4:
				var mouth := CylinderMesh.new()
				mouth.top_radius = 0.014
				mouth.bottom_radius = 0.014
				mouth.height = 0.01
				var mn := _add(mouth, at + Vector3(-0.022 + 0.044 * (k % 2), -0.02 + 0.035 * (k / 2), 0.066), Color(0.95, 0.55, 0.25))
				mn.rotation.x = PI * 0.5
		else:
			_pack_part(pid, at, dark, color2)
		_mark_in(slot, at + Vector3(0, 0.02, 0.08))
	# the back: a pack, what's in each back slot
	var backs: Array = (Data.FRAMES[frame].slots if frame != "" else ["back"]).filter(func(sl): return Data.slot_kind(sl) == "back")
	if not backs.is_empty() or frame == "":
		var pack := BoxMesh.new()
		pack.size = Vector3(0.2 if backs.size() < 3 else 0.32, 0.16, 0.07)
		_add(pack, Vector3(0, chest_y, -0.125), dark, true)
	for slot in backs:
		var pid := part(slot)
		var at: Vector3 = BACK_AT[slot] + Vector3(0, chest_y, 0)
		if pid == "back_missile":
			var rnd := Node3D.new()
			rnd.position = at
			rr.add_child(rnd)
			_back_rounds[slot] = rnd
			var was := _into
			_into = rnd
			var body := CapsuleMesh.new()
			body.radius = 0.04
			body.height = 0.26
			_add(body, Vector3(0, 0.05, 0), Color(0.86, 0.86, 0.9), true)
			var nose := CylinderMesh.new()
			nose.top_radius = 0.0
			nose.bottom_radius = 0.038
			nose.height = 0.07
			_add(nose, Vector3(0, 0.21, 0), Color(0.86, 0.3, 0.26))
			for k in 4:
				var fin := PrismMesh.new()
				fin.size = Vector3(0.06, 0.06, 0.01)
				var fa := TAU * k / 4.0
				var fn := _add(fin, Vector3(cos(fa) * 0.045, -0.06, sin(fa) * 0.045), Color(0.86, 0.3, 0.26))
				fn.rotation.y = -fa
			_into = was
			_mark_in(slot, at + Vector3(0, 0.24, 0))
		elif pid != "":
			_pack_part(pid, at + Vector3(0, -0.06, 0.0), dark, color2)
			_mark_in(slot, at + Vector3(0, -0.12, -0.04))
	# the arms: a shoulder joint, the upper arm down, the forearm forward, the hand
	for slot in ARM_AT:
		if frame != "" and not slot in Data.FRAMES[frame].slots:
			continue
		if frame == "" and not Data.ROBOT_SLOTS.has(slot):
			continue
		var pivot := Node3D.new()
		pivot.name = "joint_" + slot
		pivot.position = ARM_AT[slot] + Vector3(0, chest_y, 0)
		rr.add_child(pivot)
		_arms[slot] = pivot
		_arm_base[slot] = pivot.position
		var was := _into
		_into = pivot
		var ball := SphereMesh.new()
		ball.radius = 0.05
		ball.height = 0.1
		_add(ball, Vector3.ZERO, joint, true)
		var upper := BoxMesh.new()
		upper.size = Vector3(0.06, 0.12, 0.06)
		_add(upper, Vector3(0, -0.06, 0), color)
		var fore := BoxMesh.new()
		fore.size = Vector3(0.065, 0.065, 0.14)
		_add(fore, Vector3(0, -0.12, 0.06), color2)
		_held(part(slot), Vector3(0, -0.12, 0.15), dark, slot)
		_into = was


## Where things sit on a robot (from its chest's middle).
const ARM_AT := {"arm_l": Vector3(-0.19, 0.06, 0.0), "arm_r": Vector3(0.19, 0.06, 0.0),
	"arm_l2": Vector3(-0.2, -0.06, 0.03), "arm_r2": Vector3(0.2, -0.06, 0.03)}
const SH_AT := {"sh_l": Vector3(-0.13, 0.15, -0.01), "sh_r": Vector3(0.13, 0.15, -0.01),
	"sh_l2": Vector3(-0.13, 0.2, -0.13), "sh_r2": Vector3(0.13, 0.2, -0.13)}
const BACK_AT := {"back": Vector3(0, 0.12, -0.175), "back2": Vector3(-0.11, 0.12, -0.175), "back3": Vector3(0.11, 0.12, -0.175)}


## A head: THE PIT's (none in its slot): a box, a dome or a wedge from its
## seed, a visor. ROBOT PIT's by what it is: SENSOR (one big lens), RADAR (a
## dish), LASER EYE (a wedge, a red eye - where its beam comes out), ARMOUR
## (heavy, a slit).
func _head(id: String, at: Vector3, look: Dictionary, eye: Color, joint: Color, slot: String, k := 1.0) -> void:
	var hn := Node3D.new()
	hn.position = at
	hn.scale = Vector3.ONE * k
	_into.add_child(hn)
	var was := _into
	_into = hn
	var dark := Color(0.2, 0.2, 0.24)
	match id:
		"sensor":
			var hb := BoxMesh.new()
			hb.size = Vector3(0.13, 0.1, 0.12)
			_add(hb, Vector3.ZERO, color)
			var lens := CylinderMesh.new()
			lens.top_radius = 0.035
			lens.bottom_radius = 0.04
			lens.height = 0.03
			var ln := _add(lens, Vector3(0, 0.005, 0.065), dark, true)
			ln.rotation.x = PI * 0.5
			var glass := SphereMesh.new()
			glass.radius = 0.026
			glass.height = 0.03
			_glow_part(_add(glass, Vector3(0, 0.005, 0.08), eye), eye)
		"radar":
			var hb := BoxMesh.new()
			hb.size = Vector3(0.12, 0.08, 0.11)
			_add(hb, Vector3.ZERO, color)
			var visor := BoxMesh.new()
			visor.size = Vector3(0.09, 0.02, 0.02)
			_glow_part(_add(visor, Vector3(0, 0.0, 0.056), eye), eye)
			_dish(Vector3(0, 0.02, -0.02), dark)
		"laser_eye":
			var wedge := PrismMesh.new()
			wedge.size = Vector3(0.15, 0.12, 0.12)
			_add(wedge, Vector3(0, 0.005, 0), color)
			_lens(Vector3(0, 0.0, 0.06), 0.025)
			if slot != "":
				_mark_in(slot, Vector3(0, 0.0, 0.08))
		"armour":
			var hb := BoxMesh.new()
			hb.size = Vector3(0.17, 0.12, 0.15)
			_add(hb, Vector3.ZERO, color.darkened(0.25), true)
			var brow := BoxMesh.new()
			brow.size = Vector3(0.18, 0.03, 0.04)
			_add(brow, Vector3(0, 0.045, 0.06), dark, true)
			var slit := BoxMesh.new()
			slit.size = Vector3(0.11, 0.012, 0.02)
			_glow_part(_add(slit, Vector3(0, 0.01, 0.076), eye), eye)
		_:
			match int(look.get("seed", 0)) % 3:
				0:
					var hb := BoxMesh.new()
					hb.size = Vector3(0.13, 0.11, 0.12)
					_add(hb, Vector3.ZERO, color)
					var ant := CylinderMesh.new()
					ant.top_radius = 0.006
					ant.bottom_radius = 0.008
					ant.height = 0.08
					_add(ant, Vector3(0.04, 0.09, 0), joint, true)
					var bulb := SphereMesh.new()
					bulb.radius = 0.016
					bulb.height = 0.032
					_glow_part(_add(bulb, Vector3(0.04, 0.135, 0), eye), eye)
				1:
					var dome := SphereMesh.new()
					dome.radius = 0.075
					dome.height = 0.13
					_add(dome, Vector3.ZERO, color)
				_:
					var wedge := PrismMesh.new()
					wedge.size = Vector3(0.15, 0.12, 0.12)
					_add(wedge, Vector3(0, 0.005, 0), color)
			var visor := BoxMesh.new()
			visor.size = Vector3(0.1, 0.025, 0.02)
			_glow_part(_add(visor, Vector3(0, 0.01, 0.062), eye), eye)
	_into = was


## Gear that's carried rather than fired (on a shoulder, the back, a hand):
## a POWER BANK (cells glowing its reactor's colour), a BOOSTER (two nozzles),
## an AMMO BANK (a striped crate), HOMING AMMO (a blue drum), PIERCING AMMO
## (a red drum with a point).
func _pack_part(id: String, at: Vector3, dark: Color, color2: Color) -> void:
	match id:
		"power_bank":
			var cell := BoxMesh.new()
			cell.size = Vector3(0.09, 0.14, 0.07)
			_add(cell, at, dark, true)
			for k in 3:
				var strip := BoxMesh.new()
				strip.size = Vector3(0.07, 0.015, 0.01)
				_glow_part(_add(strip, at + Vector3(0, -0.04 + 0.04 * k, -0.04), glow), glow)
		"booster":
			for side in [-1, 1]:
				var noz := CylinderMesh.new()
				noz.top_radius = 0.022
				noz.bottom_radius = 0.035
				noz.height = 0.1
				var nn := _add(noz, at + Vector3(side * 0.035, -0.02, -0.02), Color(0.4, 0.4, 0.44), true)
				nn.rotation.x = -0.5
				var flame := CylinderMesh.new()
				flame.top_radius = 0.018
				flame.bottom_radius = 0.018
				flame.height = 0.01
				_glow_part(_add(flame, at + Vector3(side * 0.035, -0.07, -0.045), Color(1.0, 0.55, 0.2)), Color(1.0, 0.45, 0.15))
		"ammo_bank":
			var crate := BoxMesh.new()
			crate.size = Vector3(0.12, 0.1, 0.08)
			_add(crate, at, Color(0.4, 0.42, 0.3))
			var band := BoxMesh.new()
			band.size = Vector3(0.125, 0.025, 0.085)
			_add(band, at, Color(0.9, 0.7, 0.2))
		"homing_ammo", "piercing_ammo":
			var drum := CylinderMesh.new()
			drum.top_radius = 0.045
			drum.bottom_radius = 0.045
			drum.height = 0.1
			var c := Color(0.3, 0.6, 0.95) if id == "homing_ammo" else Color(0.85, 0.3, 0.25)
			var dn := _add(drum, at, c, true)
			dn.rotation.x = PI * 0.5
			var ring := CylinderMesh.new()
			ring.top_radius = 0.048
			ring.bottom_radius = 0.048
			ring.height = 0.02
			var rn := _add(ring, at, color2)
			rn.rotation.x = PI * 0.5
			if id == "piercing_ammo":
				var pt := CylinderMesh.new()
				pt.top_radius = 0.0
				pt.bottom_radius = 0.03
				pt.height = 0.06
				var pn := _add(pt, at + Vector3(0, 0, 0.08), Color(0.85, 0.87, 0.9), true)
				pn.rotation.x = PI * 0.5


## What an arm holds, at its hand (pointing forward, +z); a marker at the end.
func _held(id: String, at: Vector3, dark: Color, slot: String) -> void:
	match id:
		"rapid":
			var hn := CylinderMesh.new()
			hn.top_radius = 0.035
			hn.bottom_radius = 0.035
			hn.height = 0.07
			var _n := _add(hn, at, Color(0.5, 0.5, 0.55), true)
			_n.rotation.x = PI * 0.5
			for k in 3:
				var ba := TAU * k / 3.0
				var barrel := CylinderMesh.new()
				barrel.top_radius = 0.012
				barrel.bottom_radius = 0.012
				barrel.height = 0.16
				var _b := _add(barrel, at + Vector3(cos(ba) * 0.02, sin(ba) * 0.02, 0.1), dark, true)
				_b.rotation.x = PI * 0.5
			_mark_in(slot, at + Vector3(0, 0, 0.19))
		"laser":
			var house := CylinderMesh.new()
			house.top_radius = 0.035
			house.bottom_radius = 0.045
			house.height = 0.12
			var _n := _add(house, at + Vector3(0, 0, 0.04), dark, true)
			_n.rotation.x = PI * 0.5
			_lens(at + Vector3(0, 0, 0.105), 0.03)
			_mark_in(slot, at + Vector3(0, 0, 0.13))
		"rockets":
			var pod := BoxMesh.new()
			pod.size = Vector3(0.08, 0.08, 0.15)
			_add(pod, at + Vector3(0, 0, 0.04), dark, true)
			for k in 4:
				var mouth := CylinderMesh.new()
				mouth.top_radius = 0.013
				mouth.bottom_radius = 0.013
				mouth.height = 0.01
				var _m := _add(mouth, at + Vector3(-0.02 + 0.04 * (k % 2), -0.02 + 0.04 * (k / 2), 0.116), Color(0.95, 0.55, 0.25))
				_m.rotation.x = PI * 0.5
			_mark_in(slot, at + Vector3(0, 0, 0.13))
		"axe":
			var haft := CylinderMesh.new()
			haft.top_radius = 0.012
			haft.bottom_radius = 0.012
			haft.height = 0.26
			var _n := _add(haft, at + Vector3(0, 0, 0.08), Color(0.5, 0.36, 0.22))
			_n.rotation.x = PI * 0.5
			var blade := PrismMesh.new()  # a wedge: its edge out to the side it chops with (down, when swung)
			blade.size = Vector3(0.1, 0.12, 0.018)
			var bn := _add(blade, at + Vector3(0, -0.045, 0.18), Color(0.82, 0.84, 0.88), true)
			bn.rotation = Vector3(PI * 0.5, PI * 0.5, 0)
			_mark_in(slot, at + Vector3(0, 0, 0.22))
		"spear":
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.01
			shaft.bottom_radius = 0.01
			shaft.height = 0.5
			var _n := _add(shaft, at + Vector3(0, 0, 0.18), Color(0.5, 0.36, 0.22))
			_n.rotation.x = PI * 0.5
			var head := CylinderMesh.new()
			head.top_radius = 0.0
			head.bottom_radius = 0.03
			head.height = 0.1
			var _h := _add(head, at + Vector3(0, 0, 0.47), Color(0.82, 0.84, 0.88), true)
			_h.rotation.x = PI * 0.5
			_mark_in(slot, at + Vector3(0, 0, 0.52))
		"fist":
			var fist := BoxMesh.new()
			fist.size = Vector3(0.11, 0.11, 0.11)
			_add(fist, at + Vector3(0, 0, 0.03), Color(0.62, 0.64, 0.7), true)
			for k in 4:  # knuckles
				var kn := BoxMesh.new()
				kn.size = Vector3(0.022, 0.025, 0.02)
				_add(kn, at + Vector3(-0.039 + 0.026 * k, 0.02, 0.09), dark, true)
			_mark_in(slot, at + Vector3(0, 0, 0.09))
		"shield":  # a slab held up in front
			var slab := BoxMesh.new()
			slab.size = Vector3(0.2, 0.2, 0.025)
			_add(slab, at + Vector3(0, 0.03, 0.06), Color(0.6, 0.62, 0.66), true)
			var stripe := BoxMesh.new()
			stripe.size = Vector3(0.2, 0.04, 0.03)
			_add(stripe, at + Vector3(0, 0.03, 0.065), Color(0.9, 0.7, 0.2))
			_mark_in(slot, at + Vector3(0, 0, 0.08))
		"homing_ammo", "piercing_ammo":
			_pack_part(id, at + Vector3(0, 0, 0.02), dark, Color(0.42, 0.43, 0.48))
			_mark_in(slot, at + Vector3(0, 0, 0.08))
		_:  # an empty hand
			var hand := BoxMesh.new()
			hand.size = Vector3(0.06, 0.06, 0.06)
			_add(hand, at, Color(0.42, 0.43, 0.48), true)
			_mark_in(slot, at + Vector3(0, 0, 0.04))


func _mark_in(name: String, at: Vector3) -> void:
	var m := Node3D.new()
	m.name = name
	m.position = at
	_into.add_child(m)


func _glow_part(mi: MeshInstance3D, c: Color) -> void:
	var m: StandardMaterial3D = mi.material_override
	m.emission_enabled = true
	m.emission = c


## A robot's arms this frame: at rest pointing forward; a gun kicks up and
## back when it fires; an axe is held up and chops down; a fist, a punch and
## a spear jab out.
func _pose_arms(dt: float) -> void:
	for slot in swing.keys():
		swing[slot] = maxf(0.0, swing[slot] - dt * 3.0)
	for slot in _arms:
		var pivot: Node3D = _arms[slot]
		var k: float = swing.get(slot, 0.0)
		var phase := sin(PI * (1.0 - k)) if k > 0.0 else 0.0  # out and back
		var base: Vector3 = _arm_base[slot]
		pivot.position = base
		pivot.rotation = Vector3.ZERO
		match part(slot):
			"axe":
				pivot.rotation.x = -0.9 + 1.7 * phase
			"fist", "punch":
				pivot.position.z = base.z + 0.12 * phase
			"spear":
				pivot.position.z = base.z + 0.22 * phase
			_:
				pivot.rotation.x = -0.35 * k
				pivot.position.z = base.z - 0.04 * k
	for slot in _back_rounds:
		_back_rounds[slot].visible = int(ammo.get(slot, 1)) > 0


## A launch tube standing up, open at the top (orange inside).
func _tube(at: Vector3, dark: Color) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.06
	tube.bottom_radius = 0.07
	tube.height = 0.2
	_add(tube, at + Vector3(0, 0.1, 0), dark, true)
	var mouth := CylinderMesh.new()
	mouth.top_radius = 0.045
	mouth.bottom_radius = 0.045
	mouth.height = 0.01
	_add(mouth, at + Vector3(0, 0.205, 0), Color(1.0, 0.55, 0.2))


## A gun of three barrels round a hub, pointing forward.
func _gun(at: Vector3, dark: Color) -> void:
	var hub := CylinderMesh.new()
	hub.top_radius = 0.05
	hub.bottom_radius = 0.05
	hub.height = 0.1
	var hn := _add(hub, at, Color(0.5, 0.5, 0.55), true)
	hn.rotation.x = PI * 0.5
	for k in 3:
		var ba := TAU * k / 3.0
		var barrel := CylinderMesh.new()
		barrel.top_radius = 0.018
		barrel.bottom_radius = 0.018
		barrel.height = 0.22
		var bn := _add(barrel, at + Vector3(cos(ba) * 0.03, sin(ba) * 0.03, 0.14), dark, true)
		bn.rotation.x = PI * 0.5


## A little dish, tipped up, with a stalk in the middle.
func _dish(at: Vector3, dark: Color) -> void:
	var dish := SphereMesh.new()
	dish.radius = 0.09
	dish.height = 0.06
	dish.is_hemisphere = true
	var dn := _add(dish, at + Vector3(0, 0.08, 0), Color(0.85, 0.87, 0.9), true)
	dn.rotation = Vector3(PI + 0.5, 0, 0)
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.012
	stalk.bottom_radius = 0.02
	stalk.height = 0.1
	_add(stalk, at + Vector3(0, 0.04, 0), dark, true)
	var tipb := SphereMesh.new()
	tipb.radius = 0.022
	tipb.height = 0.044
	var tn := _add(tipb, at + Vector3(0, 0.13, 0.02), Color(0.45, 0.9, 1.0))
	var tm: StandardMaterial3D = tn.material_override
	tm.emission_enabled = true
	tm.emission = Color(0.3, 0.8, 1.0)


## A glowing red lens.
func _lens(at: Vector3, r: float) -> void:
	var lens := SphereMesh.new()
	lens.radius = r
	lens.height = r * 2.0
	var ln := _add(lens, at, Color(1.0, 0.2, 0.2))
	var lm: StandardMaterial3D = ln.material_override
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.15, 0.1)


func _cast(n: Node, on: bool) -> void:
	if n is GeometryInstance3D:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_cast(c, on)


## An icon's picture as a see-through material.
static func icon_material(icon: String, ink: Color) -> StandardMaterial3D:
	var rows: Array = Data.ICONS[icon]
	var img := Image.create(13, 13, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				img.set_pixel(x + 1, y + 1, ink)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _add(mesh: Mesh, at: Vector3, col: Color, metal := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.3 if metal else 0.45
	m.metallic = 0.65 if metal else 0.05
	if ps1:
		low_poly(mesh)
		grit_material(m, metal)
	mi.material_override = m
	mi.position = at
	_into.add_child(mi)
	return mi


## ROBOT PIT's look: few sides to round things.
static func low_poly(mesh: Mesh) -> void:
	if mesh is CylinderMesh:
		mesh.radial_segments = 8
		mesh.rings = 1
	elif mesh is SphereMesh:
		mesh.radial_segments = 8
		mesh.rings = 4
	elif mesh is CapsuleMesh:
		mesh.radial_segments = 8
		mesh.rings = 2
	elif mesh is TorusMesh:
		mesh.rings = 12
		mesh.ring_segments = 6


## ...and a gritty pixel texture over the colour (scratches, grime, rivets),
## lit per vertex, no smoothing.
static func grit_material(m: StandardMaterial3D, metal := false) -> void:
	if _grit == null:
		_grit = ImageTexture.create_from_image(grit_image(32, 11))
	m.albedo_texture = _grit
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 6.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 0.6 if metal else 0.85
	m.metallic = 0.35 if metal else 0.0


## A tile of grit (greys, near white): speckle, scratches, a panel seam,
## rivets, grime pooled at the bottom.
static func grit_image(n: int, seed_value: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var v := 0.88 + rng.randf_range(-0.07, 0.07)
			if y > n * 0.75:
				v -= 0.08 * float(y - n * 0.75) / (n * 0.25) * rng.randf()
			img.set_pixel(x, y, Color(v, v, v))
	for k in 5:  # scratches
		var x0 := rng.randi() % n
		var y0 := rng.randi() % n
		var dx := 1 if rng.randf() < 0.5 else -1
		for i in rng.randi_range(3, 8):
			var px := posmod(x0 + i * dx, n)
			var py := posmod(y0 + i / 2, n)
			img.set_pixel(px, py, Color(1, 1, 1))
	for x in n:  # a panel seam
		img.set_pixel(x, 0, Color(0.6, 0.6, 0.62))
	for y in n:
		img.set_pixel(0, y, Color(0.66, 0.66, 0.68))
	for c in [Vector2i(3, 3), Vector2i(n - 4, 3), Vector2i(3, n - 4), Vector2i(n - 4, n - 4)]:  # rivets
		img.set_pixel(c.x, c.y, Color(1, 1, 1))
		img.set_pixel(c.x + 1, c.y + 1, Color(0.55, 0.55, 0.57))
	for k in 6:  # grime
		var g := Vector2i(rng.randi() % n, rng.randi() % n)
		for i in 4:
			var q := g + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
			img.set_pixel(posmod(q.x, n), posmod(q.y, n), Color(0.62, 0.6, 0.56))
	return img


## Its own motion for dt: the bowl's slope, its drive, grip and air, spin
## running down (faster the faster it goes), a wobble when it's slow.
func step(dt: float) -> void:
	if state != "spinning":
		return
	var sf := spin / max_spin
	var acc: Vector2 = -slope_at(p) * Data.GRAVITY * slope_pull
	if v.length() > 0.05:
		acc += v.normalized() * drive * sf
	elif p.length() > 0.01:
		acc += Vector2(-p.y, p.x).normalized() * drive * sf * 0.5
	if sf < 0.3:  # slow: it wobbles about
		acc += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (0.3 - sf) * 14.0
	v += acc * dt
	if centre_pull > 0.0 and p.length() > 0.1:
		acc -= p.normalized() * centre_pull
	v *= exp(-(grip * 0.8 + Data.AIR) * dt)
	p += v * dt
	spin -= (drain + v.length() * Data.SPEED_DRAIN) * spin_loss * dt
	_angle += minf(spin * TURN, TURN_MOST) * dt * spin_dir  # (the blades turn here: where they are is where they hit)
	if spin <= 0.0:
		topple()


## The ground under a point: its height, its slope (rise a metre, x/z), its normal.
func height_at(q: Vector2) -> float:
	return ground.height(q) if ground else Data.bowl_height(q.length())


func slope_at(q: Vector2) -> Vector2:
	return ground.slope(q) if ground else q * (2.0 * Data.BOWL_K)


func normal_at(q: Vector2) -> Vector3:
	var s := slope_at(q)
	return Vector3(-s.x, 1.0, -s.y).normalized()


## Dropped into a pit: falls in (physics from here).
func fall_in() -> void:
	if state != "spinning":
		return
	state = "out"
	_become_body(Vector3(v.x, 0, v.y) * 0.6, Vector3(randf_range(-3, 3), minf(spin * 0.45, 20.0), randf_range(-3, 3)))


## How far its blades reach out towards a direction (an angle on the bowl,
## x/z) right now - a blade's tip that way, or the gap between two.
func edge(world_angle: float) -> float:
	return _tab(_edge_r, world_angle + _angle)


## How steep its outline is there (0: a smooth curve, 1: a blade's edge
## head-on) - a steep edge hits hard, a round lobe glances off.
func edge_steep(world_angle: float) -> float:
	var r := _tab(_edge_r, world_angle + _angle)
	var dr := _tab(_edge_dr, world_angle + _angle)
	return absf(dr) / sqrt(r * r + dr * dr)


## Its outline's outward normal at a direction (on the bowl, x/z), right now.
func outline_normal(world_angle: float) -> Vector2:
	var r := _tab(_edge_r, world_angle + _angle)
	var dr := _tab(_edge_dr, world_angle + _angle)
	var radial := Vector2(cos(world_angle), sin(world_angle))
	var tangent := radial * dr + Vector2(-radial.y, radial.x) * r
	return Vector2(tangent.y, -tangent.x).normalized()


## Its blades' band, that way: how high its middle is (the ground, the ring's
## height, how it's leaning that way) and half how thick.
func ring_band(dir: Vector2) -> Vector2:
	var r := edge(atan2(dir.y, dir.x))
	var lean := 0.0
	if _tilt:
		lean = r * (dir.x * sin(_tilt.rotation.z) - dir.y * sin(_tilt.rotation.x))
	var u := Data.TOP_SCALE * size
	return Vector2(height_at(p) + 0.43 * u + lean, (0.05 + 0.06 * _edge_thick) * u)


## Its body under the blades (what still meets when the blades pass over or under).
func core_radius() -> float:
	return 0.42 * Data.TOP_SCALE * size


## How fast its blades turn (radians a second; the way _angle goes).
func turn_rate() -> float:
	return minf(spin * TURN, TURN_MOST) * spin_dir


func _make_edge_table() -> void:
	_edge_r.resize(EDGE_N)
	_edge_dr.resize(EDGE_N)
	edge_max = 0.0
	for i in EDGE_N:
		var a := TAU * i / EDGE_N
		_edge_r[i] = _edge_local(a)
		_edge_dr[i] = (_edge_local(a + 0.01) - _edge_local(a - 0.01)) / 0.02
		edge_max = maxf(edge_max, _edge_r[i])


func _tab(arr: PackedFloat32Array, a: float) -> float:
	if arr.is_empty():
		return Data.TOP_R * size
	var f := fposmod(a, TAU) / TAU * EDGE_N
	var i0 := int(f) % EDGE_N
	return lerpf(arr[i0], arr[(i0 + 1) % EDGE_N], f - floorf(f))


func _edge_local(a: float) -> float:
	var per := TAU / maxf(1.0, _edge_blades)
	var t := fposmod(a, per) / per
	return Shapes.blade_r(_edge_style, t, _edge_length) * Data.TOP_SCALE * size + reach


## How long its aimed gear (or DASH) takes to charge.
func charge_time(id: String) -> float:
	if id == "dash":
		return Data.DASH.charge[dash_lv - 1]
	return Data.gear_val(id, "charge", lv(id)) * (Data.FOE_CHARGE if team == 1 else 1.0) * charge_scale


## Its aimed gear and DASH charging (theirs too).
func recharge(dt: float) -> void:
	for id in charge:
		charge[id] = maxf(0.0, charge[id] - dt)


func ready(id: String) -> bool:
	return charge.has(id) and charge[id] <= 0.0 and spinning()


## How it looks this frame (stopped or out: physics moves it).
func show_frame(dt: float) -> void:
	if not _arms.is_empty() or not _back_rounds.is_empty():
		_pose_arms(dt)
	if live and _rb != null:  # TRUE SIM: the body's where physics put it; the hub kept turned to its target
		position = _rb.global_position
		var up := _rb.global_basis.y.normalized()
		hub_yaw = lerp_angle(hub_yaw, face_yaw, clampf(dt * 6.0, 0.0, 1.0))
		var fwd := Vector3(sin(hub_yaw), 0, cos(hub_yaw))
		var right := up.cross(fwd).normalized()
		if right.length() > 0.01:
			var s := Data.TOP_SCALE * size
			_hub.global_basis = Basis(right * s, up * s, right.cross(up).normalized() * s)
		var bm2: StandardMaterial3D = _blur.material_override
		bm2.albedo_color.a = clampf((minf(spin * TURN, TURN_MOST) - 22.0) / 40.0, 0.0, 0.35) if state == "spinning" else 0.0
		return
	if _rb != null:
		if _rb.global_position.y < -12.0:
			_rb.freeze = true
		return
	var sf := spin / max_spin
	position = Vector3(p.x, height_at(p) + hover, p.y)
	_shadow.visible = hover > 0.05
	if _shadow.visible:  # on the bowl under it, bigger the closer it gets
		_shadow.position = Vector3(0, -hover + 0.06, 0)
		var k := clampf(1.0 - hover / (Data.HOVER * 3.0), 0.65, 1.0)
		var n := normal_at(p)  # the slope there
		_shadow.basis = Basis(Quaternion(Vector3.UP, n)).scaled(Vector3(k, 1, k))
	if _casting != (hover <= 0.05):
		_casting = hover <= 0.05
		_cast(_tilt, _casting)
	if _push and is_inside_tree():
		_push.global_position = global_position + Vector3(0, 0.3 * Data.TOP_SCALE * size, 0)
	var turn := minf(spin * TURN, TURN_MOST)
	if state != "spinning":  # (spinning: step() turns it)
		_angle += turn * dt * spin_dir
	var bm: StandardMaterial3D = _blur.material_override
	bm.albedo_color.a = clampf((turn - 22.0) / 40.0, 0.0, 0.35)
	_body.rotation.y = _angle
	hub_yaw = lerp_angle(hub_yaw, face_yaw, clampf(dt * 6.0, 0.0, 1.0))
	_hub.rotation.y = hub_yaw
	_wobble += dt * (4.0 + sf * 6.0)
	var lean := 0.04 + pow(1.0 - sf, 2.0) * 0.3
	if state == "idle" or state == "dropping":
		lean = 0.0
	_tilt.rotation = Vector3(sin(_wobble) * lean, 0, cos(_wobble) * lean)


## Its ring's surface, made for this top (the same each time - from its
## seed): wood grain or brushed metal or paint (its pattern in its colours),
## then wear - scratches, dents, chipped paint, rust on metal.
static func ring_texture(look: Dictionary) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.get("seed", 1))
	var mat: String = look.get("material", "")
	var pattern: String = look.get("pattern", "classic")
	var c1: Color = look.get("color", Color.WHITE)
	var c2: Color = look.get("color2", c1.darkened(0.35))
	var n := 64
	var img: Image
	if mat == "wood":
		img = PixelTex.wood_grain(c1, rng.randi() % 997).get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(n, n, Image.INTERPOLATE_NEAREST)
	else:
		img = Image.create(n, n, false, Image.FORMAT_RGBA8)
		var base: Color = c1 if mat != "" or pattern in Data.PAINTED_PATTERNS else Color(0.88, 0.88, 0.88)
		img.fill(base)
		if mat == "metal":  # brushed
			for y in n:
				var streak := rng.randf_range(-0.05, 0.05)
				for x in n:
					img.set_pixel(x, y, base.lightened(streak) if streak > 0.0 else base.darkened(-streak))
	match pattern if mat == "" else "":
		"camo":
			for k in 16:
				_blob(img, rng, Vector2(rng.randf() * n, rng.randf() * n), rng.randf_range(4, 9), c2 if k % 2 == 0 else c1.darkened(0.3))
		"speckle":
			for k in int(n * n * 0.12):
				img.set_pixel(rng.randi() % n, rng.randi() % n, c2)
		"check":
			for y in n:
				for x in n:
					if (x / 8 + y / 8) % 2 == 0:
						img.set_pixel(x, y, c2)
		"racing":
			for y in n:
				for x in n:
					if (x + y) % 16 < 5:
						img.set_pixel(x, y, c2)
	var wear: float = look.get("wear", 0.3)
	var under: Color = Color(0.62, 0.62, 0.66) if mat != "wood" else c1.darkened(0.35)
	if mat == "":  # chipped paint: the metal under it
		for k in int(wear * 12):
			_blob(img, rng, Vector2(rng.randf() * n, rng.randf() * n), rng.randf_range(0.8, 2.2), under)
	for k in int(wear * 16):  # scratches
		var a := Vector2(rng.randf() * n, rng.randf() * n)
		var d := Vector2.RIGHT.rotated(rng.randf() * TAU)
		var len := rng.randf_range(5, 18)
		var col: Color = c1.lightened(0.35) if mat == "metal" else (c1.darkened(0.35) if mat == "wood" else under.lightened(0.2))
		for t in int(len):
			var q := a + d * t
			img.set_pixel(posmod(int(floorf(q.x)), n), posmod(int(floorf(q.y)), n), col)
	for k in int(wear * 7):  # dents: a dark pit, a light rim
		var at := Vector2(rng.randf() * n, rng.randf() * n)
		var r := rng.randf_range(1.0, 2.2)
		_blob(img, rng, at + Vector2(-0.6, -0.6), r + 0.6, img.get_pixel(int(at.x) % n, int(at.y) % n).lightened(0.25))
		_blob(img, rng, at, r, img.get_pixel(int(at.x) % n, int(at.y) % n).darkened(0.3))
	if mat == "metal" and Data.RUST:  # rust (off: it didn't look right)
		var rust: float = look.get("rust", 0.0)
		for k in int(rust * 14):
			var at := Vector2(rng.randf() * n, rng.randf() * n)
			var r := rng.randf_range(2.0, 6.0)
			for j in int(r * r * 2.5):
				var q := at + Vector2(rng.randfn(0, r * 0.6), rng.randfn(0, r * 0.6))
				var rc := Color(0.55, 0.28, 0.12).lerp(Color(0.78, 0.45, 0.2), rng.randf())
				img.set_pixel(int(q.x + n * 4) % n, int(q.y + n * 4) % n, rc)
	return ImageTexture.create_from_image(img)


static func _blob(img: Image, rng: RandomNumberGenerator, at: Vector2, r: float, col: Color) -> void:
	var n := img.get_width()
	for y in range(int(at.y - r) - 1, int(at.y + r) + 2):
		for x in range(int(at.x - r) - 1, int(at.x + r) + 2):
			var wob := r * (0.85 + 0.3 * sin(atan2(y - at.y, x - at.x) * 3.0 + at.x))
			if Vector2(x, y).distance_to(at) <= wob:
				img.set_pixel((x + n * 4) % n, (y + n * 4) % n, col)


static var _stone: ImageTexture


## Stone: grey speckles (made once).
static func _speckle_tex() -> ImageTexture:
	if _stone == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for y in 32:
			for x in 32:
				var v := rng.randf_range(0.72, 1.0)
				if rng.randf() < 0.08:
					v = 0.55
				img.set_pixel(x, y, Color(v, v, v))
		_stone = ImageTexture.create_from_image(img)
	return _stone


## Its weapons loaded (THE PIT): so many shots each, each weighing something -
## it's heavier going in, lighter as it fires.
func load_ammo() -> void:
	ammo = {}
	ammo_w = {}
	for id in gear:
		if Data.AMMO.has(id):
			ammo[id] = int(Data.AMMO[id][0])
	for slot in robot_slots():  # (a robot: each slot its own)
		var a: Variant = Data.ROBOT_PARTS[part(slot)].get("ammo")
		if a != null:  # (AMMO BANKS: more of every kind)
			ammo[slot] = int(round(a[0] * (1.0 + sum_part_val("ammo_bank", "more"))))
			ammo_w[slot] = float(a[1])
	reweigh()


func reweigh() -> void:
	mass = base_mass
	for id in ammo:
		mass += ammo[id] * (ammo_w[id] if ammo_w.has(id) else (Data.AMMO[id][1] if Data.AMMO.has(id) else 0.0))


## Whether it's any shots left for this (no limit: yes).
func has_ammo(id: String) -> bool:
	return ammo.is_empty() or not ammo.has(id) or ammo[id] > 0


## A shot of this gone (lighter now).
func use_ammo(id: String, n := 1) -> void:
	if ammo.has(id):
		ammo[id] = maxi(0, ammo[id] - n)
		reweigh()


## Where something comes out (a marker on the hub: "muzzle", "lens", "dish",
## "tube_l", "tube_r", "tube_b"); none: the middle of the top.
func muzzle(name: String) -> Vector3:
	var base := Vector3(p.x, height_at(p), p.y)
	var n: Node = _hub.find_child(name, true, false) if _hub else null
	if n:  # (where it is on the hub - an arm's marker, through its joint - the hub turned the way it's facing)
		var at := Vector3.ZERO
		var x: Node = n
		while x != _hub:
			at = (x as Node3D).transform * at
			x = x.get_parent()
		return base + Basis(Vector3.UP, face_yaw) * (at * Data.TOP_SCALE * size)
	return base + Vector3(0, 0.6 * size, 0)


func has_muzzle(name: String) -> bool:
	return _hub != null and _hub.find_child(name, true, false) != null


func _mark(name: String, at: Vector3) -> void:
	var m := Node3D.new()
	m.name = name
	m.position = at
	_hub.add_child(m)


## A mortar tube on the hub, leaning out to its side (0: back) and up.
func _mortar(at: Vector3, side: int, dark: Color, mark: String) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.055
	tube.bottom_radius = 0.065
	tube.height = 0.2
	var tn := _add(tube, at + Vector3(0, 0.08, 0), dark, true)
	var lean := Vector3(side * 0.4, 0.0, 0.0) if side != 0 else Vector3(0, 0, 0.4)
	tn.rotation = Vector3(-lean.z, 0, -lean.x)
	var mouth := CylinderMesh.new()
	mouth.top_radius = 0.04
	mouth.bottom_radius = 0.04
	mouth.height = 0.01
	var mn := _add(mouth, at + Vector3(0, 0.08, 0) + tn.basis.y * 0.1, Color(1.0, 0.55, 0.2))
	mn.rotation = tn.rotation
	_mark(mark, at + Vector3(0, 0.08, 0) + tn.basis.y * 0.12)


## The hub turns to face this way (on the bowl, x/z).
func face(d: Vector2) -> void:
	if d.length() > 0.001:
		face_yaw = atan2(d.x, d.y)


# ── TRUE SIM: a real body the whole fight ────────────────────────────────────

const W_MAX := 50.0  # its spin (radians a second) at its most (its blades move little enough a physics step to hit each other)

## Made a real body: its blades (one solid piece each), its hub, its weight
## disc, its tip (sharp: a point; ball: a ball; flat: a wide pad); dropped in
## from `at`, moving `vel`, spun `frac` of its most.
func go_live(at: Vector3, vel: Vector3, frac: float) -> void:
	if _rb != null:
		return
	live = true
	state = "spinning"
	if _push:
		_push.queue_free()
		_push = null
	var u := Data.TOP_SCALE * size
	_rb = RigidBody3D.new()
	_rb.top_level = true
	_rb.collision_layer = FALLEN_LAYER
	_rb.collision_mask = WORLD_LAYER | FALLEN_LAYER
	_rb.mass = mass
	_rb.continuous_cd = true
	_rb.contact_monitor = true
	_rb.max_contacts_reported = 4
	_rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_rb.center_of_mass = Vector3(0, 0.22 * u, 0)
	_rb.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_rb.angular_damp = {"sharp": 0.03, "ball": 0.05, "flat": 0.09}.get(tip_kind, 0.05)
	var pm := PhysicsMaterial.new()
	pm.friction = {"sharp": 0.12, "ball": 0.3, "flat": 0.7}.get(tip_kind, 0.3)
	pm.bounce = 0.45
	_rb.physics_material_override = pm
	# the blades: each one a solid piece from the hub out to its outline
	var per := TAU / maxf(1.0, _edge_blades)
	var y0 := (0.43 - (0.04 + 0.06 * _edge_thick)) * u
	var y1 := (0.43 + 0.02) * u
	for b in _edge_blades:
		var pts := PackedVector3Array()
		for k in 7:
			var a := per * b + per * k / 6.0
			var r := Shapes.blade_r(_edge_style, float(k) / 6.0, _edge_length) * u
			var dir := Vector3(cos(a), 0, sin(a))
			for y in [y0, y1]:
				pts.append(dir * r + Vector3(0, y, 0))
				pts.append(dir * 0.3 * u + Vector3(0, y, 0))
		var cvx := ConvexPolygonShape3D.new()
		cvx.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = cvx
		_rb.add_child(cs)
	for part in [[0.33 * u, 0.2 * u, 0.45 * u], [0.42 * u, 0.1 * u, 0.29 * u], [0.15 * u, 0.2 * u, 0.14 * u]]:  # the hub, the disc, the tip's cone
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = part[0]
		cyl.height = part[1]
		cs.shape = cyl
		cs.position = Vector3(0, part[2], 0)
		_rb.add_child(cs)
	var foot := CollisionShape3D.new()  # what it spins on
	if tip_kind == "flat":
		var pad := CylinderShape3D.new()
		pad.radius = 0.11 * u
		pad.height = 0.03 * u
		foot.shape = pad
		foot.position = Vector3(0, 0.015 * u, 0)
	else:
		var ball := SphereShape3D.new()
		ball.radius = (0.02 if tip_kind == "sharp" else 0.05) * u
		foot.shape = ball
		foot.position = Vector3(0, ball.radius, 0)
	_rb.add_child(foot)
	add_child(_rb)
	_rb.global_transform = Transform3D(Basis.IDENTITY, at)
	var sc := _tilt.scale
	remove_child(_tilt)
	_rb.add_child(_tilt)
	_tilt.transform = Transform3D(Basis.from_scale(sc), Vector3.ZERO)
	_body.rotation = Vector3.ZERO
	_rb.linear_velocity = vel
	_rb.angular_velocity = Vector3.UP * W_MAX * clampf(frac, 0.05, 1.0) * spin_dir
	_rb.body_entered.connect(_on_hit)


signal clashed(other, at: Vector3)


func _on_hit(other: Node) -> void:
	if other is RigidBody3D and other.get_parent() != null and other.get_parent().get("live"):
		clashed.emit(other.get_parent(), (_rb.global_position + other.global_position) * 0.5)


## Each physics step: kept upright by its spin (a top's spin holds it up -
## the less spin, the less it does: slow, it wobbles and falls), pulled to
## the middle (`pull`); where it is, how fast, how much spin, read back. Out
## over the rim or fallen over: out / toppled.
func live_step(dt: float, pull: float) -> void:
	if _rb == null or state != "spinning":
		return
	var up := _rb.global_basis.y.normalized()
	var w: Vector3 = _rb.angular_velocity
	var w_spin := w.dot(up)
	var frac := clampf(absf(w_spin) / W_MAX, 0.0, 1.0)
	var lean_axis := up.cross(Vector3.UP)
	var lean := asin(clampf(lean_axis.length(), 0.0, 1.0))
	var wobble := w - up * w_spin
	var hold := Data.TRUE_SIM.hold * frac * mass
	_rb.apply_torque(lean_axis.normalized() * lean * hold - wobble * Data.TRUE_SIM.steady * frac * mass if lean_axis.length() > 0.0001 else -wobble * Data.TRUE_SIM.steady * frac * mass)
	var flat_p := Vector2(_rb.global_position.x, _rb.global_position.z)
	if pull > 0.0 and flat_p.length() > 0.1:
		_rb.apply_central_force(-Vector3(flat_p.x, 0, flat_p.y).normalized() * pull * mass)
	p = flat_p
	v = Vector2(_rb.linear_velocity.x, _rb.linear_velocity.z)
	spin = frac * max_spin
	_angle = _rb.global_basis.get_euler().y  # (for where its blades are)
	if flat_p.length() > Data.ARENA_R + 0.35 or _rb.global_position.y < -0.3:
		state = "out"
	elif lean > 1.0 or frac < 0.05:
		spin = 0.0
		state = "toppled"


## The fight's rules changed it (a weapon's hit, a dash, its own recoil, spin
## lost to a shot): the body made to match - its speed, its spin.
func live_apply(v_was: Vector2, spin_was: float) -> void:
	if _rb == null or state != "spinning":
		return
	var dv := v - v_was
	if dv.length() > 0.0001:
		_rb.linear_velocity += Vector3(dv.x, 0, dv.y)
	if spin_was > 0.01 and absf(spin - spin_was) > 0.0001:
		var up := _rb.global_basis.y.normalized()
		var w: Vector3 = _rb.angular_velocity
		var w_spin := w.dot(up)
		_rb.angular_velocity = w + up * w_spin * (spin / spin_was - 1.0)


## Out of spin: it falls over (physics from here).
func topple() -> void:
	if state != "spinning":
		return
	spin = 0.0
	state = "toppled"
	if live:  # (it's a body already: it just falls)
		return
	var lean_dir := Vector3(_tilt.rotation.z, 0, -_tilt.rotation.x)  # the way it leans
	if lean_dir.length() < 0.01:
		lean_dir = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	var axis := Vector3.UP.cross(lean_dir.normalized())
	_become_body(Vector3(v.x, 0, v.y), axis * 3.0 + Vector3.UP * 4.0)


## Knocked out over the rim: thrown up and outward (physics from here).
func fly_out() -> void:
	state = "out"
	if live:
		return
	var out := Vector3(v.x, 0, v.y)
	var axis := Vector3.UP.cross(out.normalized())
	_become_body(out.normalized() * clampf(out.length() * 0.8, 2.6, 4.0) + Vector3(0, 4.5, 0),
		axis * randf_range(2.0, 5.0) + Vector3.UP * minf(spin * 0.45, 20.0))


## From here on physics moves it: a body the shape of a top (a squat
## cylinder on a little tip), at its lean, moving and turning as it was.
func _become_body(vel: Vector3, turn: Vector3) -> void:
	if _rb != null or not is_inside_tree():
		return
	if _push:
		_push.queue_free()
		_push = null
	var u := Data.TOP_SCALE * size
	_rb = RigidBody3D.new()
	_rb.top_level = true
	_rb.collision_layer = FALLEN_LAYER
	_rb.collision_mask = WORLD_LAYER | FALLEN_LAYER | PUSH_LAYER
	_rb.mass = mass
	_rb.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.3
	_rb.physics_material_override = pm
	for part in [[0.5 * u, 0.3 * u, 0.42 * u], [0.13 * u, 0.24 * u, 0.12 * u]]:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = part[0]
		cyl.height = part[1]
		cs.shape = cyl
		cs.position = Vector3(0, part[2], 0)
		_rb.add_child(cs)
	add_child(_rb)
	_rb.global_transform = Transform3D(Basis.from_euler(_tilt.rotation), global_position + Vector3(0, 0.12, 0))
	var sc := _tilt.scale
	remove_child(_tilt)
	_rb.add_child(_tilt)
	_tilt.transform = Transform3D(Basis.from_scale(sc), Vector3.ZERO)
	_rb.linear_velocity = vel
	_rb.angular_velocity = turn
