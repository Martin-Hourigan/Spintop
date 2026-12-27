extends Node3D
## SPINTOP (working title): a spinning-top roguelike for the phone.
##
## A run is fights in a row (one top, or a swarm of little ones), shops now
## and then, a boss at the end. Before a fight you see your top - its three
## stats (TIP, WEIGHT, LAUNCH) and its gear slots - and who you're up against.
## Then the LAUNCH: a marker swings round the rim (tap), a power meter goes up
## and down (tap; the gold zone spins it more). After that it's out of your
## hands: the tops spin about the bowl, their gear (missiles, lasers, mines...)
## working by itself. Win: gold and a pick of three upgrades. Lose: a heart.

const Data = preload("res://scripts/data.gd")
const TopScript = preload("res://scripts/top.gd")
const ArenaScript = preload("res://scripts/arena.gd")
const HudScript = preload("res://scripts/hud.gd")
const Update = preload("res://scripts/update.gd")

var arena
var hud
var you  # your top
var foes: Array = []  # theirs this fight
var mode := "menu"  # menu, prefight, workshop, aim, power, clash, fight_end, reward, shop, run_over, champion
var paint := {}  # your top's colours, pattern, icon (kept between runs)
var shape := {}  # its shape: the workshop's steps (kept between runs, fitted to your material)
var shape_before := {}  # ...as it was when the workshop opened (its stats shown against it)
var tab := "shape"  # the workshop's tab: shape or paint
var testing := false  # SETTINGS: testing mode (THE PIT: $100,000, no betting limit, its own save)
var settings_open := false
var material_flash := 0.0  # a step up refused (not enough material): the material flashes
const SAVE := "user://spintop.cfg"
var paused := false
var run_going := false

# the run
var stats := {}
var gear := {}  # id -> level
var slots := 1
var hearts := 3
var gold := 0
var stage := 0  # where in Data.RUN
var dash_lv := 1

# a fight
var aim := 0.0
var power := 0.0
var power_dir := 1.0
var perfect := false
var fight_time := 0.0
var result := ""  # won, out, spin, time
var won := false
var gold_won := 0
var end_wait := 0.0
var bullets: Array = []  # {p, v, team, hit, push, node, life}
var bombs: Array = []  # lobbed missiles: {from, to, t, flight, team, hit, blast, node, mark, gone}
var flashes: Array = []  # beams and blasts fading: {node, life, full, grow, size}
var aiming := ""  # what you're aiming: dash or a gear ("": nothing)
var aim_at := Vector2.ZERO  # where (on the bowl)
var aim_shown := false  # a finger's down: the aim shows
var mines: Array = []  # {p, team, owner, arm, hit, push, node, gone}
var blast_hits_own := true  # a missile's blast hits its own side too
var contacts := 0  # times tops have touched (a count, for checking)
var shot_costs := false  # every shot pushes its top back and costs it spin (THE PIT)
var puffs: Array = []  # a dash's fire and smoke: {node, v, life, grow}
var auto_dash := true  # your top dashes by itself (the ladder: it all plays itself)
var dash_all := false  # every top dashes by itself (THE PIT)
var _pair_wait := {}  # two tops just clashed: a moment before they can again
var _shake := 0.0

# rewards and the shop: offers {kind: stat/gear/slot/heart, id, price, sold}
var offers: Array = []

# updates (phones): the latest release on GitHub, downloaded and handed to the installer
var http: HTTPRequest
var download: HTTPRequest
var update_state := ""
var update_tag := ""
var update_url := ""
var update_page := ""
var update_asked := false
var update_note := 0.0


func _ready() -> void:
	randomize()
	arena = ArenaScript.new()
	add_child(arena)
	arena.build()
	you = TopScript.new()
	add_child(you)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.game = self
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	_load_paint()
	new_run()
	to_menu()
	if FileAccess.file_exists(Update.APK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Update.APK))
	if OS.has_feature("mobile"):
		_check_update()
	_dev_args.call_deferred()


func _dev_args() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size():
		var v: String = args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--stage":
				stage = clampi(int(v), 0, Data.RUN.size() - 1)
				run_going = true
				_to_stage()
			"--gear":  # e.g. missiles,laser:2
				for g in v.split(","):
					var bits := g.split(":")
					gear[bits[0]] = int(bits[1]) if bits.size() > 1 else 1
				slots = maxi(slots, gear.size())
				if mode == "prefight":
					_prefight()
			"--go":  # launch at once
				fight()
				aim = 1.2
				power = 0.9
				launch()
			"--reward":
				run_going = true
				_offer_rewards()
			"--shop":
				run_going = true
				gold = 40
				_open_shop()


# ── The run ──────────────────────────────────────────────────────────────────

func new_run() -> void:
	stats = Data.START_STATS.duplicate()
	gear = Data.START_GEAR.duplicate()
	dash_lv = 1
	slots = Data.SLOTS[0]
	_fit_shape()
	hearts = Data.HEARTS
	gold = 0
	stage = 0
	run_going = false


func node() -> Dictionary:
	return Data.RUN[stage]


## PLAY on the menu: a new run - first, your weapon.
func play() -> void:
	new_run()
	run_going = true
	_pick_weapon()


func _pick_weapon() -> void:
	paused = false
	offers = []
	var choice: Array = Data.WEAPONS.duplicate()
	choice.shuffle()
	for id in choice.slice(0, Data.START_CHOICES):
		offers.append({"kind": "gear", "id": id, "price": 0})
	_prefight_look()
	mode = "start"


## A weapon picked: yours, on to the first fight.
func take_start(i: int) -> void:
	if mode != "start" or i < 0 or i >= offers.size():
		return
	gear = {offers[i].id: 1}
	_to_stage()


## CONTINUE: back where the run was.
func continue_run() -> void:
	if gear.is_empty():
		_pick_weapon()
	else:
		_to_stage()


func _to_stage() -> void:
	paused = false
	if node().kind == "shop":
		_open_shop()
	else:
		_prefight()


## The main menu: tops battling on their own behind it.
func to_menu() -> void:
	mode = "menu"
	paused = false
	_demo_launch()


func _demo_launch() -> void:
	_clear_fight()
	you.setup(Data.player_look({"tip": 4, "material": 3, "launch": 4}, paint), {"rapid": 1, "missiles": 1}, 0)
	var f = _make_foe(["okko", "vex", "bomber", "gunner"].pick_random())
	var a := randf() * TAU
	_launch_top(you, a, 0.8, false)
	_launch_top(f, a + PI, 0.8, false)


## Before a fight: your top in the middle, theirs round the rim.
func _prefight() -> void:
	mode = "prefight"
	_clear_fight()
	you.setup(Data.player_look(stats, paint, shape), gear, 0)
	you.p = Vector2.ZERO
	you.spin = 22.0  # turning slowly: on show
	for id in node().foes:
		_make_foe(id)
	_place_foes(-PI * 0.5)


func _make_foe(id: String):
	var f = TopScript.new()
	add_child(f)
	var d: Dictionary = Data.FOES[id]
	f.setup(d, d.gear, 1, d.name)
	foes.append(f)
	return f


func _place_foes(across: float) -> void:
	var n := foes.size()
	for i in n:
		var a := across - PI + TAU * (i + 1) / (n + 1)  # evenly round the rim (you're at across - PI)
		foes[i].p = Vector2(cos(a), sin(a)) * (Data.ARENA_R - 1.0)
		foes[i].spin = 40.0
		foes[i].state = "idle"


func _clear_fight() -> void:
	for t in tops():
		_unwarn(t)
	for f in foes:
		f.queue_free()
	foes.clear()
	for b in bullets:
		b.node.queue_free()
	bullets.clear()
	for f in puffs:
		f.node.queue_free()
	puffs.clear()
	for b in bombs:
		b.node.queue_free()
		b.mark.queue_free()
	bombs.clear()
	for f in flashes:
		f.node.queue_free()
	flashes.clear()
	aiming = ""
	aim_shown = false
	for m in mines:
		m.node.queue_free()
	mines.clear()
	_pair_wait.clear()


func tops() -> Array:
	return [you] + foes


## FIGHT: the launch.
func fight() -> void:
	if mode != "prefight":
		return
	you.setup(Data.player_look(stats, paint, shape), gear, 0)
	you.dash_lv = dash_lv
	you.charge.dash = you.charge_time("dash")  # it starts empty, charges up
	mode = "aim"
	fight_time = 0.0
	_place_idle()


## Before the launch: every top held up over where it'll land.
func _place_idle() -> void:
	you.p = Vector2(cos(aim), sin(aim)) * (Data.ARENA_R - 0.8)
	you.state = "idle"
	_place_foes(aim + PI)
	var bob := sin(Time.get_ticks_msec() / 300.0) * 0.12
	for t in tops():
		t.hover = Data.HOVER + bob
		t.p = t.p.normalized() * (Data.ARENA_R - 0.8)


## A tap: in AIM, the place is set; in POWER, it's launched; after, on.
func tap() -> void:
	match mode:
		"aim":
			mode = "power"
			power = 0.0
			power_dir = 1.0
		"power":
			launch()
		"fight_end":
			if end_wait > 0.0:
				return
			if won:
				if node().kind == "boss":
					mode = "champion"
					run_going = false
				else:
					_offer_rewards()
			elif hearts <= 0:
				mode = "run_over"
				run_going = false
			else:
				_prefight()
		"run_over", "champion":
			new_run()
			to_menu()


func launch() -> void:
	perfect = power >= Data.PERFECT[0] and power <= Data.PERFECT[1]
	_launch_top(you, aim, power, perfect)
	var n := foes.size()
	for i in n:
		var a := aim + TAU * (i + 1) / (n + 1)
		_launch_top(foes[i], a, randf_range(0.5, 0.95), false)
	for t in tops():  # they drop in
		t.state = "dropping"
		t.hover = Data.HOVER
		t.drop_v = 0.0
		t.drop_wait = 0.0 if t == you else randf_range(0.0, Data.DROP_STAGGER)
	mode = "clash"
	fight_time = 0.0


## Dropping in: falls, lands (sparks, a ring of dust), spins off. Whether any
## are still in the air.
func _drops(dt: float) -> bool:
	var any := false
	for t in tops():
		if t.state != "dropping":
			continue
		any = true
		if t.drop_wait > 0.0:
			t.drop_wait -= dt
			continue
		t.drop_v += Data.DROP_G * dt
		t.hover -= t.drop_v * dt
		if t.hover <= 0.0:
			t.hover = 0.0
			t.state = "spinning"
			var at := _at3(t.p)
			arena.sparks(at, 5.0 if t == you else 3.0)
			_dust(t.p, t.radius() * 1.8)
			if t == you:
				_shake = 0.2
	return any


## A ring of dust spreading out from a point.
func _dust(at: Vector2, size: float) -> void:
	var ring := _area(at, size * 0.3, Color(0.95, 0.92, 0.85, 0.5))
	flashes.append({"node": ring, "life": 0.35, "full": 0.35, "grow": true, "size": size, "at": at})


func _launch_top(t, angle: float, pw: float, perf: bool) -> void:
	t.p = Vector2(cos(angle), sin(angle)) * (Data.ARENA_R - 0.8)
	var along: Vector2 = Vector2(-sin(angle), cos(angle)) * -float(t.spin_dir)  # round the rim, the way it spins
	t.v = along * lerpf(Data.LAUNCH_SPEED[0], Data.LAUNCH_SPEED[1], pw) - t.p.normalized() * 0.6
	t.spin = t.max_spin * lerpf(Data.WEAKEST, 1.0, pw) + (Data.PERFECT_SPIN if perf else 0.0)
	t.max_spin = maxf(t.max_spin, t.spin)
	t.state = "spinning"
	t.hover = 0.0


func pause(on: bool) -> void:
	if mode in ["aim", "power", "clash"]:
		paused = on


## RESTART from the pause panel: the launch again (nothing lost).
func restart() -> void:
	paused = false
	_prefight()
	fight()


# ── Each frame ───────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	update_note -= dt
	material_flash = maxf(0.0, material_flash - dt)
	if paused:
		hud.queue_redraw()
		return
	end_wait = maxf(0.0, end_wait - dt)
	_shake = maxf(0.0, _shake - dt)
	match mode:
		"menu":
			_demo_step(dt)
		"aim":
			aim = wrapf(aim + Data.AIM_SPEED * dt, 0.0, TAU)
			_place_idle()
			you.spin = 12.0
		"power":
			power += power_dir * Data.POWER_SPEED * dt
			if power >= 1.0:
				power = 1.0
				power_dir = -1.0
			elif power <= 0.0:
				power = 0.0
				power_dir = 1.0
			_place_idle()
			you.spin = lerpf(12.0, you.max_spin, power)  # spun up as the meter rises
		"clash":
			dt *= Data.SLOW if aiming != "" else 1.0
			step(dt)
		"fight_end":
			_bullets_step(dt)  # what's in the air flies on
			_bombs_step(dt)
			_flashes_step(dt)
	for t in tops():
		t.show_frame(dt)
	if mode == "clash":  # the camera follows the tops still going
		var pts := []
		for t in tops():
			if t.spinning():
				pts.append(t.p)
		arena.view_points(pts, dt)
	elif mode == "workshop":  # close on your top, up above the panel
		arena.view_at(Vector2(0, 3.1), 7.5, dt)
	else:
		arena.view_all(dt)
	arena.camera.h_offset = sin(Time.get_ticks_msec() * 0.08) * _shake * 0.4
	hud.queue_redraw()


## Behind the menu: the tops battle forever (spin topped up, held in).
func _demo_step(dt: float) -> void:
	for t in tops():
		if not t.spinning():
			_demo_launch()
			return
		t.spin = t.max_spin * 0.8
	_sim(dt, true)
	if bullets.size() + bombs.size() > 30:
		_clear_fight()
		_demo_launch()


## The clash, dt at a time: the tops dropping in, the tops, their gear, how
## it ends (once they're all down).
func step(dt: float) -> void:
	var in_air := _drops(dt)
	_sim(dt, false)
	if in_air:
		return
	fight_time += dt
	_check_end()


func _sim(dt: float, held: bool) -> void:
	var n := 4
	for k in n:
		var h := dt / n
		for t in tops():
			t.step(h)
		for t in tops():
			_rim(t, held)
		for key in _pair_wait.keys():
			_pair_wait[key] -= h
			if _pair_wait[key] <= 0.0:
				_pair_wait.erase(key)
		var all := tops()
		for i in all.size():
			for j in range(i + 1, all.size()):
				_collide(all[i], all[j])
	_gear(dt, held)
	_puffs_step(dt)
	_bullets_step(dt)
	_bombs_step(dt)
	_flashes_step(dt)
	_mines_step(dt)


## At the rim: over it fast enough - out; else it bounces back in.
func _rim(t, held := false) -> void:
	if not t.spinning():
		return
	var r: float = t.p.length()
	var edge: float = Data.ARENA_R - t.radius()
	if r <= edge:
		return
	var n: Vector2 = t.p / r
	var out: float = t.v.dot(n)
	if out > Data.OUT_SPEED and not held:
		t.fly_out()
		return
	t.p = n * edge
	if out > 0.0:
		t.v -= n * out * 1.5


## Two tops touching: pushed apart, and if they're closing - a clash: thrown
## apart (harder the more spin, blades hit harder), spin lost (less with a
## guard, more against a heavier top).
func _collide(a, b) -> void:
	if not a.spinning() or not b.spinning():
		return
	var c := _contact(a, b)
	if c.is_empty():
		return
	contacts += 1
	var n: Vector2 = c.n  # (pushes a away from b)
	a.p += n * c.depth * b.mass / (a.mass + b.mass)
	b.p -= n * c.depth * a.mass / (a.mass + b.mass)
	var closing: float = -(a.v - b.v).dot(n)
	var key := "%d:%d" % [a.get_instance_id(), b.get_instance_id()]
	if closing <= 0.0 or _pair_wait.has(key):
		return
	_pair_wait[key] = 0.08
	var e := 0.6
	var j: float = (1.0 + e) * closing / (1.0 / a.mass + 1.0 / b.mass)
	a.v += n * j / a.mass
	b.v -= n * j / b.mass
	var against: float = Data.OPPOSITE_SPIN if a.spin_dir != b.spin_dir else 1.0  # spinning opposite ways: harder
	var edge_a: float = 0.6 + 1.2 * c.steep_a  # a blade's edge hitting head-on: hard; a round lobe: a glance
	var edge_b: float = 0.6 + 1.2 * c.steep_b
	var kick_a: float = (1.6 + 4.4 * b.atk * b.spin / b.max_spin) * sqrt(b.mass) / a.mass * against * edge_b
	var kick_b: float = (1.6 + 4.4 * a.atk * a.spin / a.max_spin) * sqrt(a.mass) / b.mass * against * edge_a
	a.v += n * kick_a * a.steady
	b.v -= n * kick_b * b.steady
	# each is carried along the way the other's blades are moving where they touched (a spin's sideways knock)
	var q: Vector2 = c.point
	var surf_a: Vector2 = a.turn_rate() * Vector2((q - a.p).y, -(q - a.p).x)
	var surf_b: Vector2 = b.turn_rate() * Vector2((q - b.p).y, -(q - b.p).x)
	if surf_b.length() > 0.01:
		a.v += surf_b.normalized() * Data.SPIN_GRAB * j * (b.spin / b.max_spin) / a.mass
	if surf_a.length() > 0.01:
		b.v += surf_a.normalized() * Data.SPIN_GRAB * j * (a.spin / a.max_spin) / b.mass
	var hard := closing + (kick_a + kick_b) * 0.5
	_hurt(a, (1.5 + hard * 1.4) * b.atk * sqrt(b.mass / a.mass) * against * edge_b)
	_hurt(b, (1.5 + hard * 1.4) * a.atk * sqrt(a.mass / b.mass) * against * edge_a)
	arena.sparks(_at3(q), hard)
	if a == you or b == you:
		_shake = clampf(hard * 0.05, 0.0, 0.25)


## Where two tops' shapes meet, if they do: their blade outlines as they're
## turned right now, shape against shape - each one's outline (round where
## it faces the other) tested inside the other's - the deepest point in.
## If their blade bands miss each other up and down (one leaning, higher on
## the slope), only their bodies underneath can meet. {depth, point, n (out
## from b, towards a), steep_a, steep_b}; none: {}.
func _contact(a, b) -> Dictionary:
	var d: Vector2 = b.p - a.p
	var dist := d.length()
	if dist >= a.edge_max + b.edge_max or dist < 0.001:
		return {}
	var dir := d / dist
	var band_a: Vector2 = a.ring_band(dir)
	var band_b: Vector2 = b.ring_band(-dir)
	if absf(band_a.x - band_b.x) > band_a.y + band_b.y:  # blades pass over / under: only the bodies
		var touch: float = a.core_radius() + b.core_radius()
		if dist >= touch:
			return {}
		return {"depth": touch - dist, "point": a.p + dir * a.core_radius(), "n": -dir, "steep_a": 0.0, "steep_b": 0.0}
	var best := {}
	var deepest := 0.0
	for pass_i in 2:
		var x = a if pass_i == 0 else b  # its outline's points...
		var y = b if pass_i == 0 else a  # ...inside this one's?
		var toward := atan2((y.p - x.p).y, (y.p - x.p).x)
		for k in range(-12, 13):
			var ang := toward + k * 0.1
			var q: Vector2 = x.p + Vector2(cos(ang), sin(ang)) * x.edge(ang)
			var rel: Vector2 = q - y.p
			var at := atan2(rel.y, rel.x)
			var depth: float = y.edge(at) - rel.length()
			if depth > deepest:
				deepest = depth
				var out: Vector2 = y.outline_normal(at)  # (out of y, there)
				best = {"depth": depth, "point": q,
					"n": out if pass_i == 0 else -out,
					"steep_a": x.edge_steep(ang) if pass_i == 0 else y.edge_steep(at),
					"steep_b": y.edge_steep(at) if pass_i == 0 else x.edge_steep(ang)}
	return best


## Spin lost to a hit (a guard blocks some).
func _hurt(t, amount: float, pierce := false) -> void:
	t.spin = maxf(0.0, t.spin - amount * (1.0 - (0.0 if pierce else t.guard)))
	if t.spin <= 0.0 and t.spinning():
		t.topple()


func _at3(p: Vector2) -> Vector3:
	return Vector3(p.x, you.height_at(p), p.y)


## Where a laser from a, along d, stops (the rim).
func _beam_end(a: Vector2, d: Vector2) -> Vector2:
	return _to_rim(a, d)


## Whether a point's well outside the arena (shots there are gone).
func _outside(q: Vector2) -> bool:
	return q.length() > Data.ARENA_R + 1.0


## A point kept inside the arena (`by` in from its edge).
func _keep_in(at: Vector2, by: float) -> Vector2:
	if at.length() > Data.ARENA_R - by:
		at = at.normalized() * (Data.ARENA_R - by)
	return at


func _blast_of(t) -> float:
	return Data.gear_val("missiles", "blast", t.lv("missiles"))


func _enemies_of(team: int) -> Array:
	return tops().filter(func(o): return o.team != team and o.spinning())


func _nearest(at: Vector2, list: Array):
	var best = null
	var bd := INF
	for o in list:
		var dd: float = o.p.distance_to(at)
		if dd < bd:
			bd = dd
			best = o
	return best


## Every top's gear: charging; theirs aimed at you and fired when ready (a
## laser after its warning line); mines dropped; magnets pulling. Yours waits
## for you to aim it (behind the menu both sides fire by themselves).
func _gear(dt: float, auto_all := false) -> void:
	for t in tops():
		if not t.spinning():
			_unwarn(t)
			continue
		t.recharge(dt)
		var enemies := _enemies_of(t.team)
		if enemies.is_empty():
			continue
		_think(t, enemies, dt)  # every top's gear fires by itself (yours too)
		if t.lv("mines") > 0:
			t.mine_wait -= dt
			if t.mine_wait <= 0.0:
				t.mine_wait = Data.gear_val("mines", "every", t.lv("mines"))
				_drop_mine(t)
		if t.lv("magnet") > 0:
			var o = _nearest(t.p, enemies)
			var d: Vector2 = t.p - o.p
			if d.length() < Data.GEAR.magnet.range and d.length() > 0.01:
				o.v += d.normalized() * Data.gear_val("magnet", "pull", t.lv("magnet")) * dt / o.mass


## A top firing by itself: at the nearest of the other side, a moment after
## its gear's ready; a laser warns first (a line), then fires along it.
func _think(t, enemies: Array, dt: float) -> void:
	if not t.robot.is_empty():
		_robot_think(t, enemies, dt)
		return
	var target = _target_of(t, enemies)
	if t.warn.is_empty() and target != null:
		t.face(target.p - t.p)  # its hub keeps on its target
	if not t.warn.is_empty():
		t.warn.time -= dt
		_show_warn(t)
		if t.warn.time <= 0.0:
			var dir: Vector2 = t.warn.dir
			var which: String = t.warn.get("id", "laser")
			_unwarn(t)
			if which == "chain":
				_chain(t, dir)
			else:
				_laser(t, dir)
			if shot_costs:
				t.v -= dir * Data.RECOIL.get(which, 0.3) / t.mass
				t.spin = maxf(1.0, t.spin - Data.SHOT_SPIN.get(which, 1.0))
		return
	if (t == you or dash_all) and auto_dash and t.ready("dash") and _auto_dash(t, enemies):
		return
	t.aim_wait -= dt
	if t.aim_wait > 0.0 or not can_fire(t):
		return
	for id in Data.AIMED:
		if t.ready(id) and t.has_ammo(id):
			t.aim_wait = randf_range(0.3, 1.0)
			match id:
				"rapid", "seekers":
					use(t, id, target.p + target.v * 0.15)
				"laser", "chain":  # a warning line first
					t.warn = {"dir": (target.p - t.p).normalized(), "time": Data.GEAR[id].warn, "id": id}
					t.face(t.warn.dir)
					t.charge[id] = t.charge_time(id)
				_:
					use(t, id, target.p, target)
			return


## A robot: its melee arms swing at whatever's in reach (its target first)
## as soon as they're ready; the rest fire at its target a moment after
## they're ready (a laser warns first) - one at a time.
func _robot_think(t, enemies: Array, dt: float) -> void:
	var target = _target_of(t, enemies)
	if target == null:
		return
	for slot in t.robot_slots():
		if Data.ROBOT_PARTS[t.part(slot)].kind == "melee" and t.ready(slot):
			var o = target if in_reach(t, target, slot) else null
			if o == null:
				for e in enemies:
					if in_reach(t, e, slot):
						o = e
						break
			if o != null:
				_swing(t, slot, o)
	if not t.warn.is_empty():
		t.warn.time -= dt
		_show_warn(t)
		if t.warn.time <= 0.0:
			var dir: Vector2 = t.warn.dir
			var slot: String = t.warn.slot
			_unwarn(t)
			t.swing[slot] = 1.0
			_laser(t, dir, "laser", t.part_val(slot, "hit"), slot)
			_kick(t, slot, dir)
		return
	for slot in t.robot_slots():  # BOOSTERS: out of a blast's way, or a burst at its target
		if t.part(slot) == "booster" and t.ready(slot) and _boost(t, slot, target):
			break
	t.face(target.p - t.p)
	t.aim_wait -= dt
	if t.aim_wait > 0.0 or not can_fire(t):
		return
	for slot in t.robot_slots():
		var g: Dictionary = Data.ROBOT_PARTS[t.part(slot)]
		if not g.kind in ["shot", "beam", "rocket", "lob"] or not t.ready(slot) or not t.has_ammo(slot):
			continue
		t.aim_wait = randf_range(0.3, 1.0) * (t.best_part_val("sensor", "aim") if t.has_part("sensor") else 1.0)
		if g.kind == "beam":  # a warning line first
			t.warn = {"dir": (target.p - t.p).normalized(), "time": g.warn, "slot": slot}
			t.face(t.warn.dir)
			t.charge[slot] = t.part_charge(slot)
		else:
			robot_fire(t, slot, target)
		return


## A BOOSTER's burst: away from a missile about to land on it, else (now and
## then) at its target to ram it. Whether it went.
func _boost(t, slot: String, target) -> bool:
	var dir := Vector2.ZERO
	for b in bombs:
		if b.team != t.team and b.t > 0.3 and t.p.distance_to(b.to) < b.blast + t.radius():
			dir = (t.p - b.to).normalized() if t.p.distance_to(b.to) > 0.05 else Vector2.RIGHT.rotated(randf() * TAU)
			break
	if dir == Vector2.ZERO:
		var dist: float = target.p.distance_to(t.p)
		if dist < 1.5 or dist > 5.0 or randf() > 0.3:
			return false
		dir = (target.p + target.v * 0.3 - t.p).normalized()
	t.charge[slot] = t.part_charge(slot)
	t.swing[slot] = 1.0
	t.v = dir * t.part_val(slot, "speed")
	t.spin = maxf(1.0, t.spin - t.part_val(slot, "spin"))
	_rocket(t, dir)
	return true


## Whether a robot's melee arm reaches a top (past the edges of both).
func in_reach(t, o, slot: String) -> bool:
	return o.spinning() and t.p.distance_to(o.p) - t.radius() - o.radius() < t.part_val(slot, "reach")


## A melee arm swings: it hits, knocks the top away.
func _swing(t, slot: String, o) -> void:
	t.charge[slot] = t.part_charge(slot)
	t.swing[slot] = 1.0
	var d: Vector2 = o.p - t.p
	var dir := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
	t.face(dir)
	_hurt(o, t.part_val(slot, "hit"))
	o.v += dir * t.part_val(slot, "push") / o.mass
	arena.sparks(_at3(o.p) + Vector3(0, 0.5, 0), 1.5)
	_kick(t, slot, dir)


## A robot's shot, rockets or missile out of a slot, at a top.
func robot_fire(t, slot: String, target) -> void:
	if not t.ready(slot) or not t.has_ammo(slot):
		return
	var id: String = t.part(slot)
	var g: Dictionary = Data.ROBOT_PARTS[id]
	t.charge[slot] = t.part_charge(slot)
	t.swing[slot] = 1.0
	var mouth: Vector3 = t.muzzle(slot)
	var from := Vector2(mouth.x, mouth.z)
	var at: Vector2 = target.p
	match g.kind:
		"shot":  # (a SENSOR: leads its target more; HOMING AMMO: rocket-powered, turning after it; PIERCING AMMO: through defences)
			at = target.p + target.v * 0.15 * (t.best_part_val("sensor", "lead") if t.has_part("sensor") else 1.0)
			var shots := mini(int(t.part_val(slot, "shots")), int(t.ammo.get(slot, 99)))
			var dir0: Vector2 = (at - from).normalized()
			var homing: bool = t.has_part("homing_ammo")
			for k in shots:
				var bd := dir0.rotated(randf_range(-0.05, 0.05))
				_bullet(t, from - bd * k * 0.6, bd, t.part_val(slot, "hit"), "homing" if homing else "rapid", target)
				if homing:
					bullets[-1].turn = t.best_part_val("homing_ammo", "turn")
				bullets[-1].pierce = t.has_part("piercing_ammo")
			t.use_ammo(slot, shots - 1)
		"rocket":  # straight at where it's going, no steering
			at = target.p + target.v * 0.3
			_rocket_shot(t, from, at, slot)
		"lob":  # (the back missile: where it'll be by the time it lands)
			if g.get("lead", false):
				at = target.p + target.v * g.flight
			_lob_part(t, at, slot, target, from)
	t.use_ammo(slot)
	var d: Vector2 = at - t.p
	var dir := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
	t.face(dir)
	_kick(t, slot, dir)
	if shot_costs and slot.begins_with("sh_"):  # (a shoulder's missile shoves it sideways)
		t.v += Vector2(-dir.y, dir.x) * (-1.0 if slot == "sh_l" else 1.0) * 0.35 / t.mass


## Using a slot pushes a robot back and costs it spin (THE PIT).
func _kick(t, slot: String, dir: Vector2) -> void:
	if shot_costs:
		t.v -= dir * t.part_val(slot, "recoil") / t.mass
		t.spin = maxf(1.0, t.spin - t.part_val(slot, "spin"))


## ROCKETS: a little rocket flying straight to a spot, blowing up there or on
## the first top of another side it meets.
func _rocket_shot(t, from: Vector2, at: Vector2, slot: String) -> void:
	var d := at - from
	var dir := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
	var speed: float = t.part_val(slot, "speed")
	var mi := _missile(Color(1.0, 0.6, 0.25))
	mi.basis = Basis(Quaternion(Vector3.UP, Vector3(dir.x, 0, dir.y))).scaled(Vector3.ONE * 0.45)
	arena.add_child(mi)
	mi.position = _at3(from) + Vector3(0, 0.6, 0)
	bullets.append({"p": from, "v": dir * speed, "team": t.team, "hit": t.part_val(slot, "hit"), "push": t.part_val(slot, "push"), "node": mi,
		"life": clampf(d.length() / speed, 0.15, 2.0), "turn": 0.0, "target": null, "blast": t.part_val(slot, "blast")})


## A robot's missile lobbed out of a slot (shoulder: turns a little after its
## target; back: bigger).
func _lob_part(t, at: Vector2, slot: String, target, from: Vector2) -> void:
	at = _keep_in(at, 0.2)
	var g: Dictionary = Data.ROBOT_PARTS[t.part(slot)]
	var blast: float = t.part_val(slot, "blast")
	var mi := _missile(Color(1.0, 0.55, 0.2) if t.team == 0 else Color(1.0, 0.3, 0.3))
	arena.add_child(mi)
	var mark := _orb(at, blast, Color(1.0, 0.5, 0.2, 0.22) if t.team == 0 else Color(1.0, 0.15, 0.15, 0.28))
	bombs.append({"from": from, "to": at, "t": 0.0, "flight": g.flight, "team": t.team, "id": t.part(slot), "target": target,
		"hit": t.part_val(slot, "hit"), "blast": blast, "node": mi, "mark": mark, "gone": false, "zap": 0.0, "zap_wait": 0.0,
		"chase": float(g.get("chase", 0.0)) * (t.best_part_val("radar", "chase") if t.has_part("radar") else 1.0), "push": float(g.push), "scale": 1.5 if slot == "back" else 1.0})
	_bombs_step(0.0)


## A blast: every top in it (its own side too, if blasts hit their own) loses
## spin and is thrown out from the middle.
func _explode(at: Vector2, team: int, hit: float, blast: float, push: float) -> void:
	for o in tops():
		if not o.spinning():
			continue
		var d: Vector2 = o.p - at
		if (o.team != team or blast_hits_own) and in_blast(o, at, blast):
			_hurt(o, hit)
			var away: Vector2 = d.normalized() if d.length() > 0.05 else Vector2.RIGHT.rotated(randf() * TAU)
			o.v += away * push / o.mass
	arena.sparks(_at3(at), 6.0)
	var ball := _orb(at, blast, Color(1.0, 0.75, 0.3, 0.6))
	ball.scale = Vector3.ONE * 0.3
	flashes.append({"node": ball, "life": 0.3, "full": 0.3, "grow": true, "size": blast, "orb": true})
	_shake = 0.2


## What a top fires at (and its hub tracks): the nearest.
func _target_of(t, enemies: Array):
	return _nearest(t.p, enemies)


## Whether a top may fire now (THE PIT: the one you backed waits for FIRE).
func can_fire(_t) -> bool:
	return true


## Your top dashing by itself: out of a missile's blast or a laser's line
## coming its way; else now and then at the nearest one, to ram it. Whether
## it did.
func _auto_dash(t, enemies: Array) -> bool:
	for b in bombs:
		if b.team != t.team and b.t > 0.35 and t.p.distance_to(b.to) < b.blast + t.radius():
			var away: Vector2 = (t.p - b.to).normalized() if t.p.distance_to(b.to) > 0.05 else Vector2.RIGHT.rotated(randf() * TAU)
			use(t, "dash", t.p + away * 3.0)
			return true
	for o in enemies:
		if o.warn.is_empty():
			continue
		var d: Vector2 = o.warn.dir
		var rel: Vector2 = t.p - o.p
		var side := rel.cross(d)
		if rel.dot(d) > 0.0 and absf(side) < t.radius() + 0.4:
			var out := Vector2(-d.y, d.x) * (-1.0 if side > 0.0 else 1.0)
			use(t, "dash", t.p + out * 3.0)
			return true
	var near = _nearest(t.p, enemies)
	var dist: float = near.p.distance_to(t.p)
	if dist > 1.6 and dist < 5.0 and randf() < 0.02:
		use(t, "dash", near.p + near.v * 0.3)
		return true
	return false


## A laser's warning: a thin red line from it, the way it'll fire.
func _show_warn(t) -> void:
	if not t.warn.has("node"):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1, 0.03, 0.06)
		mi.mesh = bm
		mi.material_override = _glow(Color(1.0, 0.2, 0.2, 0.5))
		arena.add_child(mi)
		t.warn.node = mi
	var a: Vector2 = t.p
	var b: Vector2 = _beam_end(a, t.warn.dir)
	_place_beam(t.warn.node, a, b, 0.9 * t.size)
	t.warn.node.visible = int(Time.get_ticks_msec() / 80) % 2 == 0


func _unwarn(t) -> void:
	if t.warn.has("node"):
		t.warn.node.queue_free()
	t.warn = {}


func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## A box mesh stretched from a to b (on the bowl), at a height.
## From h over the bowl at a to h over it at b (the bowl curves up, so the
## straight line between stays above it).
func _place_beam(mi: MeshInstance3D, a: Vector2, b: Vector2, h: float) -> void:
	var a3 := _at3(a) + Vector3(0, h, 0)
	var b3 := _at3(b) + Vector3(0, h, 0)
	var d := b3 - a3
	if d.length() < 0.01:
		return
	var x := d.normalized()
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	mi.transform = Transform3D(Basis(x * d.length(), y, z), (a3 + b3) * 0.5)


## A flat patch on the bowl's surface (following its curve, not cutting into
## it): a disc round a point, out to a radius (clipped at the rim).
func _area_mesh(center: Vector2, radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 5
	var segs := 36
	var pt := func(r: float, a: float) -> Vector3:
		var q: Vector2 = center + Vector2(cos(a), sin(a)) * r
		q = _keep_in(q, 0.05)
		return Vector3(q.x, you.height_at(q) + 0.05, q.y)
	for i in rings:
		for j in segs:
			var r0 := radius * i / rings
			var r1 := radius * (i + 1) / rings
			var a0 := TAU * j / segs
			var a1 := TAU * (j + 1) / segs
			var q := [pt.call(r0, a0), pt.call(r1, a0), pt.call(r1, a1), pt.call(r0, a1)]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.add_vertex(q[k])
	return st.commit()


## A missile: a round body, a pointed nose, four fins (pointing along +Y).
func _missile(col: Color) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.08
	cap.height = 0.36
	body.mesh = cap
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.85, 0.86, 0.9)
	bm.metallic = 0.4
	bm.roughness = 0.35
	body.material_override = bm
	root.add_child(body)
	var nose := MeshInstance3D.new()
	var nc := CylinderMesh.new()
	nc.top_radius = 0.0
	nc.bottom_radius = 0.075
	nc.height = 0.14
	nose.mesh = nc
	nose.material_override = _glow(col)
	nose.position = Vector3(0, 0.2, 0)
	root.add_child(nose)
	for k in 4:
		var fin := MeshInstance3D.new()
		var fm := PrismMesh.new()
		fm.size = Vector3(0.12, 0.12, 0.015)
		fin.mesh = fm
		fin.material_override = _glow(col)
		var fa := TAU * k / 4.0
		fin.position = Vector3(cos(fa) * 0.09, -0.12, sin(fa) * 0.09)
		fin.rotation.y = -fa
		root.add_child(fin)
	return root


## A missile's blast: an orb round where it lands (on the bowl). A see-through
## ball; the bowl hides the half under it.
func _orb(at: Vector2, radius: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	mi.mesh = sm
	var m := _glow(col)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = _at3(at)
	arena.add_child(mi)
	return mi


## Whether a top's inside a blast orb round a point on the bowl (from the
## middle of its body, so height counts).
func in_blast(o, at: Vector2, radius: float) -> bool:
	var body := _at3(o.p) + Vector3(0, 0.35 * Data.TOP_SCALE * o.size, 0)
	return body.distance_to(_at3(at)) < radius + o.radius() * 0.5


func _area(center: Vector2, radius: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _area_mesh(center, radius)
	var m := _glow(col)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	return mi


## From a, along d, to the rim.
static func _to_rim(a: Vector2, d: Vector2) -> Vector2:
	var ad := a.dot(d)
	var s := -ad + sqrt(maxf(0.0, ad * ad - (a.length_squared() - Data.ARENA_R * Data.ARENA_R)))
	return a + d * s


static func _seg_dist(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var k := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return q.distance_to(a + ab * k)


# ── Yours: DASH and aimed gear ───────────────────────────────────────────────

## What you can use in the clash, in order: DASH, then your aimed gear.
func actions() -> Array:
	var out := ["dash"]
	for id in Data.AIMED:
		if gear.has(id):
			out.append(id)
	return out


## Tap DASH or a ready gear: aim it (time slows). Tap it again: don't.
func start_aim(id: String) -> void:
	if mode != "clash" or not you.ready(id):
		return
	aiming = "" if aiming == id else id
	aim_shown = false


## A finger down / moving while aiming: where it's aimed.
func aim_to(at: Vector2) -> void:
	if aiming != "":
		aim_at = at
		aim_shown = true


## The finger up: used there.
func release_aim(at: Vector2) -> void:
	if aiming == "" or not you.ready(aiming):
		aiming = ""
		return
	var id := aiming
	aiming = ""
	aim_shown = false
	use(you, id, at)


## Where a point on the screen is on the bowl.
func bowl_point(screen: Vector2) -> Vector2:
	var cam: Camera3D = arena.camera
	var o := cam.project_ray_origin(screen)
	var n := cam.project_ray_normal(screen)
	if absf(n.y) < 0.001:
		return Vector2.ZERO
	var k := (0.3 - o.y) / n.y
	var hit := o + n * k
	return Vector2(hit.x, hit.z)


## A top uses DASH or aimed gear at a point: dashes there, fires a burst, a
## beam, or lobs a missile.
func use(t, id: String, at: Vector2, target = null) -> void:
	if not t.ready(id) or not t.has_ammo(id):
		return
	t.charge[id] = t.charge_time(id)
	var d: Vector2 = at - t.p
	if d.length() < 0.01:
		d = Vector2.RIGHT
	var dir := d.normalized()
	if id != "dash":
		t.face(dir)  # its hub turns to where it fires
	var side := 0  # (a missile from a side tube shoves the top sideways)
	match id:
		"dash":
			t.v = dir * Data.DASH.speed[t.dash_lv - 1]
			t.spin = maxf(1.0, t.spin - Data.DASH.spin)
			_rocket(t, dir)
		"rapid", "homing", "seekers":  # a burst of shots out of the gun (homing: off the dish) - curving after their target
			var out: Vector3 = t.muzzle("dish" if id == "homing" else "muzzle")
			var from := Vector2(out.x, out.z)
			var shots := int(Data.gear_val(id, "shots", t.lv(id)))
			if not t.ammo.is_empty() and t.ammo.has(id):
				shots = mini(shots, t.ammo[id])
			for k in shots:
				var bd := dir.rotated(randf_range(-0.05, 0.05) + (k - 0.5) * (0.35 if id == "homing" else 0.0))
				_bullet(t, from - bd * k * 0.6, bd, Data.gear_val(id, "hit", t.lv(id)), id, target)
			t.use_ammo(id, shots - 1)
		"laser":
			_laser(t, dir)
		"chain":
			_chain(t, dir)
		"pulse":
			_laser(t, dir, "pulse")
		"missiles", "hunters", "skylaser":  # out of a tube - left, then right
			side = -1 if t.get_meta("tube", 1) > 0 else 1
			t.set_meta("tube", side)
			var mouth: Vector3 = t.muzzle("tube_l" if side < 0 else "tube_r")
			_lob(t, at, id, target, Vector2(mouth.x, mouth.z))
		"barrage":  # one out of each tube, round the spot
			var tubes := ["tube_l", "tube_r", "tube_b"]
			var salvo := mini(3, t.ammo.get(id, 3)) if not t.ammo.is_empty() else 3
			for k in salvo:
				var off := Vector2.ZERO if k == 0 else Vector2(1.1, 0).rotated(TAU * k / 3.0 + randf())
				var m3: Vector3 = t.muzzle(tubes[k])
				_lob(t, at + off, id, target, Vector2(m3.x, m3.z))
			t.use_ammo(id, salvo - 1)
	if id == "dash":
		return
	t.use_ammo(id)
	if shot_costs:  # every shot pushes it back and costs it spin
		t.v -= dir * Data.RECOIL.get(id, 0.2) / t.mass
		if side != 0:
			t.v += Vector2(-dir.y, dir.x) * side * 0.35 / t.mass
		t.spin = maxf(1.0, t.spin - Data.SHOT_SPIN.get(id, 0.5))


## A dash: a burst of fire and smoke out the back.
func _rocket(t, dir: Vector2) -> void:
	var at3: Vector3 = _at3(t.p) + Vector3(0, 0.4 * t.size, 0)
	for k in 12:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.06, 0.12)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 6
		sm.rings = 3
		mi.mesh = sm
		var fire := k < 7
		mi.material_override = _glow(Color(1.0, randf_range(0.45, 0.8), 0.15) if fire else Color(0.55, 0.55, 0.58, 0.7))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = at3 - Vector3(dir.x, 0, dir.y) * t.radius()
		arena.add_child(mi)
		var back := -Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, randf_range(-0.5, 0.5)) * randf_range(2.0, 4.5)
		puffs.append({"node": mi, "v": back + Vector3(0, randf_range(0.2, 1.2), 0), "life": randf_range(0.25, 0.5), "grow": not fire})


func _puffs_step(dt: float) -> void:
	for f in puffs:
		f.life -= dt
		f.node.position += f.v * dt
		f.v *= exp(-3.0 * dt)
		if f.grow:
			f.node.scale *= 1.0 + dt * 2.5
		if f.life <= 0.0:
			f.node.queue_free()
	puffs = puffs.filter(func(f): return f.life > 0.0)


func _bullet(t, at: Vector2, dir: Vector2, hit: float, id := "rapid", target = null) -> void:
	var g: Dictionary = Data.GEAR[id]
	var homing: bool = g.has("turn")
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()  # a round slug, pointing the way it flies
	cm.radius = 0.06 if id == "homing" else 0.045
	cm.height = 0.24 if id == "homing" else 0.3
	cm.radial_segments = 8
	cm.rings = 2
	mi.mesh = cm
	mi.material_override = _glow(Color(0.45, 0.9, 1.0) if homing else Color(1.0, 0.9, 0.5))
	mi.basis = Basis(Quaternion(Vector3.UP, Vector3(dir.x, 0, dir.y)))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mi)
	mi.position = _at3(at) + Vector3(0, 0.6, 0)
	bullets.append({"p": at, "v": dir * g.speed, "team": t.team, "hit": hit, "push": g.push, "node": mi,
		"life": 2.5 if homing else 1.5, "turn": g.get("turn", 0.0), "target": target})


## Bullets fly straight and hit the first top of the other side they touch.
func _bullets_step(dt: float) -> void:
	for b in bullets:
		b.life -= dt
		if b.turn > 0.0:  # homing: turning after its target (or the nearest, if that's gone)
			if b.target == null or not is_instance_valid(b.target) or not b.target.spinning():
				b.target = _nearest(b.p, _enemies_of(b.team))
			if b.target != null:
				var speed: float = b.v.length()
				b.v = b.v.lerp((b.target.p - b.p).normalized() * speed, clampf(b.turn * dt, 0.0, 1.0)).normalized() * speed
				b.node.basis = Basis(Quaternion(Vector3.UP, Vector3(b.v.x, 0, b.v.y).normalized()))
		b.p += b.v * dt
		b.node.position = _at3(b.p) + Vector3(0, 0.6, 0)
		for o in tops():
			if o.team != b.team and o.spinning() and o.p.distance_to(b.p) < o.radius():
				if b.get("blast", 0.0) <= 0.0 and not b.get("pierce", false) and not o.robot.is_empty() and o.shield_blocks(b.v):
					arena.sparks(_at3(b.p) + Vector3(0, 0.5, 0), 1.2)  # (a SHIELD: stopped)
				elif b.get("blast", 0.0) <= 0.0:
					_hurt(o, b.hit, b.get("pierce", false))
					o.v += b.v.normalized() * b.push / o.mass
					arena.sparks(_at3(b.p), 0.8)
				b.life = 0.0
				break
		if _outside(b.p):
			b.life = 0.0
		if b.life <= 0.0:
			if b.get("blast", 0.0) > 0.0 and not _outside(b.p):  # a rocket: it blows up
				_explode(b.p, b.team, b.hit, b.blast, b.push)
			b.node.queue_free()
	bullets = bullets.filter(func(b): return b.life > 0.0)


## A laser: a beam from the top to the rim; every top of the other side across
## it loses spin and is pushed along it.
func _laser(t, dir: Vector2, id := "laser", hit := -1.0, mark := "lens") -> Array:
	var g: Dictionary = Data.GEAR[id]
	var lens: Vector3 = t.muzzle(mark)
	var a: Vector2 = Vector2(lens.x, lens.z) if t.has_muzzle(mark) else t.p + dir * Data.TOP_R * t.size
	var b := _beam_end(t.p, dir)
	if hit < 0.0:
		hit = Data.gear_val(id, "hit", t.lv(id))
	var hits := []
	for o in tops():
		if o.team != t.team and o.spinning() and _seg_dist(o.p, a, b) < o.radius() + g.width * 0.5:
			var pierce: bool = not t.robot.is_empty() and t.has_part("piercing_ammo")
			if not pierce and not o.robot.is_empty() and o.shield_blocks(dir):
				arena.sparks(_at3(o.p) + Vector3(0, 0.5, 0), 2.0)
				continue
			_hurt(o, hit, pierce)
			o.v += dir * g.push / o.mass
			arena.sparks(_at3(o.p), 2.5)
			hits.append(o)
	_beam_flash(_at3(a) + Vector3(0, 0.9 * t.size, 0), _at3(b) + Vector3(0, 0.9 * t.size, 0), g.width, Color(1.0, 0.3, 0.25))
	if t == you:
		_shake = 0.1
	return hits


## A beam's flash from one point to another (fading).
func _beam_flash(a3: Vector3, b3: Vector3, width: float, col: Color) -> void:
	var d := b3 - a3
	if d.length() < 0.01:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 0.12, width)
	mi.mesh = bm
	mi.material_override = _glow(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var x := d.normalized()
	var side := x.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	var z := side.normalized()
	var y := z.cross(x)
	mi.transform = Transform3D(Basis(x * d.length(), y, z), (a3 + b3) * 0.5)
	arena.add_child(mi)
	flashes.append({"node": mi, "life": 0.25, "full": 0.25, "grow": false})


## CHAIN LASER: a beam along its line, then from the first top it hit on to
## the next nearest (not yet hit, in range), as many bounces as its level.
func _chain(t, dir: Vector2) -> void:
	var hits: Array = _laser(t, dir, "chain")
	if hits.is_empty():
		return
	hits.sort_custom(func(a, b): return a.p.distance_to(t.p) < b.p.distance_to(t.p))
	var from = hits[0]
	var hit := Data.gear_val("chain", "hit", t.lv("chain"))
	for k in int(Data.gear_val("chain", "bounces", t.lv("chain"))):
		var next = null
		var best: float = Data.GEAR.chain.range
		for o in _enemies_of(t.team):
			if o in hits:
				continue
			var dd: float = o.p.distance_to(from.p)
			if dd < best:
				best = dd
				next = o
		if next == null:
			return
		_hurt(next, hit)
		next.v += (next.p - from.p).normalized() * Data.GEAR.chain.push / next.mass
		arena.sparks(_at3(next.p), 2.5)
		_beam_flash(_at3(from.p) + Vector3(0, 0.7, 0), _at3(next.p) + Vector3(0, 0.7, 0), 0.2, Color(1.0, 0.45, 0.9))
		hits.append(next)
		from = next


## A missile lobbed: up and down onto a spot (a circle shows where), then it
## blows up.
func _lob(t, at: Vector2, id := "missiles", target = null, from := Vector2.INF) -> void:
	at = _keep_in(at, 0.2)
	var blast: float = _blast_of(t) if id == "missiles" else Data.gear_val(id, "blast", t.lv(id))
	var mi := _missile(Color(1.0, 0.55, 0.2) if t.team == 0 else Color(1.0, 0.3, 0.3))
	arena.add_child(mi)
	var mark := _orb(at, blast, Color(1.0, 0.5, 0.2, 0.22) if t.team == 0 else Color(1.0, 0.15, 0.15, 0.28))
	var flight: float = Data.GEAR.missiles.flight if t.team == 0 else Data.GEAR.missiles.foe_flight
	if id == "hunters":
		flight *= 1.3
	bombs.append({"from": t.p if from == Vector2.INF else from, "to": at, "t": 0.0, "flight": flight, "team": t.team, "id": id, "target": target,
		"hit": Data.gear_val(id, "hit", t.lv(id)), "blast": blast, "node": mi, "mark": mark, "gone": false,
		"zap": Data.gear_val("skylaser", "zap", t.lv("skylaser")) if id == "skylaser" else 0.0, "zap_wait": 0.0})
	_bombs_step(0.0)


## Missiles arc over and land: everything in the blast (yours too) loses spin
## and is thrown out from the middle of it.
func _bombs_step(dt: float) -> void:
	for b in bombs:
		b.t += dt / b.flight
		var k: float = clampf(b.t, 0.0, 1.0)
		var tg = b.get("target")
		var chase: float = b.get("chase", Data.GEAR.hunters.chase if b.get("id", "") == "hunters" else 0.0)
		if chase > 0.0 and tg != null and is_instance_valid(tg) and tg.spinning():  # chasing it
			b.to = _keep_in(b.to.move_toward(tg.p, chase * dt), 0.2)
			b.mark.position = _at3(b.to)
		var at: Vector2 = b.from.lerp(b.to, k)
		if b.get("id", "") == "skylaser" and k < 0.95:  # lasers down at what it flies over
			b.zap_wait -= dt
			if b.zap_wait <= 0.0:
				b.zap_wait = Data.GEAR.skylaser.zap_every
				var up3: Vector3 = _at3(at) + Vector3(0, 0.6 + 12.0 * k * (1.0 - k), 0)
				for o in tops():
					if o.team != b.team and o.spinning() and o.p.distance_to(at) < Data.GEAR.skylaser.zap_range:
						_hurt(o, b.zap)
						arena.sparks(_at3(o.p), 1.0)
						_beam_flash(up3, _at3(o.p) + Vector3(0, 0.4, 0), 0.12, Color(1.0, 0.3, 0.25))
		b.node.position = _at3(at) + Vector3(0, 0.6 + 4.0 * 3.0 * k * (1.0 - k), 0)
		var across: Vector2 = (b.to - b.from) / b.flight
		var heading := Vector3(across.x, 12.0 * (1.0 - 2.0 * k) / b.flight, across.y)  # nose along its arc
		if heading.length() > 0.01:
			b.node.basis = Basis(Quaternion(Vector3.UP, heading.normalized())).scaled(Vector3.ONE * b.get("scale", 1.0))
		b.mark.visible = b.t < 0.75 or int(Time.get_ticks_msec() / 70) % 2 == 0
		if b.t < 1.0:
			continue
		var push: float = b.push if b.has("push") else Data.GEAR[b.get("id", "missiles")].get("push", 3.6)
		_explode(b.to, b.team, b.hit, b.blast, push)
		b.gone = true
		b.node.queue_free()
		b.mark.queue_free()
	bombs = bombs.filter(func(b): return not b.gone)


## Beams and blasts fading out.
func _flashes_step(dt: float) -> void:
	for f in flashes:
		f.life -= dt
		var k: float = 1.0 - f.life / f.full
		if f.grow and f.get("orb", false):
			f.node.scale = Vector3.ONE * lerpf(0.3, 1.0, clampf(k, 0.0, 1.0))
		elif f.grow:
			f.node.mesh = _area_mesh(f.at, lerpf(0.3, 1.0, clampf(k, 0.0, 1.0)) * f.size)
		var m: StandardMaterial3D = f.node.material_override
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = clampf(1.0 - k, 0.0, 1.0)
		if f.life <= 0.0:
			f.node.queue_free()
	flashes = flashes.filter(func(f): return f.life > 0.0)


func _drop_mine(t) -> void:
	var own := mines.filter(func(m): return m.owner == t)
	if own.size() >= Data.GEAR.mines.most:
		own[0].node.queue_free()
		mines.erase(own[0])
	var back: Vector2 = -t.v.normalized() if t.v.length() > 0.1 else Vector2.RIGHT
	var mi := MeshInstance3D.new()  # a low dome with a blinking light, studs round it
	var dome := SphereMesh.new()
	dome.radius = 0.22
	dome.height = 0.12
	dome.is_hemisphere = true
	mi.mesh = dome
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.22, 0.26)
	m.metallic = 0.5
	m.roughness = 0.35
	mi.material_override = m
	var blip := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 0.045
	bs.height = 0.09
	blip.mesh = bs
	blip.material_override = _glow(Color(1.0, 0.2, 0.2))
	blip.position = Vector3(0, 0.12, 0)
	mi.add_child(blip)
	for k in 6:
		var stud := MeshInstance3D.new()
		var ss := SphereMesh.new()
		ss.radius = 0.03
		ss.height = 0.06
		stud.mesh = ss
		stud.material_override = m
		var sa := TAU * k / 6.0
		stud.position = Vector3(cos(sa) * 0.2, 0.02, sin(sa) * 0.2)
		mi.add_child(stud)
	var at: Vector2 = t.p + back * (t.radius() + 0.3)
	at = _keep_in(at, 0.3)
	var up: Vector3 = you.normal_at(at)  # lying on the slope
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), _at3(at) + up * 0.05)
	arena.add_child(mi)
	mines.append({"p": at, "team": t.team, "owner": t, "arm": 0.8, "hit": Data.gear_val("mines", "hit", t.lv("mines")),
		"push": Data.GEAR.mines.push, "node": mi, "gone": false})


## Mines arm, then go off under any top of the other side: knocked away, spin lost.
func _mines_step(dt: float) -> void:
	for m in mines:
		m.arm -= dt
		if m.arm > 0.0:
			continue
		m.node.get_child(0).visible = int(Time.get_ticks_msec() / 250) % 2 == 0
		for o in tops():
			if o.team != m.team and o.spinning() and o.p.distance_to(m.p) < o.radius() + 0.2:
				_hurt(o, m.hit)
				var away: Vector2 = (o.p - m.p).normalized() if o.p.distance_to(m.p) > 0.01 else Vector2.UP
				o.v += away * m.push / o.mass
				arena.sparks(_at3(m.p), 4.0)
				_shake = 0.15
				m.gone = true
				m.node.queue_free()
				break
	mines = mines.filter(func(m): return not m.gone)


## Your top out or stopped: lost. All theirs: won. Too long: the faster spin.
func _check_end() -> void:
	var left := foes.filter(func(f): return f.spinning())
	if not you.spinning():
		_end(false, "out" if you.state == "out" else "spin")
	elif left.is_empty():
		_end(true, "won")
	elif fight_time >= Data.FIGHT_TIME:
		var best := 0.0
		for f in left:
			best = maxf(best, f.spin)
		_end(you.spin > best, "time")


func _end(p_won: bool, why: String) -> void:
	won = p_won
	result = why
	mode = "fight_end"
	end_wait = 1.0
	if won:
		gold_won = Data.GOLD.base + Data.GOLD.each * foes.size()
		gold += gold_won
	else:
		hearts -= 1


# ── The workshop: shape and paint ───────────────────────────────────────────

## WORKSHOP from before a fight: your top close up; SHAPE (steps, within
## your material) and PAINT (colours, pattern, icon) tabs.
func open_workshop() -> void:
	if mode == "prefight":
		mode = "workshop"
		tab = "shape"
		shape_before = shape.duplicate()


func close_workshop() -> void:
	if mode == "workshop":
		_prefight()


func material_cap() -> int:
	return Data.material_cap(stats.material)


## A shape's - or + (step -1 / +1; SHAPE and WEIGHT AT go round). A step up
## that'd take more material than your cap doesn't happen (the material
## flashes). Whether it changed.
func shape_step(key: String, step: int) -> bool:
	var steps: Array = Data.SHAPE_STEPS[key]
	var at := Data.step_of(key, shape[key])
	var to := at + step
	if key in Data.SHAPE_COSTED:
		if to < 0 or to >= steps.size():
			return false
		if step > 0 and Data.points(shape) + 1 > material_cap():
			material_flash = 0.5
			return false
	else:
		to = wrapi(to, 0, steps.size())
	shape[key] = steps[to]
	_save()
	_show_you()
	return true


## SETTINGS: testing mode on / off (saved).
func toggle_testing() -> void:
	testing = not testing
	_save()


## Change part of the paint (color / color2: a PAINTS index, pattern, icon).
func set_paint(key: String, value) -> void:
	paint[key] = value
	_save()
	_show_you()


func _show_you() -> void:
	var keep_p: Vector2 = you.p
	you.setup(Data.player_look(stats, paint, shape), gear, 0)
	you.p = keep_p
	you.spin = 22.0  # turning slowly: on show


## The next pattern along (step +1 / -1).
func cycle_pattern(step: int) -> void:
	var at := Data.PATTERNS.find(paint.pattern)
	set_paint("pattern", Data.PATTERNS[wrapi(at + step, 0, Data.PATTERNS.size())])


## A shape that's more than your material cap made smaller till it fits
## (a step down at a time: length, thickness, blades, size in turn).
func _fit_shape() -> void:
	var order := ["length", "thick", "blades", "size"]
	var k := 0
	while Data.points(shape) > material_cap() and k < 100:
		var key: String = order[k % order.size()]
		var at := Data.step_of(key, shape[key])
		if at > 0:
			shape[key] = Data.SHAPE_STEPS[key][at - 1]
		k += 1


func _load_paint() -> void:
	paint = Data.START_PAINT.duplicate()
	shape = Data.SHAPE_START.duplicate()
	var cf := ConfigFile.new()
	if DisplayServer.get_name() == "headless" or cf.load(SAVE) != OK:
		return
	testing = bool(cf.get_value("settings", "testing", false))
	for key in paint:
		paint[key] = cf.get_value("paint", key, paint[key])
	for key in shape:
		var v := float(cf.get_value("shape", key, shape[key]))
		shape[key] = Data.SHAPE_STEPS[key][Data.step_of(key, v)]  # onto a step
	shape.rim = Data.SHAPE_START.rim  # weight placement: fixed for now
	paint.color = clampi(int(paint.color), 0, Data.PAINTS.size() - 1)
	paint.color2 = clampi(int(paint.color2), 0, Data.PAINTS.size() - 1)
	if not paint.pattern in Data.PATTERNS:
		paint.pattern = "classic"
	if not paint.icon in Data.ICON_ORDER:
		paint.icon = ""


func _save() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cf := ConfigFile.new()
	for key in paint:
		cf.set_value("paint", key, paint[key])
	for key in shape:
		cf.set_value("shape", key, shape[key])
	cf.set_value("settings", "testing", testing)
	cf.save(SAVE)


# ── Rewards and the shop ──────────────────────────────────────────────────────

func free_slots() -> int:
	return slots - gear.size()


## Everything you could get now: +1 to a stat, gear new (with a free slot,
## unless any is wanted) or a level up, a slot.
func _pool(need_slot := true) -> Array:
	var out := []
	if need_slot and slots < Data.SLOTS[1]:
		out.append({"kind": "slot", "id": "slot", "price": Data.PRICES.slot})
	if dash_lv < Data.DASH_MAX:
		out.append({"kind": "dash", "id": "dash", "price": Data.PRICES.upgrade})
	for s in Data.STATS:
		if stats[s] < Data.STAT_MAX:
			out.append({"kind": "stat", "id": s, "price": Data.PRICES.stat})
	for id in Data.GEAR:
		if Data.COMBOS.has(id) and not gear.has(id):
			continue  # (combos: only when you've both their weapons - below)
		if gear.has(id):
			if gear[id] < Data.gear_max(id):
				out.append({"kind": "gear", "id": id, "price": Data.PRICES.upgrade})
		elif free_slots() > 0 or not need_slot:
			out.append({"kind": "gear", "id": id, "price": Data.PRICES.gear})
	for id in Data.combos_for(gear):
		out.append({"kind": "gear", "id": id, "price": Data.PRICES.gear})
	return out


## A fight won: a pick of three (gear in it when there's room for some).
func _offer_rewards() -> void:
	var pool := _pool()
	pool.shuffle()
	var ups := pool.filter(func(o): return o.kind == "gear" and (o.id in Data.WEAPONS or Data.COMBOS.has(o.id)) and gear.has(o.id))
	var others := pool.filter(func(o): return o.kind == "gear" and o.id in Data.WEAPONS and not gear.has(o.id))
	var rest := pool.filter(func(o): return not (o.kind == "gear" and (o.id in Data.WEAPONS or Data.COMBOS.has(o.id))))
	var combos := pool.filter(func(o): return Data.COMBOS.has(o.id) and not gear.has(o.id))
	rest = rest.filter(func(o): return not o in combos)
	offers = []
	if not ups.is_empty():  # your weapon up a level, nearly always
		offers.append(ups[0])
	if not combos.is_empty():  # a combo, when your weapons make one
		offers.append(combos[0])
	if not others.is_empty() and randf() < Data.RARE_WEAPON:  # another weapon: now and then
		offers.append(others[0])
	for o in rest:
		if offers.size() >= 3:
			break
		offers.append(o)
	_prefight_look()
	mode = "reward"


## Take an offer: the stat up a level, the gear on (or up a level).
func _apply(o: Dictionary) -> void:
	match o.kind:
		"stat":
			stats[o.id] = mini(Data.STAT_MAX, stats[o.id] + 1)
		"gear":
			Data.take_gear(gear, o.id)
		"slot":
			slots = mini(Data.SLOTS[1], slots + 1)
		"heart":
			hearts = mini(Data.HEARTS, hearts + 1)
		"dash":
			dash_lv = mini(Data.DASH_MAX, dash_lv + 1)


func take(i: int) -> void:
	if mode != "reward" or i < 0 or i >= offers.size():
		return
	_apply(offers[i])
	_next_stage()


func _next_stage() -> void:
	stage = mini(stage + 1, Data.RUN.size() - 1)
	_to_stage()


func _open_shop() -> void:
	mode = "shop"
	_prefight_look()
	var pool := _pool(false)
	pool.shuffle()
	offers = []
	var gear_ones := pool.filter(func(o): return o.kind == "gear" and (gear.has(o.id) or not o.id in Data.WEAPONS))
	var others := pool.filter(func(o): return o.kind == "gear" and o.id in Data.WEAPONS and not gear.has(o.id))
	var stat_ones := pool.filter(func(o): return o.kind == "stat" or o.kind == "dash")
	gear_ones.sort_custom(func(a, b): return a.id in Data.WEAPONS and not b.id in Data.WEAPONS)  # your weapon first
	offers.append_array(gear_ones.slice(0, 3))
	if not others.is_empty() and randf() < Data.RARE_WEAPON * 2.0:
		offers.append(others[0])
	offers.append_array(stat_ones.slice(0, 1))
	if slots < Data.SLOTS[1]:
		offers.append({"kind": "slot", "id": "slot", "price": Data.PRICES.slot})
	if hearts < Data.HEARTS:
		offers.append({"kind": "heart", "id": "heart", "price": Data.PRICES.heart})


## Your top turning in the middle of the bowl, nobody else.
func _prefight_look() -> void:
	_clear_fight()
	you.setup(Data.player_look(stats, paint, shape), gear, 0)
	you.p = Vector2.ZERO
	you.spin = 22.0  # turning slowly: on show


## Whether a shop offer can be bought (enough gold, and room for new gear).
func can_buy(i: int) -> bool:
	if i < 0 or i >= offers.size() or offers[i].get("sold", false):
		return false
	var o: Dictionary = offers[i]
	if gold < o.price:
		return false
	if o.kind == "gear" and not gear.has(o.id) and free_slots() <= 0 and not Data.COMBOS.has(o.id):
		return false
	if o.kind == "gear" and int(gear.get(o.id, 0)) >= Data.gear_max(o.id):
		return false
	if o.kind == "stat" and stats[o.id] >= Data.STAT_MAX:
		return false
	if o.kind == "dash" and dash_lv >= Data.DASH_MAX:
		return false
	return true


func buy(i: int) -> void:
	if mode != "shop" or not can_buy(i):
		return
	var o: Dictionary = offers[i]
	gold -= o.price
	_apply(o)
	if o.kind in ["stat", "gear", "dash"]:
		o.sold = true
	elif o.kind == "slot" and slots >= Data.SLOTS[1]:
		o.sold = true
	elif o.kind == "heart" and hearts >= Data.HEARTS:
		o.sold = true
	you.setup(Data.player_look(stats, paint, shape), gear, 0)
	you.spin = 22.0  # turning slowly: on show


func leave_shop() -> void:
	if mode == "shop":
		_next_stage()


## Who's in the next fight, e.g. "BRAM + 2 MINIS".
func foes_text() -> String:
	var counts := {}
	var order := []
	for id in node().get("foes", []):
		if not counts.has(id):
			order.append(id)
		counts[id] = counts.get(id, 0) + 1
	var bits := []
	for id in order:
		var nm: String = Data.FOES[id].name
		bits.append(nm if counts[id] == 1 else "%d %sS" % [counts[id], nm])
	return " + ".join(bits)


# ── Updates (phones) ─────────────────────────────────────────────────────────

func _check_update() -> void:
	if http == null:
		http = HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(_on_release)
	update_state = "checking"
	if http.request(Update.API, ["User-Agent: Spintop", "Accept: application/vnd.github+json"]) != OK:
		update_state = "failed"


func _on_release(result_code: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var rel := {}
	if result_code == HTTPRequest.RESULT_SUCCESS and code == 200:
		rel = Update.read_release(body.get_string_from_utf8())
	if rel.is_empty():
		update_state = "failed"
		return
	update_tag = rel.tag
	update_url = rel.url
	update_page = rel.page
	update_state = "new" if Update.newer(update_tag, Update.current()) else "latest"
	if update_state == "latest" and update_asked:
		update_note = 2.0
	update_asked = false


func _download_update() -> void:
	if download == null:
		download = HTTPRequest.new()
		download.use_threads = true
		download.download_file = Update.APK
		add_child(download)
		download.request_completed.connect(_on_downloaded)
	update_state = "downloading"
	if download.request(update_url, ["User-Agent: Spintop"]) != OK:
		update_state = "download_failed"


func _on_downloaded(result_code: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(Update.APK):
		update_state = "download_failed"
		return
	update_state = "ready"
	Update.install()


func update_label() -> String:
	match update_state:
		"checking":
			return "CHECKING..."
		"latest":
			return "UP TO DATE" if update_note > 0.0 else "UPDATE"
		"new":
			return "UPDATE TO " + update_tag.to_upper()
		"downloading":
			var size := download.get_body_size()
			if size > 0:
				return "DOWNLOADING %d" % (100 * download.get_downloaded_bytes() / size)
			return "DOWNLOADING..."
		"ready":
			return "INSTALL " + update_tag
		"download_failed":
			return "FAILED. RETRY"
	return "UPDATE"


func update_tap() -> void:
	match update_state:
		"new", "download_failed":
			if OS.get_name() == "Android":
				_download_update()
			else:
				OS.shell_open(update_page)
		"ready":
			Update.install()
		"checking", "downloading":
			pass
		_:
			update_asked = true
			_check_update()
