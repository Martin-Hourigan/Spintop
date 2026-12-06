extends "res://scripts/game.gd"
## THE PIT: betting on tops. You're a kid with a little money (and an
## allowance every day). Each day's card: duels, then a free-for-all, between
## tops from the roster. Look them over (tap one for a close look), see their
## records and the bookie's odds, bet on one (or just watch). They drop in -
## each launched harder or softer, by chance - and fight it out by themselves.
## Win: your bet back times the odds. Get to a million.
##
## The tops, their fights and gear are the ladder's (game.gd): here every top
## is its own side, all of them fire and dash by themselves.

const Roster = preload("res://scripts/roster.gd")
const PitHud = preload("res://scripts/pit_hud.gd")
const PIT_SAVE := "user://pit.json"

var rng := RandomNumberGenerator.new()
var roster: Array = []
var coins := 0
var day := 1
var card: Array = []  # the day's fights: {kind: duel / ffa, tops: [roster index]}
var event := 0  # which of them now
var odds: Array = []  # this fight's, one for each of its tops
var pick := -1  # the one you're looking at / backing (its place in the fight)
var stake := 10
var bet := {}  # {slot, stake, odds}
var winner := -1  # its place in the fight (-1: nobody - a draw)
var payout := 0
var fast := false  # watching at triple speed
var nodes: Array = []  # this fight's tops, in order


func _ready() -> void:
	rng.randomize()
	dash_all = true
	arena = ArenaScript.new()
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
	_setup_event()
	_dev_args.call_deferred()


func _dev_args() -> void:
	for a in OS.get_cmdline_args():
		if a == "--ffa":  # straight to the day's free-for-all
			event = card.size() - 1
			_setup_event()


func new_game() -> void:
	roster = Roster.make(Data.PIT.roster, rng)
	coins = Data.PIT.start
	day = 1
	card = Roster.card(roster, rng)
	event = 0
	_save()


func to_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func fight_now() -> Dictionary:
	return card[event]


# ── Before a fight: look, bet ────────────────────────────────────────────────

## The fight's tops, made, sitting in the bowl (a row or two), turning slowly.
func _setup_event() -> void:
	if you != null:
		_clear_fight()  # (shots, missiles, mines, flashes of the last one)
	for t in nodes:
		t.queue_free()
	nodes.clear()
	foes.clear()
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
		var col := i % cols
		var row := i / cols
		var in_row := mini(cols, n - row * cols)
		t.p = Vector2((col - (in_row - 1) * 0.5) * 2.6, (row - (rows - 1) * 0.5) * 2.4)
		t.spin = 22.0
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
	stake = clampi(stake, mini(1, coins), coins)
	mode = "bet"


func choose(slot: int) -> void:
	if mode == "bet":
		pick = slot if pick != slot else -1


func add_stake(n: int) -> void:
	stake = clampi(stake + n, 0, coins)


func all_in() -> void:
	stake = coins


func can_bet() -> bool:
	return mode == "bet" and pick >= 0 and stake > 0 and stake <= coins


## BET: your stake on the one you picked, then watch.
func place_bet() -> void:
	if not can_bet():
		return
	coins -= stake
	bet = {"slot": pick, "stake": stake, "odds": odds[pick]}
	_save()
	_start()


## WATCH: no bet, just watch.
func just_watch() -> void:
	if mode != "bet":
		return
	bet = {}
	_start()


## They're dropped in round the bowl, each launched harder or softer.
func _start() -> void:
	var ev := fight_now()
	var n := nodes.size()
	var turn := randf() * TAU
	for i in n:
		var e: Dictionary = roster[ev.tops[i]]
		_launch_top(nodes[i], turn + TAU * i / n, rng.randf_range(e.launch[0], e.launch[1]), false)
		nodes[i].state = "dropping"
		nodes[i].hover = Data.HOVER
		nodes[i].drop_v = 0.0
		nodes[i].drop_wait = randf_range(0.0, 0.25)
	fight_time = 0.0
	pick = -1
	mode = "watch"


# ── Each frame ───────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt)
	end_wait = maxf(0.0, end_wait - dt)
	if mode == "watch":
		for k in (3 if fast else 1):
			step_watch(dt)
			if mode != "watch":
				break
	for t in nodes:
		if is_instance_valid(t):
			t.show_frame(dt)
	_camera(dt)
	hud.queue_redraw()


func step_watch(dt: float) -> void:
	var in_air := _drops(dt)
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


## The result: records and odds, your winnings (a draw: your stake back).
func _settle(slot: int) -> void:
	var ev := fight_now()
	winner = slot
	payout = 0
	if slot >= 0:
		Roster.record(roster, ev.tops, ev.tops[slot])
	if not bet.is_empty():
		if slot < 0:
			payout = bet.stake
		elif bet.slot == slot:
			payout = roundi(bet.stake * bet.odds)
		coins += payout
	mode = "result"
	end_wait = 1.0
	_save()


## Tap after a result: the next fight, or the day's end.
func next() -> void:
	match mode:
		"result":
			if end_wait > 0.0:
				return
			event += 1
			if event >= card.size():
				mode = "dayend"
				end_wait = 0.6
			else:
				_setup_event()
			_save()
		"dayend":
			if end_wait > 0.0:
				return
			new_day()


## A new day: the fights nobody watched, your allowance, a new card.
func new_day() -> void:
	Roster.simulate(roster, Data.PIT.between, rng)
	day += 1
	coins += Data.PIT.allowance
	card = Roster.card(roster, rng)
	event = 0
	_save()
	_setup_event()


func _camera(dt: float) -> void:
	if mode == "bet" and pick >= 0:  # close on the one you're looking at, above the panel
		arena.view_at(nodes[pick].p + Vector2(0, 1.9), 6.5, dt)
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


# ── Saving (the roster, your money, the day) ─────────────────────────────────

func _save() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(PIT_SAVE, FileAccess.WRITE)
	if f == null:
		return
	var resume := event if mode == "bet" or mode == "watch" else event + 1  # (a fight that's over: the one after)
	f.store_string(JSON.stringify({"roster": roster, "coins": coins, "day": day, "card": card, "event": resume}))


func _load() -> bool:
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(PIT_SAVE):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PIT_SAVE))
	if typeof(d) != TYPE_DICTIONARY or not d.has("roster"):
		return false
	roster = d.roster
	for e in roster:  # (JSON numbers come back as floats)
		e.shape.blades = float(e.shape.blades)
		e.paint.color = int(e.paint.color)
		e.paint.color2 = int(e.paint.color2)
		for id in e.gear:
			e.gear[id] = int(e.gear[id])
		e.wins = int(e.wins)
		e.losses = int(e.losses)
	coins = int(d.coins)
	day = int(d.day)
	card = d.card
	for ev in card:
		ev.tops = ev.tops.map(func(x): return int(x))
	event = int(d.event)
	if event >= card.size():  # the day was over: the next one
		Roster.simulate(roster, Data.PIT.between, rng)
		day += 1
		coins += Data.PIT.allowance
		card = Roster.card(roster, rng)
		event = 0
	return true
