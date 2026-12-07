extends SceneTree
## SPIN CITY checks: godot --headless --path . --script res://tests/spincity.gd

const Roster = preload("res://scripts/spin_roster.gd")
const Sim = preload("res://scripts/spin_sim.gd")

var g
var fails := 0


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		print("TIMED OUT")
		quit(1))
	g = load("res://scenes/spincity.tscn").instantiate()
	root.add_child(g)
	_run.call_deferred()


func check(ok: bool, what: String, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + what + ("  " + info if info != "" else ""))
	if not ok:
		fails += 1


func _run() -> void:
	await process_frame
	check(g.roster.size() == 16 and g.coins == 100 and g.card.size() == 5, "a new game: 16 tops, $100, five fights today")
	check(g.roster.all(func(e): return e.wins + e.losses > 0), "  everyone has form already")
	var kinds: Array = g.card.map(func(ev): return ev.kind)
	check(kinds.has("duel") and kinds.has("ffa"), "  duels and free-for-alls", str(kinds))
	var od: Array = Roster.odds(g.roster, g.card[0].tops)
	check(od.size() == 2 and od.all(func(x): return x >= 1.1), "  odds for the first fight", str(od))
	# walk to the bookie
	g.tap(g.PLACES.bookie.rect.get_center())
	for k in 200:
		g._process(1.0 / 30.0)
		if g.mode != "hub":
			break
	check(g.mode == "bookie", "tap the bookie: you walk there, the window opens", g.mode)
	g.tap(g.bookie_rows()[0].get_center())
	check(g.pick == 0, "  tap a top: backed")
	g.stake = 10
	g.place_bet()
	check(g.mode == "watch" and g.coins == 90, "  BET: $10 down, the fight starts", "%s %d" % [g.mode, g.coins])
	var t := 0.0
	while g.mode == "watch" and t < 60.0:
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	check(g.mode == "result", "  the fight ends (%.0f s)" % t)
	var w: int = g.sim.winner
	var expect: int = 90 + (g.payout if w >= 0 else 10)
	check(g.event == 1 and g.coins == expect, "  paid out right (winner %d, $%d)" % [w, g.coins])
	check(g.sim.lines.size() > 1, "  the commentator talked", str(g.sim.lines.map(func(l): return l[0])))
	# a free-for-all, just watched
	g._back_to_hall()
	g.event = 2
	g.just_watch()
	var n: int = g.sim.tops.size()
	t = 0.0
	while g.mode == "watch" and t < 60.0:
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	check(n >= 4 and g.mode == "result", "a free-for-all of %d plays out (%.0f s)" % [n, t])
	# sleep
	g._back_to_hall()
	var before: int = g.coins
	g.sleep()
	check(g.day == 2 and g.coins == before + 10 and g.event == 0, "HOME: a new day, $10 pocket money, a new card")
	# lots of fights: they end, somebody usually wins
	var ends := 0
	var wins := 0
	for k in 30:
		var s = Sim.new()
		var ids: Array = Roster.pick(16, 2 if k % 2 == 0 else 5, g.rng)
		s.setup(ids.map(func(i): return g.roster[i]), k)
		var tt := 0.0
		while not s.ended and tt < 60.0:
			s.step(1.0 / 30.0)
			tt += 1.0 / 30.0
		ends += 1 if s.ended else 0
		wins += 1 if s.winner >= 0 else 0
	check(ends == 30 and wins >= 25, "30 fights: all end, nearly all with a winner", "%d %d" % [ends, wins])
	print("SPINCITY " + ("OK" if fails == 0 else "FAILED (%d failed)" % fails))
	quit(0 if fails == 0 else 1)
