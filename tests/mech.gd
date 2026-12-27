extends SceneTree
## MECH ARENA checks: godot --headless --path . --script res://tests/mech.gd [-- sections]
## sections: sim, parts, rivals, mode

const D = preload("res://scripts/mech/mech_data.gd")
const Sim = preload("res://scripts/mech/mech_sim.gd")

var fails := 0
var only := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		only = args[0].split(",")
	create_timer(100.0).timeout.connect(func():
		print("TIMED OUT")
		quit(1))
	_run.call_deferred()


func want(sec: String) -> bool:
	return only.is_empty() or sec in only


func check(ok: bool, what: String, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func build(frame: String, parts: Dictionary) -> Dictionary:
	var p := {}
	for slot in D.FRAMES[frame].slots:
		p[slot] = parts.get(slot, "")
	return {"name": "T", "frame": frame, "parts": p, "blade": "two", "color": Color(0.7, 0.6, 0.5)}


func play(a: Dictionary, b: Dictionary, league := "electric", seed_ := 1) -> Sim:
	var s := Sim.new()
	s.setup(a, b, league, seed_)
	while not s.done:
		s.step(1.0 / 30.0)
	return s


## A sim with two still bots facing each other, so one part can be checked.
func stand(a: Dictionary, b: Dictionary, gap := 3.0) -> Sim:
	var s := Sim.new()
	s.setup(a, b, "electric", 3)
	s.bots[0].p = Vector2(-gap * 0.5, 0)
	s.bots[1].p = Vector2(gap * 0.5, 0)
	return s


func _run() -> void:
	if want("rivals"):
		_rivals()
	if want("sim"):
		_sim()
	if want("parts"):
		_parts()
	if want("mode"):
		await _mode()
	print("MECH OK" if fails == 0 else "MECH FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)


func _rivals() -> void:
	var frames := {}
	var ok_cap := true
	var ok_fit := true
	var ok_weapon := true
	for league in D.LEAGUES:
		for i in D.LADDER:
			for seed_ in 8:
				var r := Sim.rival(league, i, seed_)
				frames[r.frame] = true
				if D.points(r) > D.FRAMES[r.frame].cap:
					ok_cap = false
				var armed := false
				for slot in r.parts:
					if not D.fits(r.parts[slot], slot):
						ok_fit = false
					if r.parts[slot] != "" and D.PARTS[r.parts[slot]].kind in ["gun", "beam", "rocket", "melee"]:
						armed = true
				if not armed:
					ok_weapon = false
	check(frames.size() == D.FRAMES.size(), "rivals: every frame turns up", str(frames.keys()))
	check(ok_cap, "rivals: within capacity")
	check(ok_fit, "rivals: parts fit their slots")
	check(ok_weapon, "rivals: always carry a weapon")
	check(Sim.rival("electric", 2, 5) == Sim.rival("electric", 2, 5), "rivals: same seed, same rival")


func _sim() -> void:
	var lens := []
	var hows := {}
	var ok := true
	for league in D.LEAGUES:
		for i in 6:
			var a := Sim.rival(league, D.LADDER - 1, 100 + i)
			var b := Sim.rival(league, D.LADDER - 1, 200 + i)
			var s := play(a, b, league, i)
			lens.append(snappedf(s.t, 0.1))
			hows[s.how] = true
			if s.winner < 0:
				ok = false
	check(ok, "sim: every fight ends with a winner")
	print("      fight lengths (s): ", lens, "  ", hows.keys())


func _parts() -> void:
	# armour
	var s := stand(build("standard", {"head": "armour"}), build("standard", {}))
	s.hurt(s.bots[0], 10.0, false)
	s.hurt(s.bots[1], 10.0, false)
	check(is_equal_approx(s.bots[0].hp, s.bots[0].hp_max - 8.0) and is_equal_approx(s.bots[1].hp, s.bots[1].hp_max - 10.0), "armour takes less")
	s.hurt(s.bots[0], 10.0, true)
	check(is_equal_approx(s.bots[0].hp, s.bots[0].hp_max - 18.0), "piercing ignores armour")
	# power bank
	s = stand(build("no_arms", {"back": "power_bank"}), build("standard", {}))
	check(s.bots[0].spin_max > s.bots[1].spin_max, "power bank: more spin")
	# ammo bank
	s = stand(build("standard", {"arm_r": "rapid", "back": "ammo_bank"}), build("standard", {"arm_r": "rapid"}))
	check(s.bots[0].ammo.arm_r > s.bots[1].ammo.arm_r, "ammo bank: more ammo")
	# shield, front and back
	s = stand(build("standard", {}), build("standard", {"arm_l": "shield"}))
	s.bots[1].face = PI
	check(s._blocks(s.bots[1], Vector2.RIGHT), "shield blocks from the front")
	check(not s._blocks(s.bots[1], Vector2.LEFT), "shield doesn't block from behind")
	# rapid fires and hits a still target
	s = stand(build("standard", {"arm_r": "rapid", "head": "sensor"}), build("standard", {}))
	var hp0: float = s.bots[1].hp
	for i in 150:
		s.bots[1].v = Vector2.ZERO
		s.bots[1].p = Vector2(1.5, 0)
		s.step(1.0 / 30.0)
	check(s.bots[1].hp < hp0, "rapid hits")
	# homing ammo turns shots
	s = stand(build("standard", {"arm_r": "rapid", "arm_l": "homing_ammo"}), build("standard", {}))
	s._fire(s.bots[0], s.bots[1], "arm_r", D.PARTS.rapid)
	check(s.shots[-1].turn > 0.0, "homing ammo: shots home")
	# missiles home, radar harder
	s = stand(build("standard", {"sh_l": "missiles", "head": "radar"}), build("standard", {"sh_l": "missiles"}))
	s._fire(s.bots[0], s.bots[1], "sh_l", D.PARTS.missiles)
	s._fire(s.bots[1], s.bots[0], "sh_l", D.PARTS.missiles)
	check(s.shots[0].turn > s.shots[1].turn and s.shots[1].turn > 0.0, "missiles home, radar harder")
	# back missile explodes
	s = stand(build("no_arms", {"back": "back_missile"}), build("standard", {}))
	s._fire(s.bots[0], s.bots[1], "back", D.PARTS.back_missile)
	hp0 = s.bots[1].hp
	for i in 60:
		s.bots[1].v = Vector2.ZERO
		s._shots_step(1.0 / 30.0)
	check(s.bots[1].hp < hp0 - 10.0 and s.bots[0].ammo.back == 0, "back missile: one big blast")
	# melee swings land
	s = stand(build("standard", {"arm_r": "axe"}), build("standard", {}), 1.0)
	hp0 = s.bots[1].hp
	for i in 90:
		s.step(1.0 / 30.0)
	check(s.bots[1].hp < hp0 - 8.0, "axe hits")
	# empty arm punches
	s = stand(build("standard", {}), build("standard", {}), 0.95)
	check(Sim.id_of(s.bots[0], "arm_l") == "punch", "empty arm punches")
	# laser eye warns before it fires
	s = stand(build("twin_head", {"head": "laser_eye"}), build("standard", {}))
	s.bots[0].cd.head = 0.0
	s.step(1.0 / 30.0)
	check(s.bots[0].wind.has("head") and s.beams.is_empty(), "laser eye: warning first")
	# booster bursts
	s = stand(build("standard", {"arm_r": "axe", "back": "booster"}), build("standard", {}), 4.0)
	s.bots[0].cd.back = 0.0
	s.step(1.0 / 30.0)
	check(s.bots[0].v.length() > 3.0, "booster: a burst at the target")
	# toppling
	s = stand(build("standard", {}), build("standard", {}))
	s.bots[0].spin = 0.01
	s.step(1.0 / 30.0)
	check(s.done and s.winner == 1 and s.how == "TOPPLED", "spin out = toppled")


func _mode() -> void:
	var M = load("res://scripts/mech/mech_mode.gd")
	M.testing = true
	var g = load("res://scenes/mech.tscn").instantiate()
	root.add_child(g)
	for i in 3:
		await process_frame
	check(g.screen == "garage", "mode: opens in the garage")
	check(g.money == D.START_MONEY and g.league == "electric", "mode: start money, ELECTRIC")
	# buy and fit
	var m0: int = g.money
	check(g.buy("fist"), "mode: buy a part")
	check(g.money == m0 - D.PARTS.fist.price and g.owned.fist == 2, "mode: paid, owned")
	g.cycle_slot("arm_l")
	check(D.fits(g.player.parts.arm_l, "arm_l"), "mode: a slot cycles to something that fits")
	check(D.points(g.player) <= D.FRAMES[g.player.frame].cap, "mode: within capacity")
	# a fight
	g.start_fight()
	check(g.screen == "fight" and g.sim != null, "mode: fight starts")
	var n := 0
	while not g.sim.done and n < 5000:
		g.step_fight(1.0 / 30.0)
		n += 1
	g.step_fight(0.1)
	check(g.screen == "result", "mode: fight ends on the result")
	var won: bool = g.sim.winner == 0
	var m1: int = g.money
	var r0: int = g.rung
	g.finish()
	check(g.screen == "garage", "mode: back to the garage")
	check(g.money > m1 and (g.rung == r0 + 1 if won else g.rung == r0), "mode: paid, ladder moved")
	# beating ELECTRIC opens NUCLEAR
	g.rung = D.LADDER - 1
	g.start_fight()
	g.sim.bots[1].hp = 0.0
	g.sim.bots[1].state = "broken"
	g.step_fight(0.1)
	g.step_fight(0.1)
	g.finish()
	check(g.league == "nuclear" and g.rung == 0, "mode: ELECTRIC beaten opens NUCLEAR")
	g.queue_free()
	await process_frame
