extends "res://scripts/game.gd"
## SWARM: a big arena of hills, dips and pits. You steer your top (drag: a
## stick); its spin is your health - only hits take it. Your gear fires by
## itself on timers. Tops drop in around you in waves and come at you;
## knock them down or into the pits for experience and a little spin back.
## Level up: one of three - new gear, gear up a level, or a stacking boost.
## At SWARM.boss_at the boss drops in; beat it and you've won.
##
## The tops, their clashes, the gear (rapid, homing, missiles, laser...), the
## dropping in and the fallen tops are the ladder's (game.gd); this is the
## arena, steering, waves, levelling.

const TerrainScript = preload("res://scripts/terrain.gd")
const SwarmHud = preload("res://scripts/swarm_hud.gd")
const SWARM_GEAR := ["rapid", "homing", "missiles", "laser", "mines", "magnet", "blades", "guard"]

var steer := Vector2.ZERO  # from the stick: a direction, 0-1 long
var time := 0.0
var kills := 0
var level := 1
var xp := 0
var level_ups := 0  # waiting to be picked
var boosts := {}  # id -> how many
var picks: Array = []  # what's offered (to start, at a level up): {kind: gear / boost, id}
var spawn_wait := {}
var boss = null
var boss_out := false
var dying: Array = []  # knocked-out tops on their way: [top, seconds left]


func _ready() -> void:
	randomize()
	blast_hits_own = false  # (your missiles don't hurt you here)
	auto_dash = false  # (you steer)
	arena = TerrainScript.new()
	add_child(arena)
	arena.build(randi())
	you = TopScript.new()
	add_child(you)
	you.ground = arena
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = SwarmHud.new()
	hud.game = self
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	_load_paint()
	stats = Data.START_STATS.duplicate()
	gear = {}
	mode = "pick"
	picks = []
	var choice: Array = Data.SWARM_STARTS.duplicate()
	choice.shuffle()
	for id in choice.slice(0, Data.START_CHOICES):
		picks.append({"kind": "gear", "id": id})
	_apply_you(true)
	you.state = "idle"
	you.spin = 22.0
	_dev_args.call_deferred()


func _dev_args() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size():
		var v: String = args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--start":  # straight in with this gear
				picks = [{"kind": "gear", "id": v if v in Data.WEAPONS else "rapid"}]
				take_pick(0)
			"--time":  # this far in
				time = float(v)
			"--levelup":
				xp = need()


## Your top as your workshop shape, your gear and your boosts make it (where
## it is, its spin and charging kept unless `fresh`).
func _apply_you(fresh: bool) -> void:
	var keep := {"p": you.p, "v": you.v, "spin": you.spin, "state": you.state, "hover": you.hover, "charge": you.charge.duplicate()}
	you.charge_scale = Data.SWARM.charge * pow(1.0 - Data.SWARM_BOOSTS.quick.each, boosts.get("quick", 0))
	you.setup(Data.player_look(stats, paint, shape), gear, 0)
	you.drive = 0.0
	you.drain = 0.0
	you.slope_pull = Data.SWARM.slope
	you.mass *= 1.0 + Data.SWARM_BOOSTS.heavy.each * boosts.get("heavy", 0)
	you.atk *= 1.0 + Data.SWARM_BOOSTS.power.each * boosts.get("power", 0)
	you.max_spin = Data.SWARM.spin + Data.SWARM_BOOSTS.spin.each * boosts.get("spin", 0)
	if fresh:
		you.spin = you.max_spin
		return
	you.p = keep.p
	you.v = keep.v
	you.spin = minf(keep.spin, you.max_spin)
	you.state = keep.state
	you.hover = keep.hover
	for id in keep.charge:
		if you.charge.has(id):
			you.charge[id] = keep.charge[id]


## Experience for the next level.
func need() -> int:
	return Data.SWARM.xp[0] + Data.SWARM.xp[1] * (level - 1)


# ── Picks: your first gear, level ups ─────────────────────────────────────────

func take_pick(i: int) -> void:
	if not mode in ["pick", "level"] or i < 0 or i >= picks.size():
		return
	var o: Dictionary = picks[i]
	if o.kind == "gear":
		Data.take_gear(gear, o.id)
	else:
		boosts[o.id] = int(boosts.get(o.id, 0)) + 1
	if mode == "pick":  # the start: it drops in
		_apply_you(true)
		you.p = Vector2.ZERO
		you.v = Vector2.ZERO
		you.state = "dropping"
		you.hover = Data.HOVER
		you.drop_v = 0.0
		you.drop_wait = 0.0
		mode = "play"
		return
	if o.id == "spin":
		you.spin += Data.SWARM_BOOSTS.spin.each
	_apply_you(false)
	level_ups -= 1
	if level_ups > 0:
		_offer_level()
	else:
		mode = "play"


## A level up: three of what you could take (gear you haven't got while
## there's room, gear up a level, a boost not yet at its most).
func _offer_level() -> void:
	var pool := []
	for id in SWARM_GEAR + Data.COMBOS.keys():
		if gear.has(id):
			if gear[id] < Data.gear_max(id):
				pool.append({"kind": "gear", "id": id})
		elif gear.size() < Data.SWARM.slots and not Data.COMBOS.has(id):
			pool.append({"kind": "gear", "id": id})
	var combos := []
	for id in Data.combos_for(gear):
		combos.append({"kind": "gear", "id": id})
	for id in Data.SWARM_BOOSTS:
		if boosts.get(id, 0) < Data.BOOST_MAX:
			pool.append({"kind": "boost", "id": id})
	pool.shuffle()
	picks = combos.slice(0, 1) + pool.slice(0, 3 - mini(1, combos.size()))  # a combo, when there is one
	if picks.is_empty():
		level_ups = 0
		return
	mode = "level"


# ── Each frame ───────────────────────────────────────────────────────────────

func pause(on: bool) -> void:
	if mode == "play":
		paused = on


func to_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt)
	end_wait = maxf(0.0, end_wait - dt)
	if not paused and mode == "play":
		play_step(dt)
	for d in dying:
		d[1] -= dt
		if d[1] <= 0.0:
			d[0].queue_free()
	dying = dying.filter(func(d): return d[1] > 0.0)
	if not paused:
		for t in tops():
			t.show_frame(dt)
	arena.follow(you.p, dt)
	arena.camera.h_offset = sin(Time.get_ticks_msec() * 0.08) * _shake * 0.4
	hud.queue_redraw()


## The fight, dt at a time: the waves, you steering, them coming at you, the
## tops (and their gear - yours too, by itself), knockouts, the end.
func play_step(dt: float) -> void:
	time += dt
	_spawn(dt)
	if you.spinning():
		you.v += steer * Data.SWARM.steer * (1.0 + Data.SWARM_BOOSTS.speed.each * boosts.get("speed", 0)) * dt
	for f in foes:
		if f.spinning():
			var d: Vector2 = you.p - f.p
			if d.length() > 0.01:
				f.v += d.normalized() * float(f.get_meta("chase", 2.0)) * dt
	_drops(dt)
	_sim(dt, false)
	_knockouts()
	if not you.spinning() and you.state != "dropping":
		mode = "over"
		end_wait = 1.2


func _gear(dt: float, _auto_all := false) -> void:
	super._gear(dt, true)  # yours fire by themselves too


## Tops coming in: dropped in round you, out of sight, in the arena (not in a
## pit). Minis more at once as time goes on; the boss once.
func _spawn(dt: float) -> void:
	for id in Data.SWARM_WAVES:
		var w: Array = Data.SWARM_WAVES[id]
		if time < w[0]:
			continue
		spawn_wait[id] = spawn_wait.get(id, 0.0) - dt
		if spawn_wait[id] > 0.0:
			continue
		spawn_wait[id] = w[1]
		var n: int = 1 + int(time / 45.0) if id == "mini" else 1
		for k in n:
			if foes.size() < Data.SWARM.most:
				_spawn_one(id)
	if time >= Data.SWARM.boss_at and not boss_out:
		boss_out = true
		boss = _spawn_one("raz")


func _spawn_one(id: String):
	var at := Vector2.ZERO
	for tries in 20:
		var a := randf() * TAU
		at = arena.keep_in(you.p + Vector2(cos(a), sin(a)) * randf_range(9.0, 12.0), 1.5)
		if not arena.in_pit(at) and at.distance_to(you.p) > 6.0:
			break
	var d: Dictionary = Data.SWARM_FOES[id]
	var f = TopScript.new()
	add_child(f)
	f.ground = arena
	f.slope_pull = Data.SWARM.slope
	f.setup(d, d.gear, 1, d.name)
	f.max_spin = d.spin
	f.spin = d.spin
	f.set_meta("chase", d.chase)
	f.set_meta("xp", d.xp)
	f.set_meta("harmless", d.get("harmless", false))
	f.p = at
	f.v = Vector2.ZERO
	f.state = "dropping"
	f.hover = Data.HOVER
	f.drop_v = 0.0
	f.drop_wait = randf_range(0.0, 0.3)
	foes.append(f)
	return f


## Theirs stopped or in a pit: gone (their bodies fall, then go), experience
## and a little spin back for you; enough experience - a level up.
func _knockouts() -> void:
	for f in foes.duplicate():
		if f.state != "toppled" and f.state != "out":
			continue
		foes.erase(f)
		_unwarn(f)
		dying.append([f, 2.5])
		kills += 1
		xp += int(f.get_meta("xp", 1))
		you.spin = minf(you.max_spin, you.spin + 1.0 + Data.SWARM_BOOSTS.leech.each * boosts.get("leech", 0))
		if f == boss:
			mode = "won"
			end_wait = 1.2
			return
	while xp >= need():
		xp -= need()
		level += 1
		level_ups += 1
	if level_ups > 0 and mode == "play":
		_offer_level()


## A clash: as on the ladder, but a harmless top bumping into you takes none of
## your spin (it still knocks you about).
func _collide(a, b) -> void:
	var other = b if a == you else (a if b == you else null)
	var keep: float = you.spin
	super._collide(a, b)
	if other != null and other.get_meta("harmless", false) and you.spin < keep:
		you.spin = keep
		if you.state == "toppled":
			you.state = "spinning"


## The walls hold the tops in; over a pit, they fall in (you: it costs you
## spin, and you're dropped back in the middle).
func _rim(t, _held := false) -> void:
	if not t.spinning():
		return
	if arena.in_pit(t.p):
		if t == you:
			_you_fell()
		else:
			t.fall_in()
		return
	var lim: float = arena.HALF - t.radius()
	if absf(t.p.x) > lim:
		t.p.x = signf(t.p.x) * lim
		if t.v.x * signf(t.p.x) > 0.0:
			t.v.x *= -0.6
	if absf(t.p.y) > lim:
		t.p.y = signf(t.p.y) * lim
		if t.v.y * signf(t.p.y) > 0.0:
			t.v.y *= -0.6


func _you_fell() -> void:
	you.spin -= you.max_spin * Data.SWARM.pit
	if you.spin <= 0.0:
		you.spin = 0.0
		you.fall_in()
		return
	_shake = 0.3
	you.p = Vector2.ZERO
	you.v = Vector2.ZERO
	you.state = "dropping"
	you.hover = Data.HOVER
	you.drop_v = 0.0
	you.drop_wait = 0.3


# ── The arena's shape, for the ladder's gear ──────────────────────────────────

## A laser goes this far (or to a wall).
func _beam_end(a: Vector2, d: Vector2) -> Vector2:
	var reach := 9.0
	if absf(d.x) > 0.001:
		reach = minf(reach, ((arena.HALF if d.x > 0.0 else -arena.HALF) - a.x) / d.x)
	if absf(d.y) > 0.001:
		reach = minf(reach, ((arena.HALF if d.y > 0.0 else -arena.HALF) - a.y) / d.y)
	return a + d * maxf(0.0, reach)


func _outside(q: Vector2) -> bool:
	return not arena.inside(q, -1.0)


func _keep_in(at: Vector2, by: float) -> Vector2:
	return arena.keep_in(at, by)
