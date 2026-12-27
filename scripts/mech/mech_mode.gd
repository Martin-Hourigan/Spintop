extends Node3D
## MECH ARENA: build one robot in the garage, buy parts, fight up the
## ELECTRIC ladder, then NUCLEAR.

const D = preload("res://scripts/mech/mech_data.gd")
const Sim = preload("res://scripts/mech/mech_sim.gd")
const Look = preload("res://scripts/mech/mech_look.gd")
const Pal = preload("res://scripts/pal.gd")
const UI = preload("res://scripts/mech/mech_ui.gd")

const PLAYER_COLOR := Color(0.86, 0.62, 0.38)
const BG := Color(0.07, 0.08, 0.12)
const PANEL := Color(0.12, 0.13, 0.18, 0.94)
const EDGE := Color(0.36, 0.4, 0.48)
const TEXT := Color(0.9, 0.86, 0.76)
const DIM := Color(0.55, 0.56, 0.6)
const GOOD := Color(0.55, 0.85, 0.5)
const WARN := Color(0.95, 0.55, 0.4)

static var testing := false

var money := D.START_MONEY
var league := "electric"
var rung := 0
var seed_ := 1
var champion := false
var owned := {"rapid": 1, "fist": 1}
var frames := ["standard"]
var player := {}

var screen := "garage"   # garage / shop / fight / result
var sim: Sim
var speed := 1
var result_t := 0.0
var prize := 0
var shop_scroll := 0

var cam: Camera3D
var arena: Node3D
var stand: Node3D        # the robot on show in the garage
var bot_nodes: Array = []
var fx: Node3D
var ui: Control
var _t := 0.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(BG)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BG
	add_child(env)
	arena = Look.arena()
	add_child(arena)
	fx = Node3D.new()
	add_child(fx)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = UI.new()
	ui.g = self
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	player = _starter()
	_load()
	_dev_args()
	if screen == "garage":
		show_garage()


func _starter() -> Dictionary:
	var parts := {}
	for slot in D.FRAMES.standard.slots:
		parts[slot] = ""
	parts.arm_r = "rapid"
	parts.arm_l = "fist"
	return {"name": "YOU", "frame": "standard", "parts": parts, "blade": "three", "color": PLAYER_COLOR}


func _dev_args() -> void:
	var args := OS.get_cmdline_args()
	if "--nuclear" in args:
		league = "nuclear"
	if "--loaded" in args:  # every part owned and a full robot, for looking at
		for id in D.PARTS:
			owned[id] = 4
		frames = D.FRAMES.keys()
		var r := Sim.rival(league, D.LADDER - 1, 77)
		player.frame = r.frame
		player.parts = r.parts
		money = 999
	for a in args:
		if a.begins_with("--frame="):
			var r := Sim.rival(league, D.LADDER - 1, 5)
			for k in 50:
				r = Sim.rival(league, D.LADDER - 1, 5 + k)
				if r.frame == a.trim_prefix("--frame="):
					break
			player.frame = r.frame
			player.parts = r.parts
	if "--shop" in args:
		screen = "shop"
		show_garage()
	if "--fight" in args:
		start_fight()


# ── Saving ───────────────────────────────────────────────────────────────────

func save_path() -> String:
	return "user://mech_test.json" if testing else "user://mech.json"


func _no_save() -> bool:
	return DisplayServer.get_name() == "headless" or "--shot" in OS.get_cmdline_args()


func save() -> void:
	if _no_save():
		return
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"money": money, "league": league, "rung": rung, "seed": seed_, "champion": champion,
		"owned": owned, "frames": frames, "frame": player.frame, "parts": player.parts}))


func _load() -> void:
	if _no_save() or not FileAccess.file_exists(save_path()):
		seed_ = randi() % 100000
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if typeof(d) != TYPE_DICTIONARY:
		return
	money = int(d.get("money", money))
	league = d.get("league", league)
	rung = int(d.get("rung", 0))
	seed_ = int(d.get("seed", 1))
	champion = d.get("champion", false)
	owned = {}
	for k in d.get("owned", {}):
		if D.PARTS.has(k):
			owned[k] = int(d.owned[k])
	frames = d.get("frames", frames).filter(func(f): return D.FRAMES.has(f))
	if D.FRAMES.has(d.get("frame", "")):
		player.frame = d.frame
		player.parts = {}
		for slot in D.FRAMES[player.frame].slots:
			var id: String = d.get("parts", {}).get(slot, "")
			player.parts[slot] = id if D.PARTS.has(id) else ""


# ── The garage ───────────────────────────────────────────────────────────────

func next_rival() -> Dictionary:
	return Sim.rival(league, rung, seed_)


func show_garage() -> void:
	_clear_bots()
	if stand:
		stand.queue_free()
	stand = Look.robot(player, league)
	add_child(stand)
	stand.position = Vector3(0, 0, 0)
	cam.fov = 38.0
	cam.position = Vector3(0, 1.15, 2.7)
	cam.look_at(Vector3(0, 0.55, 0))
	cam.v_offset = -0.55
	ui.queue_redraw()


## How many of this part are fitted to the robot.
func fitted(id: String) -> int:
	return player.parts.values().count(id)


## The next thing this slot can take: owned, not all fitted elsewhere, and
## within the frame's capacity. Empty is always a choice.
func cycle_slot(slot: String) -> void:
	var now: String = player.parts[slot]
	var opts := [""]
	var free_pts: int = D.FRAMES[player.frame].cap - D.points(player) + (D.PARTS[now].pts if now != "" else 0)
	for id in D.PARTS:
		if not D.fits(id, slot) or owned.get(id, 0) == 0:
			continue
		if id != now and fitted(id) >= owned[id]:
			continue
		if D.PARTS[id].pts > free_pts:
			continue
		opts.append(id)
	var i := opts.find(now)
	player.parts[slot] = opts[(i + 1) % opts.size()]
	save()
	show_garage()


func cycle_frame() -> void:
	var i := frames.find(player.frame)
	set_frame(frames[(i + 1) % frames.size()])


## Changes frame, keeping what still fits; drops parts until it's in capacity.
func set_frame(f: String) -> void:
	var old: Dictionary = player.parts
	player.frame = f
	player.parts = {}
	for slot in D.FRAMES[f].slots:
		var id: String = old.get(slot, "")
		player.parts[slot] = id if D.fits(id, slot) else ""
	var slots: Array = D.FRAMES[f].slots
	var i := slots.size() - 1
	while D.points(player) > D.FRAMES[f].cap and i >= 0:
		player.parts[slots[i]] = ""
		i -= 1
	save()
	show_garage()


func buy(id: String) -> bool:
	var price: int = D.FRAMES[id].price if D.FRAMES.has(id) else D.PARTS[id].price
	if money < price or (D.FRAMES.has(id) and id in frames):
		return false
	money -= price
	if D.FRAMES.has(id):
		frames.append(id)
	else:
		owned[id] = owned.get(id, 0) + 1
	save()
	ui.queue_redraw()
	return true


func shop_items() -> Array:
	var out := []
	for id in D.PARTS:
		out.append(id)
	for f in D.FRAMES:
		if D.FRAMES[f].price > 0:
			out.append(f)
	return out


# ── The fight ────────────────────────────────────────────────────────────────

func start_fight() -> void:
	if stand:
		stand.queue_free()
		stand = null
	_clear_bots()
	sim = Sim.new()
	var r := next_rival()
	sim.setup(player, r, league, seed_ * 31 + rung)
	bot_nodes = [Look.robot(player, league, PLAYER_COLOR.lightened(0.2)), Look.robot(r, league, r.color.lightened(0.25))]
	for n in bot_nodes:
		add_child(n)
	for i in 2:
		Look.pose(bot_nodes[i], sim.bots[i], 0.0)
	cam.fov = 60.0
	cam.v_offset = 0.0
	_follow(1.0)
	screen = "fight"
	result_t = 0.0
	ui.queue_redraw()


## The camera keeps both robots in view, closer when they're close.
func _follow(k: float) -> void:
	var a: Vector2 = sim.bots[0].p
	var b: Vector2 = sim.bots[1].p
	var mid := (a + b) * 0.5
	var w := maxf(4.2, a.distance_to(b) + 2.6)
	var dist := w / 1.155
	var look := Vector3(mid.x, 0.4, mid.y)
	var want := look + Vector3(0, 0.78, 0.62).normalized() * dist
	cam.position = cam.position.lerp(want, k)
	cam.look_at(cam.position - Vector3(0, 0.78, 0.62).normalized())


func _clear_bots() -> void:
	for n in bot_nodes:
		n.queue_free()
	bot_nodes = []
	for c in fx.get_children():
		c.queue_free()


func step_fight(dt: float) -> void:
	if screen != "fight":
		return
	var n := speed * 2
	for i in n:
		sim.step(dt * speed / n)
	if sim.done:
		result_t += dt
		if result_t >= (0.0 if testing or DisplayServer.get_name() == "headless" else 1.6):
			screen = "result"
			var won := sim.winner == 0
			prize = (D.LEAGUES[league].prize + D.LEAGUES[league].step * rung) if won else D.LOSS_PAY
			ui.queue_redraw()


## Pays out and moves the ladder on.
func finish() -> void:
	if screen != "result":
		return
	money += prize
	if sim.winner == 0:
		if rung < D.LADDER - 1:
			rung += 1
		elif league == "electric":
			league = "nuclear"
			rung = 0
		else:
			champion = true
			seed_ += 1
	screen = "garage"
	speed = 1
	save()
	show_garage()


# ── Each frame ───────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	_t += delta
	if screen == "fight":
		step_fight(delta)
	if (screen == "fight" or screen == "result") and sim:
		for i in mini(2, bot_nodes.size()):
			Look.pose(bot_nodes[i], sim.bots[i], delta * speed)
		_draw_fx()
		_follow(minf(1.0, delta * 2.0))
	elif stand:
		var b := _stand_bot()
		Look.pose(stand, b, delta)
	ui.queue_redraw()


var _show: Sim.Bot
func _stand_bot() -> Sim.Bot:
	if _show == null or _show.build != player:
		_show = Sim.Bot.new()
		_show.build = player
		for slot in D.FRAMES[player.frame].slots:
			_show.anim[slot] = 9.0
	_show.face = PI * 0.5 + sin(_t * 0.6) * 0.9
	_show.spin_angle = _t * 3.0
	return _show


func _draw_fx() -> void:
	for c in fx.get_children():
		c.free()
	for s in sim.shots:
		var at := Vector3(s.p.x, 0.62, s.p.y)
		if s.blast > 0.0:
			var mi := Look.add_glow(fx, Look.box(0.08, 0.08, 0.26 if s.kind == "back_missile" else 0.18), Look.CREAM, at)
			mi.rotation.y = Look.yaw(s.v.angle())
			Look.add_glow(fx, Look.box(0.06, 0.06, 0.12), Look.HOT, at + Vector3(-s.v.normalized().x, 0, -s.v.normalized().y) * 0.18).rotation.y = mi.rotation.y
		else:
			var col := Color(1.0, 0.92, 0.6)
			if s.pierce:
				col = Look.PIERCE
			elif s.turn > 0.0:
				col = Look.HOMING
			var mi := Look.add_glow(fx, Look.box(0.06, 0.06, 0.2), col, at)
			mi.rotation.y = Look.yaw(s.v.angle())
	for i in 2:
		var b: Sim.Bot = sim.bots[i]
		for slot in b.wind:
			if b.aim.has(slot):  # a beam warming up: a thin line where it'll go
				var pd: Dictionary = D.PARTS[b.part(slot)]
				var dir: Vector2 = b.aim[slot]
				var mid: Vector2 = b.p + dir * (0.4 + pd.range * 0.5)
				var mi := Look.add_glow(fx, Look.box(0.03, 0.01, pd.range), Look.LENS, Vector3(mid.x, 0.66, mid.y))
				mi.material_override = Look.glow(Look.LENS, 0.45)
				mi.rotation.y = Look.yaw(dir.angle())
	for e in sim.beams:
		var a: Vector2 = e.from
		var z: Vector2 = e.to
		var w: float = 0.09 * (1.0 - e.t / 0.25) + 0.02
		var mid := (a + z) * 0.5
		var mi := Look.add_glow(fx, Look.box(w, w, a.distance_to(z)), Color(1.0, 0.5, 0.45), Vector3(mid.x, 0.66, mid.y))
		mi.rotation.y = Look.yaw((z - a).angle())
		Look.add_glow(fx, Look.box(w * 0.4, w * 0.4, a.distance_to(z)), Color(1.0, 0.95, 0.85), Vector3(mid.x, 0.66, mid.y)).rotation.y = mi.rotation.y
	for e in sim.blasts:
		var f: float = e.t / 0.5
		var mi := Look.add_glow(fx, Look.ball(1.0), Color(1.0, 0.7, 0.35), Vector3(e.p.x, 0.3, e.p.y))
		mi.material_override = Look.glow(Color(1.0, 0.7 - f * 0.3, 0.35), snappedf(1.0 - f, 0.1))
		mi.scale = Vector3.ONE * e.r * (0.4 + 0.6 * f)
	for e in sim.hits:
		var s: float = 0.18 * (1.0 - e.t / 0.3)
		var mi := Look.add_glow(fx, Look.box(s, s, s), Color(1.0, 0.95, 0.7), Vector3(e.p.x, 0.6, e.p.y))
		mi.rotation = Vector3(0.6, 0.8, 0.0)


# ── Taps ─────────────────────────────────────────────────────────────────────

## Taps come as touches (a mouse click is turned into one too).
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not e.pressed:
		tap(e.position)
		get_viewport().set_input_as_handled()


func tap(p: Vector2) -> void:
	match screen:
		"garage":
			var r: Dictionary = ui.garage_rects()
			if r.frame.has_point(p):
				cycle_frame()
			elif r.shop.has_point(p):
				screen = "shop"
			elif r.fight.has_point(p):
				start_fight()
			elif r.menu.has_point(p):
				get_tree().change_scene_to_file("res://scenes/main.tscn")
			else:
				for slot in r.slots:
					if r.slots[slot].has_point(p):
						cycle_slot(slot)
		"shop":
			var r: Dictionary = ui.shop_rects()
			if r.back.has_point(p):
				screen = "garage"
			for id in r.items:
				if r.items[id].has_point(p):
					buy(id)
		"fight":
			if ui.speed_rect().has_point(p):
				speed = {1: 2, 2: 4, 4: 1}[speed]
		"result":
			finish()
	ui.queue_redraw()
