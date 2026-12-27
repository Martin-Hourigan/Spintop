extends RefCounted
## THE PIT's tops: a roster of made-up tops, each with a name, paint, a build
## (random within a cap - some big and thin, some small and spiky...), maybe a
## weapon, how hard it tends to be launched, and its record. The odds come
## from the records (an Elo rating each), not from what they're really like -
## that you have to judge by looking.

const Data = preload("res://scripts/data.gd")

const FIRST := ["IRON", "BLUE", "OLD", "LUCKY", "RED", "GREY", "WILD", "QUIET", "BRASS", "SALTY", "TINY",
	"GRAND", "DUSTY", "NEON", "SOUR", "PALE", "MAD", "SILK", "STORMY", "ROTTEN", "SWEET", "BIG", "SLY", "LAZY"]
const SECOND := ["WREN", "SPROCKET", "PEBBLE", "MOTH", "DUCHESS", "HAMMER", "BISCUIT", "COMET", "GOOSE",
	"BARON", "TURNIP", "WHISTLE", "BADGER", "MARBLE", "PICKLE", "SAUCER", "ANVIL", "OTTER", "NUTMEG",
	"KETTLE", "VIPER", "BUTTON", "HORNET", "TOFFEE"]


## A roster of n tops for a league, then some made-up past to give them records.
static func make(n: int, rng: RandomNumberGenerator, league := "powered") -> Array:
	var names := []
	while names.size() < n:
		var nm: String = FIRST[rng.randi() % FIRST.size()] + " " + SECOND[rng.randi() % SECOND.size()]
		if not nm in names:
			names.append(nm)
	var out := []
	for nm in names:
		out.append(make_top(nm, rng, league))
	simulate(out, Data.PIT.history, rng, not Data.armed(league))
	return out


## One top: a build within a cap (each of size, blades, blade length and
## thickness some share of it - so it's all trade-offs), a blade shape, paint,
## maybe a weapon, a launch it tends to get, a hidden spark (luck, nerve).
static func make_top(nm: String, rng: RandomNumberGenerator, league := "powered") -> Dictionary:
	var u := []
	for k in 4:
		u.append(rng.randf_range(0.05, 1.0))
	var budget := rng.randf_range(Data.PIT.budget[0], Data.PIT.budget[1])
	var powered := Data.armed(league)
	if powered:  # (all the same size: the budget's shared by the blades alone)
		u[0] = 0.0
		budget *= 0.75
	var total: float = u[0] + u[1] + u[2] + u[3]
	for k in 4:
		u[k] = clampf(u[k] / total * budget, 0.0, 1.0)
	var shape := {
		"size": Data.POWERED_SIZE if powered else lerpf(0.8, 1.3, u[0]),
		"blades": float(roundi(lerpf(2.0, 8.0, u[1]))),
		"length": u[2],
		"thick": u[3],
		"style": rng.randf_range(0.0, 2.0),
		"rim": 0.5,
	}
	var robot := make_robot(rng) if league == "powered" else {}
	var frame := ""
	if Data.ROBO_LEAGUES.has(league):  # ROBOT PIT: a frame, its slots filled within what it can carry
		var frames: Array = Data.FRAMES.keys()
		frame = frames[rng.randi() % frames.size()]
		robot = make_frame_robot(frame, league, rng)
	var owner := make_owner(rng)
	var tips: Array = Data.TIPS.keys()
	var aims: Array = Data.AIMS.keys()
	return {
		"name": nm, "shape": shape, "gear": {}, "robot": robot, "frame": frame, "league": league, "owner": owner,
		"material": Data.league(league).material,
		"tip": tips[rng.randi() % tips.size()],
		"seed": rng.randi() % 100000, "wear": rng.randf_range(0.0, 0.85),
		"rust": rng.randf_range(0.0, 0.9) if league == "metal" and rng.randf() < 0.7 else 0.0,
		"finish": Data.FINISHES[rng.randi() % Data.FINISHES.size()],
		"aim": aims[rng.randi() % aims.size()],
		"paint": {"color": rng.randi() % Data.PAINTS.size(), "color2": rng.randi() % Data.PAINTS.size(),
			"pattern": Data.PATTERNS[rng.randi() % Data.PATTERNS.size()], "icon": Data.ICON_ORDER[rng.randi() % Data.ICON_ORDER.size()]},
		"launch": launch_of(owner),
		"spark": rng.randfn(0.0, 0.25),
		"elo": 1000.0, "wins": 0, "losses": 0,
	}


## ROBOT PIT: a frame's every slot filled (at the league's levels) - then,
## while it's more than the frame can carry, a part a level down, or (all at
## the lowest) the dearest swapped for the cheapest that fits.
static func make_frame_robot(frame: String, league: String, rng: RandomNumberGenerator) -> Dictionary:
	var lg: Dictionary = Data.ROBO_LEAGUES[league]
	var cap: int = Data.FRAMES[frame].cap + int(lg.cap)
	var out := {}
	for slot in Data.FRAMES[frame].slots:
		var can: Array = Data.ROBO_FOR[Data.slot_kind(slot)]
		out[slot] = [can[rng.randi() % can.size()], rng.randi_range(lg.levels[0], lg.levels[1])]
	var guard := 0
	while robot_cost(out) > cap and guard < 100:
		guard += 1
		var high: Array = out.keys().filter(func(sl): return out[sl][1] > lg.levels[0])
		if not high.is_empty():
			out[high[rng.randi() % high.size()]][1] -= 1
			continue
		var dear: String = out.keys()[0]
		for sl in out:
			if Data.part_cost(out[sl][0], 1) > Data.part_cost(out[dear][0], 1):
				dear = sl
		var cheap: String = out[dear][0]
		for id in Data.ROBO_FOR[Data.slot_kind(dear)]:
			if Data.part_cost(id, 1) < Data.part_cost(cheap, 1):
				cheap = id
		if cheap == out[dear][0]:
			break
		out[dear][0] = cheap
	return out


static func robot_cost(robot: Dictionary) -> int:
	var n := 0
	for slot in robot:
		n += Data.part_cost(robot[slot][0], int(robot[slot][1]))
	return n


## A robot: every slot filled with something that fits it - slot -> [part, level].
static func make_robot(rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for slot in Data.ROBOT_SLOTS:
		var can: Array = Data.ROBOT_FOR[Data.ROBOT_SLOTS[slot]]
		out[slot] = [can[rng.randi() % can.size()], rng.randi_range(1, 3)]
	return out


## Its owner: a name, how strong, how steady (and how they look: skin, hair,
## shirt).
static func make_owner(rng: RandomNumberGenerator) -> Dictionary:
	return {
		"name": Data.OWNER_FIRST[rng.randi() % Data.OWNER_FIRST.size()] + " " + Data.OWNER_NAME[rng.randi() % Data.OWNER_NAME.size()],
		"strength": rng.randf(), "nerve": rng.randf(),
		"skin": rng.randi() % Data.SKINS.size(), "hair": rng.randi() % Data.HAIRS.size(),
		"shirt": rng.randi() % Data.PAINTS.size(), "bald": rng.randf() < 0.2,
		"clockwise": rng.randf() < 0.5,  # which way they always spin their top
	}


## How hard an owner launches (a range: a strong one hard, a steady one
## always about the same, a nervous one anything).
static func launch_of(o: Dictionary) -> Array:
	var mid: float = 0.45 + 0.4 * o.strength
	var spread: float = 0.06 + 0.3 * (1.0 - o.nerve)
	return [clampf(mid - spread, 0.25, 1.0), clampf(mid + spread * 0.6, 0.3, 1.0)]


## What a top's like to build (Top.setup), from its entry - its shape, its
## paint (or what it's made of).
static func look_of(e: Dictionary) -> Dictionary:
	var ss := Data.shape_stats(e.shape, {"tip": 1, "material": 1, "launch": 1})
	var pt: Dictionary = e.paint
	var look := {"mass": ss.mass, "drain": 0.0, "spin": ss.spin, "atk": ss.atk, "guard": ss.guard, "steady": ss.steady,
		"reach": ss.reach, "drive": 1.2, "scale": e.shape.size, "spikes": int(e.shape.blades), "style": e.shape.style,
		"length": e.shape.length, "thick": e.shape.thick, "rim": 0.5,
		"color": Data.PAINTS[pt.color], "color2": Data.PAINTS[pt.color2], "pattern": pt.pattern, "icon": pt.icon}
	var tip: Dictionary = Data.TIPS[e.get("tip", "ball")]
	look.tip = e.get("tip", "ball")
	var h := absi(hash(e.name))  # (its wear and finish: made once - older saves work them out from the name)
	look.seed = int(e.get("seed", h % 100000))
	look.wear = float(e.get("wear", float(h % 100) / 100.0 * 0.8))
	look.rust = float(e.get("rust", float((h / 100) % 100) / 100.0 * 0.7))
	look.finish = e.get("finish", Data.FINISHES[(h / 10000) % Data.FINISHES.size()])
	look.drive = tip.drive
	look.grip = tip.grip
	look.drain = tip.drain
	look.atk *= tip.atk
	var mat: String = e.get("material", "")
	if mat != "":
		var m: Dictionary = Data.MATERIALS[mat]
		look.material = mat
		look.color = m.color
		look.mass *= m.mass
		look.atk *= m.atk
		look.guard = minf(0.75, look.guard + m.guard)
		if not pt.pattern in ["stripes", "band", "dots"]:
			look.pattern = "solid"
	var robot: Dictionary = e.get("robot", {})
	if not robot.is_empty():  # the torso and its parts weigh something
		look.robot = robot
		var frame: String = e.get("frame", "")
		if frame != "":  # (ROBOT PIT: its frame, its league's reactor)
			look.frame = frame
			look.league = e.get("league", "electric")
			look.spin *= float(Data.ROBO_LEAGUES[look.league].spin)
		look.mass += Data.FRAMES[frame].weight if frame != "" else Data.ROBOT_WEIGHT
		for slot in robot:
			look.mass += Data.part_val(robot[slot][0], "weight", 1)
	return look


## How strong it really is (for the fights nobody watches): weight, how hard
## it hits, how well it takes hits, its weapon, its spark.
static func power(e: Dictionary) -> float:
	var ss := look_of(e)
	var weapon := 0.0
	for id in e.gear:
		weapon += 0.25 * e.gear[id] * (1.5 if Data.COMBOS.has(id) else 1.0)
	var robot: Dictionary = e.get("robot", {})
	for slot in robot:
		weapon += 0.1 * robot[slot][1]
	return 1.2 * log(ss.mass) + ss.atk + 2.0 * ss.guard + weapon + e.spark + 0.3 * (e.launch[0] + e.launch[1]) - 0.15 * ss.drain


## The bookie's odds for these tops (roster indices): what you get back for
## each 1 bet, from their ratings, less the bookie's cut.
static func odds(roster: Array, tops: Array) -> Array:
	var q := []
	var total := 0.0
	for i in tops:
		var w := pow(10.0, roster[i].elo / 400.0)
		q.append(w)
		total += w
	var out := []
	for w in q:
		var p: float = w / total
		out.append(maxf(1.05, snappedf(1.0 / (p * (1.0 + Data.PIT.cut)), 0.1)))
	return out


## A result: the winner (a roster index) of these tops - records and ratings.
static func record(roster: Array, tops: Array, winner: int) -> void:
	var k: float = Data.PIT.elo_k / maxf(1.0, tops.size() - 1.0)
	for i in tops:
		if i == winner:
			continue
		var w: Dictionary = roster[winner]
		var l: Dictionary = roster[i]
		var expect := 1.0 / (1.0 + pow(10.0, (l.elo - w.elo) / 400.0))
		w.elo += k * (1.0 - expect)
		l.elo -= k * (1.0 - expect)
		l.losses += 1
	roster[winner].wins += 1


## Fights nobody watched (between days): mostly duels, some free-for-alls;
## the stronger usually wins, not always.
static func simulate(roster: Array, fights: int, rng: RandomNumberGenerator, duels_only := false) -> void:
	for f in fights:
		var n := 2 if duels_only or rng.randf() < 0.75 else rng.randi_range(4, 6)
		var tops := pick(roster.size(), n, rng)
		var weights := []
		var total := 0.0
		for i in tops:
			var w := exp(power(roster[i]) * 2.5)
			weights.append(w)
			total += w
		var r := rng.randf() * total
		var winner: int = tops[0]
		for k in tops.size():
			r -= weights[k]
			if r <= 0.0:
				winner = tops[k]
				break
		record(roster, tops, winner)


## n different roster indices.
static func pick(size: int, n: int, rng: RandomNumberGenerator) -> Array:
	var all := range(size)
	for k in range(all.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp = all[k]
		all[k] = all[j]
		all[j] = tmp
	return all.slice(0, n)


## A day's card: the basic league duels; the powered league duels, then a
## free-for-all.
static func card(roster: Array, rng: RandomNumberGenerator, league := "powered") -> Array:
	var out := []
	for k in (Data.PIT.duels if Data.armed(league) else Data.PIT.basic_duels):
		out.append({"kind": "duel", "tops": pick(roster.size(), 2, rng)})
	if Data.armed(league):
		out.append({"kind": "ffa", "tops": pick(roster.size(), rng.randi_range(Data.PIT.ffa[0], Data.PIT.ffa[1]), rng)})
	return out
