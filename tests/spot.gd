extends SceneTree
## Spot checks: godot --headless --path . --script res://tests/spot.gd

const Data = preload("res://scripts/data.gd")
const TopScript = preload("res://scripts/top.gd")

var g
var fails := 0


func _initialize() -> void:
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


func _run() -> void:
	await frames(2)
	check(g.mode == "menu" and not g.run_going, "it opens on the main menu (no run to continue)")
	await frames(30)
	check(g.you.spinning() and g.foe.spinning(), "  two tops battle behind it")
	check(g.hud.menu_buttons().has("update") and not g.hud.menu_buttons().has("continue"), "  PLAY and the update button, no CONTINUE")
	g.hud._tap(g.hud.menu_buttons().play.get_center())
	check(g.mode == "garage" and g.owned.size() == Data.START_OWNED.size(), "PLAY: the garage, with the parts you start with")
	g.hud._tap(g.hud.back_button().get_center())
	check(g.mode == "menu" and g.hud.menu_buttons().has("continue"), "  < MENU: back to the menu, now with CONTINUE")
	g.hud._tap(g.hud.menu_buttons()["continue"].get_center())
	check(g.mode == "garage", "  CONTINUE: the garage again")
	g.cycle("ring")
	check(g.parts.ring == "fang", "  a ring row tapped: the next ring you own", g.parts.ring)
	g.cycle("ring")
	check(g.parts.ring == "crown", "  ...and round again")
	# the launch
	g.start_match()
	check(g.mode == "aim", "FIGHT: aim (a marker round the rim)")
	g.hud._tap(g.hud.pause_button().get_center())
	check(g.paused, "  the pause button: paused")
	var a0: float = g.aim
	await frames(5)
	check(g.aim == a0, "  ...everything stopped")
	g.hud._tap(g.hud.pause_buttons().resume.get_center())
	check(not g.paused and g.mode == "aim", "  RESUME: back to it")
	g.tap()
	check(g.mode == "power", "  tap: the power meter")
	g.power = 0.9
	g.tap()
	check(g.mode == "clash" and g.you.spinning() and g.foe.spinning(), "  tap: both launched, spinning")
	check(g.perfect and g.you.spin > g.foe.spin - 50.0, "  a pull in the sweet zone: perfect, more spin")
	# the tops move about the bowl by themselves, spin running down
	var p0: Vector2 = g.you.p
	var s0: float = g.you.spin
	for k in 30:
		g.step(1.0 / 60.0)
	check(g.you.p != p0 and g.you.spin < s0, "  in the clash they move, spin running down")
	# a collision: thrown apart, spin lost
	g.you.p = Vector2(-0.5, 0)
	g.you.v = Vector2(2, 0)
	g.foe.p = Vector2(0.5, 0)
	g.foe.v = Vector2(-2, 0)
	var ys: float = g.you.spin
	var fs: float = g.foe.spin
	g._hit_wait = 0.0
	g._collide(g.you, g.foe)
	check(g.you.v.x < 0 and g.foe.v.x > 0 and g.you.spin < ys and g.foe.spin < fs and g.meter == 1, "  a clash: thrown apart, spin lost, the rush meter fills")
	# a nudge
	var n0: int = g.nudges
	g.you.v = Vector2.ZERO
	g.nudge(Vector2(1, 0))
	check(g.you.v.x > 0 and g.nudges == n0 - 1, "  a swipe: a nudge that way (one fewer left)")
	# out over the rim
	g.foe.state = "spinning"
	g.foe.p = Vector2(Data.ARENA_R - Data.TOP_R + 0.01, 0)
	g.foe.v = Vector2(Data.OUT_SPEED + 1.0, 0)
	g._rim(g.foe)
	check(g.foe.state == "out", "over the rim fast: out of the arena")
	g.you.state = "spinning"
	g._check_end()
	check(g.mode == "round_end" and g.result == "out" and g.points[0] == Data.POINTS.out, "  the round: OUT, your points", str(g.points))
	# slow at the rim: it bounces back
	g.you.state = "spinning"
	g.you.p = Vector2(Data.ARENA_R - Data.TOP_R + 0.01, 0)
	g.you.v = Vector2(Data.OUT_SPEED - 1.0, 0)
	g._rim(g.you)
	check(g.you.spinning() and g.you.v.x < 0, "  slower at the rim: it bounces back in")
	# spin out, the match
	g.end_wait = 0.0
	g.tap()
	check(g.mode == "aim", "tap: the next round")
	g.tap()
	g.tap()
	g.foe.spin = 0.01
	g.step(1.0 / 60.0)
	check(g.result == "spin" and g.mode == "match_end" and g.result_you, "  their spin runs out: a point - 3: the match is yours", str(g.points))
	g.end_wait = 0.0
	g.tap()
	check(g.mode == "reward" and g.rewards.size() == 3, "won: three parts to choose from")
	var pick: String = g.rewards[0]
	g.take(pick)
	check(g.owned.has(pick) and g.rung == 1 and g.mode == "garage" and g.parts[Data.kind_of(pick)] == pick, "  one taken: yours (and on), the next opponent", pick)
	# a burst
	g.start_match()
	g.tap()
	g.tap()
	g.foe.burst = 1.0
	g.you.p = Vector2(-0.5, 0)
	g.you.v = Vector2(4, 0)
	g.foe.p = Vector2(0.5, 0)
	g.foe.v = Vector2(-4, 0)
	g._hit_wait = 0.0
	g._collide(g.you, g.foe)
	g._check_end()
	check(g.foe.state == "broken" and g.result == "break", "a hard hit on a worn top: it bursts apart (BREAK)", g.foe.state)
	var st: Dictionary = TopScript.stats_of({"ring": "saw", "weight": "light", "tip": "rubber"})
	var st2: Dictionary = TopScript.stats_of({"ring": "dome", "weight": "rim", "tip": "needle"})
	check(st.ATTACK > st2.ATTACK and st2.STAMINA > st.STAMINA and st2.DEFENCE > st.DEFENCE, "the parts add up: saw/rubber attacks, dome/rim/needle lasts and defends")
	g.start_match()
	g.pause(true)
	g.hud._tap(g.hud.pause_buttons().menu.get_center())
	check(g.mode == "menu" and not g.paused and g.run_going, "pause - MAIN MENU: the menu, the run kept")
	check(g.Update.newer("v0.2", "0.1") and not g.Update.newer("v0.1", "0.1"), "the updater compares versions")
	print("SPOT %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)
