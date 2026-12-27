extends Control
## SPIN CITY: a betting game about spinning tops. You're a kid with $100
## (pocket money each morning) in a little town, seen from above. Walk (or
## ride) the streets: SPIN CITY is the arena - tap where to go inside: the
## BOOKIE takes your bet on the next fight, the FORM board has everyone's
## record, THE PIT's where they fight, EXIT's back to the street. The TOY
## STORE sells a bicycle, a ten-speed, a street map, a proper top. HOME:
## sleep (a new day) and the workbench - build a top of your own from parts
## found in bins, under the park's trees and at the SCRAPYARD. Your top can
## be entered in fights (and win a purse).

const Roster = preload("res://scripts/spin_roster.gd")
const Sim = preload("res://scripts/spin_sim.gd")
const Town = preload("res://scripts/spin_town.gd")
const SAVE := "user://spincity.json"
const TEST_SAVE := "user://spincity_test.json"
const TEST_MONEY := 100000
const SIZES := {1: 8, 2: 13, 3: 20}
const MAP_SIZE := Vector2(Town.COLS * Town.TILE, Town.ROWS * Town.TILE)
const TOP_Y := 16.0  # the strip along the top
static var test_mode := false  # testing mode (the menu's settings): $100,000, its own save

var rng := RandomNumberGenerator.new()
var roster: Array = []  # the 16 tops, and yours after them (once you have one)
var coins := 0
var day := 1
var card: Array = []
var event := 0
var goal_seen := false
var mode := "street"  # street, map, found, hall, bookie, board, store, home, bench, watch, result, morning
# the town
var me := Vector2.ZERO
var route: Array = []  # tile centres still to walk
var going := ""  # what's done on arrival: "place:<id>", "spot:<id>"
var step_t := 0.0
var cam := Vector2.ZERO
var revealed := PackedByteArray()
var searched := {}  # spot id -> the day it was last searched
var items := {}  # what you've bought (bike, ten, map)
var parts: Array = []  # {id, q}
var found_text: Array = []  # the popup after a search: [line, colour]
var bench := {"body": -1, "tip": -1, "ring": -1}  # the workbench's picks (places in parts)
# the arena
var npcs: Array = []  # {p, to, wait, color, line, say_t}
var pick := -1
var stake := 5
var bet := {}  # {slot, stake, odds}
var odds: Array = []
var payout := 0
var prize := 0
var page := 0
var sim
var fast := false
var crowd: Array = []  # [angle, radius, colour, bob]
var cheer := 0.0
var end_wait := 0.0
var _font: Font

const HALL := {
	"bookie": {"rect": Rect2(8, 72, 68, 50)},
	"board": {"rect": Rect2(140, 72, 68, 50)},
	"pit": {"rect": Rect2(62, 160, 92, 84)},
	"exit": {"rect": Rect2(86, 340, 44, 40)},
}
const NPC_LINES := ["I ONCE SAW A TOP SPIN FOR A WEEK.", "NEVER BET ON A SLEEPY ONE.", "THE BIG ONES ALWAYS WIN. MOSTLY.",
	"MY TOP RAN OFF WITH A PIGEON.", "I'M ON A WINNING STREAK. OF LOSING.", "SPIKY ONES HIT HARDER, THEY SAY.",
	"THE ANGRY ONES GO STRAIGHT IN.", "WHO NAMES A TOP 'DOORKNOB'?", "I BUILT MINE FROM A HUBCAP.",
	"THE SCRAPYARD DOG BIT MY TOP."]


func _ready() -> void:
	rng.randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not _load():
		new_game()
	for k in 2:
		npcs.append({"p": Vector2(rng.randf_range(30, 186), rng.randf_range(270, 320)), "to": Vector2.ZERO, "wait": rng.randf(),
			"color": Color.from_hsv(rng.randf(), 0.5, 0.8), "line": "", "say_t": 0.0})
	for k in 70:
		crowd.append([rng.randf() * TAU, rng.randf_range(Sim.R + Sim.MOAT + 8, Sim.R + Sim.MOAT + 22), Color.from_hsv(rng.randf(), 0.4, rng.randf_range(0.5, 0.9)), rng.randf() * TAU])
	_reveal()
	_follow(true)
	if "--watch-ffa" in OS.get_cmdline_args():  # (screenshots: straight into a free-for-all)
		event = 2
		just_watch()
		if "--shatter" in OS.get_cmdline_args():  # (and one in bits at once)
			sim._shatter(sim.tops[0], Vector2.RIGHT)


func new_game() -> void:
	roster = Roster.make(rng)
	Roster.new_moods(roster, rng)
	coins = TEST_MONEY if test_mode else Roster.START
	day = 1
	card = Roster.card(roster, rng)
	event = 0
	goal_seen = false
	items = {}
	parts = []
	searched = {}
	revealed = PackedByteArray()
	revealed.resize(Town.COLS * Town.ROWS)
	me = Town.center(Town.PLACES.home.door)
	mode = "street"
	_save()


func fight_now() -> Dictionary:
	return card[event] if event < card.size() else {}


func _size() -> Vector2:
	return Vector2(get_viewport_rect().size)


func has_mine() -> bool:
	return roster.size() > Roster.ROSTER


func mine() -> Dictionary:
	return roster[Roster.ROSTER] if has_mine() else {}


func speed() -> float:
	return Town.SPEED.ten if items.has("ten") else (Town.SPEED.bike if items.has("bike") else Town.SPEED.foot)


# ── Each frame ───────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	end_wait = maxf(0.0, end_wait - dt)
	cheer = maxf(0.0, cheer - dt)
	if mode == "street":
		_walk(dt)
		_follow(false, dt)
	if mode == "hall":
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
	var left := speed() * dt
	while left > 0.0 and not route.is_empty():
		var to: Vector2 = route[0]
		var d := to - me
		if d.length() <= left:
			me = to
			left -= d.length()
			route.pop_front()
			_reveal()
		else:
			me += d.normalized() * left
			left = 0.0
		step_t += dt * (0.6 if items.has("bike") else 1.0)
	if route.is_empty() and going != "":
		var g := going
		going = ""
		arrive(g)


## The camera over the town: on you, not past its edges.
func _follow(snap: bool, dt := 0.0) -> void:
	var view := _size() - Vector2(0, TOP_Y)
	var want := me - view * 0.5
	want.x = clampf(want.x, 0.0, maxf(0.0, MAP_SIZE.x - view.x))
	want.y = clampf(want.y, 0.0, maxf(0.0, MAP_SIZE.y - view.y))
	cam = want if snap else cam.lerp(want, minf(1.0, dt * 6.0))


## What you've seen of the town (the rest is dark till the street map).
func _reveal() -> void:
	if revealed.size() != Town.COLS * Town.ROWS:
		revealed.resize(Town.COLS * Town.ROWS)
	var t := Town.tile_of(me)
	for y in range(t.y - 5, t.y + 6):
		for x in range(t.x - 5, t.x + 6):
			if x >= 0 and y >= 0 and x < Town.COLS and y < Town.ROWS and Vector2(x - t.x, y - t.y).length() <= 5.2:
				revealed[y * Town.COLS + x] = 1


func seen(t: Vector2i) -> bool:
	return items.has("map") or revealed[t.y * Town.COLS + t.x] == 1


func _npcs(dt: float) -> void:
	for n in npcs:
		n.say_t = maxf(0.0, n.say_t - dt)
		n.wait -= dt
		if n.wait <= 0.0:
			n.wait = rng.randf_range(2.0, 5.0)
			n.to = Vector2(rng.randf_range(20, 196), rng.randf_range(262, 322))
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
		"street":
			if menu_rect().has_point(p):
				get_tree().change_scene_to_file("res://scenes/main.tscn")
				return
			if items.has("map") and map_rect().grow(3).has_point(p):
				mode = "map"
				return
			go_to(p + cam - Vector2(0, TOP_Y))
		"map":
			var k := map_scale()
			var w_at := (p - map_origin()) / k
			mode = "street"
			if Rect2(Vector2.ZERO, MAP_SIZE).has_point(w_at):
				go_to(w_at)
		"found":
			mode = "street"
		"hall":
			if menu_rect().has_point(p):
				get_tree().change_scene_to_file("res://scenes/main.tscn")
				return
			for n in npcs:  # a regular: what they've to say
				if p.distance_to(n.p + Vector2(0, -8)) < 12.0:
					n.line = NPC_LINES[rng.randi() % NPC_LINES.size()]
					n.say_t = 3.5
					return
			for id in HALL:
				if HALL[id].rect.grow(4).has_point(p):
					use_hall(id)
					return
		"bookie":
			_tap_bookie(p)
		"board":
			var b := board_buttons()
			if b.back.has_point(p):
				mode = "hall"
			elif b.next.has_point(p):
				page = (page + 1) % pages()
		"store":
			_tap_store(p)
		"home":
			var h := home_buttons()
			if h.bench.has_point(p):
				open_bench()
			elif h.sleep.has_point(p):
				sleep()
			elif h.back.has_point(p):
				mode = "street"
		"bench":
			_tap_bench(p)
		"watch":
			if fast_rect().grow(4).has_point(p):
				fast = not fast
		"result":
			if end_wait <= 0.0:
				mode = "hall"
		"morning":
			mode = "street"


## Walk to a point in the town: a place - to its door, then in; a bin or a
## tree - beside it, then search; else the nearest bit of street.
func go_to(w_at: Vector2) -> void:
	var target := Vector2i(-1, -1)
	going = ""
	for id in Town.PLACES:
		var pl: Dictionary = Town.PLACES[id]
		var r := Rect2(Vector2(pl.block.position * Town.TILE), Vector2(pl.block.size * Town.TILE))
		if r.has_point(w_at) or Town.center(pl.door).distance_to(w_at) < 10.0:
			target = pl.door
			going = "place:" + id
	if going == "":
		for s in Town.SPOTS:
			if Town.center(s.tile).distance_to(w_at) < 12.0:
				target = Town.spot_stand(s)
				going = "spot:" + s.id
	if going == "":
		target = Town.nearest_walkable(Town.tile_of(w_at))
	var from := Town.nearest_walkable(Town.tile_of(me))
	route = Town.path(from, target)
	if route.is_empty() and from != target:
		going = ""


## Got there: go in / search.
func arrive(what: String) -> void:
	var bits := what.split(":")
	if bits[0] == "spot":
		for s in Town.SPOTS:
			if s.id == bits[1]:
				search(s.id, s.kind)
		return
	match bits[1]:
		"arena":
			mode = "hall"
		"store":
			mode = "store"
		"home":
			mode = "home"
		"scrap":
			search("scrap", "scrap")


## Look through a bin / under a tree / round the scrapyard: once a day each.
func search(id: String, kind: String) -> void:
	mode = "found"
	if int(searched.get(id, 0)) == day:
		found_text = [["YOU'VE LOOKED HERE TODAY.", Color(0.85, 0.85, 0.9)], ["TRY AGAIN TOMORROW.", Color(0.65, 0.65, 0.72)]]
		return
	searched[id] = day
	var got := Town.search(kind, rng)
	if got.is_empty():
		var lines: Array = Town.NOTHING[kind]
		found_text = [[lines[rng.randi() % lines.size()], Color(0.85, 0.85, 0.9)]]
	else:
		parts.append(got)
		var pd: Dictionary = Town.PARTS[got.id]
		found_text = [["YOU FOUND:", Color(0.85, 0.85, 0.9)], [pd.name + "!", Color(1.0, 0.85, 0.35)],
			["A TOP " + pd.kind.to_upper() + " - FOR THE WORKBENCH AT HOME", Color(0.65, 0.65, 0.72)]]
	_save()


## Inside the arena: straight there.
func use_hall(id: String) -> void:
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
		"exit":
			mode = "street"
			me = Town.center(Town.PLACES.arena.door)
			_follow(true)


func _open_bookie() -> void:
	mode = "bookie"
	pick = -1
	if event < card.size():
		odds = Roster.odds(roster, fight_now().tops)
	stake = clampi(stake, mini(1, coins), coins)


func _tap_bookie(p: Vector2) -> void:
	var b := bookie_buttons()
	if b.back.has_point(p):
		mode = "hall"
		return
	if event >= card.size():
		return
	var rows := bookie_rows()
	for i in rows.size():
		if rows[i].has_point(p):
			pick = i if pick != i else -1
			return
	if has_mine() and enter_rect().grow(2).has_point(p):
		enter_top()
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


## Your top in this fight: in the last top's place, for the entry fee.
func can_enter() -> bool:
	return has_mine() and event < card.size() and not fight_now().tops.has(Roster.ROSTER) and coins >= Town.ENTRY


func enter_top() -> void:
	if not can_enter():
		return
	coins -= Town.ENTRY
	var ev := fight_now()
	ev.tops[ev.tops.size() - 1] = Roster.ROSTER
	odds = Roster.odds(roster, ev.tops)
	pick = -1
	_save()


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
	var ev := fight_now()
	var ids: Array = ev.tops
	if sim.winner >= 0:
		Roster.record(roster, ids, ids[sim.winner])
	payout = 0
	prize = 0
	if not bet.is_empty():
		if sim.winner < 0:
			payout = bet.stake
		elif bet.slot == sim.winner:
			payout = roundi(bet.stake * bet.odds)
		coins += payout
	if sim.winner >= 0 and ids[sim.winner] == Roster.ROSTER:  # your top won: the purse
		prize = Town.PURSE[ev.kind]
		coins += prize
	event += 1
	mode = "result"
	end_wait = 1.0
	cheer = 1.0
	_save()


# ── The store, home, the workbench ───────────────────────────────────────────

func can_buy(id: String) -> bool:
	if items.has(id) or coins < Town.ITEMS[id].price:
		return false
	return id != "ten" or items.has("bike")


func buy(id: String) -> void:
	if not can_buy(id):
		return
	coins -= Town.ITEMS[id].price
	if id == "top":
		_set_mine(Town.shop_top(_top_name(), rng))
		goal_seen = true
	else:
		items[id] = true
	_save()


func _tap_store(p: Vector2) -> void:
	if store_back().has_point(p):
		mode = "street"
		return
	var rows := store_rows()
	var ids := Town.ITEMS.keys()
	for i in rows.size():
		if _buy_rect(rows[i]).grow(2).has_point(p):
			buy(ids[i])
			return


func _set_mine(e: Dictionary) -> void:
	if has_mine():
		roster[Roster.ROSTER] = e
	else:
		roster.append(e)


func _top_name() -> String:
	return Roster.FIRST[rng.randi() % Roster.FIRST.size()] + " " + Roster.LAST[rng.randi() % Roster.LAST.size()]


## The parts you have of a kind (places in parts).
func parts_of(kind: String) -> Array:
	var out := []
	for i in parts.size():
		if Town.PARTS[parts[i].id].kind == kind:
			out.append(i)
	return out


func open_bench() -> void:
	mode = "bench"
	for kind in ["body", "tip", "ring"]:
		var have := parts_of(kind)
		bench[kind] = have[0] if not have.is_empty() else -1


func can_build() -> bool:
	return bench.body >= 0 and bench.tip >= 0


func build_top() -> void:
	if not can_build():
		return
	var ring: Dictionary = parts[bench.ring] if bench.ring >= 0 else {}
	_set_mine(Town.build(parts[bench.body], parts[bench.tip], ring, _top_name(), rng))
	var used := [bench.body, bench.tip, bench.ring].filter(func(i): return i >= 0)
	used.sort()
	used.reverse()
	for i in used:
		parts.remove_at(i)
	mode = "home"
	_save()


func _tap_bench(p: Vector2) -> void:
	var r := bench_rects()
	if r.back.has_point(p):
		mode = "home"
		return
	if r.build.has_point(p):
		build_top()
		return
	for kind in ["body", "tip", "ring"]:
		if r[kind].has_point(p):  # the next one of that kind (a ring: or none)
			var have := parts_of(kind)
			if kind == "ring":
				have.append(-1)
			if have.is_empty():
				return
			var at := have.find(bench[kind])
			bench[kind] = have[(at + 1) % have.size()]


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
	me = Town.center(Town.PLACES.home.door)
	route = []
	_follow(true)
	_save()


# ── Where things are ─────────────────────────────────────────────────────────

func menu_rect() -> Rect2:
	return Rect2(4, 20, 36, 13)


func map_rect() -> Rect2:
	return Rect2(_size().x - 42, _size().y - 24, 38, 20)


func map_scale() -> float:
	var view := _size() - Vector2(0, TOP_Y)
	return minf(view.x / MAP_SIZE.x, view.y / MAP_SIZE.y)


func map_origin() -> Vector2:
	var k := map_scale()
	return Vector2((_size().x - MAP_SIZE.x * k) * 0.5, TOP_Y)


func bookie_rows() -> Array:
	var out := []
	if event >= card.size():
		return out
	var n: int = fight_now().tops.size()
	var h := 32.0 if n > 4 else 38.0
	for i in n:
		out.append(Rect2(10, 64 + i * (h + 3), 196, h))
	return out


func enter_rect() -> Rect2:
	return Rect2(30, 278, 156, 17)


func stake_rects() -> Array:
	var out := []
	for k in 5:
		out.append(Rect2(82 + k * 25, 300, 23, 16))
	return out


func bookie_buttons() -> Dictionary:
	return {"bet": Rect2(12, 330, 94, 22), "watch": Rect2(110, 330, 94, 22), "back": Rect2(70, 358, 76, 18)}


func board_buttons() -> Dictionary:
	return {"next": Rect2(12, 354, 90, 20), "back": Rect2(114, 354, 90, 20)}


func pages() -> int:
	return ceili(roster.size() / 8.0)


func store_rows() -> Array:
	var out := []
	for i in Town.ITEMS.size():
		out.append(Rect2(10, 62 + i * 62, 196, 56))
	return out


func _buy_rect(row: Rect2) -> Rect2:
	return Rect2(row.end.x - 62, row.end.y - 24, 56, 19)


func store_back() -> Rect2:
	return Rect2(70, 356, 76, 20)


func home_buttons() -> Dictionary:
	return {"bench": Rect2(30, 236, 156, 24), "sleep": Rect2(30, 268, 156, 24), "back": Rect2(30, 300, 156, 24)}


func bench_rects() -> Dictionary:
	return {"body": Rect2(12, 62, 192, 34), "tip": Rect2(12, 100, 192, 34), "ring": Rect2(12, 138, 192, 34),
		"build": Rect2(30, 300, 156, 24), "back": Rect2(70, 334, 76, 20)}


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
## pose (in a fight): {face, swing, warn, ammo} - which way its robot faces,
## its arms mid-swing, a laser warming up, what's left to fire.
func draw_top(c: Vector2, e: Dictionary, k: float, angle: float, look := Vector2.RIGHT, lean := 0.0, state := "in", alpha := 1.0, dim := 0.0, pose := {}) -> void:
	var col := Color(e.color).lerp(Color(0.3, 0.3, 0.33), dim)
	var col2 := Color(e.color2).lerp(Color(0.3, 0.3, 0.33), dim)
	col.a = alpha
	col2.a = alpha
	var r: float = e.r * k
	var squash := Vector2(1.0 + lean * 0.3, 1.0 - lean * 0.35)
	if state == "down":
		squash = Vector2(1.25, 0.55)
	draw_set_transform(c, 0.0, squash)
	draw_circle(Vector2(1.5, 3.0) * k / squash, r * 1.05, Color(0, 0, 0, 0.3 * alpha))  # its shadow
	var spikes: int = e.spikes
	if spikes == 1:  # one spike: a single point sticking out
		var a1 := angle
		var len1: float = e.spike_len * k
		draw_colored_polygon(PackedVector2Array([Vector2(cos(a1 - 0.5), sin(a1 - 0.5)) * r, Vector2(cos(a1), sin(a1)) * (r + len1), Vector2(cos(a1 + 0.5), sin(a1 + 0.5)) * r]), col.darkened(0.35))
	elif spikes > 1:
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
	if not e.get("robot", {}).is_empty():
		draw_set_transform(c, float(pose.get("face", -PI / 2.0)) + PI / 2.0, squash)
		_robot(e, r * Sim.ROBOT_K, k, col, col2, state, alpha, pose)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_circle(Vector2.ZERO, r * 0.45, Color(0.97, 0.95, 0.9, alpha))  # the cap
	_eyes(r, k, e.eyes, look, state, alpha)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Its robot, seen from above, facing up: the pack and big missile behind,
## the chest, the shoulder pods, the arms and what they hold, the head (its
## cap, with its eyes).
func _robot(e: Dictionary, r: float, k: float, col: Color, col2: Color, state: String, alpha: float, pose: Dictionary) -> void:
	var steel := Color(0.55, 0.57, 0.62, alpha)
	var dark := Color(0.25, 0.25, 0.3, alpha)
	var ink := Color(0.1, 0.08, 0.08, alpha)
	var hot := Color(1.0, 0.55, 0.2, alpha)
	var ammo: Dictionary = pose.get("ammo", {})
	var swing: Dictionary = pose.get("swing", {})
	var robot: Dictionary = e.robot
	draw_rect(Rect2(Vector2(-0.3, 0.3) * r, Vector2(0.6, 0.45) * r), dark)  # the pack
	if robot.has("back") and ammo.get("back", 1) > 0:  # the big missile, standing in it
		draw_circle(Vector2(0, 0.6) * r, 0.2 * r, Color(0.85, 0.3, 0.25, alpha))
		draw_circle(Vector2(0, 0.6) * r, 0.08 * r, Color(0.95, 0.9, 0.85, alpha))
	for side in [-1, 1]:  # the shoulder pods
		var slot := "sh_l" if side < 0 else "sh_r"
		if not robot.has(slot):
			continue
		var pod := Rect2(Vector2(side * 0.55 - 0.17, -0.22) * r, Vector2(0.34, 0.44) * r)
		draw_rect(pod, col2.darkened(0.3))
		draw_rect(pod, ink, false, 1.0)
		var left: int = ammo.get(slot, 2)
		for m in 2:
			draw_circle(Vector2(side * 0.55 + (m - 0.5) * 0.16, -0.12) * r, 0.06 * r, hot if m < left else ink)
	var chest := Rect2(Vector2(-0.42, -0.3) * r, Vector2(0.84, 0.66) * r)
	draw_rect(chest, col)
	draw_rect(Rect2(Vector2(-0.24, 0.1) * r, Vector2(0.48, 0.18) * r), col2)
	draw_rect(chest, col.darkened(0.45), false, 1.0)
	for side in [-1, 1]:  # the arms
		var slot := "arm_l" if side < 0 else "arm_r"
		var id: String = robot[slot][0] if robot.has(slot) else "punch"
		var ph: float = sin(PI * (1.0 - float(swing.get(slot, 0.0))))
		var hand: Vector2 = Sim.MOUNT[slot] * r
		var shoulder := Vector2(side * 0.5, -0.05) * r
		match id:
			"fist", "punch":
				hand.y -= 0.35 * r * ph
			"spear":
				hand.y -= 0.5 * r * ph
			"rapid", "laser", "rockets":
				hand.y += 0.12 * r * float(swing.get(slot, 0.0))  # the kick
		draw_line(shoulder, hand, steel, maxf(1.5, 0.2 * r))
		_held(id, hand, side, r, ph, col2, alpha, pose.get("warn", {}).has(slot))
	draw_circle(Vector2.ZERO, r * 0.4, Color(0.97, 0.95, 0.9, alpha))  # the head
	draw_arc(Vector2.ZERO, r * 0.4, 0.0, TAU, 14, col.darkened(0.45), 1.0)
	_eyes(r * 0.9, k, e.eyes, Vector2.UP, state, alpha)


## What a hand holds, pointing forward (up).
func _held(id: String, at: Vector2, side: int, r: float, ph: float, col2: Color, alpha: float, warming: bool) -> void:
	var steel := Color(0.7, 0.72, 0.76, alpha)
	var dark := Color(0.22, 0.22, 0.26, alpha)
	var wood := Color(0.55, 0.38, 0.22, alpha)
	match id:
		"rapid":  # three barrels
			for b in 3:
				draw_line(at + Vector2((b - 1) * 0.1 * r, 0), at + Vector2((b - 1) * 0.1 * r, -0.55 * r), dark, 1.0)
			draw_rect(Rect2(at - Vector2(0.18, 0.1) * r, Vector2(0.36, 0.22) * r), col2)
		"laser":
			draw_rect(Rect2(at - Vector2(0.11, 0.55) * r, Vector2(0.22, 0.65) * r), dark)
			draw_circle(at - Vector2(0, 0.55) * r, 0.1 * r, Color(0.5, 0.95, 1.0, alpha) if not warming else Color(1.0, 0.95, 0.9, alpha))
		"rockets":
			var pod := Rect2(at - Vector2(0.18, 0.4) * r, Vector2(0.36, 0.5) * r)
			draw_rect(pod, col2.darkened(0.2))
			draw_rect(pod, dark, false, 1.0)
			for m in 4:
				draw_circle(at + Vector2(((m % 2) - 0.5) * 0.16, -0.3 + (m / 2) * 0.16) * r, 0.05 * r, dark)
		"axe":  # raised out to the side, chopping in
			var a: float = lerpf(-PI / 2.0 - side * 1.3, -PI / 2.0 + side * 0.2, ph)
			var d := Vector2.from_angle(a)
			var end: Vector2 = at + d * 0.75 * r
			draw_line(at, end, wood, maxf(1.0, 0.09 * r))
			var o := d.rotated(PI / 2.0 * side) * 0.3 * r
			draw_colored_polygon(PackedVector2Array([end - d * 0.25 * r, end + d * 0.05 * r, end + d * 0.12 * r + o, end - d * 0.35 * r + o]), steel)
		"spear":
			var tip := at - Vector2(0, 1.15) * r
			draw_line(at + Vector2(0, 0.25) * r, tip, wood, maxf(1.0, 0.08 * r))
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.1, 0.05) * r, tip - Vector2(0, 0.28) * r, tip + Vector2(0.1, 0.05) * r]), steel)
		"fist":
			draw_rect(Rect2(at - Vector2(0.17, 0.22) * r, Vector2(0.34, 0.34) * r), col2)
			draw_rect(Rect2(at - Vector2(0.17, 0.26) * r, Vector2(0.34, 0.08) * r), steel)
		_:  # an empty hand
			draw_circle(at, 0.12 * r, steel)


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
		"street", "found", "store", "home", "bench", "morning":
			_draw_street()
		"map":
			_draw_street()
			_draw_map()
		"watch", "result":
			_draw_watch()
		_:
			_draw_hall()
	match mode:
		"found":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.45))
			box(Rect2(12, 150, s.x - 24, 74), Color(0.06, 0.05, 0.08, 0.92), Color(1.0, 0.8, 0.3), 10, true, 2)
			for k in found_text.size():
				mid(162 + k * 16 if found_text.size() > 1 else 176, found_text[k][0], found_text[k][1], 2 if k == 1 else 1)
			mid(210, "TAP", Color(0.6, 0.6, 0.68))
		"bookie":
			_draw_bookie()
		"board":
			_draw_board()
		"store":
			_draw_store()
		"home":
			_draw_home()
		"bench":
			_draw_bench()
		"result":
			_draw_result()
		"morning":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.1, 0.25, 0.65))
			mid(150, "GOOD MORNING!", Color(1.0, 0.85, 0.4), 3)
			mid(182, "DAY %d.  +%s POCKET MONEY" % [day, money(Roster.POCKET)], Color(0.95, 0.93, 0.9))
			mid(196, "THE BINS HAVE BEEN FILLED AGAIN", Color(0.75, 0.75, 0.85))
			mid(214, money(coins), Color(1.0, 0.85, 0.4), 2)
			mid(240, "TAP", Color(0.8, 0.8, 0.85))
	_draw_strip()


func _draw_strip() -> void:
	var s := _size()
	draw_rect(Rect2(0, 0, s.x, 15), Color(0.06, 0.04, 0.08, 0.95))
	draw_rect(Rect2(0, 15, s.x, 1), Color(1.0, 0.4, 0.7))
	text(Vector2(5, 3), "DAY %d" % day, Color(0.9, 0.9, 0.95))
	var m := money(coins)
	box(Rect2(s.x * 0.5 - w(m) * 0.5 - 6, 1.5, w(m) + 12, 12), Color(0.2, 0.15, 0.05), Color(1.0, 0.8, 0.3), 6, false)
	text(Vector2(s.x * 0.5 - w(m) * 0.5, 3), m, Color(1.0, 0.85, 0.35))
	var g := "GOAL " + money(Town.ITEMS.top.price)
	if has_mine():
		g = "YOURS W%d L%d" % [mine().wins, mine().losses]
	text(Vector2(s.x - 5 - w(g), 3), g, Color(0.75, 0.75, 0.85))


## The town from above, under the camera (or the whole of it, for the map).
func _draw_street() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.05, 0.08))
	draw_set_transform(Vector2(-cam.x, TOP_Y - cam.y), 0.0, Vector2.ONE)
	_draw_town(false)
	# you: on foot, or on your bicycle
	var walking := not route.is_empty()
	if items.has("bike"):
		var dir := Vector2.RIGHT
		if walking:
			dir = (route[0] - me).normalized()
		var frame := Color(0.85, 0.2, 0.2) if items.has("ten") else Color(0.2, 0.55, 0.85)
		draw_line(me - dir * 6, me + dir * 6, frame, 2.0)
		draw_circle(me - dir * 6, 3.0, Color(0.1, 0.1, 0.12))
		draw_circle(me + dir * 6, 3.0, Color(0.1, 0.1, 0.12))
		draw_person(me + Vector2(0, -2), Color(0.3, 0.55, 0.9), false, true)
	else:
		draw_person(me + Vector2(0, 4), Color(0.3, 0.55, 0.9), walking, true)
	if not route.is_empty():  # where you're headed: a little ring
		var end_at: Vector2 = route[-1]
		draw_arc(end_at, 4.0 + sin(Time.get_ticks_msec() / 150.0), 0.0, TAU, 12, Color(1.0, 0.85, 0.35, 0.8), 1.0)
	_draw_fog()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if mode != "street":
		return
	box(menu_rect(), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.25), 5, false)
	text(menu_rect().position + Vector2(4, 2), "< MENU", Color(0.9, 0.9, 0.95))
	if items.has("map"):
		button(map_rect(), "MAP", Color(0.95, 0.85, 0.5))
	if route.is_empty():
		var hint := "TAP WHERE TO GO"
		box(Rect2(s.x * 0.5 - w(hint) * 0.5 - 6, s.y - 20, w(hint) + 12, 14), Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.2), 7, false)
		mid(s.y - 18, hint, Color(0.9, 0.9, 0.95))


## The town in world pixels: pavement, roads with their lines, houses, the
## places with their signs, the park and its trees, bins.
func _draw_town(labels := true) -> void:
	var T := Town.TILE
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color(0.42, 0.42, 0.45))  # pavement
	for y in Town.ROWS:
		for x in Town.COLS:
			var t := Vector2i(x, y)
			if Town.walkable(t) and not Town.PARK.has_point(t):
				draw_rect(Rect2(Vector2(t * T), Vector2(T, T)), Color(0.22, 0.22, 0.25))
	for x in Town.ROAD_X:  # the lines down the middle
		for y in range(Town.ROAD_Y[0] * T, Town.ROAD_Y[-1] * T + T, 10):
			draw_rect(Rect2(x * T + T * 0.5 - 0.5, y, 1, 5), Color(0.9, 0.85, 0.5, 0.6))
	for y in Town.ROAD_Y:
		for x in range(Town.ROAD_X[0] * T, Town.ROAD_X[-1] * T + T, 10):
			draw_rect(Rect2(x, y * T + T * 0.5 - 0.5, 5, 1), Color(0.9, 0.85, 0.5, 0.6))
	# houses on the blocks that aren't places
	for blk in [Rect2i(2, 2, 8, 7), Rect2i(2, 18, 8, 7), Rect2i(11, 18, 7, 7)]:
		var r := Rect2(Vector2(blk.position * T), Vector2(blk.size * T))
		var hues := [0.05, 0.1, 0.55, 0.3]
		for k in 4:
			var hr := Rect2(r.position + Vector2((k % 2) * r.size.x * 0.5 + 4, (k / 2) * r.size.y * 0.5 + 4), r.size * 0.5 - Vector2(8, 8))
			box(hr, Color.from_hsv(hues[(k + blk.position.y) % 4], 0.35, 0.6), Color(0, 0, 0, 0.5), 2)
			draw_line(Vector2(hr.position.x, hr.get_center().y), Vector2(hr.end.x, hr.get_center().y), Color(0, 0, 0, 0.25), 1.0)
	# the park
	var pk := Rect2(Vector2(Town.PARK.position * T), Vector2(Town.PARK.size * T))
	draw_rect(pk, Color(0.3, 0.55, 0.3))
	for k in 18:
		var gp := pk.position + Vector2(fmod(k * 37.0, pk.size.x), fmod(k * 53.0, pk.size.y))
		draw_rect(Rect2(gp, Vector2(1, 2)), Color(0.4, 0.68, 0.38))
	draw_rect(Rect2(pk.position + Vector2(pk.size.x * 0.5 - 6, pk.size.y - 22), Vector2(12, 12)), Color(0.5, 0.7, 0.9))  # a pond
	# the places
	var glow := 0.8 + 0.2 * sin(Time.get_ticks_msec() / 300.0)
	for id in Town.PLACES:
		var pl: Dictionary = Town.PLACES[id]
		var r := Rect2(Vector2(pl.block.position * T) + Vector2(2, 2), Vector2(pl.block.size * T) - Vector2(4, 4))
		box(r, pl.color, pl.color.darkened(0.5), 3)
		box(Rect2(r.position + Vector2(4, 4), r.size - Vector2(8, 8)), pl.color.lightened(0.12), Color(0, 0, 0, 0), 2, false, 0)
		var dc := Town.center(pl.door)
		var side := -1.0 if pl.door.y < pl.block.position.y else 1.0  # the door on the block's top or bottom edge
		var dy: float = r.position.y - 2 if side < 0 else r.end.y - 8
		draw_rect(Rect2(dc.x - 5, dy, 10, 10), Color(0.25, 0.15, 0.1))
		if id == "arena":  # neon
			var nm := "SPIN CITY"
			var at := r.get_center() - Vector2(w(nm, 2) * 0.5, 8)
			text(at, nm, Color(1.0, 0.45, 0.75) * glow + Color(0, 0, 0, 1.0 - glow), 2, true)
			for k in 6:
				draw_circle(r.get_center() + Vector2(cos(k + Time.get_ticks_msec() / 400.0), sin(k + Time.get_ticks_msec() / 400.0)) * 34, 2, Color(1.0, 0.85, 0.35, 0.7))
		else:
			var nm2: String = pl.name
			_sign(Rect2(r.get_center().x - w(nm2) * 0.5 - 5, r.get_center().y - 6, w(nm2) + 10, 12), nm2, Color(1.0, 0.9, 0.7))
		if id == "scrap":
			for k in 4:
				draw_circle(r.position + Vector2(10 + k * 24, r.size.y - 12), 6, Color(0.5, 0.45, 0.4))
	# bins and trees (a glint: not looked in today)
	for sp in Town.SPOTS:
		var c := Town.center(sp.tile)
		if sp.kind == "tree":
			draw_circle(c + Vector2(1, 3), 9, Color(0, 0, 0, 0.25))
			draw_circle(c, 9, Color(0.2, 0.42, 0.22))
			draw_circle(c + Vector2(-2, -2), 6, Color(0.28, 0.55, 0.28))
		else:
			var side2 := Vector2(5, 0) if sp.tile.x in Town.ROAD_X else Vector2(0, 5)
			draw_rect(Rect2(c + side2 - Vector2(3, 4), Vector2(6, 8)), Color(0.3, 0.45, 0.35))
			draw_rect(Rect2(c + side2 - Vector2(4, 5), Vector2(8, 2)), Color(0.2, 0.32, 0.25))
		if int(searched.get(sp.id, 0)) != day:
			var a := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0 + sp.tile.x)
			draw_circle(c + Vector2(4, -7), 1.5, Color(1, 1, 0.7, a))


func _draw_fog() -> void:
	if items.has("map"):
		return
	var T := Town.TILE
	for y in Town.ROWS:
		for x in Town.COLS:
			if revealed[y * Town.COLS + x] == 0:
				draw_rect(Rect2(x * T, y * T, T, T), Color(0.05, 0.05, 0.08))


## The street map: the whole town, the places named, you; tap to go.
func _draw_map() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.9, 0.85, 0.72))
	var k := map_scale()
	var o := map_origin()
	draw_set_transform(o, 0.0, Vector2(k, k))
	_draw_town()
	draw_circle(me, 7, Color(0.3, 0.55, 0.9))
	draw_arc(me, 7, 0.0, TAU, 12, Color(1, 1, 1), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	mid(s.y - 16, "TAP A PLACE TO GO THERE", Color(0.15, 0.1, 0.1), 1, false)


func _draw_store() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
	box(Rect2(4, 20, s.x - 8, s.y - 24), Color(0.92, 0.95, 0.98), Color(0.2, 0.3, 0.45), 10)
	mid(28, "TOY STORE", Color(0.15, 0.25, 0.45), 2)
	var ids := Town.ITEMS.keys()
	var rows := store_rows()
	for i in rows.size():
		var it: Dictionary = Town.ITEMS[ids[i]]
		var r: Rect2 = rows[i]
		box(r, Color(0.84, 0.88, 0.94), Color(0.5, 0.58, 0.7), 6, false)
		text(r.position + Vector2(8, 6), it.name, Color(0.12, 0.12, 0.2))
		text(r.position + Vector2(8, 18), it.about, Color(0.4, 0.42, 0.5))
		if items.has(ids[i]) or (ids[i] == "top" and has_mine() and goal_seen):
			text(Vector2(_buy_rect(r).position.x + 10, _buy_rect(r).position.y + 5), "OWNED", Color(0.3, 0.6, 0.35))
		else:
			button(_buy_rect(r), money(it.price), Color(1.0, 0.78, 0.3), can_buy(ids[i]))
	button(store_back(), "LEAVE", Color(0.75, 0.72, 0.68))


func _draw_home() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
	box(Rect2(10, 40, s.x - 20, 300), Color(0.95, 0.92, 0.84), Color(0.4, 0.25, 0.15), 10)
	mid(48, "HOME", Color(0.3, 0.18, 0.1), 2)
	var ink := Color(0.15, 0.1, 0.1)
	var pencil := Color(0.45, 0.4, 0.36)
	if has_mine():
		var e := mine()
		draw_top(Vector2(s.x * 0.5, 104), e, 1.6, Time.get_ticks_msec() / 300.0 * e.dir)
		mid(138, e.name, ink)
		mid(150, "YOUR TOP:  W%d  L%d" % [e.wins, e.losses], pencil)
	else:
		mid(96, "NO TOP OF YOUR OWN YET", ink)
		mid(110, "BUILD ONE FROM PARTS, OR BUY ONE", pencil)
		mid(122, "AT THE TOY STORE (%s)" % money(Town.ITEMS.top.price), pencil)
	var counts := "PARTS:  %d BODIES, %d TIPS, %d RINGS" % [parts_of("body").size(), parts_of("tip").size(), parts_of("ring").size()]
	mid(176, counts, ink)
	mid(190, "FOUND IN BINS, THE PARK, THE SCRAPYARD", pencil)
	var h := home_buttons()
	button(h.bench, "WORKBENCH", Color(0.95, 0.75, 0.3))
	button(h.sleep, "SLEEP (A NEW DAY)", Color(0.55, 0.6, 0.9))
	button(h.back, "OUT TO THE STREET", Color(0.75, 0.72, 0.68))


func _draw_bench() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6))
	box(Rect2(4, 20, s.x - 8, s.y - 24), Color(0.62, 0.45, 0.3), Color(0.3, 0.2, 0.12), 10)
	mid(28, "WORKBENCH", Color(0.98, 0.94, 0.85), 2)
	var r := bench_rects()
	for kind in ["body", "tip", "ring"]:
		var rr: Rect2 = r[kind]
		box(rr, Color(0.95, 0.92, 0.84), Color(0.3, 0.2, 0.12), 6, false)
		text(rr.position + Vector2(8, 5), kind.to_upper(), Color(0.45, 0.4, 0.36))
		var i: int = bench[kind]
		var label: String = "NONE" if i < 0 else Town.PARTS[parts[i].id].name
		if i < 0 and kind != "ring":
			label = "NONE - GO FIND ONE"
		text(rr.position + Vector2(8, 17), label, Color(0.15, 0.1, 0.1))
		if parts_of(kind).size() > (0 if kind == "ring" else 1):
			text(Vector2(rr.end.x - 8 - w("TAP: NEXT"), rr.position.y + 12), "TAP: NEXT", Color(0.45, 0.4, 0.36))
	if can_build():  # what it'd make
		var ring: Dictionary = parts[bench.ring] if bench.ring >= 0 else {}
		var preview := Town.build(parts[bench.body], parts[bench.tip], ring, "", RandomNumberGenerator.new())
		preview.color2 = "ffffff"
		preview.eyes = "plain"
		draw_top(Vector2(s.x * 0.5, 232), preview, 2.0, Time.get_ticks_msec() / 250.0)
	else:
		mid(226, "A TOP NEEDS A BODY AND A TIP", Color(0.98, 0.94, 0.85))
	button(r.build, "BUILD IT" + (" (REPLACES YOURS)" if has_mine() else ""), Color(1.0, 0.78, 0.3), can_build())
	button(r.back, "BACK", Color(0.75, 0.72, 0.68))


## The arena inside: the back wall's neon sign, the bookie's booth, the form
## board, the pit with its crowd, the way out, the regulars. Tap to go.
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
	var bk: Rect2 = HALL.bookie.rect
	draw_person(bk.position + Vector2(34, 26), Color(0.3, 0.5, 0.3), false)
	draw_rect(Rect2(bk.position.x + 22, bk.position.y + 2, 24, 2), Color(0.2, 0.6, 0.3))  # a visor
	box(Rect2(bk.position.x, bk.position.y + 22, bk.size.x, 28), Color(0.55, 0.35, 0.2), Color(0.3, 0.18, 0.1), 4)
	_sign(Rect2(bk.position.x + 6, bk.position.y + 28, bk.size.x - 12, 13), "BOOKIE", Color(1.0, 0.85, 0.35))
	# the form board
	var bd: Rect2 = HALL.board.rect
	box(bd, Color(0.16, 0.3, 0.22), Color(0.45, 0.3, 0.15), 3, true, 2)
	text(bd.position + Vector2(6, 4), "FORM", Color(0.92, 0.92, 0.85))
	for k in 4:
		draw_line(bd.position + Vector2(6, 18 + k * 7), bd.position + Vector2(20 + (k * 13) % 40, 18 + k * 7), Color(0.85, 0.85, 0.8, 0.7), 1.0)
		draw_line(bd.position + Vector2(48, 18 + k * 7), bd.position + Vector2(60, 18 + k * 7), Color(0.85, 0.85, 0.8, 0.5), 1.0)
	# the pit, its crowd, the next fight's first two going round
	var pc: Vector2 = HALL.pit.rect.get_center()
	for c in crowd.slice(0, 26):
		var a: float = c[0]
		var bob := sin(Time.get_ticks_msec() / 200.0 + c[3]) * 0.8
		draw_circle(pc + Vector2(cos(a), sin(a) * 0.8) * 46.0 + Vector2(0, bob), 3.5, c[2])
	draw_circle(pc, 40, Color(0.22, 0.2, 0.24))
	draw_circle(pc, 38, Color(0.06, 0.05, 0.08))
	draw_circle(pc, 34, Color(0.45, 0.35, 0.24))
	draw_circle(pc, 33, Color(0.78, 0.7, 0.55))
	for k in 24:
		draw_circle(pc + Vector2(cos(TAU * k / 24.0), sin(TAU * k / 24.0)) * 39, 0.9, Color(0.72, 0.74, 0.78))
	draw_arc(pc, 22, 0.0, TAU, 24, Color(0.68, 0.6, 0.46), 1.0)
	var tt := Time.get_ticks_msec() / 1000.0
	if card.size() > event:
		var ids: Array = fight_now().tops
		draw_top(pc + Vector2(cos(tt * 1.3), sin(tt * 1.3)) * 14, roster[ids[0]], 0.6, tt * 8.0)
		draw_top(pc + Vector2(cos(tt * 1.3 + PI), sin(tt * 1.3 + PI)) * 14, roster[ids[1]], 0.6, -tt * 8.0)
	_sign(Rect2(pc.x - 26, HALL.pit.rect.end.y - 6, 52, 12), "THE PIT", Color(1.0, 0.45, 0.75))
	# the way out
	var dr: Rect2 = HALL.exit.rect
	draw_rect(Rect2(dr.position + Vector2(-3, -3), dr.size + Vector2(6, 3)), Color(0.12, 0.08, 0.06))
	draw_rect(dr, Color(0.45, 0.28, 0.15))
	draw_rect(Rect2(dr.position + Vector2(4, 4), Vector2(dr.size.x - 8, 12)), Color(0.4, 0.24, 0.12))
	draw_circle(dr.position + Vector2(dr.size.x - 8, 24), 1.5, Color(1.0, 0.85, 0.35))
	_sign(Rect2(dr.position.x + 4, dr.position.y - 14, dr.size.x - 8, 11), "EXIT", Color(0.8, 0.9, 1.0))
	# the regulars
	for n in npcs:
		draw_person(n.p, n.color, n.to != Vector2.ZERO and n.p.distance_to(n.to) > 1.0)
		if n.say_t > 0.0:
			var tw := w(n.line) + 8
			var bx := clampf(n.p.x - tw * 0.5, 2, s.x - tw - 2)
			box(Rect2(bx, n.p.y - 38, tw, 13), Color(0.98, 0.97, 0.93), Color(0.2, 0.2, 0.2), 6, false)
			text(Vector2(bx + 4, n.p.y - 36), n.line, Color(0.15, 0.12, 0.12))
	if mode == "hall":
		var hint := "TAP WHERE TO GO" if event < card.size() else "THAT'S ALL TODAY - GO HOME AND SLEEP"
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
		text(Vector2(x, r.position.y + 4), e.name, Color(0.6, 0.4, 0.0) if e.get("mine", false) else ink)
		if e.get("mine", false):
			text(Vector2(x + w(e.name) + 4, r.position.y + 4), "YOURS", Color(0.85, 0.55, 0.1))
		for f in e.form.size():  # the last five: green won, red lost
			draw_circle(Vector2(x + 3 + f * 8, r.position.y + r.size.y - 8), 3, Color(0.3, 0.7, 0.35) if e.form[f] == "W" else Color(0.8, 0.3, 0.25))
		text(Vector2(x + 46, r.position.y + r.size.y - 12), "W%d L%d" % [e.wins, e.losses], pencil)
		var od := "x%.1f" % odds[i]
		var bw := w(od) + 10
		box(Rect2(r.end.x - bw - 6, r.get_center().y - 7, bw, 14), Color(0.15, 0.1, 0.12), Color(1.0, 0.8, 0.3), 7, false)
		text(Vector2(r.end.x - bw - 1, r.get_center().y - 5), od, Color(1.0, 0.85, 0.35))
	if has_mine() and not ev.tops.has(Roster.ROSTER):  # your top in this fight
		button(enter_rect(), "ENTER YOUR TOP  %s" % money(Town.ENTRY), Color(0.55, 0.8, 0.5), can_enter())
	elif ev.tops.has(Roster.ROSTER):
		mid(enter_rect().position.y + 4, "YOUR TOP'S IN!  WINS %s IF IT WINS" % money(Town.PURSE[ev.kind]), Color(0.3, 0.5, 0.25))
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
		text(Vector2(46, y + 4), e.name + ("  (YOURS)" if e.get("mine", false) else ""), Color(1.0, 0.8, 0.35) if e.get("mine", false) else Color(0.95, 0.95, 0.88))
		text(Vector2(46, y + 16), "W%d  L%d" % [e.wins, e.losses], Color(0.75, 0.8, 0.72))
		for f in e.form.size():
			draw_circle(Vector2(140 + f * 9, y + 14), 3.2, Color(0.45, 0.85, 0.45) if e.form[f] == "W" else Color(0.9, 0.4, 0.35))
	var b := board_buttons()
	button(b.next, "PAGE %d/%d" % [page + 1, pages()], Color(0.75, 0.72, 0.68))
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
	# the cage's floor ring, the moat (dark, a long way down), the pit's lip, the pit
	draw_circle(c, Sim.R + Sim.MOAT + 4, Color(0.22, 0.2, 0.24))
	draw_circle(c, Sim.R + Sim.MOAT, Color(0.06, 0.05, 0.08))
	draw_arc(c, Sim.R + Sim.MOAT - 1.5, 0.0, TAU, 60, Color(0.14, 0.12, 0.16), 2.0)
	draw_circle(c, Sim.R + 2, Color(0.45, 0.35, 0.24))
	draw_circle(c, Sim.R, Color(0.82, 0.74, 0.58))
	for rr in [0.33, 0.66]:
		draw_arc(c, Sim.R * rr, 0.0, TAU, 40, Color(0.72, 0.64, 0.5), 1.0)
	if sim != null:
		for o in sim.tops:  # in the moat: lying there, in the dark
			if o.state == "out":
				var k: float = maxf(0.55, 1.0 - o.fly * 1.5) * minf(1.0, 9.0 / o.e.r)
				draw_top(c + o.p, o.e, k, o.angle, o.look, 0.0, "down" if o.fly > 0.2 else "in", 1.0, minf(0.55, o.fly * 2.0))
		for pc in sim.pieces:
			if pc.moat:
				_draw_piece(c, pc, 0.5)
	# the cage: posts, mesh between
	var cage := Sim.R + Sim.MOAT + 2
	draw_arc(c, cage, 0.0, TAU, 72, Color(0.6, 0.62, 0.66, 0.55), 1.0)
	draw_arc(c, cage + 1.5, 0.0, TAU, 72, Color(0.6, 0.62, 0.66, 0.35), 1.0)
	for k2 in 36:
		var ang := TAU * k2 / 36.0
		draw_circle(c + Vector2(cos(ang), sin(ang)) * cage, 1.6 if k2 % 3 == 0 else 0.9, Color(0.72, 0.74, 0.78))
	if sim == null:
		return
	for pc in sim.pieces:  # the bits of the shattered, in the pit
		if not pc.moat:
			_draw_piece(c, pc, 0.0)
	for o in sim.tops:  # the toppled, greyed (out of it), the spinning over them
		if o.state == "down":
			draw_top(c + o.p, o.e, 1.0, o.angle, o.look, 0.0, "down", 1.0, 0.5)
	for o in sim.tops:
		if o.state == "in":
			var wob: float = o.lean * 4.0
			var off := Vector2(sin(sim.t * 9.0 + o.angle), cos(sim.t * 7.0)) * wob
			draw_top(c + o.p + off, o.e, 1.0, o.angle, o.look, o.lean, "in", 1.0, 0.0, o)
	for o in sim.tops:  # lasers warming up: a thin line where they'll fire
		if o.state == "in":
			for slot in o.warn:
				var a: Vector2 = c + sim.mount(o, slot, 0.5)
				draw_line(a, a + Vector2.from_angle(o.face) * Sim.R * 2.0, Color(1.0, 0.4, 0.4, 0.5), 1.0)
	for bm in sim.beams:
		draw_line(c + bm[0], c + bm[1], Color(0.6, 0.95, 1.0, clampf(bm[2] * 5.0, 0.0, 1.0)), 3.0)
		draw_line(c + bm[0], c + bm[1], Color(1, 1, 1, clampf(bm[2] * 5.0, 0.0, 1.0)), 1.0)
	for sh in sim.shots:
		if sh.blast > 0.0:  # a rocket: a trail behind it
			draw_line(c + sh.p, c + sh.p - sh.v.normalized() * 5.0, Color(1.0, 0.7, 0.3, 0.7), 1.5)
			draw_circle(c + sh.p, 1.6, Color(0.85, 0.3, 0.25))
		else:
			draw_circle(c + sh.p, 1.1, Color(1.0, 0.92, 0.5))
	for m in sim.lobs:  # missiles: up in the air (their shadow on the ground)
		var size: float = 2.6 if m.big else 1.8
		draw_circle(c + m.p, size, Color(0, 0, 0, 0.3))
		var up: Vector2 = c + m.p - Vector2(0, m.z)
		var d: Vector2 = (m.to - m.a).normalized()
		draw_line(up - d * size * 2.0, up + d * size * 1.5, Color(0.85, 0.3, 0.25), size)
		draw_circle(up - d * size * 2.2, size * 0.6, Color(1.0, 0.7, 0.3, 0.8))
	for bl in sim.blasts:
		var k3: float = 1.0 - bl[2] / 0.4
		draw_circle(c + bl[0], bl[1] * (0.4 + 0.6 * k3), Color(1.0, 0.6, 0.25, 0.5 * (1.0 - k3)))
		draw_arc(c + bl[0], bl[1] * (0.4 + 0.6 * k3), 0.0, TAU, 20, Color(1.0, 0.9, 0.6, 1.0 - k3), 1.0)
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
	for o in sim.tops:  # names (the ones still in it)
		if o.state == "in":
			var nm: String = o.e.name
			var is_mine: bool = (not bet.is_empty() and sim.tops.find(o) == bet.slot) or o.e.get("mine", false)
			var at: Vector2 = c + o.p - Vector2(w(nm) * 0.5, o.r + 15)
			box(Rect2(at - Vector2(3, 1), Vector2(w(nm) + 6, 11)), Color(0, 0, 0, 0.5), Color(1.0, 0.8, 0.3) if is_mine else Color(0, 0, 0, 0), 5, false, 1 if is_mine else 0)
			text(at, nm, Color(1.0, 0.85, 0.35) if is_mine else Color(0.95, 0.95, 0.95))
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
		line = "%s ON %s AT x%.1f" % [money(bet.stake), sim.tops[bet.slot].e.name, bet.odds]
	text(Vector2(8, 360), line, Color(0.9, 0.9, 0.95))
	if mode == "watch":
		button(fast_rect(), "x3" if fast else ">>", Color(1.0, 0.78, 0.3) if fast else Color(0.75, 0.72, 0.68))


## A piece of a shattered top: a shard of its body, its cap (eyes crossed),
## its tip, a spike.
func _draw_piece(c: Vector2, pc: Dictionary, dim: float) -> void:
	var col: Color = pc.col.lerp(Color(0.2, 0.2, 0.24), dim)
	var at: Vector2 = c + pc.p
	draw_set_transform(at, pc.a, Vector2.ONE)
	match pc.kind:
		"shard":  # a quarter of the body
			var pts := PackedVector2Array([Vector2.ZERO])
			for k in 5:
				var a := -0.8 + 1.6 * k / 4.0
				pts.append(Vector2(cos(a), sin(a)) * pc.size * 0.75)
			draw_colored_polygon(pts, col)
			draw_polyline(pts, col.darkened(0.45), 1.0)
		"cap":
			draw_circle(Vector2.ZERO, pc.size, Color(0.97, 0.95, 0.9).lerp(Color(0.3, 0.3, 0.33), dim))
			var er: float = maxf(1.4, pc.size * 0.35)
			for side in [-1, 1]:
				var e := Vector2(side * pc.size * 0.45, 0)
				draw_line(e + Vector2(-er, -er) * 0.7, e + Vector2(er, er) * 0.7, Color(0.1, 0.08, 0.08), 1.0)
				draw_line(e + Vector2(-er, er) * 0.7, e + Vector2(er, -er) * 0.7, Color(0.1, 0.08, 0.08), 1.0)
		"tip":
			draw_colored_polygon(PackedVector2Array([Vector2(-pc.size, -pc.size * 0.6), Vector2(pc.size * 1.4, 0), Vector2(-pc.size, pc.size * 0.6)]), col)
		"spike":
			draw_colored_polygon(PackedVector2Array([Vector2(0, -1.6), Vector2(pc.size, 0), Vector2(0, 1.6)]), col)
		"part":  # one of its robot's parts
			draw_rect(Rect2(-pc.size * 0.5, -1.5, pc.size, 3.0), col)
			draw_rect(Rect2(-pc.size * 0.5, -1.5, pc.size, 3.0), Color(0.1, 0.1, 0.12), false, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
	if prize > 0:
		mid(146, "YOUR TOP WON!  +%s PRIZE" % money(prize), Color(0.5, 0.95, 0.5))
	elif coins >= Town.ITEMS.top.price and not has_mine():
		mid(146, "ENOUGH FOR A TOP AT THE TOY STORE!", Color(1.0, 0.45, 0.75))
	if end_wait <= 0.0:
		mid(158, "TAP", Color(0.75, 0.75, 0.8))


func save_path() -> String:
	return TEST_SAVE if test_mode else SAVE


# ── Saving ───────────────────────────────────────────────────────────────────

func _save() -> void:
	if DisplayServer.get_name() == "headless" or "--shot" in OS.get_cmdline_args():  # (screenshot runs: never touch the save)
		return
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"roster": roster, "coins": coins, "day": day, "card": card, "event": event, "goal_seen": goal_seen,
			"items": items, "parts": parts, "searched": searched, "revealed": Marshalls.raw_to_base64(revealed), "me": [me.x, me.y]}))


func _load() -> bool:
	if DisplayServer.get_name() == "headless" or "--shot" in OS.get_cmdline_args() or not FileAccess.file_exists(save_path()):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if typeof(d) != TYPE_DICTIONARY or not d.has("roster"):
		return false
	if d.roster.is_empty() or not d.roster[0].has("robot"):  # (from before the robots: a new game)
		return false
	roster = d.roster
	for e in roster:
		for key in ["spikes", "dir", "wins", "losses"]:
			e[key] = int(e[key])
		for slot in e.get("robot", {}):
			e.robot[slot][1] = int(e.robot[slot][1])
	coins = int(d.coins)
	day = int(d.day)
	card = d.card
	for ev in card:
		ev.tops = ev.tops.map(func(x): return int(x))
	event = int(d.event)
	goal_seen = bool(d.get("goal_seen", false))
	items = d.get("items", {})
	parts = d.get("parts", [])
	searched = d.get("searched", {})
	revealed = Marshalls.base64_to_raw(str(d.get("revealed", "")))
	if revealed.size() != Town.COLS * Town.ROWS:
		revealed = PackedByteArray()
		revealed.resize(Town.COLS * Town.ROWS)
	var at: Array = d.get("me", [])
	me = Vector2(float(at[0]), float(at[1])) if at.size() == 2 else Town.center(Town.PLACES.home.door)
	mode = "street"
	return true
