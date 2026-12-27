extends RefCounted
## MECH ARENA numbers. Every value here is a first guess.

const ARENA_R := 5.5        # floor radius, metres
const BODY_R := 0.45        # every spinner is this size
const FIGHT_LIMIT := 120.0  # seconds, then the judges go on HP left
const SPIN_DRAIN := 0.7     # spin lost per second just from spinning
const SPEED := 1.3          # top drive speed at full spin, m/s
const TURN := 2.4           # how fast a torso turns to face, rad/s
const CLASH_DMG := 2.0      # spinners touching: HP off each
const CLASH_SPIN := 3.0     # and spin off each
const WALL_SPIN := 1.0

## Frames: slots, capacity points, HP, price.
const FRAMES := {
	"standard": {"name": "STANDARD", "slots": ["arm_l", "arm_r", "sh_l", "sh_r", "back", "head"], "cap": 12, "hp": 140, "price": 0},
	"four_arm": {"name": "FOUR-ARM", "slots": ["arm_l", "arm_r", "arm_l2", "arm_r2", "back", "head"], "cap": 12, "hp": 130, "price": 220},
	"gunner": {"name": "GUNNER", "slots": ["arm_l", "arm_r", "sh_l", "sh_r", "sh_l2", "sh_r2", "head"], "cap": 14, "hp": 120, "price": 260},
	"twin_head": {"name": "TWIN-HEAD", "slots": ["arm_l", "arm_r", "back", "head", "head2"], "cap": 11, "hp": 145, "price": 200},
	"no_arms": {"name": "NO-ARMS", "slots": ["back", "back2", "back3", "head"], "cap": 10, "hp": 160, "price": 180},
}

## kind: what the part does. fits: which slot kinds take it. pts: capacity
## points. price: shop dollars.
const PARTS := {
	# arms
	"rapid": {"name": "RAPID", "kind": "gun", "fits": ["arm"], "pts": 2, "price": 60,
		"cd": 2.4, "burst": 3, "gap": 0.16, "dmg": 2.0, "speed": 9.0, "range": 5.0, "ammo": 36, "spread": 0.12},
	"laser": {"name": "LASER", "kind": "beam", "fits": ["arm"], "pts": 3, "price": 110,
		"cd": 6.0, "warn": 0.9, "dmg": 7.0, "range": 6.0, "spin": 2.0},
	"rockets": {"name": "ROCKETS", "kind": "rocket", "fits": ["arm"], "pts": 3, "price": 100,
		"cd": 4.0, "dmg": 5.0, "blast": 0.8, "speed": 5.0, "range": 5.5, "ammo": 8, "turn": 0.0},
	"axe": {"name": "AXE", "kind": "melee", "fits": ["arm"], "pts": 2, "price": 70,
		"cd": 2.6, "wind": 0.45, "dmg": 9.0, "range": 1.35, "push": 1.2},
	"fist": {"name": "FIST", "kind": "melee", "fits": ["arm"], "pts": 1, "price": 30,
		"cd": 1.5, "wind": 0.25, "dmg": 4.0, "range": 1.15, "push": 2.6},
	"spear": {"name": "SPEAR", "kind": "melee", "fits": ["arm"], "pts": 2, "price": 70,
		"cd": 2.1, "wind": 0.35, "dmg": 6.0, "range": 1.8, "push": 0.8},
	"shield": {"name": "SHIELD", "kind": "shield", "fits": ["arm"], "pts": 2, "price": 80, "cone": 0.5},
	# shoulders
	"missiles": {"name": "MISSILES", "kind": "rocket", "fits": ["sh"], "pts": 3, "price": 120,
		"cd": 7.0, "dmg": 8.0, "blast": 1.2, "speed": 4.0, "range": 7.0, "ammo": 4, "turn": 1.1},
	# back
	"back_missile": {"name": "BACK MISSILE", "kind": "rocket", "fits": ["back"], "pts": 3, "price": 130,
		"cd": 9.0, "dmg": 18.0, "blast": 1.6, "speed": 4.5, "range": 8.0, "ammo": 1, "turn": 0.0, "lead": true},
	"power_bank": {"name": "POWER BANK", "kind": "passive", "fits": ["back"], "pts": 2, "price": 90, "spin": 35.0},
	"booster": {"name": "BOOSTER", "kind": "boost", "fits": ["back"], "pts": 2, "price": 90, "cd": 7.0, "speed": 5.0, "spin": 4.0},
	"ammo_bank": {"name": "AMMO BANK", "kind": "passive", "fits": ["back"], "pts": 1, "price": 60, "more": 0.5},
	# heads
	"sensor": {"name": "SENSOR", "kind": "passive", "fits": ["head"], "pts": 1, "price": 60, "spread": 0.4},
	"radar": {"name": "RADAR", "kind": "passive", "fits": ["head"], "pts": 1, "price": 60, "turn": 1.8},
	"laser_eye": {"name": "LASER EYE", "kind": "beam", "fits": ["head"], "pts": 2, "price": 100,
		"cd": 8.0, "warn": 0.7, "dmg": 4.0, "range": 5.0, "spin": 1.0},
	"armour": {"name": "ARMOUR", "kind": "passive", "fits": ["head"], "pts": 2, "price": 90, "guard": 0.2},
	# specialised: any slot but a head
	"homing_ammo": {"name": "HOMING AMMO", "kind": "passive", "fits": ["arm", "sh", "back"], "pts": 1, "price": 70, "turn": 2.0},
	"piercing_ammo": {"name": "PIERCING AMMO", "kind": "passive", "fits": ["arm", "sh", "back"], "pts": 1, "price": 70},
}

## An empty arm still punches, weakly.
const PUNCH := {"name": "PUNCH", "kind": "melee", "cd": 1.8, "wind": 0.25, "dmg": 2.0, "range": 1.05, "push": 1.0}

const LEAGUES := {
	"electric": {"name": "ELECTRIC", "spin": 100.0, "prize": 60, "step": 20, "glow": Color(0.35, 0.85, 0.9)},
	"nuclear": {"name": "NUCLEAR", "spin": 130.0, "prize": 140, "step": 40, "glow": Color(0.6, 0.95, 0.3)},
}
const LADDER := 5            # rivals per league
const LOSS_PAY := 15
const START_MONEY := 150

const RIVAL_NAMES := ["RUST BUCKET", "COGSWORTH", "TIN DRUM", "SCRAPJAW", "BOLT", "GRINDER", "OLD SPARKY", "PISTON",
	"HEX", "DYNAMO", "WRENCH", "CLATTER", "FUSE", "GASKET", "RIVET", "TORQUE", "MAGNETO", "SPROCKET", "ANVIL", "KILOWATT"]

const BLADES := ["two", "three", "four", "ring", "star"]


static func slot_kind(slot: String) -> String:
	if slot.begins_with("arm"):
		return "arm"
	if slot.begins_with("sh"):
		return "sh"
	if slot.begins_with("back"):
		return "back"
	return "head"


static func fits(part: String, slot: String) -> bool:
	return part == "" or slot_kind(slot) in PARTS[part].fits


## Capacity points a build uses.
static func points(build: Dictionary) -> int:
	var n := 0
	for slot in build.parts:
		var p: String = build.parts[slot]
		if p != "":
			n += PARTS[p].pts
	return n
