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
	# the streets: tap the arena - you walk there (along the streets), then in
	check(g.mode == "street", "you start on the street, by home")
	var arena: Dictionary = g.Town.PLACES.arena
	g.go_to(Vector2(arena.block.get_center() * g.Town.TILE))
	check(not g.route.is_empty(), "  tap SPIN CITY: a way there", str(g.route.size()))
	var walked := 0.0
	while g.mode == "street" and walked < 40.0:
		g._process(1.0 / 30.0)
		walked += 1.0 / 30.0
	check(g.mode == "hall", "  walked there on foot (%.0f s), inside" % walked, g.mode)
	g.tap(g.HALL.bookie.rect.get_center())
	check(g.mode == "bookie", "inside: tap the bookie - straight there", g.mode)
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
	g.mode = "hall"
	g.event = 2
	g.just_watch()
	var n: int = g.sim.tops.size()
	t = 0.0
	while g.mode == "watch" and t < 60.0:
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	check(n >= 4 and g.mode == "result", "a free-for-all of %d plays out (%.0f s)" % [n, t])
	# the store: a bicycle - faster
	g.coins = 500
	var foot: float = g.speed()
	g.buy("bike")
	check(g.items.has("bike") and g.coins == 460 and g.speed() > foot, "TOY STORE: a bicycle ($40) - faster about town")
	check(not g.can_buy("top"), "  a shop top: $1,000 - not yet")
	g.buy("map")
	check(g.items.has("map") and g.seen(Vector2i(19, 33)), "  the street map: the whole town seen")
	# searching: a bin, once a day
	g.parts = []
	var tries := 0
	while g.parts.size() < 3 and tries < 200:  # (luck: look till something turns up)
		g.searched = {}
		g.search("bin1", "trash")
		tries += 1
	check(g.parts.size() >= 2, "searching bins: parts turn up", str(g.parts))
	g.search("bin1", "trash")
	check(g.found_text[0][0].begins_with("YOU'VE LOOKED"), "  once a day each")
	# the workbench: a top of your own from a body and a tip
	g.parts = [{"id": "tin_lid", "q": 1.0}, {"id": "nail", "q": 1.0}, {"id": "forks", "q": 1.0}]
	g.open_bench()
	check(g.can_build(), "WORKBENCH: a body and a tip - you can build")
	g.build_top()
	check(g.has_mine() and g.roster.size() == 17 and g.parts.is_empty() and g.mine().spikes == 4, "  built: your top (forks - 4 spikes), the parts used", str(g.mine().get("spikes")))
	# enter it in the next fight
	g.event = 0
	g._open_bookie()
	g.enter_top()
	check(g.fight_now().tops.has(16) and g.coins == 460 - 25 - 10, "  entered in a fight ($10)", str(g.coins))
	g.just_watch()
	t = 0.0
	while g.mode == "watch" and t < 60.0:
		g._process(1.0 / 30.0)
		t += 1.0 / 30.0
	check(g.mode == "result" and g.mine().wins + g.mine().losses == 1, "  it fought (%s); a win pays the purse: %d" % ["won" if g.prize > 0 else "lost", g.prize])
	# sleep
	g.mode = "hall"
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
