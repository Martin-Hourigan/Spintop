extends RefCounted
## SPIN CITY's tops: a cast of daft characters. Each has a look (colour,
## pattern, size, spikes, eyes), what it's really like (weight, stamina, how
## hard it hits, grip), a personality (what it does in the pit), a mood
## that changes day to day, and its form (wins, losses, its last five).
## The bookie's odds come from form - what it's really like you judge by
## looking (and its eyes give its personality away, mostly).

const FIRST := ["SIR", "LADY", "DISCO", "GRANDMA'S", "LITTLE", "BIG", "CAPTAIN", "DOCTOR", "SNEAKY", "SLEEPY",
	"MIGHTY", "LUCKY", "SOGGY", "PROFESSOR", "AUNTIE", "UNCLE"]
const LAST := ["WOBBLES", "DAVE", "BISCUIT", "SOCK", "NOODLE", "PICKLE", "THUNDER", "BUTTONS", "CRUMPET",
	"TORNADO", "GIBLETS", "SPROCKET", "MUFFIN", "RUMBLE", "WHIRL", "DOORKNOB", "TEACUP", "BEANS"]
## Personalities: what they do in the pit, and the eyes they usually have.
const TRAITS := {
	"brute": {"name": "A BRUTE", "eyes": "angry"},
	"coward": {"name": "A COWARD", "eyes": "worried"},
	"lazy": {"name": "LAZY", "eyes": "sleepy"},
	"showoff": {"name": "A SHOW-OFF", "eyes": "happy"},
	"wobbler": {"name": "A WOBBLER", "eyes": "googly"},
	"steady": {"name": "STEADY", "eyes": "plain"},
}
const EYES := ["angry", "worried", "sleepy", "happy", "googly", "plain"]
const PATTERNS := ["plain", "stripes", "spots", "swirl"]
const ROSTER := 16
const GOAL := 1000
const START := 100
const POCKET := 10  # pocket money every morning
const MARGIN := 0.12  # the bookie's cut
const SIZE := 11.5  # every top the same size (the spikes still differ)
const Data = preload("res://scripts/data.gd")
const PitRoster = preload("res://scripts/roster.gd")


static func make(rng: RandomNumberGenerator) -> Array:
	var names := []
	while names.size() < ROSTER:
		var nm: String = FIRST[rng.randi() % FIRST.size()] + " " + LAST[rng.randi() % LAST.size()]
		if not nm in names:
			names.append(nm)
	var out := []
	for nm in names:
		out.append(make_top(nm, rng))
	simulate(out, rng, 40)  # a made-up past: they've form already
	return out


static func make_top(nm: String, rng: RandomNumberGenerator) -> Dictionary:
	var traits: Array = TRAITS.keys()
	var tr: String = traits[rng.randi() % traits.size()]
	var eyes: String = TRAITS[tr].eyes if rng.randf() < 0.7 else EYES[rng.randi() % EYES.size()]
	var hue := rng.randf()
	return {
		"name": nm,
		"color": Color.from_hsv(hue, rng.randf_range(0.45, 0.8), rng.randf_range(0.7, 0.95)).to_html(),
		"color2": Color.from_hsv(fposmod(hue + rng.randf_range(0.3, 0.7), 1.0), rng.randf_range(0.3, 0.8), rng.randf_range(0.35, 0.95)).to_html(),
		"pattern": PATTERNS[rng.randi() % PATTERNS.size()],
		"r": SIZE,
		"spikes": rng.randi_range(0, 7),
		"spike_len": rng.randf_range(2.0, 6.0),
		"weight": rng.randf_range(0.7, 1.4),
		"stamina": rng.randf_range(0.7, 1.35),
		"atk": rng.randf_range(0.7, 1.35),
		"grip": rng.randf_range(0.6, 1.4),
		"trait": tr,
		"eyes": eyes,
		"dir": 1 if rng.randf() < 0.5 else -1,
		"mood": 0.0,
		"wins": 0, "losses": 0, "form": [],
		"robot": PitRoster.make_robot(rng),  # its robot: every slot filled
	}


## How good it really is (for the fights nobody watches): size and weight,
## stamina, its hits, its personality, today's mood.
static func power(e: Dictionary) -> float:
	var t := {"brute": 0.15, "coward": -0.1, "lazy": -0.05, "showoff": 0.05, "wobbler": -0.05, "steady": 0.1}
	return e.r / 12.0 * e.weight * 0.9 + e.stamina * 0.8 + e.atk * 0.7 + float(e.spikes) * 0.03 + t[e.trait] + e.mood + robot_power(e)


## What its robot adds: a little for each part, more for better ones.
static func robot_power(e: Dictionary) -> float:
	var x := 0.0
	for slot in e.get("robot", {}):
		x += 0.1 * int(e.robot[slot][1])
	return x


## Its form, as the bookie sees it: wins over games (a little hopeful for new
## ones), the last five counting double.
static func rating(e: Dictionary) -> float:
	var played: int = e.wins + e.losses
	var base: float = (e.wins + 1.0) / (played + 2.0)
	var recent := 0.5
	if not e.form.is_empty():
		recent = float(e.form.count("W")) / e.form.size()
	return base * 0.5 + recent * 0.5


## The odds for these tops: what you get back for each $1 bet.
static func odds(roster: Array, ids: Array) -> Array:
	var w := []
	var total := 0.0
	for i in ids:
		var x: float = exp(rating(roster[i]) * 3.0)
		w.append(x)
		total += x
	var out := []
	for x in w:
		out.append(maxf(1.1, snappedf((1.0 - MARGIN) / (x / total), 0.1)))
	return out


## A result: the winner's form and the rest's.
static func record(roster: Array, ids: Array, winner: int) -> void:
	for i in ids:
		var e: Dictionary = roster[i]
		var won: bool = i == winner
		if won:
			e.wins += 1
		else:
			e.losses += 1
		e.form.append("W" if won else "L")
		while e.form.size() > 5:
			e.form.pop_front()


## Fights nobody watched (overnight): duels and free-for-alls; the better one
## usually wins, not always.
static func simulate(roster: Array, rng: RandomNumberGenerator, fights: int) -> void:
	for f in fights:
		var n := 2 if rng.randf() < 0.65 else rng.randi_range(4, 6)
		var ids := pick(ROSTER, n, rng)
		var weights := []
		var total := 0.0
		for i in ids:
			var x: float = exp(power(roster[i]) * 3.0)
			weights.append(x)
			total += x
		var r: float = rng.randf() * total
		var win: int = ids[0]
		for k in ids.size():
			r -= weights[k]
			if r <= 0.0:
				win = ids[k]
				break
		record(roster, ids, win)


static func pick(size: int, n: int, rng: RandomNumberGenerator) -> Array:
	var all := range(size)
	for k in range(all.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp = all[k]
		all[k] = all[j]
		all[j] = tmp
	return all.slice(0, n)


## A day's card: five fights - duels and free-for-alls.
static func card(roster: Array, rng: RandomNumberGenerator) -> Array:
	var out := []
	for kind in ["duel", "duel", "ffa", "duel", "ffa"]:
		var n := 2 if kind == "duel" else rng.randi_range(4, 6)
		out.append({"kind": kind, "tops": pick(ROSTER, n, rng)})
	return out


## Everyone's mood for a new day.
static func new_moods(roster: Array, rng: RandomNumberGenerator) -> void:
	for e in roster:
		e.mood = rng.randfn(0.0, 0.12)
