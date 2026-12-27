extends RefCounted
## SPIN CITY's town, seen from above: a grid of streets with blocks between.
## The places you go in (SPIN CITY - the arena, the TOY STORE, HOME, the
## SCRAPYARD), the park (walk in it; search under its trees), bins along the
## streets (search them). What turns up: parts to build a top of your own.

const TILE := 16
const COLS := 20
const ROWS := 34
const ROAD_X := [1, 10, 18]
const ROAD_Y := [1, 9, 17, 25, 32]
const PARK := Rect2i(11, 10, 7, 7)  # (tiles) grass you can walk on

## The places with a door (the road tile you go in from) and the block they fill.
const PLACES := {
	"arena": {"name": "SPIN CITY", "block": Rect2i(11, 2, 7, 7), "door": Vector2i(14, 9), "color": Color(0.55, 0.2, 0.45)},
	"store": {"name": "TOY STORE", "block": Rect2i(2, 10, 8, 7), "door": Vector2i(5, 9), "color": Color(0.25, 0.45, 0.65)},
	"home": {"name": "HOME", "block": Rect2i(2, 26, 8, 6), "door": Vector2i(5, 25), "color": Color(0.6, 0.4, 0.3)},
	"scrap": {"name": "SCRAPYARD", "block": Rect2i(11, 26, 7, 6), "door": Vector2i(14, 25), "color": Color(0.42, 0.4, 0.36)},
}
## Where you can look for parts: bins (on the street), trees (in the park).
const SPOTS := [
	{"id": "bin1", "kind": "trash", "tile": Vector2i(1, 5)},
	{"id": "bin2", "kind": "trash", "tile": Vector2i(10, 13)},
	{"id": "bin3", "kind": "trash", "tile": Vector2i(18, 21)},
	{"id": "bin4", "kind": "trash", "tile": Vector2i(1, 21)},
	{"id": "bin5", "kind": "trash", "tile": Vector2i(10, 30)},
	{"id": "bin6", "kind": "trash", "tile": Vector2i(6, 1)},
	{"id": "tree1", "kind": "tree", "tile": Vector2i(12, 11)},
	{"id": "tree2", "kind": "tree", "tile": Vector2i(16, 12)},
	{"id": "tree3", "kind": "tree", "tile": Vector2i(13, 15)},
]
const FIND_CHANCE := {"trash": 0.55, "tree": 0.6, "scrap": 0.75}
const NOTHING := {
	"trash": ["JUST BANANA PEELS.", "A VERY ANGRY CAT.", "NOTHING BUT OLD SOCKS.", "SOMEBODY'S HOMEWORK. GROSS."],
	"tree": ["JUST LEAVES.", "A SQUIRREL GLARES AT YOU.", "NOTHING BUT TWIGS."],
	"scrap": ["RUST. LOTS OF RUST.", "THE DOG CHASES YOU OFF."],
}

## Parts: a BODY (its size, weight, colour), a TIP (how long it spins, its
## grip), a RING (its spikes). Where each turns up.
const PARTS := {
	"bottle_cap": {"kind": "body", "name": "BOTTLE CAP", "r": 8.5, "weight": 0.8, "color": "c8463c", "where": "trash"},
	"tin_lid": {"kind": "body", "name": "TIN LID", "r": 12.0, "weight": 1.0, "color": "a8b0b8", "where": "trash"},
	"cotton_reel": {"kind": "body", "name": "COTTON REEL", "r": 10.0, "weight": 0.9, "color": "c89a5a", "where": "trash"},
	"jar_lid": {"kind": "body", "name": "JAR LID", "r": 13.0, "weight": 1.1, "color": "d8c050", "where": "trash"},
	"acorn": {"kind": "body", "name": "ACORN", "r": 9.0, "weight": 0.75, "color": "8a5a2a", "where": "tree"},
	"conker": {"kind": "body", "name": "CONKER", "r": 10.5, "weight": 1.0, "color": "7a3a18", "where": "tree"},
	"cog": {"kind": "body", "name": "COG", "r": 12.0, "weight": 1.3, "color": "707880", "where": "scrap"},
	"hubcap": {"kind": "body", "name": "HUBCAP", "r": 14.0, "weight": 1.35, "color": "c0c8d0", "where": "scrap"},
	"pencil": {"kind": "tip", "name": "PENCIL STUB", "stamina": 0.8, "grip": 1.2, "where": "trash"},
	"nail": {"kind": "tip", "name": "NAIL", "stamina": 1.05, "grip": 0.9, "where": "trash"},
	"marble": {"kind": "tip", "name": "MARBLE", "stamina": 1.25, "grip": 0.6, "where": "trash"},
	"thorn": {"kind": "tip", "name": "BIG THORN", "stamina": 0.95, "grip": 1.1, "where": "tree"},
	"bearing": {"kind": "tip", "name": "BALL BEARING", "stamina": 1.35, "grip": 0.8, "where": "scrap"},
	"paper_clips": {"kind": "ring", "name": "PAPER CLIPS", "spikes": 3, "len": 2.5, "atk": 0.95, "where": "trash"},
	"forks": {"kind": "ring", "name": "BENT FORKS", "spikes": 4, "len": 4.0, "atk": 1.1, "where": "trash"},
	"thorns": {"kind": "ring", "name": "THORNS", "spikes": 6, "len": 3.0, "atk": 1.05, "where": "tree"},
	"saw_blade": {"kind": "ring", "name": "SAW BLADE", "spikes": 7, "len": 5.0, "atk": 1.3, "where": "scrap"},
}

## The toy store: what it sells.
const ITEMS := {
	"bike": {"name": "BICYCLE", "price": 40, "about": "GET ABOUT TOWN FASTER"},
	"ten": {"name": "TEN-SPEED", "price": 150, "about": "MUCH FASTER (NEEDS THE BICYCLE)"},
	"map": {"name": "STREET MAP", "price": 25, "about": "SEE THE WHOLE TOWN. TAP A PLACE TO GO"},
	"top": {"name": "A SHOP TOP", "price": 1000, "about": "A PROPER TOP OF YOUR OWN"},
}
const SPEED := {"foot": 34.0, "bike": 75.0, "ten": 125.0}
const ENTRY := 10  # to enter your top in a fight
const PURSE := {"duel": 40, "ffa": 80}  # if it wins


static func walkable(t: Vector2i) -> bool:
	if t.x < 0 or t.y < 0 or t.x >= COLS or t.y >= ROWS:
		return false
	if t.x in ROAD_X and t.y >= ROAD_Y[0] and t.y <= ROAD_Y[-1]:
		return true
	if t.y in ROAD_Y and t.x >= ROAD_X[0] and t.x <= ROAD_X[-1]:
		return true
	if PARK.has_point(t):
		return not tree_at(t)
	return false


static func tree_at(t: Vector2i) -> bool:
	for s in SPOTS:
		if s.kind == "tree" and s.tile == t:
			return true
	return false


static func center(t: Vector2i) -> Vector2:
	return Vector2(t) * TILE + Vector2(TILE, TILE) * 0.5


static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


## The nearest tile you can walk to (from a tapped one).
static func nearest_walkable(t: Vector2i) -> Vector2i:
	if walkable(t):
		return t
	for r in range(1, 12):
		var best := Vector2i(-1, -1)
		var bd := INF
		for y in range(t.y - r, t.y + r + 1):
			for x in range(t.x - r, t.x + r + 1):
				var c := Vector2i(x, y)
				if walkable(c) and Vector2(c - t).length() < bd:
					bd = Vector2(c - t).length()
					best = c
		if best.x >= 0:
			return best
	return t


## The way from one tile to another along the streets (tile centres; [] if none).
static func path(from: Vector2i, to: Vector2i) -> Array:
	if not walkable(to):
		return []
	var came := {from: from}
	var queue := [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if walkable(n) and not came.has(n):
				came[n] = c
				queue.append(n)
	if not came.has(to):
		return []
	var out := []
	var c2 := to
	while c2 != from:
		out.push_front(center(c2))
		c2 = came[c2]
	return out


## Where a spot is searched from: a bin, its own tile; a tree, a tile beside it.
static func spot_stand(s: Dictionary) -> Vector2i:
	if walkable(s.tile):
		return s.tile
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		if walkable(s.tile + d):
			return s.tile + d
	return s.tile


## Searching: a part (its id and a quality, 0.9-1.1) or nothing.
static func search(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	if rng.randf() > FIND_CHANCE[kind]:
		return {}
	var pool := []
	for id in PARTS:
		if PARTS[id].where == kind:
			pool.append(id)
	return {"id": pool[rng.randi() % pool.size()], "q": snappedf(rng.randf_range(0.9, 1.1), 0.01)}


## A top from parts (a body and a tip; a ring if you have one).
static func build(body: Dictionary, tip: Dictionary, ring: Dictionary, nm: String, rng: RandomNumberGenerator) -> Dictionary:
	var Roster = load("res://scripts/spin_roster.gd")
	var e: Dictionary = Roster.make_top(nm, rng)
	var b: Dictionary = PARTS[body.id]
	var t: Dictionary = PARTS[tip.id]
	e.r = Roster.SIZE  # (every top's the same size now: the body's weight still counts)
	e.weight = b.weight * body.q
	e.color = b.color
	e.pattern = ["plain", "stripes", "spots"][rng.randi() % 3]
	e.stamina = t.stamina * tip.q
	e.grip = t.grip * tip.q
	if ring.is_empty():
		e.spikes = 0
		e.spike_len = 0.0
		e.atk = 0.8
	else:
		var rr: Dictionary = PARTS[ring.id]
		e.spikes = rr.spikes
		e.spike_len = rr.len
		e.atk = rr.atk * ring.q
	e.mine = true
	e.wins = 0
	e.losses = 0
	e.form = []
	return e


## The toy store's top: a good one.
static func shop_top(nm: String, rng: RandomNumberGenerator) -> Dictionary:
	var Roster = load("res://scripts/spin_roster.gd")
	var e: Dictionary = Roster.make_top(nm, rng)
	e.weight = 1.3
	e.stamina = 1.3
	e.atk = 1.25
	e.grip = 1.0
	e.spikes = 5
	e.spike_len = 4.0
	e.trait = ["steady", "brute"][rng.randi() % 2]
	e.eyes = Roster.TRAITS[e.trait].eyes
	e.mine = true
	e.wins = 0
	e.losses = 0
	e.form = []
	return e
