extends Node3D
## SPINTOP (working title): a spinning-top battler, a prototype for the phone.
##
## A run is a ladder of opponents. Before each match, the GARAGE: pick your
## ring, weight and tip from the parts you own. A match is rounds: AIM (a
## marker swings round the rim - tap), POWER (a meter goes up and down - tap;
## the sweet zone spins it more), then the CLASH - the tops spin about the bowl
## by themselves; swipe to nudge yours (a few times a round, costs spin), and
## when your meter's full from hits, RUSH. A round ends when a top's out of
## the arena, stops spinning, or bursts. Win the match: pick a new part.

const Data = preload("res://scripts/data.gd")
const TopScript = preload("res://scripts/top.gd")
const ArenaScript = preload("res://scripts/arena.gd")
const HudScript = preload("res://scripts/hud.gd")
const Update = preload("res://scripts/update.gd")

var arena
var hud
var you  # your top
var foe  # theirs
var mode := "menu"  # menu, garage, aim, power, clash, round_end, match_end, reward, champion
var paused := false  # in a match: the pause panel up, everything stopped
var run_going := false  # a run's been started (the menu offers CONTINUE)
var owned: Array = []
var parts := {}
var rung := 0  # which opponent on the ladder
var points := [0, 0]  # yours, theirs
var aim := 0.0  # where you launch from (an angle round the rim)
var power := 0.0
var power_dir := 1.0
var perfect := false
var nudges := 0
var nudge_wait := 0.0
var meter := 0  # hits towards a rush
var round_time := 0.0
var result := ""  # out, spin, break, time (who: result_you)
var result_you := false  # the round (or match) went to you
var end_wait := 0.0
var rewards: Array = []
var _foe_think := 0.0
var _hit_wait := 0.0  # the tops just clashed: a moment before they can again
var _shake := 0.0
# updates (phones): the latest release on GitHub, downloaded and handed to the installer
var http: HTTPRequest
var download: HTTPRequest
var update_state := ""
var update_tag := ""
var update_url := ""
var update_page := ""
var update_asked := false
var update_note := 0.0


func _ready() -> void:
	randomize()
	arena = ArenaScript.new()
	add_child(arena)
	arena.build()
	you = TopScript.new()
	foe = TopScript.new()
	add_child(you)
	add_child(foe)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.game = self
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	new_run()
	to_menu()
	if FileAccess.file_exists(Update.APK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Update.APK))
	if OS.has_feature("mobile"):
		_check_update()
	_dev_args.call_deferred()


func _dev_args() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size():
		var v: String = args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--fight":  # straight into the clash with a quick launch on both sides
				rung = clampi(int(v), 0, Data.OPPONENTS.size() - 1)
				start_match()
				aim = 1.2
				power = 0.9
				launch()
			"--rung":
				rung = clampi(int(v), 0, Data.OPPONENTS.size() - 1)
			"--reward":
				_offer_rewards()


func new_run() -> void:
	owned = Data.START_OWNED.duplicate()
	parts = Data.START.duplicate()
	rung = 0
	run_going = false
	_to_garage()


## The main menu: two tops battling on their own behind it.
func to_menu() -> void:
	mode = "menu"
	paused = false
	_demo_launch()


func _demo_launch() -> void:
	you.build(parts, Data.PLAYER_COLOR)
	var o: Dictionary = Data.OPPONENTS[randi() % Data.OPPONENTS.size()]
	foe.build({"ring": o.ring, "weight": o.weight, "tip": o.tip}, o.color)
	var a := randf() * TAU
	_launch_top(you, a, 0.8, false)
	_launch_top(foe, a + PI, 0.8, false)


## PLAY on the menu: a new run, to the garage.
func play() -> void:
	new_run()
	run_going = true


## CONTINUE on the menu: back to the garage of the run going.
func continue_run() -> void:
	_to_garage()


func pause(on: bool) -> void:
	if mode in ["aim", "power", "clash", "round_end"]:
		paused = on


## Give up the match from the pause panel: back to the garage, nothing lost.
func give_up() -> void:
	paused = false
	_to_garage()


func opponent() -> Dictionary:
	return Data.OPPONENTS[rung]


func _to_garage() -> void:
	mode = "garage"
	you.build(parts, Data.PLAYER_COLOR)
	you.p = Vector2.ZERO
	you.state = "idle"
	you.spin = 60.0  # turning slowly on show
	foe.visible = false


## The garage: the next part of a kind you own, in turn.
func cycle(kind: String) -> void:
	var list: Array = owned.filter(func(id): return Data.kind_of(id) == kind)
	var at := list.find(parts[kind])
	parts[kind] = list[(at + 1) % list.size()]
	you.build(parts, Data.PLAYER_COLOR)
	you.spin = 60.0


func start_match() -> void:
	run_going = true
	points = [0, 0]
	_start_round()


func _start_round() -> void:
	you.build(parts, Data.PLAYER_COLOR)
	var o := opponent()
	foe.build({"ring": o.ring, "weight": o.weight, "tip": o.tip}, o.color)
	foe.visible = true
	you.visible = true
	nudges = Data.NUDGE.charges
	meter = 0
	round_time = 0.0
	mode = "aim"
	you.state = "idle"
	foe.state = "idle"
	_place_idle()


func _place_idle() -> void:
	you.p = Vector2(cos(aim), sin(aim)) * (Data.ARENA_R - 0.7)
	foe.p = Vector2(cos(aim + PI), sin(aim + PI)) * (Data.ARENA_R - 0.7)


## A tap: in AIM, the place is set; in POWER, it's launched.
func tap() -> void:
	match mode:
		"aim":
			mode = "power"
			power = 0.0
			power_dir = 1.0
		"power":
			launch()
		"round_end":
			if end_wait <= 0.0:
				_next_round()
		"match_end":
			if end_wait <= 0.0:
				if result_you:
					if rung >= Data.OPPONENTS.size() - 1:
						mode = "champion"
					else:
						_offer_rewards()
				else:
					_to_garage()  # try again, perhaps with other parts
		"champion":
			new_run()
			to_menu()


func launch() -> void:
	perfect = power >= Data.PERFECT[0] and power <= Data.PERFECT[1]
	_launch_top(you, aim, power, perfect)
	var o := opponent()
	var fp := randf_range(o.power[0], o.power[1])
	_launch_top(foe, aim + PI + randf_range(-0.6, 0.6), fp, false)
	mode = "clash"
	_hit_wait = 0.0


func _launch_top(t, angle: float, pw: float, perf: bool) -> void:
	t.p = Vector2(cos(angle), sin(angle)) * (Data.ARENA_R - 0.8)
	var along := Vector2(-sin(angle), cos(angle))  # round the rim, anticlockwise
	t.v = along * lerpf(Data.LAUNCH_SPEED[0], Data.LAUNCH_SPEED[1], pw) - t.p.normalized() * 0.6
	t.max_spin = Data.SPIN_LAUNCH[1] + Data.PERFECT_SPIN
	t.spin = lerpf(Data.SPIN_LAUNCH[0], Data.SPIN_LAUNCH[1], pw) + (Data.PERFECT_SPIN if perf else 0.0)
	t.state = "spinning"


## A swipe in the clash: your top nudged that way (a vector on the screen).
func nudge(screen_dir: Vector2) -> void:
	if mode != "clash" or not you.spinning() or nudges <= 0 or nudge_wait > 0.0 or screen_dir.length() < 0.01:
		return
	var d := screen_dir.normalized()  # the camera looks down from the south: screen x = x, screen down = +z
	you.v += d * Data.NUDGE.speed / you.mass
	you.spin = maxf(1.0, you.spin - Data.NUDGE.spin)
	nudges -= 1
	nudge_wait = Data.NUDGE.cooldown


func can_rush() -> bool:
	return mode == "clash" and you.spinning() and foe.spinning() and meter >= Data.RUSH.hits


## RUSH: your top dashes at theirs, hitting harder for a moment.
func rush() -> void:
	if not can_rush():
		return
	var d: Vector2 = (foe.p - you.p).normalized()
	you.v = d * Data.RUSH.speed
	you.rush_time = Data.RUSH.time
	meter = 0


func _process(dt: float) -> void:
	update_note -= dt
	if paused:
		hud.queue_redraw()
		return
	nudge_wait = maxf(0.0, nudge_wait - dt)
	end_wait = maxf(0.0, end_wait - dt)
	_shake = maxf(0.0, _shake - dt)
	match mode:
		"menu":
			_demo_step(dt)
			you.show_frame(dt)
			foe.show_frame(dt)
		"garage":
			you.show_frame(dt)
		"aim":
			aim = wrapf(aim + Data.AIM_SPEED * dt, 0.0, TAU)
			_place_idle()
			you.show_frame(dt)
			foe.show_frame(dt)
		"power":
			power += power_dir * Data.POWER_SPEED * dt
			if power >= 1.0:
				power = 1.0
				power_dir = -1.0
			elif power <= 0.0:
				power = 0.0
				power_dir = 1.0
			you.show_frame(dt)
			foe.show_frame(dt)
		"clash":
			step(dt)
			you.show_frame(dt)
			foe.show_frame(dt)
		_:
			you.show_frame(dt)
			foe.show_frame(dt)
	arena.camera.h_offset = sin(Time.get_ticks_msec() * 0.08) * _shake * 0.4
	hud.queue_redraw()


## Behind the menu: the tops battle forever (spin topped up, never out for long).
func _demo_step(dt: float) -> void:
	for t in [you, foe]:
		if not t.spinning():
			_demo_launch()
			return
		t.spin = t.max_spin * 0.8
		t.burst = Data.BURST
	for k in 4:
		you.step(dt / 4)
		foe.step(dt / 4)
		for t in [you, foe]:
			if t.p.length() > Data.ARENA_R - Data.TOP_R:  # the rim holds them in
				var n: Vector2 = t.p.normalized()
				t.p = n * (Data.ARENA_R - Data.TOP_R)
				t.v -= n * maxf(0.0, t.v.dot(n)) * 1.5
		_hit_wait = maxf(0.0, _hit_wait - dt / 4)
		_collide(you, foe)
	meter = 0


## The clash, dt at a time (in small steps): both tops move, the rim, the
## collision between them, the foe's nudges, how the round ends.
func step(dt: float) -> void:
	var n := 4
	for k in n:
		_substep(dt / n)
		if mode != "clash":
			return
	round_time += dt
	# the foe nudges at you now and then
	_foe_think -= dt
	if _foe_think <= 0.0:
		_foe_think = 0.5
		if foe.spinning() and randf() < opponent().aggro * 0.5:
			var d: Vector2 = (you.p - foe.p).normalized()
			foe.v += d * Data.NUDGE.speed / foe.mass
			foe.spin = maxf(1.0, foe.spin - Data.NUDGE.spin * 0.5)
	_check_end()


func _substep(dt: float) -> void:
	you.step(dt)
	foe.step(dt)
	for t in [you, foe]:
		_rim(t)
	_hit_wait = maxf(0.0, _hit_wait - dt)
	_collide(you, foe)


## At the rim: over it fast enough - out; else it bounces back in.
func _rim(t) -> void:
	if not t.spinning():
		return
	var r: float = t.p.length()
	var edge: float = Data.ARENA_R - Data.TOP_R
	if r <= edge:
		return
	var n: Vector2 = t.p / r
	var out: float = t.v.dot(n)
	if out > Data.OUT_SPEED:
		t.fly_out()
		return
	t.p = n * edge
	if out > 0.0:
		t.v -= n * out * 1.5


## Two tops touching: pushed apart, and if they're closing - a clash: thrown
## apart (bounce, and harder the more spin and attack), spin lost, burst worn.
func _collide(a, b) -> void:
	if not a.spinning() or not b.spinning():
		return
	var d: Vector2 = b.p - a.p
	var dist := d.length()
	var touch := Data.TOP_R * 2.0
	if dist >= touch or dist < 0.001:
		return
	var n := d / dist
	var push := (touch - dist)
	a.p -= n * push * b.mass / (a.mass + b.mass)
	b.p += n * push * a.mass / (a.mass + b.mass)
	var closing: float = (a.v - b.v).dot(n)
	if closing <= 0.0 or _hit_wait > 0.0:
		return
	_hit_wait = 0.08
	var a_atk: float = a.atk * (Data.RUSH.power if a.rush_time > 0.0 else 1.0)
	var b_atk: float = b.atk * (Data.RUSH.power if b.rush_time > 0.0 else 1.0)
	var e: float = (a.bounce + b.bounce) * 0.5
	var j: float = (1.0 + e) * closing / (1.0 / a.mass + 1.0 / b.mass)
	a.v -= n * j / a.mass
	b.v += n * j / b.mass
	# the spinning edges throw them apart too: more with spin and attack
	var kick_a: float = (1.6 + 4.4 * b_atk * b.spin / b.max_spin) / a.mass
	var kick_b: float = (1.6 + 4.4 * a_atk * a.spin / a.max_spin) / b.mass
	a.v -= n * kick_a
	b.v += n * kick_b
	var hard := closing + (kick_a + kick_b) * 0.5
	a.spin = maxf(0.0, a.spin - (1.5 + hard * 1.4) * b_atk / a.def)
	b.spin = maxf(0.0, b.spin - (1.5 + hard * 1.4) * a_atk / b.def)
	a.burst -= maxf(0.0, hard * b_atk * 6.0 - a.def * 10.0)
	b.burst -= maxf(0.0, hard * a_atk * 6.0 - b.def * 10.0)
	if a.spin <= 0.0:
		a.state = "toppled"
	if b.spin <= 0.0:
		b.state = "toppled"
	meter = mini(Data.RUSH.hits, meter + 1)
	var at: Vector2 = (a.p + b.p) * 0.5
	arena.sparks(Vector3(at.x, Data.bowl_height(at.length()), at.y), hard)
	_shake = clampf(hard * 0.05, 0.0, 0.25)
	for t in [a, b]:
		if t.burst <= 0.0 and t.spinning():
			t.burst_apart()


func _check_end() -> void:
	var gone := {}
	for t in [you, foe]:
		if t.state == "out":
			gone[t] = "out"
		elif t.state == "broken":
			gone[t] = "break"
		elif t.state == "toppled":
			gone[t] = "spin"
	if round_time >= Data.ROUND_TIME and gone.is_empty():  # too long: the one spinning faster
		gone[you if you.spin < foe.spin else foe] = "spin"
	if gone.is_empty():
		return
	if gone.size() == 2:  # both at once: nobody scores, go again
		result = "draw"
		result_you = false
		mode = "round_end"
		end_wait = 1.0
		return
	var loser = gone.keys()[0]
	result = gone[loser]
	result_you = loser == foe
	points[0 if result_you else 1] += Data.POINTS[result]
	mode = "round_end"
	end_wait = 1.0
	if points[0] >= Data.TO_WIN or points[1] >= Data.TO_WIN:
		result_you = points[0] >= Data.TO_WIN
		mode = "match_end"
		end_wait = 1.2


func _next_round() -> void:
	_start_round()


## A match won: three new parts to choose from (or fewer).
func _offer_rewards() -> void:
	var all: Array = Data.RINGS.keys() + Data.WEIGHTS.keys() + Data.TIPS.keys()
	var left: Array = all.filter(func(id): return not owned.has(id))
	left.shuffle()
	rewards = left.slice(0, 3)
	if rewards.is_empty():
		rung += 1
		_to_garage()
		return
	mode = "reward"


func take(id: String) -> void:
	if mode != "reward" or not id in rewards:
		return
	owned.append(id)
	parts[Data.kind_of(id)] = id  # try it straight away
	rung += 1
	_to_garage()


# ── Updates (phones) ─────────────────────────────────────────────────────────

func _check_update() -> void:
	if http == null:
		http = HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(_on_release)
	update_state = "checking"
	if http.request(Update.API, ["User-Agent: Spintop", "Accept: application/vnd.github+json"]) != OK:
		update_state = "failed"


func _on_release(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var rel := {}
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		rel = Update.read_release(body.get_string_from_utf8())
	if rel.is_empty():
		update_state = "failed"
		return
	update_tag = rel.tag
	update_url = rel.url
	update_page = rel.page
	update_state = "new" if Update.newer(update_tag, Update.current()) else "latest"
	if update_state == "latest" and update_asked:
		update_note = 2.0
	update_asked = false


func _download_update() -> void:
	if download == null:
		download = HTTPRequest.new()
		download.use_threads = true
		download.download_file = Update.APK
		add_child(download)
		download.request_completed.connect(_on_downloaded)
	update_state = "downloading"
	if download.request(update_url, ["User-Agent: Spintop"]) != OK:
		update_state = "download_failed"


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(Update.APK):
		update_state = "download_failed"
		return
	update_state = "ready"
	Update.install()


func update_label() -> String:
	match update_state:
		"checking":
			return "CHECKING..."
		"latest":
			return "NO NEW VERSION" if update_note > 0.0 else "CHECK FOR UPDATES"
		"new":
			return "UPDATE TO " + update_tag
		"downloading":
			var size := download.get_body_size()
			if size > 0:
				return "DOWNLOADING %d" % (100 * download.get_downloaded_bytes() / size)
			return "DOWNLOADING..."
		"ready":
			return "INSTALL " + update_tag
		"download_failed":
			return "FAILED. RETRY"
	return "CHECK FOR UPDATES"


func update_tap() -> void:
	match update_state:
		"new", "download_failed":
			if OS.get_name() == "Android":
				_download_update()
			else:
				OS.shell_open(update_page)
		"ready":
			Update.install()
		"checking", "downloading":
			pass
		_:
			update_asked = true
			_check_update()
