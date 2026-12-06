extends SceneTree
## THE PIT checks: godot --headless --path . --script res://tests/pit.gd

const Data = preload("res://scripts/data.gd")
const Roster = preload("res://scripts/roster.gd")

var g
var fails := 0


func _initialize() -> void:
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


## Watch the fight to its end (at most a minute), in steps.
func watch() -> float:
	var t := 0.0
	while g.mode == "watch" and t < 70.0:
		g.step_watch(1.0 / 30.0)
		t += 1.0 / 30.0
	return t


func _run() -> void:
	await frames(2)
	# the roster
	var names := {}
	for e in g.roster:
		names[e.name] = true
	check(g.roster.size() == Data.PIT.roster and names.size() == g.roster.size(), "a roster of %d tops, all named differently" % Data.PIT.roster)
	var sizes := []
	var lengths := []
	for e in g.roster:
		sizes.append(e.shape.size)
		lengths.append(e.shape.length)
	sizes.sort()
	lengths.sort()
	check(sizes[-1] - sizes[0] > 0.2 and lengths[-1] - lengths[0] > 0.4, "  builds vary (size, blade length...)", "size %.2f-%.2f" % [sizes[0], sizes[-1]])
	var over: Array = g.roster.filter(func(e): return (e.shape.size - 0.8) / 0.5 + (e.shape.blades - 2.0) / 6.0 + e.shape.length + e.shape.thick > Data.PIT.budget[1] + 0.3)
	check(over.is_empty(), "  ...within a cap (big ones give something up)")
	var played := 0
	for e in g.roster:
		played += e.wins + e.losses
	check(played > 0, "  they've records already (made-up past fights)", "%d results" % played)
	# the day
	check(g.coins == Data.PIT.start and g.day == 1 and g.card.size() == Data.PIT.duels + 1, "day 1: $%d, %d duels and a free-for-all" % [Data.PIT.start, Data.PIT.duels])
	check(g.mode == "bet" and g.nodes.size() == 2 and g.card[-1].kind == "ffa" and g.card[-1].tops.size() >= 4, "  the first fight: a duel, its two tops in the bowl")
	# odds from records
	var a: Dictionary = {"elo": 1100.0}
	var b: Dictionary = {"elo": 900.0}
	var od: Array = Roster.odds([a, b], [0, 1])
	check(od[0] < od[1] and od[0] > 1.0, "the odds: the better record pays less", str(od))
	var ffa: Array = Roster.odds([a, a, b, b, b], [0, 1, 2, 3, 4])
	check(ffa[0] > od[0], "  a free-for-all pays more", str(ffa))
	# looking, betting
	g.hud._tap(g.hud.row_rects()[1].get_center())
	check(g.pick == 1, "a top tapped: picked (the camera goes close on it)")
	g.stake = 10
	g.hud._tap(g.hud.stake_rects()[3].get_center())
	check(g.stake == 20, "  +10: bet $20")
	g.hud._tap(g.hud.stake_rects()[4].get_center())
	check(g.stake == g.coins, "  ALL: everything")
	g.stake = 25
	var c0: int = g.coins
	var od1: float = g.odds[1]
	g.hud._tap(g.hud.bet_button().get_center())
	check(g.mode == "watch" and g.coins == c0 - 25 and g.bet.slot == 1, "BET: the stake's gone, they drop in")
	check(g.nodes.all(func(t): return t.state == "dropping"), "  each dropped in (launched harder or softer)")
	var e0: Dictionary = g.roster[g.fight_now().tops[0]]
	var e1: Dictionary = g.roster[g.fight_now().tops[1]]
	var games0: int = e0.wins + e0.losses + e1.wins + e1.losses
	var took: float = await watch()
	check(g.mode == "result", "  they fight it out by themselves: a result", "%.0f s, winner %d" % [took, g.winner])
	if g.winner == 1:
		check(g.coins == c0 - 25 + roundi(25 * od1), "  your top won: your bet x the odds", "%d" % g.coins)
	elif g.winner == 0:
		check(g.coins == c0 - 25, "  your top lost: the bet's gone")
	else:
		check(g.coins == c0, "  a draw: your bet back")
	check(e0.wins + e0.losses + e1.wins + e1.losses == games0 + (2 if g.winner >= 0 else 0), "  their records")
	g.end_wait = 0.0
	g.hud._tap(Vector2(100, 100))
	check(g.mode == "bet" and g.event == 1, "tap: the next fight")
	g.hud._tap(g.hud.watch_button().get_center())
	check(g.mode == "watch" and g.bet.is_empty(), "JUST WATCH: no bet")
	await watch()
	g.fast = true
	# to the free-for-all
	while g.event < g.card.size() - 1:
		g.end_wait = 0.0
		g.next()
		if g.mode == "bet":
			g.just_watch()
			await watch()
	check(g.nodes.size() >= 4, "the free-for-all: %d tops" % g.nodes.size())
	check(g.mode == "result", "  last one spinning wins", "winner %d" % g.winner)
	g.end_wait = 0.0
	g.next()
	check(g.mode == "dayend", "the day's over")
	var before: int = g.coins
	var played0 := 0
	for e in g.roster:
		played0 += e.wins + e.losses
	g.end_wait = 0.0
	g.next()
	var played1 := 0
	for e in g.roster:
		played1 += e.wins + e.losses
	check(g.day == 2 and g.coins == before + Data.PIT.allowance and g.mode == "bet", "  tap: day 2, +$%d allowance" % Data.PIT.allowance)
	check(played1 > played0, "  fights nobody watched happened overnight (records moved)")
	# broke: you can still watch, and you get your allowance tomorrow
	g.coins = 0
	g._setup_event()
	g.choose(0)
	check(not g.can_bet() and g.stake == 0, "no money: no betting (just watching)")
	print("PIT %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)
