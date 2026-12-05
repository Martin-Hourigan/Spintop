extends SceneTree
## SWARM checks: godot --headless --path . --script res://tests/swarm.gd

const Data = preload("res://scripts/data.gd")

var g
var fails := 0


func _initialize() -> void:
	g = load("res://scenes/swarm.tscn").instantiate()
	root.add_child(g)
	_run.call_deferred()


func check(ok: bool, what: String, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Every top dropping in: down now.
func land() -> void:
	for t in g.tops():
		if t.state == "dropping":
			t.hover = 0.0
			t.state = "spinning"


func run(seconds: float) -> void:
	var t := 0.0
	while t < seconds and g.mode == "play":
		g.play_step(1.0 / 30.0)
		t += 1.0 / 30.0


func _run() -> void:
	await frames(2)
	var ar = g.arena
	check(g.mode == "pick" and g.picks.size() == Data.SWARM_STARTS.size(), "it starts with a pick of your first gear")
	# the ground
	var a := Vector2(3.3, -7.1)
	var b := a + Vector2(0.01, 0.0)
	check(absf(ar.height(a) - ar.height(b)) < 0.05, "the ground's height is all of a piece")
	var lo := INF
	var hi := -INF
	for k in 200:
		var q := Vector2(randf_range(-17, 17), randf_range(-17, 17))
		lo = minf(lo, ar.height(q))
		hi = maxf(hi, ar.height(q))
	check(hi - lo > 1.5, "  it has hills and dips", "%.1f to %.1f" % [lo, hi])
	check(not ar.pits.is_empty() and not ar.in_pit(Vector2.ZERO), "  pits, not in the middle", str(ar.pits.size()))
	# start
	g.hud._tap(g.hud.pick_rects()[0].get_center())
	check(g.mode == "play" and g.gear.has(Data.SWARM_STARTS[0]) and g.you.state == "dropping", "a gear picked: you drop in with it", Data.SWARM_STARTS[0])
	land()
	check(g.you.spin == g.you.max_spin and g.you.max_spin == Data.SWARM.spin, "  full spin (your health)")
	# steering
	g.steer = Vector2(1, 0)
	var x0: float = g.you.p.x
	run(1.0)
	check(g.you.p.x > x0 + 1.0, "steered: you go that way", "%.1f > %.1f" % [x0, g.you.p.x])
	g.steer = Vector2.ZERO
	var s0: float = g.you.spin
	for f in g.foes:
		f.free()
	g.foes.clear()
	g.time = 0.0
	g.spawn_wait = {"mini": 999.0}
	run(3.0)
	check(g.you.spin == s0, "no spin lost over time (only hits take it)")
	# they come
	g.spawn_wait = {}
	run(0.1)
	check(g.foes.size() >= 1 and g.foes[0].state == "dropping", "tops drop in round you")
	land()
	var f0 = g.foes[0]
	var d0: float = f0.p.distance_to(g.you.p)
	g.spawn_wait = {"mini": 999.0}
	run(1.0)
	check(f0.p.distance_to(g.you.p) < d0, "  and come at you")
	# your gear fires by itself
	f0.p = g.you.p + Vector2(3, 0)
	f0.v = Vector2.ZERO
	g.you.charge[Data.SWARM_STARTS[0]] = 0.0
	g.you.aim_wait = 0.0
	g._gear(0.05)
	check(g.bullets.size() > 0, "your rifle fires by itself at the nearest")
	# a knockout
	var k0: int = g.kills
	var xp0: int = g.xp
	g._hurt(f0, 999.0)
	g._knockouts()
	check(g.kills == k0 + 1 and g.xp == xp0 + 1 and not f0 in g.foes, "a top knocked down: a knockout, experience")
	# into a pit
	var pit_cell: Vector2i = ar.pits.keys()[0]
	var pit_at: Vector2 = ar._cell_center(pit_cell.x, pit_cell.y)
	g.spawn_wait = {}
	run(0.05)
	land()
	var f1 = g.foes[0]
	f1.p = pit_at
	g._rim(f1)
	g._knockouts()
	check(f1.state == "out" and not f1 in g.foes, "a top over a pit: it falls in (a knockout)")
	var sp: float = g.you.spin
	g.you.p = pit_at
	g._rim(g.you)
	check(g.you.spin < sp and g.you.state == "dropping" and g.you.p == Vector2.ZERO, "you over a pit: spin lost, dropped back in the middle")
	land()
	# the walls
	g.you.p = Vector2(ar.HALF + 3.0, 0)
	g.you.v = Vector2(5, 0)
	g._rim(g.you)
	check(g.you.p.x < ar.HALF and g.you.v.x < 0.0, "the walls hold you in")
	g.you.p = Vector2.ZERO
	# levelling up
	g.xp = g.need()
	g._knockouts()
	check(g.mode == "level" and g.picks.size() == 3 and g.level == 2, "enough experience: LEVEL UP, three to pick from")
	var pk: Dictionary = g.picks[0]
	g.hud._tap(g.hud.pick_rects()[0].get_center())
	var got: bool = g.gear.has(pk.id) if pk.kind == "gear" else g.boosts.get(pk.id, 0) == 1
	check(g.mode == "play" and got, "  one taken: on / stacked, back to it", pk.id)
	g.boosts["heavy"] = 2
	var m0: float = g.you.mass
	g._apply_you(false)
	check(g.you.mass > m0 * 0.99 and g.you.mass > Data.player_look(g.stats, g.paint, g.shape).mass, "  boosts stack (HEAVY: heavier)")
	# steering by finger
	g.hud._input(_touch(Vector2(100, 200), true))
	g.hud._input(_drag(Vector2(130, 200)))
	check(g.steer.x > 0.9 and absf(g.steer.y) < 0.1, "a finger down and dragged right: steering right")
	g.hud._input(_touch(Vector2(130, 200), false))
	check(g.steer == Vector2.ZERO, "  let go: not steering")
	# the boss
	for f in g.foes:
		f.free()
	g.foes.clear()
	g.time = Data.SWARM.boss_at
	g.spawn_wait = {"mini": 999.0, "brute": 999.0, "gunner": 999.0, "bomber": 999.0}
	run(0.05)
	check(g.boss != null and g.boss in g.foes, "at %d s: the boss" % int(Data.SWARM.boss_at))
	land()
	g._hurt(g.boss, 9999.0)
	g._knockouts()
	check(g.mode == "won", "  beaten: you win")
	# losing
	g.mode = "play"
	g._hurt(g.you, 9999.0)
	run(0.05)
	check(g.mode == "over", "your spin gone: SPUN OUT")
	# it plays a while by itself without anything going wrong
	g.free()
	g = load("res://scenes/swarm.tscn").instantiate()
	root.add_child(g)
	await frames(2)
	g.take_pick(1)
	land()
	g.time = 120.0
	var t := 0.0
	while t < 40.0 and g.mode in ["play", "level"]:
		if g.mode == "level":
			g.take_pick(0)
		g.steer = Vector2(cos(t), sin(t * 0.7))
		g.play_step(1.0 / 30.0)
		t += 1.0 / 30.0
	check(g.kills > 0, "40 s of play at 2:00 in: tops knocked out, nothing broken", "KO %d, LV %d, %s, %d out" % [g.kills, g.level, g.mode, g.foes.size()])
	print("SWARM %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)


func _touch(p: Vector2, down: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = p
	e.pressed = down
	return e


func _drag(p: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.position = p
	return e
