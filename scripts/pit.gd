extends "res://scripts/game.gd"
## THE PIT: betting on tops. You're a kid with a little money and an
## allowance. The town: your HOUSE (sleep: the day's over, tomorrow's
## allowance) and the leagues - WOOD and METAL (plain tops, duels) and
## POWERED (weapons and gear, duels then a free-for-all; a deposit to get
## in). Each league's fights are on once a day. Every top has an owner who
## launches it (strong: hard; steady: evenly - you only see how they look), a
## tip (sharp, ball, flat) and - in the powered league - a habit of what it
## goes for. Bet on one (up to your limit, which grows as you win bets), or
## just watch. Back a powered top and it holds fire till you hold FIRE.
##
## The tops, their fights and gear are the ladder's (game.gd): here every top
## is its own side; spin runs down; shots weigh something, push back and cost
## spin; the bowl pulls them in more and more, so they always meet.

const Roster = preload("res://scripts/roster.gd")
const PitHud = preload("res://scripts/pit_hud.gd")
const PIT_SAVE := "user://pit.json"
const SAVE_V := 3
static var true_sim := false  # TRUE SIM: the tops are real 3D bodies (set by the menu)
static var test_mode := false  # testing mode (the menu's settings): $100,000, no betting limit, its own save

var rng := RandomNumberGenerator.new()
var leagues := {}  # id -> {roster, done (the day it was last on), paid}
var league := ""  # where you are ("": the town)
var roster: Array = []  # that league's
var coins := 0
var day := 1
var bet_wins := 0  # bets you've won (your limit grows)
var card: Array = []  # the league's fights today: {kind: duel / ffa, tops: [roster index]}
var event := 0
var odds: Array = []
var pick := -1  # the one you're looking at / backing (its place in the fight)
var stake := 10
var bet := {}  # {slot, stake, odds}
var winner := -1
var payout := 0
var fast := false
var fire_held := false  # FIRE held down (your powered top fires)
var nodes: Array = []  # this fight's tops, in order


func _ready() -> void:
	rng.randomize()
	shot_costs = true
	if true_sim:
		Engine.physics_ticks_per_second = Data.TRUE_SIM.ticks
		Engine.max_physics_steps_per_frame = 32
	arena = ArenaScript.new()
	arena.ps1 = TopScript.ps1
	add_child(arena)
	arena.build()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = PitHud.new()
	hud.game = self
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	if not _load():
		new_game()
	league = ""  # (it always opens in town; a league you were in picks up where you left it)
	card = []
	mode = "town"
	_dev_args.call_deferred()


func _dev_args() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size():
		match args[i]:
			"--wood", "--metal", "--powered", "--electric", "--nuclear":
				if leagues.has(args[i].substr(2)):
					leagues[args[i].substr(2)].paid = true
					go(args[i].substr(2))
			"--ffa":
				var armed_id: String = leagues.keys().filter(func(id): return Data.armed(id))[-1]
				leagues[armed_id].paid = true
				go(armed_id)
				event = card.size() - 1
				_setup_event()
			"--rich":
				coins = 5000
				bet_wins = 30
			"--look":  # a close look at one of them (its place in the fight)
				choose(int(args[i + 1]) if i + 1 < args.size() else 0)
			"--watch":
				just_watch()


func new_game() -> void:
	leagues = {}
	for id in league_ids():
		leagues[id] = {"roster": Roster.make(Data.PIT.roster, rng, id), "done": 0, "paid": Data.league(id).deposit == 0}
	coins = Data.TESTING_MONEY if test_mode else Data.PIT.start
	day = 1
	bet_wins = 0
	league = ""
	card = []
	event = 0
	mode = "town"
	_save()


## The leagues in town.
func league_ids() -> Array:
	return Data.LEAGUES.keys()


func save_path() -> String:
	return "user://pit_test.json" if test_mode else PIT_SAVE


func to_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8


func fight_now() -> Dictionary:
	return card[event] if league != "" and event < card.size() else {}


## The most you can bet now (it grows with the bets you've won), and the next
## step: [wins needed, that limit] (none: []).
func bet_cap() -> int:
	if test_mode:
		return Data.BET_CAPS[-1][1]
	var cap := 0
	for c in Data.BET_CAPS:
		if bet_wins >= c[0]:
			cap = c[1]
	return cap


func next_cap() -> Array:
	for c in Data.BET_CAPS:
		if bet_wins < c[0]:
			return c
	return []


# ── The town ─────────────────────────────────────────────────────────────────

## Whether a league's on (not been today), and whether you're in (paid).
func is_open(id: String) -> bool:
	return leagues[id].done != day


func can_enter(id: String) -> bool:
	return leagues[id].paid or coins >= Data.league(id).deposit


## To a league: in (paying the deposit, the first time), today's fights.
func go(id: String) -> void:
	if mode != "town" or not is_open(id) or not can_enter(id):
		return
	if not leagues[id].paid:
		coins -= Data.league(id).deposit
		leagues[id].paid = true
	league = id
	roster = leagues[id].roster
	var lg: Dictionary = leagues[id]
	if int(lg.get("card_day", 0)) == day and int(lg.get("event", 0)) < lg.get("card", []).size():
		card = lg.card  # (back today: where you left off)
		event = int(lg.event)
	else:
		card = Roster.card(roster, rng, id)
		event = 0
		lg.card = card
		lg.card_day = day
	lg.event = event
	_save()
	_setup_event()


## < TOWN: out of the league (its next fight waits for you, today).
func leave_league() -> void:
	if mode != "bet":
		return
	leagues[league].event = event
	_clear_nodes()
	league = ""
	card = []
	mode = "town"
	_save()


## HOME: sleep - the fights nobody watched (every league), the night, your
## allowance in the morning.
func sleep() -> void:
	if mode != "town":
		return
	for id in leagues:
		Roster.simulate(leagues[id].roster, Data.PIT.between, rng, not Data.armed(id))
	day += 1
	coins += Data.PIT.allowance
	mode = "morning"
	end_wait = 0.6
	_save()


func _clear_nodes() -> void:
	if you != null:
		_clear_fight()
	for t in nodes:
		t.queue_free()
	nodes.clear()
	foes.clear()
	you = null


# ── Before a fight: look, bet ────────────────────────────────────────────────

func _setup_event() -> void:
	_clear_nodes()
	var powered := Data.armed(league)
	dash_all = false  # (no dashes now; the robots' boosters come later)
	auto_dash = false
	var ev := fight_now()
	var n: int = ev.tops.size()
	var cols := mini(n, 3)
	var rows := ceili(n / 3.0)
	for i in n:
		var e: Dictionary = roster[ev.tops[i]]
		var t = TopScript.new()
		add_child(t)
		t.setup(Roster.look_of(e), e.gear, i, e.name)
		t.charge["dash"] = t.charge_time("dash")
		t.spin_loss = 1.0
		t.spin_dir = -1.0 if e.owner.get("clockwise", false) else 1.0  # (its owner always spins it one way)
		t.set_meta("aim", e.get("aim", "nearest"))
		if powered:
			t.load_ammo()
		var col := i % cols
		var row := i / cols
		var in_row := mini(cols, n - row * cols)
		t.p = Vector2((col - (in_row - 1) * 0.5) * 2.6, (row - (rows - 1) * 0.5) * 2.4)
		t.spin = 4.0  # (turning slowly while you look them over)
		t.state = "idle"
		nodes.append(t)
	you = nodes[0]
	foes = nodes.slice(1)
	odds = Roster.odds(roster, ev.tops)
	pick = -1
	bet = {}
	winner = -1
	payout = 0
	fast = false
	fire_held = false
	stake = clampi(stake, mini(1, coins), mini(coins, bet_cap()))
	mode = "bet"


func choose(slot: int) -> void:
	if mode == "bet":
		pick = slot if pick != slot else -1


func add_stake(n: int) -> void:
	stake = clampi(stake + n, 0, mini(coins, bet_cap()))


func all_in() -> void:
	stake = mini(coins, bet_cap())


func can_bet() -> bool:
	return mode == "bet" and pick >= 0 and stake > 0 and stake <= coins and stake <= bet_cap()


func place_bet() -> void:
	if not can_bet():
		return
	coins -= stake
	bet = {"slot": pick, "stake": stake, "odds": odds[pick]}
	_save()
	_start()


func just_watch() -> void:
	if mode != "bet":
		return
	bet = {}
	_start()


## Whether there's a FIRE button: you've backed a powered top with weapons.
func can_fire_button() -> bool:
	if bet.is_empty() or not Data.armed(league):
		return false
	var t = nodes[bet.slot]
	for id in t.gear:
		if id in Data.AIMED:
			return true
	for slot in t.robot_slots():  # (a robot: anything that fires - melee arms swing by themselves)
		if Data.ROBOT_PARTS[t.part(slot)].kind in ["shot", "beam", "rocket", "lob"]:
			return true
	return false


## They're dropped in round the bowl, each launched by its owner (harder or
## softer, by chance within what that owner does).
func _start() -> void:
	var ev := fight_now()
	var n := nodes.size()
	var turn := randf() * TAU
	for i in n:
		var e: Dictionary = roster[ev.tops[i]]
		var power := rng.randf_range(e.launch[0], e.launch[1])
		_launch_top(nodes[i], turn + TAU * i / n, power, false)
		if true_sim:  # a real body: dropped in from above where it'll land, spun for real
			var t = nodes[i]
			t.go_live(_at3(t.p) + Vector3(0, Data.HOVER * 0.6, 0), Vector3(t.v.x, 0, t.v.y), t.spin / t.max_spin)
			t.clashed.connect(_on_clash)
		else:
			nodes[i].state = "dropping"
			nodes[i].hover = Data.HOVER
			nodes[i].drop_v = 0.0
			nodes[i].drop_wait = randf_range(0.0, 0.25)
	fight_time = 0.0
	pick = -1
	mode = "watch"


# ── In a fight ───────────────────────────────────────────────────────────────

## What a top goes for: its habit (the nearest, the weakest, the strongest,
## one it won't let go of).
func _target_of(t, enemies: Array):
	match t.get_meta("aim", "nearest"):
		"weakest":
			var best = enemies[0]
			for o in enemies:
				if o.spin < best.spin:
					best = o
			return best
		"strongest":
			var best = enemies[0]
			for o in enemies:
				if o.spin > best.spin:
					best = o
			return best
		"grudge":
			var g = t.get_meta("grudge") if t.has_meta("grudge") else null
			if g != null and is_instance_valid(g) and g in enemies:
				return g
			g = _nearest(t.p, enemies)
			t.set_meta("grudge", g)
			return g
	return _nearest(t.p, enemies)


## The one you backed holds fire till you hold FIRE.
func can_fire(t) -> bool:
	if can_fire_button() and t == nodes[bet.slot]:
		return fire_held
	return true


func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt)
	end_wait = maxf(0.0, end_wait - dt)
	if mode == "watch" and true_sim:  # (physics runs the tops: faster is the clock faster - and more physics steps, each as small)
		var speed: int = Data.PIT.speed[1 if fast else 0]
		Engine.time_scale = speed
		Engine.physics_ticks_per_second = Data.TRUE_SIM.ticks * speed
		step_true(dt)
	elif mode == "watch":
		Engine.time_scale = 1.0
		for k in Data.PIT.speed[1 if fast else 0]:
			step_watch(dt)
			if mode != "watch":
				break
	else:
		Engine.time_scale = 1.0
	for t in nodes:
		if is_instance_valid(t):
			t.show_frame(dt)
	_camera(dt)
	hud.queue_redraw()


func step_watch(dt: float) -> void:
	var in_air := _drops(dt)
	var pull: float = Data.PIT.pull[0] + Data.PIT.pull[1] * fight_time  # (more and more: they'll meet)
	for t in nodes:
		t.centre_pull = pull
	_sim(dt, false)
	if in_air:
		return
	fight_time += dt
	var alive := nodes.filter(func(t): return t.spinning())
	if alive.size() > 1 and fight_time < Data.PIT.time:
		return
	if alive.is_empty():
		_settle(-1)
		return
	var best = alive[0]
	for t in alive:
		if t.spin > best.spin:
			best = t
	_settle(nodes.find(best))


# ── TRUE SIM ─────────────────────────────────────────────────────────────────

func _physics_process(dt: float) -> void:
	if not true_sim or mode != "watch":
		return
	var pull: float = Data.PIT.pull[0] + Data.PIT.pull[1] * fight_time
	for t in nodes:
		t.live_step(dt, pull)


## A frame of a TRUE SIM fight: physics moves the tops; the fight's own rules
## still run (weapons, shots, mines, dashes) and what they do to the tops goes
## back into their bodies. Last one spinning wins.
func step_true(dt: float) -> void:
	fight_time += dt
	var was := {}
	for t in nodes:
		was[t] = [t.v, t.spin]
	_gear(dt)
	_puffs_step(dt)
	_bullets_step(dt)
	_bombs_step(dt)
	_flashes_step(dt)
	_mines_step(dt)
	for t in nodes:
		t.live_apply(was[t][0], was[t][1])
	if fight_time < 1.5:  # (landing)
		return
	var alive := nodes.filter(func(t): return t.spinning())
	if alive.size() > 1 and fight_time < Data.PIT.time:
		return
	Engine.time_scale = 1.0
	if alive.is_empty():
		_settle(-1)
		return
	var best = alive[0]
	for t in alive:
		if t.spin > best.spin:
			best = t
	_settle(nodes.find(best))


func _on_clash(_other, at: Vector3) -> void:
	contacts += 1
	arena.sparks(at, 2.0)


func _settle(slot: int) -> void:
	var ev := fight_now()
	winner = slot
	payout = 0
	fire_held = false
	if slot >= 0:
		Roster.record(roster, ev.tops, ev.tops[slot])
	if not bet.is_empty():
		if slot < 0:
			payout = bet.stake
		elif bet.slot == slot:
			payout = roundi(bet.stake * bet.odds)
			bet_wins += 1
		coins += payout
	mode = "result"
	end_wait = 1.0
	_save()


## A tap: after a result, the next fight (or that's the league done for
## today); after that, or the morning, the town.
func next() -> void:
	if end_wait > 0.0:
		return
	match mode:
		"result":
			event += 1
			leagues[league].event = event
			if event >= card.size():
				leagues[league].done = day
				mode = "leagueend"
				end_wait = 0.5
			else:
				_setup_event()
			_save()
		"leagueend", "morning":
			_clear_nodes()
			league = ""
			card = []
			event = 0
			mode = "town"
			_save()


func _camera(dt: float) -> void:
	if mode == "bet" and pick >= 0:  # close on the one you're looking at, a little left (its owner's on the right)
		arena.view_at(nodes[pick].p + Vector2(1.3, 1.9), 6.5, dt)
	elif mode == "bet":
		var wide := nodes.size() > 2
		arena.view_at(Vector2(0, 3.8 if wide else 3.4), 14.0 if wide else 12.5, dt)
	elif mode == "watch" or mode == "result":
		var pts := []
		for t in nodes:
			if t.spinning() or t.state == "dropping":
				pts.append(t.p)
		arena.view_points(pts, dt)
	else:
		arena.view_all(dt)
	arena.camera.h_offset = sin(Time.get_ticks_msec() * 0.08) * _shake * 0.4


# ── Saving ───────────────────────────────────────────────────────────────────

func _save() -> void:
	if DisplayServer.get_name() == "headless" or "--shot" in OS.get_cmdline_args():  # (tests and screenshots leave the save alone)
		return
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		return
	var resume := event if mode == "bet" or mode == "watch" else event + 1  # (a fight that's over: the one after)
	f.store_string(JSON.stringify({"v": SAVE_V, "leagues": leagues, "league": league, "coins": coins, "day": day,
		"bet_wins": bet_wins, "card": card, "event": resume}))


func _load() -> bool:
	if DisplayServer.get_name() == "headless" or "--shot" in OS.get_cmdline_args() or not FileAccess.file_exists(save_path()):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != SAVE_V:
		return false  # (none, or an older kind: a new one)
	leagues = d.leagues
	var pw: Dictionary = leagues.get("powered", {})
	if pw.has("roster") and not pw.roster.is_empty() and not pw.roster[0].has("robot"):  # (from before the robots: a new roster, records start over)
		pw.roster = Roster.make(Data.PIT.roster, rng, "powered")
		for k in ["card", "event", "card_day"]:
			pw.erase(k)
	for id in leagues:
		leagues[id].done = int(leagues[id].done)
		for e in leagues[id].roster:  # (JSON numbers come back as floats)
			e.shape.blades = float(e.shape.blades)
			e.paint.color = int(e.paint.color)
			e.paint.color2 = int(e.paint.color2)
			for g in e.gear:
				e.gear[g] = int(e.gear[g])
			for slot in e.get("robot", {}):
				e.robot[slot][1] = int(e.robot[slot][1])
			if e.has("seed"):
				e.seed = int(e.seed)
			e.wins = int(e.wins)
			e.losses = int(e.losses)
			e.owner.skin = int(e.owner.skin)
			e.owner.hair = int(e.owner.hair)
			e.owner.shirt = int(e.owner.shirt)
	coins = int(d.coins)
	day = int(d.day)
	bet_wins = int(d.bet_wins)
	for id in leagues:  # (a league's card for today, if you'd been in)
		for ev in leagues[id].get("card", []):
			ev.tops = ev.tops.map(func(x): return int(x))
		if leagues[id].has("event"):
			leagues[id].event = int(leagues[id].event)
			leagues[id].card_day = int(leagues[id].get("card_day", 0))
	league = ""
	return true
