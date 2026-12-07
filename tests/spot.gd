extends SceneTree
## Spot checks: godot --headless --path . --script res://tests/spot.gd

const Data = preload("res://scripts/data.gd")
const TopScript = preload("res://scripts/top.gd")

var g
var fails := 0


func _initialize() -> void:
	create_timer(90.0).timeout.connect(func():  # (a broken script mustn't hang it)
		print("TIMED OUT")
		quit(1))
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	_run.call_deferred()


func check(ok: bool, what: String, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Straight into the clash of the fight now.
func _launch() -> void:
	g.fight()
	g.tap()
	g.power = 0.9
	g.tap()
	_land()


## Every top dropping in: down now.
func _land() -> void:
	for t in g.tops():
		if t.state == "dropping":
			t.hover = 0.0
			t.state = "spinning"


func _run() -> void:
	await frames(2)
	check(g.mode == "menu" and not g.run_going, "it opens on the main menu")
	await frames(30)
	check(g.you.spinning() and g.foes.size() == 1 and g.foes[0].spinning(), "  two tops battle behind it")
	g.play()  # (the ladder's off the menu - THE PIT's PLAY - but still here)
	check(g.mode == "start" and g.offers.size() == 3 and g.offers.all(func(o): return o.id in Data.WEAPONS), "PLAY: pick your weapon (three of the four)")
	g.hud._tap(g.hud.reward_rects()[0].get_center())
	check(g.mode == "prefight" and g.stage == 0 and g.hearts == Data.HEARTS, "  picked: the first fight's screen")
	check(g.stats == Data.START_STATS and g.slots == 1 and g.gear.size() == 1 and g.gear.keys()[0] in Data.WEAPONS, "  your top: stats at 1, one slot, your weapon in it", str(g.gear))
	g.gear = {"rapid": 1}
	check(g.foes.size() == 1 and g.foes_text() == "PIP", "  who's next shown", g.foes_text())
	g.hud._tap(g.hud.back_button().get_center())
	check(g.mode == "menu", "  < MENU: the menu")
	g.continue_run()
	check(g.mode == "prefight", "  CONTINUE: back to it")
	# the WORKSHOP: SHAPE
	g.hud._tap(g.hud.workshop_button().get_center())
	check(g.mode == "workshop" and g.tab == "shape", "WORKSHOP: the shape, in steps")
	var rows: Dictionary = g.hud.shape_rows()
	var m0: float = g.you.mass
	var p0: int = Data.points(g.shape)
	g.hud._tap(rows.thick.plus.get_center())
	check(Data.step_of("thick", g.shape.thick) == 3 and g.you.mass > m0 and Data.points(g.shape) == p0 + 1, "  THICKNESS +: a step thicker, heavier, a material point more")
	g.hud._tap(rows.thick.minus.get_center())
	check(Data.points(g.shape) == p0, "  -: back, the point back")
	while g.shape_step("size", 1):
		pass
	check(Data.points(g.shape) == g.material_cap() and g.material_flash > 0.0, "  SIZE + till the material's all used: no more (it flashes)", "%d / %d" % [Data.points(g.shape), g.material_cap()])
	var st0: float = g.shape.style
	g.hud._tap(rows.style.plus.get_center())
	check(g.shape.style != st0 and Data.points(g.shape) == g.material_cap(), "  SHAPE >: the next blade shape, free")
	g.shape = {"size": 1.3, "blades": 8, "length": 1.0, "style": 1.0, "thick": 1.0, "rim": 0.5}
	g._fit_shape()
	check(Data.points(g.shape) <= g.material_cap(), "  a shape too big for your material: cut down to fit")
	g.shape = Data.SHAPE_START.duplicate()
	var shape_of := func(changes: Dictionary) -> Dictionary:
		var sh: Dictionary = Data.SHAPE_START.duplicate()
		sh.merge(changes, true)
		return Data.shape_stats(sh, g.stats)
	var base: Dictionary = shape_of.call({})
	check(shape_of.call({"style": 2.0}).atk > base.atk and shape_of.call({"style": 0.0}).guard > base.guard, "  FANG hits harder, ROUND loses less to hits")
	check(shape_of.call({"rim": 1.0}).drain < base.drain and shape_of.call({"rim": 0.0}).steady < base.steady, "  weight at the RIM: spin lasts; at the CENTRE: steadier")
	var big: Dictionary = shape_of.call({"size": 1.2, "thick": 1.0})
	check(big.mass > base.mass and big.spin < base.spin, "  bigger and thicker: heavier, spins up slower")
	check(shape_of.call({"blades": 8, "length": 1.0}).atk > base.atk and shape_of.call({"blades": 8, "length": 1.0}).drain > base.drain, "  more, longer blades: harder hits, more drag")
	g.shape = Data.SHAPE_START.duplicate()
	g._show_you()
	# ...PAINT: colours, pattern, icon
	g.hud._tap(g.hud.tab_rects().paint.get_center())
	check(g.tab == "paint", "  the PAINT tab")
	g.hud._tap(g.hud.swatches(0)[3].get_center())
	check(g.paint.color == 3 and g.you.color == Data.PAINTS[3], "  a colour tapped: your top that colour")
	g.hud._tap(g.hud.swatches(1)[5].get_center())
	g.hud._tap(g.hud.pattern_arrows()[1].get_center())
	check(g.paint.color2 == 5 and g.paint.pattern == Data.PATTERNS[1], "  the second colour, the next pattern")
	for pat in Data.PATTERNS:
		for icon in Data.ICON_ORDER:
			g.paint.pattern = pat
			g.set_paint("icon", icon)
	check(g.you.spinning() == false and g.paint.icon == Data.ICON_ORDER[-1], "  every pattern and icon builds")
	g.hud._tap(g.hud.icon_rects()[1].get_center())
	check(g.paint.icon == Data.ICON_ORDER[1], "  an icon tapped: on the middle")
	g.hud._tap(g.hud.done_button().get_center())
	check(g.mode == "prefight" and g.you.color == Data.PAINTS[3], "  DONE: back, painted")
	g.hud._tap(g.hud.fight_button().get_center())
	await frames(2)
	check(g.mode == "aim" and g.you.hover > 3.0 and g.foes[0].hover > 3.0, "FIGHT: aim - the tops held up over the bowl")
	g.tap()
	g.power = 0.9
	g.tap()
	check(g.mode == "clash" and g.you.state == "dropping" and g.perfect, "  aim, power (in the gold): launched, perfect - they drop in")
	var landed := false
	for k in 5000:
		await process_frame
		if g.you.spinning() and g.foes[0].spinning():
			landed = true
			break
	check(landed and g.you.hover == 0.0 and g.mode == "clash", "  ...land and spin off (nobody won or lost while they fell)")
	# the stats do what they say
	var lo := Data.player_look({"tip": 1, "material": 1, "launch": 1})
	var hi := Data.player_look({"tip": 5, "material": 5, "launch": 5})
	check(hi.drain < lo.drain and hi.spin > lo.spin and Data.material_cap(5) > Data.material_cap(1), "TIP loses less spin, LAUNCH spins more, MATERIAL: a bigger cap")
	# pause
	g.hud._tap(g.hud.pause_button().get_center())
	var t0: float = g.fight_time
	await frames(4)
	check(g.paused and g.fight_time == t0, "the pause button: everything stops")
	g.hud._tap(g.hud.pause_buttons().resume.get_center())
	check(not g.paused, "  RESUME")
	# it plays itself: your weapon fires at the nearest by itself
	g.you.p = Vector2(-2, 0)
	g.you.v = Vector2.ZERO
	g.foes[0].p = Vector2(2, 0)
	g.foes[0].v = Vector2.ZERO
	g.you.charge.rapid = 0.0
	g.you.aim_wait = 0.0
	g.you.charge.dash = 9.0
	var s0: float = g.foes[0].spin
	g._gear(0.01)
	check(g.bullets.size() == 1, "it plays itself: your RAPID fires at the nearest (one shot at level 1)")
	for k in 40:
		g.foes[0].p = Vector2(2, 0)
		g._bullets_step(1.0 / 60.0)
	check(g.bullets.is_empty() and g.foes[0].spin < s0 - 2.0, "  it hits", "%.1f > %.1f" % [s0, g.foes[0].spin])
	# ...and dashes by itself: out of a missile's blast
	g.you.charge.dash = 0.0
	g.you.p = Vector2(0, 0)
	g.you.v = Vector2.ZERO
	g.bombs.append({"from": Vector2(3, 0), "to": Vector2(0.3, 0), "t": 0.5, "flight": 1.0, "team": 1, "hit": 10.0, "blast": 1.5,
		"node": Node3D.new(), "mark": Node3D.new(), "gone": false})
	g.you.aim_wait = 9.0
	g._think(g.you, g._enemies_of(0), 0.01)
	check(not g.you.ready("dash") and g.you.v.x < -3.0, "  ...and DASHES by itself, out of a missile's blast")
	for b in g.bombs:
		b.node.free()
		b.mark.free()
	g.bombs.clear()
	# HOMING curves after its target
	g.gear = {"homing": 1}
	g._prefight()
	_launch()
	g.you.p = Vector2(-2, 0)
	g.foes[0].p = Vector2(1, 2.5)
	g.foes[0].v = Vector2.ZERO
	g.you.charge.homing = 0.0
	g.use(g.you, "homing", Vector2(2, 0), g.foes[0])  # fired off to the side of it
	var hs: float = g.foes[0].spin
	for k in 120:
		g.foes[0].p = Vector2(1, 2.5)
		g._bullets_step(1.0 / 60.0)
		if g.bullets.is_empty():
			break
	check(g.foes[0].spin < hs, "HOMING: a shot fired off to one side curves round and hits")
	# laser: a beam to the rim, everything across it
	g.gear = {"laser": 1}
	g.stage = 1
	g._prefight()
	_launch()
	g.you.p = Vector2(-3, 0)
	g.foes[0].p = Vector2(0, 0.2)
	g.foes[1].p = Vector2(2.5, -0.2)
	g.foes[2].p = Vector2(0, 3)
	var sp := [g.foes[0].spin, g.foes[1].spin, g.foes[2].spin]
	g.you.charge.laser = 0.0
	g.use(g.you, "laser", Vector2(0, 0))
	check(g.foes[0].spin < sp[0] and g.foes[1].spin < sp[1] and g.foes[2].spin == sp[2], "LASER: hits everything along the line, nothing off it")
	check(g.flashes.size() == 1, "  the beam shows")
	# missiles: lobbed, land, blast an area - you too
	g.gear = {"missiles": 1}
	g.stage = 0
	g._prefight()
	_launch()
	g.you.p = Vector2(-1.0, 0)
	g.you.v = Vector2.ZERO
	g.foes[0].p = Vector2(0.3, 0)
	g.foes[0].v = Vector2.ZERO
	g.you.charge.missiles = 0.0
	var ys: float = g.you.spin
	var fs: float = g.foes[0].spin
	g.use(g.you, "missiles", Vector2(0, 0))
	check(g.bombs.size() == 1, "MISSILES: one lobbed (a circle where it lands)")
	g._bombs_step(Data.GEAR.missiles.flight * 0.5)
	check(g.bombs.size() == 1 and g.bombs[0].node.position.y > 2.0 and g.foes[0].spin == fs, "  up in the air: nothing yet")
	g._bombs_step(Data.GEAR.missiles.flight * 0.6)
	check(g.bombs.is_empty() and g.foes[0].spin < fs - 5.0 and g.foes[0].v.x > 0.0, "  it lands: they lose spin, thrown out")
	check(g.you.spin < ys and g.you.v.x < 0.0, "  ...and your own top, in the blast too")
	var blast: float = Data.gear_val("missiles", "blast", 1)
	g.foes[0].p = Vector2(0, 0)
	check(g.in_blast(g.foes[0], Vector2(0, 0), blast), "  the blast's an orb: right on it, hit")
	g.foes[0].p = Vector2(blast + g.foes[0].radius() * 0.5 - 0.15, 0)
	check(g.in_blast(g.foes[0], Vector2(0, 0), blast), "  near its edge on the flat, hit")
	var reach: float = blast + g.foes[0].radius() * 0.5 - 0.05  # just inside it, measured flat
	g.foes[0].p = Vector2(4.0 + reach, 0)  # that far up the slope from a blast at 4 out
	var uphill: bool = g.in_blast(g.foes[0], Vector2(4.0, 0), blast)
	g.foes[0].p = Vector2(4.0 - reach, 0)  # ...and that far down it
	var downhill: bool = g.in_blast(g.foes[0], Vector2(4.0, 0), blast)
	check(not uphill and downhill, "  on the slope: the orb reaches less far uphill than down (height counts)")
	# the circles on the bowl follow its curve (never under its surface), even by the rim
	var low := INF
	for c in [Vector2.ZERO, Vector2(4.5, 0), Vector2(0, -5.6)]:
		var faces: PackedVector3Array = g._area_mesh(c, 1.7).get_faces()
		for q in faces:
			low = minf(low, q.y - Data.bowl_height(Vector2(q.x, q.z).length()))
	check(low > 0.0, "a missile's circle lies on the bowl, not cutting into it", "%.3f above" % low)
	# theirs fire by themselves: a laser warns first
	g.gear = {}
	g.stage = 6
	g._prefight()
	_launch()
	var okko = g.foes[0]
	okko.charge.laser = 0.0
	okko.aim_wait = 0.0
	g._gear(0.01)
	check(not okko.warn.is_empty() and okko.warn.has("node") == false or not okko.warn.is_empty(), "their LASER: a warning line first")
	var ys2: float = g.you.spin
	g.you.p = okko.p + okko.warn.dir * 2.0
	g.you.v = Vector2.ZERO
	g._gear(Data.GEAR.laser.warn * 0.5)
	check(g.you.spin >= ys2 - 1.0, "  not fired yet")
	g.you.p = okko.p + okko.warn.dir * 2.0
	g._gear(Data.GEAR.laser.warn)
	check(g.you.spin < ys2 - 8.0 and okko.warn.is_empty(), "  then it fires along the line", "%.1f > %.1f" % [ys2, g.you.spin])
	# stopped / knocked out: real bodies that land on the bowl / the table, not through them
	g.gear = {"rapid": 1}
	g.stage = 1
	g._prefight()
	_launch()
	var a = g.foes[0]
	var b = g.foes[1]
	a.p = Vector2(2.0, 1.0)
	a.show_frame(0.0)
	a.topple()
	b.p = Vector2(Data.ARENA_R - b.radius() + 0.01, 0)
	b.v = Vector2(Data.OUT_SPEED + 2.0, 0)
	b.show_frame(0.0)
	g._rim(b)
	check(a._rb != null and b._rb != null and b.state == "out", "a top stopped / knocked out: a physics body now")
	for k in 180:
		await physics_frame
	var ap: Vector3 = a._rb.global_position
	var bp: Vector3 = b._rb.global_position
	var floor_a := Data.bowl_height(Vector2(ap.x, ap.z).length())
	check(ap.y > floor_a - 0.15 and ap.y < floor_a + 0.8, "  the stopped one lies on the bowl (not through it)", "y %.2f, bowl %.2f" % [ap.y, floor_a])
	check(Vector2(bp.x, bp.z).length() > Data.ARENA_R and bp.y > -0.7 and bp.y < 0.6, "  the knocked-out one landed on the table, outside the bowl", "%s" % bp)
	# mines
	g.gear = {"mines": 1}
	g._prefight()
	_launch()
	g.you.mine_wait = 0.0
	g.you.p = Vector2(0, 0)
	g.you.v = Vector2(1, 0)
	g._gear(0.01)
	check(g.mines.size() == 1 and g.mines[0].p.x < 0.0, "MINES: one dropped behind")
	g.foes[0].p = g.mines[0].p
	g.foes[0].v = Vector2.ZERO
	var s2: float = g.foes[0].spin
	g._mines_step(0.5)
	check(g.mines.size() == 1, "  not armed yet: nothing")
	g._mines_step(0.5)
	check(g.mines.is_empty() and g.foes[0].spin < s2 and g.foes[0].v.length() > 1.0, "  armed: it goes off under them")
	# magnet
	g.gear = {"magnet": 1}
	g._prefight()
	_launch()
	g.you.p = Vector2(0, 0)
	g.foes[0].p = Vector2(3, 0)
	g.foes[0].v = Vector2.ZERO
	g._gear(0.5)
	check(g.foes[0].v.x < 0.0, "MAGNET: pulls the nearest one in")
	# blades and guard
	var plain = TopScript.new()
	plain.setup(Data.player_look(g.stats), {}, 0)
	var bladed = TopScript.new()
	bladed.setup(Data.player_look(g.stats), {"blades": 1, "guard": 1}, 0)
	check(bladed.radius() > plain.radius() and bladed.atk > plain.atk and bladed.guard > 0.0, "BLADES reach further, hit harder; GUARD blocks")
	plain.spin = 50.0
	bladed.spin = 50.0
	plain.state = "spinning"
	bladed.state = "spinning"
	g._hurt(plain, 10.0)
	g._hurt(bladed, 10.0)
	check(bladed.spin > plain.spin, "  a guarded top loses less to the same hit")
	plain.free()
	bladed.free()
	# a swarm
	g.gear = {"rapid": 1}
	g.stage = 1
	g._prefight()
	check(g.foes.size() == 3 and g.foes_text() == "3 MINIS", "a swarm: 3 little tops", g.foes_text())
	_launch()
	for f in g.foes:
		f.state = "out"
	g.step(1.0 / 60.0)
	check(g.mode == "fight_end" and g.won and g.gold == Data.GOLD.base + Data.GOLD.each * 3, "  all of theirs out: won, gold", str(g.gold))
	g.end_wait = 0.0
	g.tap()
	check(g.mode == "reward" and g.offers.size() == 3 and g.offers[0].kind == "gear" and g.gear.has(g.offers[0].id), "  a pick of three: your weapon up a level first", str(g.offers[0]))
	check(Data.gear_max("rapid") == 5 and Data.gear_max("guard") == 3 and Data.gear_max("barrage") == 3, "  weapons go to level 5 (combos and the rest 3)")
	var i_stat := -1
	for i in g.offers.size():
		if g.offers[i].kind == "stat":
			i_stat = i
	if i_stat >= 0:
		var st: String = g.offers[i_stat].id
		var before: int = g.stats[st]
		g.take(i_stat)
		check(g.stats[st] == before + 1 and g.stage == 2 and g.mode == "prefight", "  a stat taken: up a level, the next fight", st)
	else:
		var gid: String = g.offers[0].id
		g.take(0)
		check(g.gear.has(gid) and g.stage == 2, "  gear taken: on, the next fight", gid)
	# losing
	_launch()
	var h0: int = g.hearts
	g.you.state = "out"
	g.step(1.0 / 60.0)
	check(g.mode == "fight_end" and not g.won and g.hearts == h0 - 1, "your top out: lost, a heart gone")
	g.end_wait = 0.0
	g.tap()
	check(g.mode == "prefight" and g.stage == 2, "  tap: the same fight again")
	g.hearts = 1
	_launch()
	g._hurt(g.you, 999.0)
	g.step(1.0 / 60.0)
	g.end_wait = 0.0
	g.tap()
	check(g.mode == "run_over", "  the last heart gone: the run's over")
	g.tap()
	check(g.mode == "menu" and not g.run_going, "  tap: the menu")
	# the shop
	g.play()
	g.stage = 3
	g.gold = 40
	g._to_stage()
	g.slots = 1
	g._open_shop()
	check(g.mode == "shop" and g.offers.any(func(o): return o.kind == "slot"), "the shop: gear, a stat, a slot for sale")
	var i_slot := -1
	for i in g.offers.size():
		if g.offers[i].kind == "slot":
			i_slot = i
	g.hud._tap(g.hud.shop_rects()[i_slot].get_center())
	check(g.slots == 2 and g.gold == 40 - Data.PRICES.slot, "  a slot bought: 2 slots, gold spent")
	var i_gear := -1
	for i in g.offers.size():
		if g.offers[i].kind == "gear":
			i_gear = i
	var gid2: String = g.offers[i_gear].id
	g.buy(i_gear)
	check(g.gear.has(gid2) and g.offers[i_gear].sold, "  gear bought: on your top", gid2)
	g.gold = 0
	var left := -1
	for i in g.offers.size():
		if not g.offers[i].get("sold", false):
			left = i
	check(not g.can_buy(left), "  no gold: can't buy")
	g.hud._tap(g.hud.leave_button().get_center())
	check(g.mode == "prefight" and g.stage == 4 and g.foes.size() == 5, "  LEAVE: the next fight (5 minis)")
	# the boss
	g.stage = Data.RUN.size() - 1
	g._prefight()
	check(g.foes[0].lv("missiles") == 2 and g.foes[0].lv("laser") == 1, "the boss: missiles and a laser")
	_launch()
	g.foes[0].state = "out"
	g.step(1.0 / 60.0)
	g.end_wait = 0.0
	g.tap()
	check(g.mode == "champion", "  beaten: CHAMPION")
	# the lines on cards
	var lines: Array = Data.gear_lines("rapid", 1, 2)
	check(lines[0][1] == "1.6S>1.4S", "gear cards show the change", str(lines))
	# combos: two weapons at level 2 - their combo can be offered; it takes both their places
	check(Data.combos_for({"rapid": 2, "missiles": 1}).is_empty() and Data.combos_for({"rapid": 2, "missiles": 2}) == ["barrage"], "COMBOS: offered when you've both weapons at level 2")
	var cg := {"rapid": 2, "missiles": 3, "guard": 1}
	Data.take_gear(cg, "barrage")
	check(cg == {"guard": 1, "barrage": 1}, "  taken: in place of the two (a slot back)", str(cg))
	g.play()
	g.take_start(0)
	g.gear = {"rapid": 2, "laser": 2}
	g.slots = 2
	g.stage = 0
	g._offer_rewards()
	check(g.offers.any(func(o): return o.id == "pulse"), "  a reward offers it", str(g.offers.map(func(o): return o.id)))
	# the camera: all of the bowl before a fight; in, on the tops, when they're close
	g.play()
	for k in 60:
		g.arena.view_all(0.1)
	check(is_equal_approx(g.arena.camera.size, g.arena.FULL_VIEW), "the camera shows the whole bowl")
	for k in 60:
		g.arena.view_points([Vector2(2, 2), Vector2(2.5, 2.2)], 0.1)
	check(g.arena.camera.size < g.arena.CLOSEST + 0.1 and g.arena.camera.position.x > 1.5, "  two tops close: zoomed in on them, only so far", "%.1f" % g.arena.camera.size)
	for k in 60:
		g.arena.view_points([Vector2(-5, 0), Vector2(5, 0)], 0.1)
	check(g.arena.camera.size > g.arena.FULL_VIEW - 1.0, "  far apart: back out")
	check(g.Update.newer("v0.3", "0.2") and not g.Update.newer("v0.2", "0.2"), "the updater compares versions")
	# fights play out by themselves, nothing breaks
	for stage in [0, 4, 9, 11]:
		g.play()
		g.stage = stage
		g.stats = {"tip": 4, "material": 4, "launch": 4}
		g.gear = [{"missiles": 2, "laser": 1, "rapid": 1}, {"homing": 3, "barrage": 1}, {"chain": 2, "seekers": 1}, {"skylaser": 2, "hunters": 2, "pulse": 1}][[0, 4, 9, 11].find(stage)]
		g.slots = 3
		g._prefight()
		_launch()
		var t := 0.0
		while g.mode == "clash" and t < 60.0:
			g.step(1.0 / 30.0)
			t += 1.0 / 30.0
		check(g.mode == "fight_end", "  fight %d plays out by itself" % (stage + 1), "%s in %.0fs" % [g.result, t])
	print("SPOT %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)
