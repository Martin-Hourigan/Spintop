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
var mode := "menu"  # menu, prefight, aim, power, clash, fight_end, reward, shop, run_over, champion
var paused := false
var run_going := false

# the run
var stats := {}
var gear := {}  # id -> level
var slots := 1
var hearts := 3
var gold := 0
var stage := 0  # where in Data.RUN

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
var shots: Array = []  # missiles: {p, v, team, hit, push, target, node, life}
var mines: Array = []  # {p, team, owner, arm, hit, push, node, gone}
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
	gear = {}
	slots = Data.SLOTS[0]
	hearts = Data.HEARTS
	gold = 0
	stage = 0
	run_going = false


func node() -> Dictionary:
	return Data.RUN[stage]


## PLAY on the menu: a new run.
func play() -> void:
	new_run()
	run_going = true
	_to_stage()


## CONTINUE: back where the run was.
func continue_run() -> void:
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
	you.setup(Data.player_look({"tip": 4, "weight": 3, "launch": 4}), {"missiles": 1}, 0)
	var f = _make_foe(["okko", "vex", "miner", "bram"].pick_random())
	var a := randf() * TAU
	_launch_top(you, a, 0.8, false)
	_launch_top(f, a + PI, 0.8, false)


## Before a fight: your top in the middle, theirs round the rim.
func _prefight() -> void:
	mode = "prefight"
	_clear_fight()
	you.setup(Data.player_look(stats), gear, 0)
	you.p = Vector2.ZERO
	you.spin = 60.0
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
		var a := across + (i - (n - 1) * 0.5) * 0.55
		foes[i].p = Vector2(cos(a), sin(a)) * (Data.ARENA_R - 1.0)
		foes[i].spin = 40.0
		foes[i].state = "idle"


func _clear_fight() -> void:
	for f in foes:
		f.queue_free()
	foes.clear()
	for s in shots:
		s.node.queue_free()
	shots.clear()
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
	you.setup(Data.player_look(stats), gear, 0)
	mode = "aim"
	fight_time = 0.0
	_place_idle()


func _place_idle() -> void:
	you.p = Vector2(cos(aim), sin(aim)) * (Data.ARENA_R - 0.8)
	you.state = "idle"
	_place_foes(aim + PI)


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
		var a := aim + PI + (i - (n - 1) * 0.5) * 0.55
		_launch_top(foes[i], a, randf_range(0.5, 0.95), false)
	mode = "clash"
	fight_time = 0.0


func _launch_top(t, angle: float, pw: float, perf: bool) -> void:
	t.p = Vector2(cos(angle), sin(angle)) * (Data.ARENA_R - 0.8)
	var along := Vector2(-sin(angle), cos(angle))  # round the rim, anticlockwise
	t.v = along * lerpf(Data.LAUNCH_SPEED[0], Data.LAUNCH_SPEED[1], pw) - t.p.normalized() * 0.6
	t.spin = t.max_spin * lerpf(Data.WEAKEST, 1.0, pw) + (Data.PERFECT_SPIN if perf else 0.0)
	t.max_spin = maxf(t.max_spin, t.spin)
	t.state = "spinning"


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
		"power":
			power += power_dir * Data.POWER_SPEED * dt
			if power >= 1.0:
				power = 1.0
				power_dir = -1.0
			elif power <= 0.0:
				power = 0.0
				power_dir = 1.0
		"clash":
			step(dt)
		"fight_end":
			_shots_step(dt)  # what's in the air flies on
	for t in tops():
		t.show_frame(dt)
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


## The clash, dt at a time: the tops, their gear, how it ends.
func step(dt: float) -> void:
	_sim(dt, false)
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
	_gear(dt)
	_shots_step(dt)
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
	var d: Vector2 = b.p - a.p
	var dist := d.length()
	var touch: float = a.radius() + b.radius()
	if dist >= touch or dist < 0.001:
		return
	var n := d / dist
	var push := touch - dist
	a.p -= n * push * b.mass / (a.mass + b.mass)
	b.p += n * push * a.mass / (a.mass + b.mass)
	var closing: float = (a.v - b.v).dot(n)
	var key := "%d:%d" % [a.get_instance_id(), b.get_instance_id()]
	if closing <= 0.0 or _pair_wait.has(key):
		return
	_pair_wait[key] = 0.08
	var e := 0.6
	var j: float = (1.0 + e) * closing / (1.0 / a.mass + 1.0 / b.mass)
	a.v -= n * j / a.mass
	b.v += n * j / b.mass
	var kick_a: float = (1.6 + 4.4 * b.atk * b.spin / b.max_spin) * sqrt(b.mass) / a.mass
	var kick_b: float = (1.6 + 4.4 * a.atk * a.spin / a.max_spin) * sqrt(a.mass) / b.mass
	a.v -= n * kick_a
	b.v += n * kick_b
	var hard := closing + (kick_a + kick_b) * 0.5
	_hurt(a, (1.5 + hard * 1.4) * b.atk * sqrt(b.mass / a.mass))
	_hurt(b, (1.5 + hard * 1.4) * a.atk * sqrt(a.mass / b.mass))
	var at: Vector2 = (a.p + b.p) * 0.5
	arena.sparks(_at3(at), hard)
	if a == you or b == you:
		_shake = clampf(hard * 0.05, 0.0, 0.25)


## Spin lost to a hit (a guard blocks some).
func _hurt(t, amount: float) -> void:
	t.spin = maxf(0.0, t.spin - amount * (1.0 - t.guard))
	if t.spin <= 0.0 and t.spinning():
		t.state = "toppled"


func _at3(p: Vector2) -> Vector3:
	return Vector3(p.x, Data.bowl_height(p.length()), p.y)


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


## Every top's gear, working by itself: missiles fired, mines dropped, the
## laser burning what it sweeps across, the magnet pulling the nearest in.
func _gear(dt: float) -> void:
	for t in tops():
		if not t.spinning():
			continue
		var enemies := _enemies_of(t.team)
		if enemies.is_empty():
			continue
		if t.lv("missiles") > 0:
			t.missile_wait -= dt
			if t.missile_wait <= 0.0:
				t.missile_wait = Data.gear_val("missiles", "every", t.lv("missiles"))
				_fire(t, _nearest(t.p, enemies))
		if t.lv("mines") > 0:
			t.mine_wait -= dt
			if t.mine_wait <= 0.0:
				t.mine_wait = Data.gear_val("mines", "every", t.lv("mines"))
				_drop_mine(t)
		if t.lv("laser") > 0:
			var b: Array = t.beam()
			for o in enemies:
				if _seg_dist(o.p, b[0], b[1]) < o.radius():
					_hurt(o, Data.gear_val("laser", "drain", t.lv("laser")) * dt)
					if randf() < dt * 12.0:
						arena.sparks(_at3(o.p), 0.5)
		if t.lv("magnet") > 0:
			var o = _nearest(t.p, enemies)
			var d: Vector2 = t.p - o.p
			if d.length() < Data.GEAR.magnet.range and d.length() > 0.01:
				o.v += d.normalized() * Data.gear_val("magnet", "pull", t.lv("magnet")) * dt / o.mass


static func _seg_dist(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var k := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return q.distance_to(a + ab * k)


func _fire(t, target) -> void:
	var dir: Vector2 = (target.p - t.p).normalized().rotated(randf_range(-0.9, 0.9))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.14)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.6, 0.2)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	arena.add_child(mi)
	var start: Vector2 = t.p + dir * t.radius()
	mi.position = _at3(start) + Vector3(0, 0.7, 0)
	shots.append({"p": start, "v": dir * Data.GEAR.missiles.speed, "team": t.team, "target": target,
		"hit": Data.gear_val("missiles", "hit", t.lv("missiles")), "push": Data.GEAR.missiles.push, "node": mi, "life": 3.0})


## Missiles fly, turning towards their target, and hit whatever of the other
## side they touch.
func _shots_step(dt: float) -> void:
	for s in shots:
		s.life -= dt
		var target = s.target
		if target == null or not is_instance_valid(target) or not target.spinning():
			target = _nearest(s.p, _enemies_of(s.team))
			s.target = target
		if target != null:
			var want: Vector2 = (target.p - s.p).normalized() * Data.GEAR.missiles.speed
			s.v = s.v.lerp(want, clampf(dt * 3.0, 0.0, 1.0)).normalized() * Data.GEAR.missiles.speed
		s.p += s.v * dt
		s.node.position = _at3(s.p) + Vector3(0, 0.7, 0)
		for o in tops():
			if o.team != s.team and o.spinning() and o.p.distance_to(s.p) < o.radius():
				_hurt(o, s.hit)
				o.v += s.v.normalized() * s.push / o.mass
				arena.sparks(_at3(s.p), 2.0)
				s.life = 0.0
				break
		if s.p.length() > Data.ARENA_R + 2.0:
			s.life = 0.0
		if s.life <= 0.0:
			s.node.queue_free()
	shots = shots.filter(func(s): return s.life > 0.0)


func _drop_mine(t) -> void:
	var own := mines.filter(func(m): return m.owner == t)
	if own.size() >= Data.GEAR.mines.most:
		own[0].node.queue_free()
		mines.erase(own[0])
	var back: Vector2 = -t.v.normalized() if t.v.length() > 0.1 else Vector2.RIGHT
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.22
	cm.height = 0.1
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.2, 0.22)
	mi.material_override = m
	var blip := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.08, 0.05, 0.08)
	blip.mesh = bb
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1.0, 0.2, 0.2)
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blip.material_override = bm
	blip.position = Vector3(0, 0.07, 0)
	mi.add_child(blip)
	var at: Vector2 = t.p + back * (t.radius() + 0.3)
	if at.length() > Data.ARENA_R - 0.3:
		at = at.normalized() * (Data.ARENA_R - 0.3)
	mi.position = _at3(at) + Vector3(0, 0.05, 0)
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


# ── Rewards and the shop ──────────────────────────────────────────────────────

func free_slots() -> int:
	return slots - gear.size()


## Everything you could get now: +1 to a stat, gear new (with a free slot,
## unless any is wanted) or a level up.
func _pool(need_slot := true) -> Array:
	var out := []
	for s in Data.STATS:
		if stats[s] < Data.STAT_MAX:
			out.append({"kind": "stat", "id": s, "price": Data.PRICES.stat})
	for id in Data.GEAR:
		if gear.has(id):
			if gear[id] < Data.GEAR_MAX:
				out.append({"kind": "gear", "id": id, "price": Data.PRICES.upgrade})
		elif free_slots() > 0 or not need_slot:
			out.append({"kind": "gear", "id": id, "price": Data.PRICES.gear})
	return out


## A fight won: a pick of three (gear in it when there's room for some).
func _offer_rewards() -> void:
	var pool := _pool()
	pool.shuffle()
	var gear_ones := pool.filter(func(o): return o.kind == "gear")
	offers = []
	if not gear_ones.is_empty():
		offers.append(gear_ones[0])
	for o in pool:
		if offers.size() >= 3:
			break
		if not o in offers:
			offers.append(o)
	_prefight_look()
	mode = "reward"


## Take an offer: the stat up a level, the gear on (or up a level).
func _apply(o: Dictionary) -> void:
	match o.kind:
		"stat":
			stats[o.id] = mini(Data.STAT_MAX, stats[o.id] + 1)
		"gear":
			gear[o.id] = int(gear.get(o.id, 0)) + 1
		"slot":
			slots = mini(Data.SLOTS[1], slots + 1)
		"heart":
			hearts = mini(Data.HEARTS, hearts + 1)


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
	var gear_ones := pool.filter(func(o): return o.kind == "gear")
	var stat_ones := pool.filter(func(o): return o.kind == "stat")
	offers.append_array(gear_ones.slice(0, 3))
	offers.append_array(stat_ones.slice(0, 1))
	if slots < Data.SLOTS[1]:
		offers.append({"kind": "slot", "id": "slot", "price": Data.PRICES.slot})
	if hearts < Data.HEARTS:
		offers.append({"kind": "heart", "id": "heart", "price": Data.PRICES.heart})


## Your top turning in the middle of the bowl, nobody else.
func _prefight_look() -> void:
	_clear_fight()
	you.setup(Data.player_look(stats), gear, 0)
	you.p = Vector2.ZERO
	you.spin = 60.0


## Whether a shop offer can be bought (enough gold, and room for new gear).
func can_buy(i: int) -> bool:
	if i < 0 or i >= offers.size() or offers[i].get("sold", false):
		return false
	var o: Dictionary = offers[i]
	if gold < o.price:
		return false
	if o.kind == "gear" and not gear.has(o.id) and free_slots() <= 0:
		return false
	if o.kind == "gear" and int(gear.get(o.id, 0)) >= Data.GEAR_MAX:
		return false
	if o.kind == "stat" and stats[o.id] >= Data.STAT_MAX:
		return false
	return true


func buy(i: int) -> void:
	if mode != "shop" or not can_buy(i):
		return
	var o: Dictionary = offers[i]
	gold -= o.price
	_apply(o)
	if o.kind in ["stat", "gear"]:
		o.sold = true
	elif o.kind == "slot" and slots >= Data.SLOTS[1]:
		o.sold = true
	elif o.kind == "heart" and hearts >= Data.HEARTS:
		o.sold = true
	you.setup(Data.player_look(stats), gear, 0)
	you.spin = 60.0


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
			return "NO NEW VERSION" if update_note > 0.0 else "CHECK FOR UPDATES"
		"new":
			return "UPDATE TO " + update_tag
		"downloading":
			var size := download.get_body_size()
			if size > 0:
				return "DOWNLOADING %d" % (100 * download.get_downloaded_bytes() / size)
			return "DOWNLOADING..."
		"ready":
			return "INSTALL " + update_tag
		"download_failed":
			return "FAILED. RETRY"
	return "CHECK FOR UPDATES"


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
