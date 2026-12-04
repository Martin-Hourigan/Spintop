extends RefCounted
## All the numbers. ALL placeholders.
##
## The arena is a bowl: height K r^2 out to its rim at ARENA_R. A top is a
## disc of TOP_R. A top going over the rim faster than OUT_SPEED (outward) is
## out of the arena; slower, it bounces back.

const ARENA_R := 5.0
const BOWL_K := 0.03
const GRAVITY := 9.8
const OUT_SPEED := 1.8
const TOP_R := 0.7
const TOP_SCALE := 1.3  # the top's model, bigger than its parts are built
const SPIN_DRAIN := 3.2  # spin lost a second at full stamina, before speed
const SPEED_DRAIN := 0.5  # ...and a second for each m/s it moves
const AIR := 0.6  # every top slows by this much (a second) besides its tip's grip

## The launch: a marker swings round the rim (tap: there), then a power
## meter goes up and down (tap: that hard). A pull in PERFECT gets more spin.
const AIM_SPEED := 1.8  # radians a second
const POWER_SPEED := 1.4  # meter lengths a second
const SPIN_LAUNCH := [55.0, 100.0]  # spin from the weakest pull to the strongest
const PERFECT := [0.84, 0.96]
const PERFECT_SPIN := 15.0
const LAUNCH_SPEED := [1.2, 3.6]  # m/s along the rim

## In the clash: a swipe nudges your top (it costs spin; a few a round); hits
## fill a meter, full - RUSH: a dash at the other one, hitting harder.
const NUDGE := {"speed": 2.6, "spin": 5.0, "charges": 3, "cooldown": 0.5}
const RUSH := {"speed": 7.5, "hits": 4, "power": 2.0, "time": 0.6}

## A round ends when a top's out of the arena (OUT), stops spinning (SPIN) or
## bursts apart (BREAK). First to TO_WIN points takes the match. A round that
## runs past ROUND_TIME goes to the one spinning faster.
const POINTS := {"out": 2, "break": 2, "spin": 1}
const TO_WIN := 3
const ROUND_TIME := 40.0
const BURST := 100.0  # a top's burst meter; big hits wear it down

## Parts. RING: how it hits - atk (hits harder, takes the other's spin), def
## (loses less), bounce (how hard collisions throw them apart). WEIGHT: mass
## (hard to move), stamina (spin lasts). TIP: grip (slows it, keeps it in
## place), drive (pushes it along - races round the bowl), drain (spin lost).
const RINGS := {
	"crown": {"name": "Crown", "atk": 1.0, "def": 1.0, "bounce": 0.65, "shape": "spiky", "spikes": 6},
	"fang": {"name": "Fang", "atk": 1.5, "def": 0.8, "bounce": 0.9, "shape": "spiky", "spikes": 4},
	"saw": {"name": "Saw", "atk": 1.8, "def": 0.6, "bounce": 1.0, "shape": "spiky", "spikes": 8},
	"shell": {"name": "Shell", "atk": 0.7, "def": 1.4, "bounce": 0.4, "shape": "smooth"},
	"dome": {"name": "Dome", "atk": 0.5, "def": 1.8, "bounce": 0.3, "shape": "dome"},
}
const WEIGHTS := {
	"middle": {"name": "Middle", "mass": 1.0, "stamina": 1.0, "size": 0.42, "thick": 0.1},
	"light": {"name": "Light", "mass": 0.75, "stamina": 0.85, "size": 0.36, "thick": 0.08},
	"heavy": {"name": "Heavy", "mass": 1.45, "stamina": 0.95, "size": 0.44, "thick": 0.16},
	"rim": {"name": "Rim", "mass": 1.15, "stamina": 1.4, "size": 0.52, "thick": 0.07},
}
const TIPS := {
	"ball": {"name": "Ball", "grip": 1.0, "drive": 1.2, "drain": 1.0},
	"needle": {"name": "Needle", "grip": 2.4, "drive": 0.0, "drain": 0.65},
	"flat": {"name": "Flat", "grip": 0.3, "drive": 3.0, "drain": 1.3},
	"rubber": {"name": "Rubber", "grip": 0.6, "drive": 4.0, "drain": 1.65},
}
const KINDS := ["ring", "weight", "tip"]
const START := {"ring": "crown", "weight": "middle", "tip": "ball"}
const START_OWNED := ["crown", "fang", "middle", "ball", "needle"]

## The ladder: opponents in turn, each a set of parts, how hard it launches
## (power from-to), how often it nudges at you (aggro: chance a second).
const OPPONENTS := [
	{"name": "PIP", "ring": "crown", "weight": "light", "tip": "ball", "power": [0.35, 0.7], "aggro": 0.15, "color": Color(0.45, 0.75, 0.4)},
	{"name": "BRAM", "ring": "shell", "weight": "heavy", "tip": "needle", "power": [0.5, 0.8], "aggro": 0.05, "color": Color(0.4, 0.55, 0.85)},
	{"name": "VEX", "ring": "fang", "weight": "light", "tip": "flat", "power": [0.55, 0.85], "aggro": 0.35, "color": Color(0.7, 0.4, 0.8)},
	{"name": "OKKO", "ring": "dome", "weight": "rim", "tip": "needle", "power": [0.65, 0.9], "aggro": 0.1, "color": Color(0.85, 0.75, 0.3)},
	{"name": "RAZ", "ring": "saw", "weight": "heavy", "tip": "rubber", "power": [0.75, 0.95], "aggro": 0.45, "color": Color(0.85, 0.3, 0.3)},
]
const PLAYER_COLOR := Color(0.95, 0.55, 0.2)


static func part(kind: String, id: String) -> Dictionary:
	match kind:
		"ring":
			return RINGS[id]
		"weight":
			return WEIGHTS[id]
	return TIPS[id]


static func kind_of(id: String) -> String:
	if RINGS.has(id):
		return "ring"
	if WEIGHTS.has(id):
		return "weight"
	return "tip"


## The bowl's height at r from its middle.
static func bowl_height(r: float) -> float:
	return BOWL_K * minf(r, ARENA_R) * minf(r, ARENA_R)
