extends Control
## SPIN CITY: a betting hall for spinning tops, seen from above. You're a kid
## with $100 (and pocket money each morning) wanting $1,000 for a top of your
## own. Walk about the hall (tap where to go): the BOOKIE takes your bet on
## the next fight; the PIT's where you watch it (or just watch); the FORM
## board has everyone's record; the DOOR's home (sleep: a new day). Five
## fights a day, duels and free-for-alls, between a cast of daft tops - their
## looks, their form, the bookie's odds. Then you watch it play out.

const Roster = preload("res://scripts/spin_roster.gd")
const Sim = preload("res://scripts/spin_sim.gd")
const SAVE := "user://spincity.json"
const TEST_SAVE := "user://spincity_test.json"
const TEST_MONEY := 100000
static var test_mode := false  # testing mode (the menu's settings): $100,000, its own save
const SIZES := {1: 8, 2: 13, 3: 20}

var rng := RandomNumberGenerator.new()
var roster: Array = []
var coins := 0
var day := 1
var card: Array = []
var event := 0
var goal_seen := false
var mode := "hub"  # hub, bookie, board, home, watch, result, morning
# the hall
var me := Vector2(108, 290)
var walk_to := Vector2(108, 290)
var going := ""  # where you're walking to use (bookie, board, pit, home)
var step_t := 0.0
var npcs: Array = []  # {p, to, wait, color, line, say_t}
# betting
var pick := -1
var stake := 5
var bet := {}  # {slot, stake, odds}
var odds: Array = []
var payout := 0
var page := 0
# watching
var sim
var fast := false
var crowd: Array = []  # [angle, radius, colour, bob]
var cheer := 0.0
var end_wait := 0.0
var _font: Font

const PLACES := {
	"bookie": {"rect": Rect2(8, 72, 68, 50), "at": Vector2(42, 132), "name": "BOOKIE"},
	"board": {"rect": Rect2(140, 72, 68, 50), "at": Vector2(174, 132), "name": "FORM"},
	"pit": {"rect": Rect2(62, 160, 92, 84), "at": Vector2(108, 256), "name": "THE PIT"},
	"home": {"rect": Rect2(86, 346, 44, 38), "at": Vector2(108, 336), "name": "HOME"},
}
const NPC_LINES := ["I ONCE SAW A TOP SPIN FOR A WEEK.", "NEVER BET ON A SLEEPY ONE.", "THE BIG ONES ALWAYS WIN. MOSTLY.",
	"MY TOP RAN OFF WITH A PIGEON.", "I'M ON A WINNING STREAK. OF LOSING.", "SPIKY ONES HIT HARDER, THEY SAY.",
	"THE ANGRY ONES GO STRAIGHT IN.", "WHO NAMES A TOP 'DOORKNOB'?"]


func _ready() -> void:
	rng.randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not _load():
		new_game()
	for k in 2:
		npcs.append({"p": Vector2(rng.randf_range(30, 186), rng.randf_range(270, 330)), "to": Vector2.ZERO, "wait": rng.randf(),
			"color": Color.from_hsv(rng.randf(), 0.5, 0.8), "line": "", "say_t": 0.0})
	for k in 70:
		crowd.append([rng.randf() * TAU, rng.randf_range(Sim.R + 9, Sim.R + 22), Color.from_hsv(rng.randf(), 0.4, rng.randf_range(0.5, 0.9)), rng.randf() * TAU])


func new_game() -> void:
	roster = Roster.make(rng)
	Roster.new_moods(roster, rng)
	coins = TEST_MONEY if test_mode else Roster.START
	day = 1
	card = Roster.card(roster, rng)
	event = 0
	goal_seen = false
	_save()


func fight_now() -> Dictionary:
	return card[event] if event < card.size() else {}


func _size() -> Vector2:
	return Vector2(get_viewport_rect().size)


# ── Each frame ───────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	end_wait = maxf(0.0, end_wait - dt)
	cheer = maxf(0.0, cheer - dt)
	if mode == "hub":
		_walk(dt)
	_npcs(dt)
	if mode == "watch" and sim != null:
		var n_sparks: int = sim.sparks.size()
		for k in (3 if fast else 1):
			sim.step(dt)
		if sim.sparks.size() > n_sparks + 4:
			cheer = 0.5
		if sim.ended:
			_settle()
	elif mode == "result" and sim != null:
		sim.step(dt)
	queue_redraw()


func _walk(dt: float) -> void:
	var d := walk_to - me
	if d.length() > 1.0:
		me += d.normalized() * minf(d.length(), 75.0 * dt)
		step_t += dt
	elif going != "":
		var g := going
		going = ""
		use(g)


func _npcs(dt: float) -> void:
	for n in npcs:
		n.say_t = maxf(0.0, n.say_t - dt)
		n.wait -= dt
		if n.wait <= 0.0:
			n.wait = rng.randf_range(2.0, 5.0)
			n.to = Vector2(rng.randf_range(20, 196), rng.randf_range(262, 330))
		if n.to != Vector2.ZERO:
			var d: Vector2 = n.to - n.p
			if d.length() > 1.0:
				n.p += d.normalized() * minf(d.length(), 25.0 * dt)


# ── Taps ─────────────────────────────────────────────────────────────────────

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not e.pressed:
		tap(e.position)
		get_viewport().set_input_as_handled()


func tap(p: Vector2) -> void:
	match mode:
		"hub":
			if menu_rect().has_point(p):
				get_tree().change_scene_to_file("res://scenes/main.tscn")
				return
			for n in npcs:  # a regular: what they've to say
				if p.distance_to(n.p) < 12.0:
					n.line = NPC_LINES[rng.randi() % NPC_LINES.size()]
					n.say_t = 3.5
					return
			for id in PLACES:
				if PLACES[id].rect.grow(4).has_point(p):
					walk_to = PLACES[id].at
					going = id
					return
			walk_to = Vector2(clampf(p.x, 12, 204), clampf(p.y, 132, 340))  # the floor
			going = ""
		"bookie":
			_tap_bookie(p)
		"board":
			var b := board_buttons()
			if b.back.has_point(p):
				mode = "hub"
			elif b.next.has_point(p):
				page = (page + 1) % 2
		"home":
			var h := home_buttons()
			if h.yes.has_point(p):
				sleep()
			elif h.no.has_point(p):
				mode = "hub"
		"watch":
			if fast_rect().grow(4).has_point(p):
				fast = not fast
		"result":
			if end_wait <= 0.0:
				_back_to_hall()
		"morning":
			mode = "hub"


## Walked up to a place: use it.
func use(id: String) -> void:
	match id:
		"bookie":
			_open_bookie()
		"board":
			page = 0
			mode = "board"
		"pit":
			if event < card.size():  # just watch the next fight
				_open_bookie()
				just_watch()
		"home":
			mode = "home"


func _open_bookie() -> void:
	mode = "bookie"
	pick = -1
	if event < card.size():
		odds = Roster.odds(roster, fight_now().tops)
	stake = clampi(stake, mini(1, coins), coins)


func _tap_bookie(p: Vector2) -> void:
	var b := bookie_buttons()
	if b.back.has_point(p):
		mode = "hub"
		return
	if event >= card.size():
		return
	var rows := bookie_rows()
	for i in rows.size():
		if rows[i].has_point(p):
			pick = i if pick != i else -1
			return
	var st := stake_rects()
	var steps := [-5, -1, 1, 5]
	for k in st.size():
		if st[k].grow(2).has_point(p):
			if k == 4:
				stake = coins
			else:
				stake = clampi(stake + steps[k], 0, coins)
			return
	if b.bet.has_point(p):
		place_bet()
	elif b.watch.has_point(p):
		just_watch()


func can_bet() -> bool:
	return pick >= 0 and stake > 0 and stake <= coins and event < card.size()


func place_bet() -> void:
	if not can_bet():
		return
	coins -= stake
	bet = {"slot": pick, "stake": stake, "odds": odds[pick]}
	_start_fight()


func just_watch() -> void:
	if event >= card.size():
		return
	bet = {}
	_start_fight()


func _start_fight() -> void:
	var entries := []
	for i in fight_now().tops:
		entries.append(roster[i])
	sim = Sim.new()
	sim.setup(entries, rng.randi())
	fast = false
	mode = "watch"
	_save()


func _settle() -> void:
	var ids: Array = fight_now().tops
	if sim.winner >= 0:
		Roster.record(roster, ids, ids[sim.winner])
	payout = 0
	if not bet.is_empty():
		if sim.winner < 0:
			payout = bet.stake
		elif bet.slot == sim.winner:
			payout = roundi(bet.stake * bet.odds)
		coins += payout
	event += 1
	mode = "result"
	end_wait = 1.0
	cheer = 1.0
	_save()


func _back_to_hall() -> void:
	mode = "hub"
	me = PLACES.pit.at
	walk_to = me


## HOME: sleep - the fights nobody saw (the rest of today's too), pocket
## money, a new day's card.
func sleep() -> void:
	Roster.simulate(roster, rng, 12)
	Roster.new_moods(roster, rng)
	day += 1
	coins += Roster.POCKET
	card = Roster.card(roster, rng)
	event = 0
	mode = "morning"
	me = PLACES.home.at
	walk_to = me
	_save()


# ── Where things are ─────────────────────────────────────────────────────────

func menu_rect() -> Rect2:
	return Rect2(4, 18, 36, 13)


func bookie_rows() -> Array:
	var out := []
	if event >= card.size():
		return out
	var n: int = fight_now().tops.size()
	var h := 32.0 if n > 4 else 38.0
	for i in n:
		out.append(Rect2(10, 64 + i * (h + 3), 196, h))
	return out


func stake_rects() -> Array:
	var out := []
	for k in 5:
		out.append(Rect2(82 + k * 25, 300, 23, 16))
	return out


func bookie_buttons() -> Dictionary:
	return {"bet": Rect2(12, 330, 94, 22), "watch": Rect2(110, 330, 94, 22), "back": Rect2(70, 358, 76, 18)}


func board_buttons() -> Dictionary:
	return {"next": Rect2(12, 354, 90, 20), "back": Rect2(114, 354, 90, 20)}


func home_buttons() -> Dictionary:
	return {"yes": Rect2(30, 210, 72, 22), "no": Rect2(114, 210, 72, 22)}


func fast_rect() -> Rect2:
	return Rect2(176, 356, 34, 20)


# ── Drawing helpers ──────────────────────────────────────────────────────────

func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Segoe UI", "Arial", "sans-serif"])
		sf.font_weight = 700
		_font = sf
	return _font


func w(s: String, scale := 1) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[scale]).x


func text(at: Vector2, s: String, col: Color, scale := 1, outline := false) -> void:
	var size: int = SIZES[scale]
	var pos := Vector2(at.x, at.y + roundf(size * 0.74))
	if outline or scale >= 2:
		draw_string_outline(font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.8))
	draw_string(font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func mid(y: float, s: String, col: Color, scale := 1, outline := false) -> void:
	text(Vector2(_size().x * 0.5 - w(s, scale) * 0.5, y), s, col, scale, outline)


func box(r: Rect2, bg: Color, edge := Color(0, 0, 0, 0.5), radius := 6, shadow := true, edge_w := 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0, 2)
	draw_style_box(sb, r)


func button(r: Rect2, label: String, tint: Color, on := true) -> void:
	var c := tint if on else tint.darkened(0.45)
	box(Rect2(r.position + Vector2(0, 2), r.size), c.darkened(0.45), Color(0, 0, 0, 0.5), 6)
	box(r, c, c.darkened(0.5), 6, false)
	box(Rect2(r.position + Vector2(2, 1.5), Vector2(r.size.x - 4, r.size.y * 0.45)), Color(1, 1, 1, 0.2), Color(0, 0, 0, 0), 4, false, 0)
	var ink := Color(0.12, 0.1, 0.1) if c.get_luminance() > 0.45 else Color(0.97, 0.95, 0.9)
	text(Vector2(r.get_center().x - w(label) * 0.5, r.get_center().y - 4), label, ink)


static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + "$" + s + out


## A top seen from above: its spikes and body (turned by `angle`), its
## pattern, a cap with its eyes (they don't spin: they look where it's going).
func draw_top(c: Vector2, e: Dictionary, k: float, angle: float, look := Vector2.RIGHT, lean := 0.0, state := "in", alpha := 1.0) -> void:
	var col := Color(e.color)
	var col2 := Color(e.color2)
	col.a = alpha
	col2.a = alpha
	var r: float = e.r * k
	var squash := Vector2(1.0 + lean * 0.3, 1.0 - lean * 0.35)
	if state == "down":
		squash = Vector2(1.25, 0.55)
	draw_set_transform(c, 0.0, squash)
	draw_circle(Vector2(1.5, 3.0) * k / squash, r * 1.05, Color(0, 0, 0, 0.3 * alpha))  # its shadow
	var spikes: int = e.spikes
	if spikes > 0:
		var pts := PackedVector2Array()
		var len: float = e.spike_len * k
		for s in spikes * 2:
			var a := angle + TAU * s / (spikes * 2)
			pts.append(Vector2(cos(a), sin(a)) * (r + (len if s % 2 == 0 else 0.0)))
		draw_colored_polygon(pts, col.darkened(0.35))
	draw_circle(Vector2.ZERO, r, col)
	match e.pattern:
		"stripes":
			for s in 3:
				var a2 := angle + TAU * s / 3.0
				draw_line(Vector2(cos(a2), sin(a2)) * r * 0.45, Vector2(cos(a2), sin(a2)) * r * 0.95, col2, 2.2 * k)
		"spots":
			for s in 5:
				var a3 := angle + TAU * s / 5.0
				draw_circle(Vector2(cos(a3), sin(a3)) * r * 0.68, r * 0.15, col2)
		"swirl":
			draw_arc(Vector2.ZERO, r * 0.7, angle, angle + PI * 1.3, 12, col2, 2.0 * k)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, col.darkened(0.45), 1.0)
	draw_circle(Vector2.ZERO, r * 0.45, Color(0.97, 0.95, 0.9, alpha))  # the cap
	_eyes(r, k, e.eyes, look, state, alpha)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _eyes(r: float, k: float, kind: String, look: Vector2, state: String, alpha: float) -> void:
	var er := maxf(1.6, r * 0.17)
	var ink := Color(0.1, 0.08, 0.08, alpha)
	for side in [-1, 1]:
		var at := Vector2(side * r * 0.2, -r * 0.04)
		if state == "down":  # x x
			draw_line(at + Vector2(-er, -er) * 0.7, at + Vector2(er, er) * 0.7, ink, 1.0)
			draw_line(at + Vector2(-er, er) * 0.7, at + Vector2(er, -er) * 0.7, ink, 1.0)
			continue
		var big := er * (1.35 if kind == "googly" else 1.0)
		draw_circle(at, big, Color(1, 1, 1, alpha))
		draw_arc(at, big, 0.0, TAU, 10, ink, 0.6)
		var pupil := at + look * big * 0.45
		if kind == "googly":
			pupil = at + look.rotated(sin(Time.get_ticks_msec() / 90.0 + side) * 1.2) * big * 0.5
		draw_circle(pupil, big * 0.48, ink)
		match kind:
			"angry":
				draw_line(at + Vector2(-big * side, -big * 1.4), at + Vector2(big * side * 0.4, -big * 0.7), ink, 1.0)
			"worried":
				draw_line(at + Vector2(-big * side * 0.4, -big * 0.8), at + Vector2(big * side, -big * 1.4), ink, 1.0)
			"sleepy":
				draw_rect(Rect2(at - Vector2(big, big), Vector2(big * 2, big)), Color(0.97, 0.95, 0.9, alpha))
				draw_line(at - Vector2(big, 0), at + Vector2(big, 0), ink, 1.0)
			"happy":
				draw_arc(at + Vector2(0, big * 1.6), big * 0.8, PI * 1.15, PI * 1.85, 6, ink, 0.8)


## The kid (you), or a regular: a shadow, legs going when walking, a body, a head.
func draw_person(at: Vector2, shirt: Color, walking: bool, cap := false) -> void:
	var bob := sin(step_t * 14.0) * 1.2 if walking else 0.0
	draw_circle(at + Vector2(0, 2), 5, Color(0, 0, 0, 0.3))
	draw_rect(Rect2(at + Vector2(-3, -3 + bob), Vector2(2, 5)), Color(0.2, 0.2, 0.3))
	draw_rect(Rect2(at + Vector2(1, -3 - bob), Vector2(2, 5)), Color(0.2, 0.2, 0.3))
	box(Rect2(at + Vector2(-5, -12), Vector2(10, 10)), shirt, shirt.darkened(0.4), 3, false)
	draw_circle(at + Vector2(0, -15), 4.5, Color(0.95, 0.8, 0.65))
	if cap:
		draw_rect(Rect2(at + Vector2(-5, -20), Vector2(10, 3)), Color(0.85, 0.25, 0.25))
		draw_rect(Rect2(at + Vector2(1, -18), Vector2(6, 2)), Color(0.85, 0.25, 0.25))


# ── Drawing ──────────────────────────────────────────────────────────────────

func _draw() -> void:
	var s := _size()
	match mode:
		"watch", "result":
			_draw_watch()
		_:
			_draw_hall()
	match mode:
		"bookie":
			_draw_bookie()
		"board":
			_draw_board()
		"home":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6))
			box(Rect2(14, 140, 188, 104), Color(0.95, 0.92, 0.84), Color(0.3, 0.2, 0.15), 10)
			mid(152, "GO HOME AND SLEEP?", Color(0.15, 0.1, 0.1), 2)
			var left := card.size() - event
			mid(174, ("THE REST OF TODAY'S FIGHTS GO ON WITHOUT YOU" if left > 0 else "TOMORROW: NEW FIGHTS"), Color(0.35, 0.3, 0.28))
			mid(186, "+%s POCKET MONEY IN THE MORNING" % money(Roster.POCKET), Color(0.35, 0.3, 0.28))
			var h := home_buttons()
			button(h.yes, "SLEEP", Color(0.95, 0.75, 0.3))
			button(h.no, "NOT YET", Color(0.75, 0.72, 0.68))
		"result":
			_draw_result()
		"morning":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.1, 0.25, 0.65))
			mid(150, "GOOD MORNING!", Color(1.0, 0.85, 0.4), 3)
			mid(182, "DAY %d.  +%s POCKET MONEY" % [day, money(Roster.POCKET)], Color(0.95, 0.93, 0.9))
			mid(200, money(coins), Color(1.0, 0.85, 0.4), 2)
			mid(228, "TAP", Color(0.8, 0.8, 0.85))
	_draw_strip()


func _draw_strip() -> void:
	var s := _size()
	draw_rect(Rect2(0, 0, s.x, 15), Color(0.06, 0.04, 0.08, 0.9))
	draw_rect(Rect2(0, 15, s.x, 1), Color(1.0, 0.4, 0.7))
	text(Vector2(5, 3), "DAY %d" % day, Color(0.9, 0.9, 0.95))
	var m := money(coins)
	box(Rect2(s.x * 0.5 - w(m) * 0.5 - 6, 1.5, w(m) + 12, 12), Color(0.2, 0.15, 0.05), Color(1.0, 0.8, 0.3), 6, false)
	text(Vector2(s.x * 0.5 - w(m) * 0.5, 3), m, Color(1.0, 0.85, 0.35))
	var g := "GOAL " + money(Roster.GOAL)
	text(Vector2(s.x - 5 - w(g), 3), g, Color(0.75, 0.75, 0.85))


## The hall: a chequered floor, the back wall's neon sign, the bookie's booth,
## the form board, the pit with its crowd, the door home, the regulars, you.
func _draw_hall() -> void:
	var s := _size()
	for y in range(16, int(s.y), 12):
		for x in range(0, int(s.x), 12):
			draw_rect(Rect2(x, y, 12, 12), Color(0.17, 0.15, 0.23) if ((x + y) / 12) % 2 == 0 else Color(0.2, 0.18, 0.27))
	draw_rect(Rect2(0, 16, s.x, 50), Color(0.24, 0.1, 0.2))
	draw_rect(Rect2(0, 64, s.x, 3), Color(0.12, 0.05, 0.1))
	var glow := 0.8 + 0.2 * sin(Time.get_ticks_msec() / 300.0)
	mid(28, "SPIN CITY", Color(1.0, 0.45, 0.75) * glow + Color(0, 0, 0, 1.0 - glow), 3, true)
	box(menu_rect(), Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.25), 5, false)
	text(menu_rect().position + Vector2(4, 2), "< MENU", Color(0.9, 0.9, 0.95))
	# the bookie
	var bk: Rect2 = PLACES.bookie.rect
	draw_person(bk.position + Vector2(34, 26), Color(0.3, 0.5, 0.3), false)
	draw_rect(Rect2(bk.position.x + 22, bk.position.y + 2, 24, 2), Color(0.2, 0.6, 0.3))  # his visor
	box(Rect2(bk.position.x, bk.position.y + 22, bk.size.x, 28), Color(0.55, 0.35, 0.2), Color(0.3, 0.18, 0.1), 4)
	_sign(Rect2(bk.position.x + 6, bk.position.y + 28, bk.size.x - 12, 13), "BOOKIE", Color(1.0, 0.85, 0.35))
	# the form board
	var bd: Rect2 = PLACES.board.rect
	box(bd, Color(0.16, 0.3, 0.22), Color(0.45, 0.3, 0.15), 3, true, 2)
	text(bd.position + Vector2(6, 4), "FORM", Color(0.92, 0.92, 0.85))
	for k in 4:
		draw_line(bd.position + Vector2(6, 18 + k * 7), bd.position + Vector2(20 + (k * 13) % 40, 18 + k * 7), Color(0.85, 0.85, 0.8, 0.7), 1.0)
		draw_line(bd.position + Vector2(48, 18 + k * 7), bd.position + Vector2(60, 18 + k * 7), Color(0.85, 0.85, 0.8, 0.5), 1.0)
	# the pit, its crowd, two little tops going round
	var pc: Vector2 = PLACES.pit.rect.get_center()
	for c in crowd.slice(0, 26):
		var a: float = c[0]
		var bob := sin(Time.get_ticks_msec() / 200.0 + c[3]) * 0.8
		draw_circle(pc + Vector2(cos(a), sin(a) * 0.8) * 46.0 + Vector2(0, bob), 3.5, c[2])
	draw_circle(pc, 38, Color(0.3, 0.22, 0.15))
	draw_circle(pc, 35, Color(0.78, 0.7, 0.55))
	draw_arc(pc, 22, 0.0, TAU, 24, Color(0.68, 0.6, 0.46), 1.0)
	var tt := Time.get_ticks_msec() / 1000.0
	if card.size() > event:
		var ids: Array = fight_now().tops
		draw_top(pc + Vector2(cos(tt * 1.3), sin(tt * 1.3)) * 14, roster[ids[0]], 0.6, tt * 8.0)
		draw_top(pc + Vector2(cos(tt * 1.3 + PI), sin(tt * 1.3 + PI)) * 14, roster[ids[1]], 0.6, -tt * 8.0)
	_sign(Rect2(pc.x - 26, PLACES.pit.rect.end.y - 6, 52, 12), "THE PIT", Color(1.0, 0.45, 0.75))
	# the door home
	var dr: Rect2 = PLACES.home.rect
	draw_rect(Rect2(dr.position + Vector2(-3, -3), dr.size + Vector2(6, 3)), Color(0.12, 0.08, 0.06))
	draw_rect(dr, Color(0.45, 0.28, 0.15))
	draw_rect(Rect2(dr.position + Vector2(4, 4), Vector2(dr.size.x - 8, 12)), Color(0.4, 0.24, 0.12))
	draw_circle(dr.position + Vector2(dr.size.x - 8, 24), 1.5, Color(1.0, 0.85, 0.35))
	_sign(Rect2(dr.position.x + 4, dr.position.y - 14, dr.size.x - 8, 11), "HOME", Color(0.8, 0.9, 1.0))
	# the regulars, you
	for n in npcs:
		draw_person(n.p, n.color, n.to != Vector2.ZERO and n.p.distance_to(n.to) > 1.0)
		if n.say_t > 0.0:
			var tw := w(n.line) + 8
			var bx := clampf(n.p.x - tw * 0.5, 2, s.x - tw - 2)
			box(Rect2(bx, n.p.y - 38, tw, 13), Color(0.98, 0.97, 0.93), Color(0.2, 0.2, 0.2), 6, false)
			text(Vector2(bx + 4, n.p.y - 36), n.line, Color(0.15, 0.12, 0.12))
	draw_person(me, Color(0.3, 0.55, 0.9), me.distance_to(walk_to) > 1.0, true)
	if mode == "hub" and going == "" and me.distance_to(walk_to) <= 1.0:
		var hint := "TAP A PLACE TO GO THERE" if event < card.size() else "THAT'S ALL TODAY - GO HOME"
		box(Rect2(s.x * 0.5 - w(hint) * 0.5 - 6, 50, w(hint) + 12, 13), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.2), 7, false)
		mid(52, hint, Color(0.9, 0.9, 0.95))


func _sign(r: Rect2, label: String, col: Color) -> void:
	box(r, Color(0.1, 0.06, 0.1), col, 4, false)
	text(Vector2(r.get_center().x - w(label) * 0.5, r.position.y + r.size.y * 0.5 - 4.5), label, col)


## The bookie's window: the next fight, each top (how it looks, its form,
## its odds) - tap one to back it; your stake; BET or JUST WATCH.
func _draw_bookie() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
	box(Rect2(4, 20, s.x - 8, s.y - 24), Color(0.95, 0.92, 0.84), Color(0.3, 0.2, 0.15), 10)
	var ink := Color(0.15, 0.1, 0.1)
	var pencil := Color(0.45, 0.4, 0.36)
	if event >= card.size():
		mid(60, "NO MORE FIGHTS TODAY", ink, 2)
		mid(84, "COME BACK TOMORROW, KID.", pencil)
		button(bookie_buttons().back, "BACK", Color(0.75, 0.72, 0.68))
		return
	var ev := fight_now()
	mid(28, "FIGHT %d OF %d" % [event + 1, card.size()], pencil)
	mid(40, "DUEL" if ev.kind == "duel" else "FREE-FOR-ALL", ink, 2)
	var rows := bookie_rows()
	for i in rows.size():
		var r: Rect2 = rows[i]
		var e: Dictionary = roster[ev.tops[i]]
		var on := pick == i
		box(r, Color(1.0, 0.85, 0.4) if on else Color(0.88, 0.84, 0.76), Color(0.3, 0.2, 0.15) if on else Color(0.6, 0.55, 0.5), 6, false, 2 if on else 1)
		draw_top(r.position + Vector2(r.size.y * 0.5 + 2, r.size.y * 0.5), e, minf(1.0, (r.size.y * 0.42) / (e.r + e.spike_len)), Time.get_ticks_msec() / 400.0 * e.dir)
		var x := r.position.x + r.size.y + 6
		text(Vector2(x, r.position.y + 4), e.name, ink)
		for f in e.form.size():  # the last five: green won, red lost
			draw_circle(Vector2(x + 3 + f * 8, r.position.y + r.size.y - 8), 3, Color(0.3, 0.7, 0.35) if e.form[f] == "W" else Color(0.8, 0.3, 0.25))
		text(Vector2(x + 46, r.position.y + r.size.y - 12), "W%d L%d" % [e.wins, e.losses], pencil)
		var od := "x%.1f" % odds[i]
		var bw := w(od) + 10
		box(Rect2(r.end.x - bw - 6, r.get_center().y - 7, bw, 14), Color(0.15, 0.1, 0.12), Color(1.0, 0.8, 0.3), 7, false)
		text(Vector2(r.end.x - bw - 1, r.get_center().y - 5), od, Color(1.0, 0.85, 0.35))
	var sr := stake_rects()
	text(Vector2(14, sr[0].position.y + 3), "BET " + money(stake), ink)
	for k in sr.size():
		button(sr[k], ["-5", "-1", "+1", "+5", "ALL"][k], Color(0.8, 0.76, 0.68))
	if pick >= 0:
		mid(sr[0].end.y + 2, "PAYS %s IF %s WINS" % [money(roundi(stake * odds[pick])), roster[ev.tops[pick]].name], pencil)
	else:
		mid(sr[0].end.y + 2, "TAP A TOP TO BACK IT", pencil)
	var b := bookie_buttons()
	button(b.bet, "BET", Color(1.0, 0.78, 0.3), can_bet())
	button(b.watch, "JUST WATCH", Color(0.75, 0.72, 0.68))
	button(b.back, "BACK", Color(0.75, 0.72, 0.68))


## The form board: everyone, their record, their last five.
func _draw_board() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
	box(Rect2(4, 20, s.x - 8, s.y - 24), Color(0.16, 0.3, 0.22), Color(0.45, 0.3, 0.15), 8, true, 3)
	mid(28, "FORM", Color(0.95, 0.95, 0.88), 2)
	var order := range(roster.size())
	order.sort_custom(func(a, b): return roster[a].wins - roster[a].losses > roster[b].wins - roster[b].losses)
	for k in 8:
		var idx: int = page * 8 + k
		if idx >= order.size():
			break
		var e: Dictionary = roster[order[idx]]
		var y := 52.0 + k * 37
		draw_top(Vector2(26, y + 14), e, minf(1.0, 13.0 / (e.r + e.spike_len)), Time.get_ticks_msec() / 500.0 * e.dir)
		text(Vector2(46, y + 4), e.name, Color(0.95, 0.95, 0.88))
		text(Vector2(46, y + 16), "W%d  L%d" % [e.wins, e.losses], Color(0.75, 0.8, 0.72))
		for f in e.form.size():
			draw_circle(Vector2(140 + f * 9, y + 14), 3.2, Color(0.45, 0.85, 0.45) if e.form[f] == "W" else Color(0.9, 0.4, 0.35))
	var b := board_buttons()
	button(b.next, "PAGE %d/2" % (page + 1), Color(0.75, 0.72, 0.68))
	button(b.back, "BACK", Color(0.75, 0.72, 0.68))


## A fight: the crowd round the pit (cheering at the big hits), the pit, the
## tops, sparks, a pigeon or a coin, the commentary, your bet, the speed.
func _draw_watch() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.08, 0.12))
	var c := Vector2(s.x * 0.5, 180)
	for cr in crowd:
		var a: float = cr[0]
		var jump := (sin(Time.get_ticks_msec() / 60.0 + cr[3]) * 2.5 if cheer > 0.0 else sin(Time.get_ticks_msec() / 300.0 + cr[3]) * 0.6)
		var at: Vector2 = c + Vector2(cos(a), sin(a)) * cr[1] + Vector2(0, jump)
		draw_circle(at + Vector2(0, 3), 4.0, cr[2].darkened(0.3))
		draw_circle(at, 3.0, Color(0.95, 0.8, 0.65))
	draw_circle(c, Sim.R + 5, Color(0.3, 0.22, 0.15))
	draw_circle(c, Sim.R, Color(0.82, 0.74, 0.58))
	for rr in [0.33, 0.66]:
		draw_arc(c, Sim.R * rr, 0.0, TAU, 40, Color(0.72, 0.64, 0.5), 1.0)
	if sim == null:
		return
	for o in sim.tops:  # the fallen first, the spinning over them
		if o.state == "down":
			draw_top(c + o.p, o.e, 1.0, o.angle, o.look, 0.0, "down")
	for o in sim.tops:
		if o.state == "in":
			var wob: float = o.lean * 4.0
			var off := Vector2(sin(sim.t * 9.0 + o.angle), cos(sim.t * 7.0)) * wob
			draw_top(c + o.p + off, o.e, 1.0, o.angle, o.look, o.lean)
	for o in sim.tops:  # flying out: up, bigger, gone
		if o.state == "out" and o.fly < 1.2:
			draw_top(c + o.p - Vector2(0, o.z), o.e, 1.0 + o.fly * 0.8, o.angle + o.fly * 12.0, o.look, 0.0, "in", clampf(1.2 - o.fly, 0.0, 1.0))
	if not sim.pigeon.is_empty():
		var pg: Vector2 = c + sim.pigeon.p
		var step := sin(Time.get_ticks_msec() / 80.0) * 1.0
		draw_set_transform(pg, sim.pigeon.v.angle(), Vector2.ONE)
		draw_circle(Vector2(0, 0), 5, Color(0.55, 0.57, 0.62))
		draw_circle(Vector2(5, step * 0.3), 3, Color(0.45, 0.5, 0.55))
		draw_rect(Rect2(7.5, -0.7, 2.2, 1.4), Color(0.95, 0.65, 0.2))
		draw_circle(Vector2(5.5, -1.2), 0.7, Color(0.1, 0.1, 0.1))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not sim.coin.is_empty():
		draw_circle(c + sim.coin.p, 3.5, Color(1.0, 0.82, 0.3))
		draw_arc(c + sim.coin.p, 3.5, 0.0, TAU, 10, Color(0.7, 0.5, 0.15), 0.8)
	for sp in sim.sparks:
		draw_circle(c + sp[0], 1.3, Color(1.0, 0.9, 0.5, clampf(sp[2] * 3.0, 0.0, 1.0)))
	for o in sim.tops:  # names (not the ones that have gone)
		if o.state != "out":
			var nm: String = o.e.name
			var mine: bool = not bet.is_empty() and sim.tops.find(o) == bet.slot
			var at: Vector2 = c + o.p - Vector2(w(nm) * 0.5, o.r + 15)
			box(Rect2(at - Vector2(3, 1), Vector2(w(nm) + 6, 11)), Color(0, 0, 0, 0.5), Color(1.0, 0.8, 0.3) if mine else Color(0, 0, 0, 0), 5, false, 1 if mine else 0)
			text(at, nm, Color(1.0, 0.85, 0.35) if mine else Color(0.95, 0.95, 0.95))
	# the commentary
	box(Rect2(6, 290, s.x - 12, 58), Color(0.05, 0.04, 0.07, 0.85), Color(1.0, 0.4, 0.7), 8, false)
	var y := 296.0
	var shown: Array = sim.lines.slice(maxi(0, sim.lines.size() - 3))
	for k in shown.size():
		var latest := k == shown.size() - 1
		text(Vector2(12, y), shown[k][0], Color(1.0, 0.9, 0.5) if latest else Color(0.7, 0.7, 0.78))
		y += 15
	var line := "NO BET"
	if not bet.is_empty():
		line = "%s ON %s AT x%.1f" % [money(bet.stake), roster[card[mini(event, card.size() - 1)].tops[bet.slot]].name if mode == "watch" else sim.tops[bet.slot].e.name, bet.odds]
	text(Vector2(8, 360), line, Color(0.9, 0.9, 0.95))
	if mode == "watch":
		button(fast_rect(), "x3" if fast else ">>", Color(1.0, 0.78, 0.3) if fast else Color(0.75, 0.72, 0.68))


func _draw_result() -> void:
	var s := _size()
	box(Rect2(12, 96, s.x - 24, 74), Color(0.06, 0.05, 0.08, 0.9), Color(1.0, 0.8, 0.3), 10, true, 2)
	var who: String = "A DRAW!" if sim.winner < 0 else sim.tops[sim.winner].e.name + " WINS!"
	mid(104, who, Color(1.0, 0.85, 0.35), 2)
	var line := "YOU DIDN'T BET"
	var col := Color(0.9, 0.9, 0.95)
	if not bet.is_empty():
		if sim.winner < 0:
			line = "YOUR BET BACK"
		elif bet.slot == sim.winner:
			line = "YOU WIN %s!" % money(payout)
			col = Color(0.5, 0.95, 0.5)
		else:
			line = "YOU LOSE %s" % money(bet.stake)
			col = Color(1.0, 0.45, 0.4)
	mid(126, line, col, 2)
	if coins >= Roster.GOAL and not goal_seen:
		mid(146, "THAT'S ENOUGH FOR A TOP OF YOUR OWN!", Color(1.0, 0.45, 0.75))
	if end_wait <= 0.0:
		mid(156 if coins < Roster.GOAL or goal_seen else 158, "TAP", Color(0.75, 0.75, 0.8))


func save_path() -> String:
	return TEST_SAVE if test_mode else SAVE


# ── Saving ───────────────────────────────────────────────────────────────────

func _save() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"roster": roster, "coins": coins, "day": day, "card": card, "event": event, "goal_seen": goal_seen}))


func _load() -> bool:
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(save_path()):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if typeof(d) != TYPE_DICTIONARY or not d.has("roster"):
		return false
	roster = d.roster
	for e in roster:
		for key in ["spikes", "dir", "wins", "losses"]:
			e[key] = int(e[key])
	coins = int(d.coins)
	day = int(d.day)
	card = d.card
	for ev in card:
		ev.tops = ev.tops.map(func(x): return int(x))
	event = int(d.event)
	goal_seen = bool(d.get("goal_seen", false))
	return true
