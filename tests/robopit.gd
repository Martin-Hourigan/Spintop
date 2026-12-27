extends SceneTree
## ROBOT PIT checks: godot --headless --path . --script res://tests/robopit.gd

const Data = preload("res://scripts/data.gd")
const Roster = preload("res://scripts/roster.gd")
const Top = preload("res://scripts/top.gd")

var g
var fails := 0


func _initialize() -> void:
	create_timer(150.0).timeout.connect(func():
		print("TIMED OUT")
		quit(1))
	g = load("res://scenes/robopit.tscn").instantiate()
	root.add_child(g)
	_run.call_deferred()


func check(ok: bool, what: String, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## The first two tops of this fight: the first rebuilt with this frame and
## these parts; both spinning, facing each other 4 apart.
func pair(frame: String, robot: Dictionary) -> Array:
	var e: Dictionary = g.roster[g.fight_now().tops[0]]
	e.frame = frame
	e.robot = robot
	g._setup_event()
	var a = g.nodes[0]
	var b = g.nodes[1]
	for t in [a, b]:
		t.state = "spinning"
		t.hover = 0.0
		t.spin = 60.0
		t.v = Vector2.ZERO
	a.p = Vector2(-2, 0)
	b.p = Vector2(2, 0)
	a.face(Vector2.RIGHT)
	b.face(Vector2.LEFT)
	return [a, b]


func watch() -> float:
	var t := 0.0
	while g.mode == "watch" and t < 70.0:
		g.step_watch(1.0 / 30.0)
		t += 1.0 / 30.0
	return t


func _run() -> void:
	await frames(2)
	check(g.mode == "town" and g.leagues.keys() == ["electric", "nuclear"], "ROBOT PIT: town, two leagues - ELECTRIC and NUCLEAR", str(g.leagues.keys()))
	check(g.can_enter("electric") and not g.can_enter("nuclear"), "  ELECTRIC open; NUCLEAR needs a $%d deposit" % Data.ROBO_LEAGUES.nuclear.deposit)
	check(Top.ps1 and g.arena.ps1, "  the gritty look is on")
	for id in ["electric", "nuclear"]:
		var lg: Dictionary = Data.ROBO_LEAGUES[id]
		var r: Array = g.leagues[id].roster
		check(r.all(func(e): return Data.FRAMES.has(e.frame) and e.robot.keys() == Data.FRAMES[e.frame].slots), "%s: every top a robot in a frame, every slot filled" % lg.name)
		check(r.all(func(e): return Roster.robot_cost(e.robot) <= Data.FRAMES[e.frame].cap + lg.cap), "  within what its frame can carry")
		check(r.all(func(e): return e.robot.values().all(func(x): return x[1] >= lg.levels[0] and x[1] <= lg.levels[1])), "  parts at levels %d-%d" % lg.levels)
		check(r.all(func(e): return e.robot.keys().all(func(k): return e.robot[k][0] in Data.ROBO_FOR[Data.slot_kind(k)])), "  each part fits its slot")
		check(r.all(func(e): return e.shape.size == Data.POWERED_SIZE), "  one size of spinner")
	var seen := {}
	for id in g.leagues:
		for e in g.leagues[id].roster:
			seen[e.frame] = true
	check(seen.size() == Data.FRAMES.size(), "  all five frames turn up", str(seen.keys()))
	g.hud._tap(g.hud.places().electric.get_center())
	check(g.league == "electric" and g.mode == "bet" and g.card[-1].kind == "ffa", "ELECTRIC: duels and a free-for-all")
	# frames
	var p := pair("four_arm", {"arm_l": ["rapid", 1], "arm_r": ["axe", 1], "arm_l2": ["fist", 1], "arm_r2": ["spear", 1], "back": ["booster", 1], "head": ["sensor", 1]})
	check(p[0]._arms.size() == 4 and p[0].has_muzzle("arm_r2"), "FOUR-ARM: four arms")
	p = pair("no_arms", {"back": ["back_missile", 1], "back2": ["power_bank", 1], "back3": ["ammo_bank", 1], "head": ["armour", 1]})
	check(p[0]._arms.is_empty() and not "arm_l" in p[0].robot_slots() and p[0].has_muzzle("back"), "NO-ARMS: no arms (no punches), three back slots")
	p = pair("twin_head", {"arm_l": ["laser", 1], "arm_r": ["shield", 1], "back": ["back_missile", 1], "head": ["laser_eye", 1], "head2": ["radar", 1]})
	check(p[0].has_muzzle("head") and not p[0].has_muzzle("sh_l"), "TWIN-HEAD: two heads, no shoulders")
	p = pair("gunner", {"arm_l": ["rapid", 1], "arm_r": ["rapid", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "sh_l2": ["missiles", 1], "sh_r2": ["homing_ammo", 1], "head": ["sensor", 1]})
	check(p[0].has_muzzle("sh_l2") and p[0].has_muzzle("sh_r2"), "GUNNER: four shoulder slots")
	# heads and gear
	var plain := pair("standard", {"arm_l": ["rapid", 1], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "back": ["back_missile", 1], "head": ["sensor", 1]})
	var guard0: float = plain[0].guard
	var spin0: float = plain[0].max_spin
	var ammo0: int = plain[0].ammo.sh_l
	p = pair("standard", {"arm_l": ["rapid", 1], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "back": ["power_bank", 3], "head": ["armour", 1]})
	check(p[0].guard > guard0, "ARMOUR HEAD: takes less of a hit", "%.2f > %.2f" % [p[0].guard, guard0])
	check(p[0].max_spin > spin0, "POWER BANK: more spin", "%.1f > %.1f" % [p[0].max_spin, spin0])
	p = pair("standard", {"arm_l": ["rapid", 1], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "back": ["ammo_bank", 3], "head": ["sensor", 1]})
	check(p[0].ammo.sh_l > ammo0 and p[0].ammo.arm_l > Data.ROBOT_PARTS.rapid.ammo[0], "AMMO BANK: more shots for every weapon", "%d > %d" % [p[0].ammo.sh_l, ammo0])
	p = pair("standard", {"arm_l": ["rapid", 1], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["homing_ammo", 1], "back": ["booster", 1], "head": ["radar", 1]})
	p[0].charge.arm_l = 0.0
	g.robot_fire(p[0], "arm_l", p[1])
	check(g.bullets[-1].turn > 0.0, "HOMING AMMO: RAPID's shots turn after their target")
	p[0].charge.sh_l = 0.0
	g.robot_fire(p[0], "sh_l", p[1])
	check(g.bombs[-1].chase > Data.ROBOT_PARTS.missiles.chase, "RADAR HEAD: missiles home harder", "%.1f" % g.bombs[-1].chase)
	p[0].charge.back = 0.0
	p[1].p = Vector2(1.5, 0)
	var went := false
	for k in 40:
		p[0].charge.back = 0.0
		if g._boost(p[0], "back", p[1]):
			went = true
			break
	check(went and p[0].v.x > 2.0, "BOOSTER: a burst at its target", "%.1f" % p[0].v.x)
	# shield and piercing
	p = pair("standard", {"arm_l": ["rapid", 1], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "back": ["back_missile", 1], "head": ["sensor", 1]})
	var e1: Dictionary = g.roster[g.fight_now().tops[1]]
	e1.frame = "standard"
	e1.robot = {"arm_l": ["shield", 3], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "back": ["back_missile", 1], "head": ["sensor", 1]}
	p = pair("standard", {"arm_l": ["rapid", 1], "arm_r": ["fist", 1], "sh_l": ["missiles", 1], "sh_r": ["missiles", 1], "back": ["back_missile", 1], "head": ["sensor", 1]})
	var s1: float = p[1].spin
	g.bullets.clear()
	g._bullet(p[0], Vector2(1.0, 0), Vector2.RIGHT, 5.0)
	for k in 30:
		g._bullets_step(1.0 / 60.0)
	check(p[1].spin == s1, "SHIELD: a shot from the front is stopped", "%.1f" % p[1].spin)
	p[1].face(Vector2.RIGHT)
	g._bullet(p[0], Vector2(1.0, 0), Vector2.RIGHT, 5.0)
	for k in 30:
		g._bullets_step(1.0 / 60.0)
	check(p[1].spin < s1, "  ...from behind, it isn't")
	p[1].face(Vector2.LEFT)
	s1 = p[1].spin
	g._bullet(p[0], Vector2(1.0, 0), Vector2.RIGHT, 5.0)
	g.bullets[-1].pierce = true
	for k in 30:
		g._bullets_step(1.0 / 60.0)
	check(p[1].spin < s1, "PIERCING AMMO: through the shield")
	p[1].guard = 0.5
	s1 = p[1].spin
	g._hurt(p[1], 4.0, true)
	check(is_equal_approx(s1 - p[1].spin, 4.0), "  ...and past defences (all of the hit)")
	# a laser eye
	p = pair("twin_head", {"arm_l": ["fist", 1], "arm_r": ["fist", 1], "back": ["back_missile", 1], "head": ["laser_eye", 1], "head2": ["radar", 1]})
	p[0].charge.head = 0.0
	p[0].charge.back = 99.0
	p[0].aim_wait = 0.0
	g._robot_think(p[0], [p[1]], 1.0 / 60.0)
	check(not p[0].warn.is_empty() and p[0].warn.slot == "head", "LASER EYE: warms up, out of its head")
	# whole fights
	var lens := []
	for id in ["electric", "nuclear"]:
		g.leagues[id].paid = true
		for k in 2:
			g.mode = "town"
			g._clear_nodes()
			g.league = ""
			g.leagues[id].done = 0
			g.leagues[id].erase("card_day")
			g.go(id)
			g.event = g.card.size() - 1 if k == 1 else 0
			g._setup_event()
			g.just_watch()
			lens.append(snappedf(watch(), 0.1))
			check(g.mode == "result", "%s %s: it plays to a result" % [id.to_upper(), "FREE-FOR-ALL" if k == 1 else "DUEL"])
	print("  fight lengths (s): " + str(lens))
	print("ROBOPIT " + ("OK" if fails == 0 else "FAILED (%d failed)" % fails))
	quit(0 if fails == 0 else 1)
