extends SceneTree
## THE PIT checks: godot --headless --path . --script res://tests/pit.gd

const Data = preload("res://scripts/data.gd")
const Roster = preload("res://scripts/roster.gd")

var g
var fails := 0


func _initialize() -> void:
	create_timer(150.0).timeout.connect(func():  # (a broken script mustn't hang it)
		print("TIMED OUT")
		quit(1))
	g = load("res://scenes/pit.tscn").instantiate()
	root.add_child(g)
	_run.call_deferred()


func check(ok: bool, what: String, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Watch the fight to its end (at most 70 s); how close the two tops came.
func watch() -> float:
	var t := 0.0
	var c0: int = g.contacts
	while g.mode == "watch" and t < 70.0:
		g.step_watch(1.0 / 30.0)
		t += 1.0 / 30.0
	return 0.0 if g.contacts > c0 else INF  # (their shapes touched)


func _run() -> void:
	await frames(2)
	# the town
	check(g.mode == "town" and g.coins == Data.PIT.start and g.leagues.size() == 3, "it starts in town: $%d, three leagues" % Data.PIT.start)
	check(g.is_open("wood") and g.can_enter("wood") and g.can_enter("metal") and not g.can_enter("powered"), "  wood and metal open; POWERED needs a $%d deposit" % Data.LEAGUES.powered.deposit)
	check(g.bet_cap() == 20 and g.next_cap() == [3, 50], "  you can bet up to $20 (win 3 bets: $50)")
	# the wood league
	g.hud._tap(g.hud.places().wood.get_center())
	check(g.league == "wood" and g.mode == "bet" and g.card.size() == Data.PIT.basic_duels, "WOOD: %d duels" % Data.PIT.basic_duels)
	check(g.roster.all(func(e): return e.material == "wood" and e.gear.is_empty() and e.tip in Data.TIPS), "  plain wooden tops, each with a tip (sharp, ball, flat)")
	check(g.nodes.all(func(t): return t.spin_loss > 0.0), "  their spin runs down")
	g.hud._tap(g.hud.town_button().get_center())
	check(g.mode == "town" and g.is_open("wood"), "  < TOWN: back to town mid-league")
	g.go("wood")
	check(g.league == "wood" and g.event == 0 and g.mode == "bet", "  back in: where you left off")
	g.choose(0)
	g.stake = 5
	g.hud._tap(g.hud.stake_rects()[3].get_center())
	g.hud._tap(g.hud.stake_rects()[3].get_center())
	check(g.stake == 20, "  +10 +10: no more than $20", str(g.stake))
	g.place_bet()
	var closest: float = await watch()
	check(g.mode == "result", "  the duel fought out")
	check(closest < 0.05, "  the two met (the bowl pulls them in, more and more)", "closest %.2f" % closest)
	for k in Data.PIT.basic_duels - 1:
		g.end_wait = 0.0
		g.next()
		g.just_watch()
		await watch()
	g.end_wait = 0.0
	g.next()
	check(g.mode == "leagueend", "the last duel: that's all at the wood league today")
	g.end_wait = 0.0
	g.next()
	check(g.mode == "town" and not g.is_open("wood"), "  back in town; the wood league's done for today")
	g.go("wood")
	check(g.mode == "town", "  (it won't let you back in today)")
	# metal
	g.go("metal")
	check(g.league == "metal" and g.roster.all(func(e): return e.material == "metal"), "METAL: plain metal tops")
	var wood_e: Dictionary = g.leagues.wood.roster[0]
	var metal_e: Dictionary = wood_e.duplicate(true)
	metal_e.material = "metal"
	check(Roster.look_of(metal_e).mass > Roster.look_of(wood_e).mass, "  heavier than wood")
	g._clear_nodes()
	g.league = ""
	g.mode = "town"
	# sleep
	var c0: int = g.coins
	g.hud._tap(g.hud.places().home.get_center())
	check(g.mode == "morning" and g.day == 2 and g.coins == c0 + Data.PIT.allowance, "HOME: sleep - day 2, +$%d" % Data.PIT.allowance)
	g.end_wait = 0.0
	g.next()
	check(g.mode == "town" and g.is_open("wood"), "  the town again; the leagues open")
	# the powered league: a deposit
	g.coins = 400
	g.go("powered")
	check(g.league == "powered" and g.coins == 100 and g.leagues.powered.paid, "POWERED: in for the $300 deposit (once)")
	check(g.card[-1].kind == "ffa", "  duels and a free-for-all")
	# robots: every powered top, every slot filled, one size of spinner
	check(g.roster.all(func(e): return e.gear.is_empty() and e.shape.size == Data.POWERED_SIZE and e.robot.size() == Data.ROBOT_SLOTS.size()), "ROBOTS: every powered top has a robot, every slot filled; all one size, no old gear")
	check(g.roster.all(func(e): return e.robot.keys().all(func(k): return e.robot[k][0] in Data.ROBOT_FOR[Data.ROBOT_SLOTS[k]])), "  arms hold arm things, shoulders missiles, the back a back missile")
	var rob: Dictionary = g.roster[g.fight_now().tops[0]].robot
	rob.arm_l = ["rapid", 2]
	rob.arm_r = ["axe", 1]
	g._setup_event()
	var gunner = g.nodes[0]
	var other = g.nodes[1]
	check(gunner.has_muzzle("arm_l") and gunner.has_muzzle("sh_l") and gunner.has_muzzle("sh_r") and gunner.has_muzzle("back"), "  a robot on the hub: things come out of its hands, shoulders, back")
	var m0: float = gunner.mass
	var a0: int = gunner.ammo.arm_l
	check(m0 > gunner.base_mass and a0 == Data.ROBOT_PARTS.rapid.ammo[0], "  it carries its shots: heavier going in", "%.3f > %.3f" % [m0, gunner.base_mass])
	for t in g.nodes:
		t.state = "spinning"
		t.hover = 0.0
		t.spin = 60.0
	gunner.p = Vector2(-2, 0)
	gunner.v = Vector2.ZERO
	other.p = Vector2(2, 0)
	other.v = Vector2.ZERO
	gunner.charge.arm_l = 0.0
	gunner.face(Vector2.RIGHT)
	for k in 30:
		gunner.show_frame(1.0 / 30.0)
	var s0: float = gunner.spin
	var mz: Vector3 = gunner.muzzle("arm_l")
	g.robot_fire(gunner, "arm_l", other)
	check(gunner.ammo.arm_l < a0 and gunner.mass < m0, "  RAPID in a hand: a shot, one fewer, lighter", "%d > %d" % [a0, gunner.ammo.arm_l])
	check(gunner.v.x < 0.0 and gunner.spin < s0, "  ...it pushes the shooter back and costs it spin")
	check(g.bullets[-1].p.distance_to(Vector2(mz.x, mz.z)) < 0.7 and mz.x > gunner.p.x + 0.2 and absf(mz.z) > 0.05, "  the shot comes out of the gun in its hand (in front, off to one side)")
	check(gunner.swing.get("arm_l", 0.0) > 0.0, "  ...and the arm kicks")
	gunner.ammo.arm_l = 0
	gunner.charge.arm_l = 0.0
	var nb: int = g.bullets.size()
	g.robot_fire(gunner, "arm_l", other)
	check(g.bullets.size() == nb, "  none left: it can't fire")
	# melee: the axe swings at what's in reach
	other.p = Vector2(gunner.p.x + gunner.radius() + other.radius() + 0.2, 0)
	other.v = Vector2.ZERO
	other.spin = 60.0
	gunner.charge.arm_r = 0.0
	gunner.aim_wait = 5.0
	g._robot_think(gunner, [other], 1.0 / 60.0)
	check(other.spin < 60.0 and other.v.x > 0.0 and gunner.swing.get("arm_r", 0.0) > 0.0, "AXE: in reach, it swings - a hit, knocked away", "spin %.1f, pushed %.2f" % [other.spin, other.v.x])
	other.p.x += 2.0
	other.spin = 60.0
	gunner.charge.arm_r = 0.0
	g._robot_think(gunner, [other], 1.0 / 60.0)
	check(other.spin == 60.0, "  out of reach: it doesn't")
	var gap: float = gunner.radius() + other.radius() + 0.6
	other.p = Vector2(gunner.p.x + gap, 0)
	rob.arm_r = ["spear", 1]
	gunner.robot = rob.duplicate(true)
	var spear_reaches: bool = g.in_reach(gunner, other, "arm_r")
	gunner.robot.arm_r = ["fist", 1]
	check(spear_reaches and not g.in_reach(gunner, other, "arm_r"), "  a SPEAR reaches further than a FIST")
	gunner.robot.erase("arm_r")
	check(gunner.part("arm_r") == "punch" and Data.ROBOT_PARTS.punch.hit[0] < Data.ROBOT_PARTS.fist.hit[0], "  an empty arm punches (weakly)")
	# rockets: straight, blow up
	gunner.robot.arm_r = ["rockets", 1]
	gunner.ammo.arm_r = 8
	gunner.charge.arm_r = 0.0
	other.p = Vector2(1.5, 0)
	other.v = Vector2.ZERO
	other.spin = 60.0
	g.robot_fire(gunner, "arm_r", other)
	for k in 90:
		g._bullets_step(1.0 / 60.0)
		g._flashes_step(1.0 / 60.0)
	check(other.spin < 60.0 and g.bullets.is_empty(), "ROCKETS: fly straight and blow up", "spin %.1f" % other.spin)
	# missiles: the shoulders' turn after it a little; the back's aims where it'll be
	other.spin = 60.0
	other.v = Vector2(0, 2.0)
	gunner.charge.back = 0.0
	g.robot_fire(gunner, "back", other)
	var bm: Dictionary = g.bombs[-1]
	check(bm.to.y > other.p.y + 1.0 and bm.get("chase", 0.0) == 0.0 and gunner.ammo.back == 0, "BACK MISSILE: one; aimed where it's going, doesn't turn", "lands at %s" % str(bm.to))
	gunner.charge.sh_l = 0.0
	g.robot_fire(gunner, "sh_l", other)
	check(g.bombs[-1].get("chase", 0.0) > 0.0 and g.bombs[-1].blast < bm.blast, "  SHOULDER MISSILES: turn after it a little, a smaller blast")
	for k in 200:
		g._bombs_step(1.0 / 60.0)
		g._flashes_step(1.0 / 60.0)
	check(g.bombs.is_empty(), "  ...they land")
	# a whole powered fight plays out
	g._setup_event()
	g.just_watch()
	var t_watch := 0.0
	var used := false
	while g.mode == "watch" and t_watch < 70.0:
		g.step_watch(1.0 / 30.0)
		t_watch += 1.0 / 30.0
		for t in g.nodes:
			if not t.swing.is_empty():
				used = true
	check(g.mode == "result" and used, "  a robot fight: they fire and swing, to a result", "%.1f s" % t_watch)
	# what they go for
	var a = g.nodes[0]
	var t1 = _top()
	var t2 = _top()
	t1.spin = 10.0
	t2.spin = 50.0
	t1.p = Vector2(5, 0)
	t2.p = Vector2(1, 0)
	a.p = Vector2.ZERO
	a.set_meta("aim", "weakest")
	check(g._target_of(a, [t1, t2]) == t1, "HABITS: one goes for the weakest")
	a.set_meta("aim", "strongest")
	check(g._target_of(a, [t1, t2]) == t2, "  one for the strongest")
	a.set_meta("aim", "nearest")
	check(g._target_of(a, [t1, t2]) == t2, "  one for the nearest")
	t1.free()
	t2.free()
	# FIRE: back a powered top with a weapon - it waits for you
	g.roster[g.fight_now().tops[0]].robot.arm_l = ["rapid", 1]
	g._setup_event()
	g.choose(0)
	g.stake = 1
	g.place_bet()
	check(g.can_fire_button() and not g.can_fire(g.nodes[0]), "FIRE: your top holds fire")
	g.hud._input(_touch(g.hud.fire_button().get_center(), true))
	check(g.fire_held and g.can_fire(g.nodes[0]), "  held down: it fires")
	g.hud._input(_touch(g.hud.fire_button().get_center(), false))
	check(not g.fire_held, "  let go: it stops")
	# limits grow
	g.bet_wins = 3
	check(g.bet_cap() == 50, "win 3 bets: you can bet $50")
	g.bet_wins = 8
	check(g.bet_cap() == 100, "  8: $100")
	check(Data.PIT.speed == [2, 4], "fights play at x2 (x4 fast)")
	var od: Array = Roster.odds([{"elo": 1100.0}, {"elo": 900.0}], [0, 1])
	check(od[0] < od[1], "the odds: the better record pays less", str(od))
	var ls: Array = Roster.launch_of({"strength": 1.0, "nerve": 0.9})
	var lw: Array = Roster.launch_of({"strength": 0.0, "nerve": 0.9})
	var lsh: Array = Roster.launch_of({"strength": 0.5, "nerve": 0.0})
	var lst: Array = Roster.launch_of({"strength": 0.5, "nerve": 1.0})
	check(ls[0] > lw[0] and lsh[1] - lsh[0] > lst[1] - lst[0], "OWNERS: strong launches harder; nervous all over the place")
	# which way they spin: each owner always the same way; launched round the rim that way
	var cw := 0
	for e in g.roster:
		if e.owner.clockwise:
			cw += 1
	check(cw > 0 and cw < g.roster.size(), "SPIN: some owners spin clockwise, some counterclockwise", "%d clockwise" % cw)
	g._setup_event()
	var t0 = g.nodes[0]
	check(t0.spin_dir == (-1.0 if g.roster[g.fight_now().tops[0]].owner.clockwise else 1.0), "  always their way")
	t0.spin_dir = 1.0
	g._launch_top(t0, 0.0, 0.8, false)
	var ccw_v: Vector2 = t0.v
	t0.spin_dir = -1.0
	g._launch_top(t0, 0.0, 0.8, false)
	check(signf(ccw_v.y) != signf(t0.v.y), "  launched round the rim the way it spins")
	var hit := []
	for dirs in [[1.0, 1.0], [1.0, -1.0]]:
		var x = _top()
		var y = _top()
		g.add_child(x)
		g.add_child(y)
		x.spin_dir = dirs[0]
		y.spin_dir = dirs[1]
		x.max_spin = 80.0
		y.max_spin = 80.0
		x.spin = 60.0
		y.spin = 60.0
		x.p = Vector2(-0.45, 0)
		y.p = Vector2(0.45, 0)
		x.v = Vector2(2, 0)
		y.v = Vector2(-2, 0)
		g._pair_wait.clear()
		g._collide(x, y)
		hit.append(60.0 - x.spin)
		x.free()
		y.free()
	check(hit[1] > hit[0], "  spinning opposite ways: they hit each other harder", "%.1f > %.1f" % [hit[1], hit[0]])
	# blades: where they are when they meet
	var bt = _top()
	g.add_child(bt)
	bt.setup({"mass": 1.0, "drain": 0.0, "drive": 0.0, "spin": 80.0, "scale": 1.0, "color": Color.WHITE, "spikes": 4, "style": "fang", "length": 1.0}, {}, 0)
	var tips := []
	for k in 16:
		tips.append(bt.edge(TAU * k / 16.0))
	tips.sort()
	check(tips[-1] - tips[0] > 0.2, "BLADES: a top reaches further where a blade points than in a gap", "%.2f to %.2f" % [tips[0], tips[-1]])
	var steep := []
	for k in 32:
		steep.append(bt.edge_steep(TAU * k / 32.0))
	steep.sort()
	check(steep[-1] > 0.5 and steep[0] < 0.2, "  some of its outline's steep (hits hard), some smooth (glances)")
	# shape against shape: up and down, and the spin's sideways knock
	var sa = _top()
	var sb = _top()
	g.add_child(sa)
	g.add_child(sb)
	for t in [sa, sb]:
		t.setup({"mass": 1.0, "drain": 0.0, "drive": 0.0, "spin": 80.0, "scale": 1.0, "color": Color.WHITE, "spikes": 4, "style": "hook", "length": 0.8}, {}, 0)
		t.state = "spinning"
		t.spin = 70.0
		t.max_spin = 80.0
	sa.p = Vector2(-0.55, 0)
	sb.p = Vector2(0.55, 0)
	var level: Dictionary = g._contact(sa, sb)
	sa._tilt.rotation = Vector3(0, 0, 0.6)  # leaning hard: its blades tip up over the other's
	var leaning: Dictionary = g._contact(sa, sb)
	check(not level.is_empty() and level.steep_a + level.steep_b >= 0.0 and (leaning.is_empty() or leaning.steep_a == 0.0), "SHAPES: blades meet shape to shape; leaning hard, they pass over (only the bodies can meet)")
	sa._tilt.rotation = Vector3.ZERO
	sa.v = Vector2(2, 0)
	sb.v = Vector2(-2, 0)
	g._pair_wait.clear()
	var hit_side := false
	for k in 20:  # (some turn of the blades where they meet)
		sa._angle = k * 0.3
		sb._angle = k * 0.2
		sa.p = Vector2(-0.5, 0)
		sb.p = Vector2(0.5, 0)
		sa.v = Vector2(2, 0)
		sb.v = Vector2(-2, 0)
		g._pair_wait.clear()
		g._collide(sa, sb)
		if absf(sa.v.y) > 0.3:
			hit_side = true
	check(hit_side, "  a clash knocks them sideways too (the blades' spin where they meet)")
	sa.free()
	sb.free()
	bt.free()
	# testing mode: $100,000, no betting limit
	g.get_script().test_mode = true
	g.new_game()
	check(g.coins == Data.TESTING_MONEY and g.bet_cap() >= 1000000 and g.save_path() != g.PIT_SAVE, "TESTING MODE: $100,000, no betting limit, its own save")
	g.get_script().test_mode = false
	# TRUE SIM: real 3D bodies
	g.get_script().true_sim = true
	Engine.physics_ticks_per_second = Data.TRUE_SIM.ticks
	g._clear_nodes()
	g.league = ""
	g.mode = "town"
	g.leagues.metal.done = 0
	g.go("metal")
	g.just_watch()
	check(g.nodes.all(func(t): return t.live and t.spinning()), "TRUE SIM: the tops are real bodies, dropped in spinning")
	var y0: float = g.nodes[0]._rb.global_position.y
	for k in 240:
		await physics_frame
	var upright: Array = g.nodes.filter(func(t): return t.spinning() and t._rb.global_basis.y.y > 0.85)
	check(g.nodes[0]._rb.global_position.y < y0 and upright.size() >= 1, "  they've landed and spin upright (held by their spin)", "%d upright" % upright.size())
	g.fast = true
	var frames := 0
	while g.mode == "watch" and frames < 6000:
		await physics_frame
		frames += 1
	Engine.time_scale = 1.0
	check(g.mode == "result", "  ...and fight it out to a result", "winner %d after %d steps, %d clashes" % [g.winner, frames, g.contacts])
	g.get_script().true_sim = false
	Engine.physics_ticks_per_second = 60
	print("PIT %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)


func _top():
	var t = load("res://scripts/top.gd").new()
	t.state = "spinning"
	return t


func _touch(p: Vector2, down: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = p
	e.pressed = down
	return e
