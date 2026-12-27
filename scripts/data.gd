extends RefCounted
## All the numbers. ALL placeholders.
##
## The arena is a bowl: height K r^2 out to its rim at ARENA_R. A top going
## over the rim faster than OUT_SPEED (outward) is out of the arena; slower,
## it bounces back.

const ARENA_R := 6.25
const BOWL_K := 0.03
const GRAVITY := 9.8
const OUT_SPEED := 1.8
const TOP_R := 0.7  # a top's radius at scale 1
const TOP_SCALE := 1.3  # the model, bigger than its parts are built
const SPEED_DRAIN := 0.25  # spin lost a second for each m/s it moves
const SPIN_LOSS := 0.0  # spin lost over time, x the above (0: none - only hits take spin)
const AIR := 0.6  # every top slows by this much (a second) besides its tip's grip
const GRIP := 1.0

## The launch: a marker swings round the rim (tap: there), then a power
## meter goes up and down (tap: that hard). A pull in PERFECT gets more spin.
const AIM_SPEED := 1.8  # radians a second
const POWER_SPEED := 1.4  # meter lengths a second
const PERFECT := [0.84, 0.96]
const PERFECT_SPIN := 12.0
const LAUNCH_SPEED := [1.2, 3.6]  # m/s along the rim
const WEAKEST := 0.55  # the weakest pull spins it this much of its most
## Before the launch the tops hover this high over where they'll land (a
## shadow under each); launched, they drop in (falling DROP_G) and race off.
const HOVER := 4.0
const DROP_G := 16.0
const DROP_STAGGER := 0.18  # theirs drop up to this much after yours

## A fight ends when your top's out or stopped (you lose a heart) or all
## theirs are (you win). Past FIGHT_TIME: whoever's spinning faster.
const FIGHT_TIME := 45.0
const HEARTS := 3

## Your top: three stats, each a level 1-STAT_MAX.
## TIP - how cleanly it spins: the spin it loses a second.
## WEIGHT - how hard it is to knock about: its mass.
## LAUNCH - how hard you can launch it: its most spin.
## In the clash: DASH (tap it, then where) - your top shoots that way; it
## starts each fight empty and charges up; levels 1-3 (rewards, the shop).
## Your aimed gear charges up and waits; tap it when it's ready, then where.
## While you pick, time runs at SLOW.
const DASH := {"speed": [3.8, 5.0, 6.2], "spin": 4.0, "charge": [5.0, 4.2, 3.4]}
const DASH_MAX := 3
const SLOW := 0.15
const FOE_CHARGE := 1.35  # their aimed gear charges this much slower than yours

const STAT_MAX := 8
const STATS := ["tip", "material", "launch"]
const STAT_NAMES := {"tip": "TIP", "material": "MATERIAL", "launch": "LAUNCH"}
const START_STATS := {"tip": 1, "material": 1, "launch": 1}
const PLAYER_COLOR := Color(0.95, 0.55, 0.2)


static func tip_drain(level: int) -> float:
	return 2.1 * pow(0.86, level - 1)


## MATERIAL: how many points your top's shape can use (a point a step).
static func material_cap(level: int) -> int:
	return 9 + level


static func launch_spin(level: int) -> float:
	return 70.0 + 10.0 * (level - 1)


## A stat's number at a level, for showing: [what it's called, the number].
static func stat_number(stat: String, level: int) -> Array:
	match stat:
		"tip":
			return ["LOSES", "%.1f/S" % tip_drain(level)]
		"material":
			return ["CAP", "%d" % int(material_cap(level))]
	return ["SPIN", "%d" % int(launch_spin(level))]


static func player_look(stats: Dictionary, paint := {}, shape := {}) -> Dictionary:
	var pt: Dictionary = START_PAINT.duplicate()
	pt.merge(paint, true)
	var sh: Dictionary = SHAPE_START.duplicate()
	sh.merge(shape, true)
	var ss := shape_stats(sh, stats)
	return {"mass": ss.mass, "drain": ss.drain, "spin": ss.spin, "atk": ss.atk, "guard": ss.guard,
		"steady": ss.steady, "reach": ss.reach, "drive": 1.2, "scale": sh.size, "spikes": int(sh.blades),
		"style": sh.style, "length": sh.length, "thick": sh.thick, "rim": sh.rim,
		"color": PAINTS[pt.color], "color2": PAINTS[pt.color2], "pattern": pt.pattern, "icon": pt.icon}


## Your top's SHAPE (the WORKSHOP; kept between runs), in steps. SIZE,
## BLADES, LENGTH and THICKNESS cost a material point a step up (no more in
## all than your MATERIAL cap); SHAPE and WEIGHT AT are free choices. What
## they make it:
## SIZE - bigger: heavier, reaches further, a bigger target, more air drag.
## BLADES, LENGTH - more / longer: harder hits, further reach, more drag.
## SHAPE - round (loses less to hits) .. hook .. fang (hits harder).
## THICKNESS - heavier. WEIGHT AT - the centre (steadier, harder to knock
## about) .. the rim (spin lasts longer). Heavier tops spin up slower.
const SHAPE_START := {"size": 1.0, "blades": 4, "length": 0.5, "style": 1.0, "thick": 0.5, "rim": 0.5}
const SHAPE_ORDER := ["size", "blades", "length", "style", "thick"]  # (rim - WEIGHT AT - stays in the middle for now: not shown)
const SHAPE_STEPS := {"size": [0.8, 0.9, 1.0, 1.1, 1.2, 1.3], "blades": [2, 3, 4, 5, 6, 7, 8],
	"length": [0.0, 0.25, 0.5, 0.75, 1.0], "thick": [0.0, 0.25, 0.5, 0.75, 1.0], "style": [0.0, 1.0, 2.0], "rim": [0.0, 0.5, 1.0]}
const SHAPE_COSTED := ["size", "blades", "length", "thick"]


## Which step a shape's value is on (the nearest).
static func step_of(key: String, value: float) -> int:
	var steps: Array = SHAPE_STEPS[key]
	var best := 0
	for i in steps.size():
		if absf(steps[i] - value) < absf(steps[best] - value):
			best = i
	return best


## The material points a shape uses: a point for each step up.
static func points(sh: Dictionary) -> int:
	var n := 0
	for key in SHAPE_COSTED:
		n += step_of(key, sh[key])
	return n
const SHAPE_NAMES := {"size": "SIZE", "blades": "BLADES", "length": "LENGTH", "style": "SHAPE", "thick": "THICKNESS", "rim": "WEIGHT AT"}


## How much there is of a shape (its weight comes from this).
static func volume(sh: Dictionary) -> float:
	return 10.0 * sh.size * sh.size * (0.7 + 0.6 * sh.thick) * (0.75 + 0.25 * sh.blades * sh.length / 2.0)


## A number for each blade shape (SHAPE: 0 round, 1 hook, 2 fang).
static func by_style(style: float, round_v: float, hook_v: float, fang_v: float) -> float:
	if style <= 1.0:
		return lerpf(round_v, hook_v, clampf(style, 0.0, 1.0))
	return lerpf(hook_v, fang_v, clampf(style - 1.0, 0.0, 1.0))


## What a shape makes your top (with your TIP and LAUNCH).
static func shape_stats(sh: Dictionary, stats: Dictionary) -> Dictionary:
	var mass := 0.55 + 0.045 * volume(sh)
	return {
		"material": points(sh),
		"mass": mass,
		"atk": (0.7 + 0.08 * sh.blades) * (0.8 + 0.4 * sh.length) * by_style(sh.style, 0.8, 1.0, 1.25),
		"guard": by_style(sh.style, 0.25, 0.1, 0.0),
		"drain": tip_drain(stats.tip) * (0.8 + 0.1 * sh.blades * sh.length + 0.3 * (sh.size - 1.0)) * (1.15 - 0.3 * sh.rim),
		"steady": 0.85 + 0.3 * sh.rim,
		"reach": (0.5 + 0.3 * sh.length) / 0.65,
		"spin": launch_spin(stats.launch) / sqrt(mass),
	}


## Your top's paint (the PAINT screen; kept between runs): two colours (from
## PAINTS), a pattern, an icon in the middle.
const PAINTS := [Color(0.95, 0.55, 0.2), Color(0.88, 0.25, 0.22), Color(0.95, 0.82, 0.25), Color(0.4, 0.75, 0.35),
	Color(0.25, 0.7, 0.75), Color(0.3, 0.45, 0.9), Color(0.6, 0.38, 0.85), Color(0.92, 0.5, 0.7),
	Color(0.92, 0.92, 0.9), Color(0.2, 0.2, 0.24)]
const PATTERNS := ["classic", "solid", "two-tone", "stripes", "band", "dots", "camo", "speckle", "check", "racing"]
const PAINTED_PATTERNS := ["camo", "speckle", "check", "racing"]  # (painted on, over the whole ring)
## A paint's finish: dull, between, shiny (a clear coat), metal-flake.
const FINISHES := ["matte", "satin", "gloss", "metallic"]
const RUST := false  # rust patches on metal tops (off - kept in the code)
const START_PAINT := {"color": 0, "color2": 9, "pattern": "classic", "icon": ""}
## Icons for the middle of the top, as little pictures ('#' filled).
const ICONS := {
	"star": [".....#.....", ".....#.....", "....###....", "###########", ".#########.", "..#######..", "...#####...", "..#######..", "..###.###..", ".##.....##.", ".#.......#."],
	"heart": ["...........", ".###...###.", "#####.#####", "###########", "###########", ".#########.", "..#######..", "...#####...", "....###....", ".....#.....", "..........."],
	"bolt": ["......###..", ".....###...", "....###....", "...###.....", "..########.", ".......###.", "......###..", ".....###...", "....##.....", "...#.......", "..........."],
	"skull": ["...#####...", "..#######..", ".#########.", ".#..###..#.", ".#..###..#.", ".#########.", "..###.###..", "..#######..", "...#.#.#...", "...........", "..........."],
	"eye": ["...........", "...#####...", ".##.....##.", "#...###...#", "#..#####..#", "#...###...#", ".##.....##.", "...#####...", "...........", "...........", "..........."],
	"crown": ["...........", "#....#....#", "##..###..##", "###.###.###", "###########", "###########", "###########", "...........", "...........", "...........", "..........."],
	"moon": ["....####...", "..###......", ".###.......", ".###.......", ".###.......", ".###.......", "..###......", "....####...", "...........", "...........", "..........."],
	"ring": ["...#####...", "..##...##..", ".##.....##.", ".#.......#.", ".#.......#.", ".#.......#.", ".##.....##.", "..##...##..", "...#####...", "...........", "..........."],
}
const ICON_ORDER := ["", "star", "heart", "bolt", "skull", "eye", "crown", "moon", "ring"]


## Gear: things on top of your top. Each has levels 1-3 (a number per level);
## one in each slot. SLOTS: you start with one and can buy more. AIMED gear
## charges up, then you aim it (theirs fire at you by themselves, with a
## warning: a line before a laser, a circle where a missile lands); the rest
## works by itself.
const SLOTS := [1, 3]  # start, most
const GEAR_MAX := 3
const START_GEAR := {}  # (you pick one of the weapons to start)
## The four weapons: a run offers three of them to start with; you mostly
## level yours up (to 5); another one's offered now and then (RARE_WEAPON:
## the chance a reward has one). Own two at level 2 or more and their COMBO
## can be offered: it takes the place of both (a slot back), 3 levels. The
## rest of the gear (mines, blades, magnet, guard) is 3 levels.
const WEAPONS := ["rapid", "homing", "missiles", "laser"]
const START_CHOICES := 3
const RARE_WEAPON := 0.15
const COMBOS := {
	"seekers": ["rapid", "homing"],
	"barrage": ["rapid", "missiles"],
	"pulse": ["rapid", "laser"],
	"hunters": ["homing", "missiles"],
	"chain": ["homing", "laser"],
	"skylaser": ["missiles", "laser"],
}
const COMBO_FROM := 2  # both at this level or more
## THE PIT's tops carry their shots: so many, each weighing so much (lasers
## need none). Every shot pushes the shooter back (RECOIL) and costs it spin
## (SHOT_SPIN): firing or spinning on.
const AMMO := {"rapid": [60, 0.004], "seekers": [80, 0.003], "homing": [14, 0.012], "missiles": [3, 0.08],
	"barrage": [9, 0.05], "hunters": [3, 0.09], "skylaser": [3, 0.09], "mines": [5, 0.03]}
const RECOIL := {"rapid": 0.12, "seekers": 0.1, "homing": 0.25, "missiles": 0.7, "barrage": 0.4, "hunters": 0.7,
	"skylaser": 0.7, "laser": 0.5, "pulse": 0.25, "chain": 0.5}
const SHOT_SPIN := {"rapid": 0.25, "seekers": 0.2, "homing": 0.7, "missiles": 2.0, "barrage": 1.2, "hunters": 2.0,
	"skylaser": 2.5, "laser": 3.0, "pulse": 1.2, "chain": 3.0}
## Tips (THE PIT): how a top moves and lasts - SHARP settles in the middle
## and lasts; FLAT races about, hits hard, runs down fast; BALL between.
const TIPS := {
	"sharp": {"name": "SHARP", "drive": 0.3, "grip": 1.6, "drain": 1.1, "atk": 0.9},
	"ball": {"name": "BALL", "drive": 1.0, "grip": 1.0, "drain": 1.6, "atk": 1.0},
	"flat": {"name": "FLAT", "drive": 2.2, "grip": 0.5, "drain": 2.4, "atk": 1.15},
}
const OPPOSITE_SPIN := 1.25  # tops spinning opposite ways hit each other this much harder
## TRUE SIM (THE PIT, the other way to play it): tops are real 3D bodies.
## A real top's spin holds it up; the engine doesn't do that, so a force
## does - HOLD (to upright) and STEADY (against wobbling), both by how much
## spin it has left.
const TRUE_SIM := {"hold": 60.0, "steady": 6.0, "ticks": 180}
const SPIN_GRAB := 0.35  # how much a clash carries each top along the way the other's blades move there
## How a top picks what to fire at (THE PIT): the nearest, the weakest (least
## spin), the strongest (most), or one it won't let go of.
const AIMS := {"nearest": "THE NEAREST", "weakest": "THE WEAKEST", "strongest": "THE STRONGEST", "grudge": "ONE IT WON'T LET GO"}
## Everything that fires (each charges up, then fires at the nearest).
const AIMED := ["rapid", "homing", "missiles", "laser", "seekers", "barrage", "pulse", "hunters", "chain", "skylaser"]
const GEAR := {
	"rapid": {"name": "RAPID", "line": "A FAST STREAM OF SHOTS",
		"charge": [1.6, 1.4, 1.2, 1.0, 0.8], "hit": [3.0, 3.0, 3.5, 4.0, 4.5], "shots": [1, 1, 2, 2, 3], "push": 0.6, "speed": 14.0,
		"show": [["READY IN", "charge", "%.1fS"], ["SHOTS", "shots", "%d"], ["HIT EACH", "hit", "%.1f"]]},
	"homing": {"name": "HOMING", "line": "SHOTS THAT CURVE AFTER THEIR TARGET",
		"charge": [3.0, 2.7, 2.4, 2.1, 1.8], "hit": [7.0, 8.0, 9.0, 10.0, 12.0], "shots": [1, 1, 2, 2, 3], "push": 1.2, "speed": 7.0, "turn": 4.0,
		"show": [["READY IN", "charge", "%.1fS"], ["SHOTS", "shots", "%d"], ["HIT EACH", "hit", "%d"]]},
	"laser": {"name": "LASER", "line": "A BEAM. HITS ALL IN ITS LINE",
		"charge": [10.0, 8.8, 7.6, 6.6, 5.6], "hit": [14.0, 18.0, 22.0, 26.0, 30.0], "push": 1.2, "warn": 0.6, "width": 0.3,
		"show": [["READY IN", "charge", "%.1fS"], ["HIT", "hit", "%d"]]},
	"missiles": {"name": "MISSILES", "line": "LOBBED. BLASTS AN AREA",
		"charge": [8.4, 7.4, 6.4, 5.6, 4.8], "hit": [10.0, 13.0, 16.0, 19.0, 22.0], "blast": [1.3, 1.5, 1.7, 1.9, 2.1], "push": 3.6, "flight": 0.8, "foe_flight": 1.2,
		"show": [["READY IN", "charge", "%.1fS"], ["HIT", "hit", "%d"], ["BLAST", "blast", "%.1f"]]},
	# combos: two weapons in one
	"seekers": {"name": "SEEKERS", "line": "A STREAM OF SHOTS THAT CURVE IN",
		"charge": [0.9, 0.75, 0.6], "hit": [3.5, 4.0, 4.5], "shots": [2, 2, 3], "push": 0.7, "speed": 11.0, "turn": 2.0,
		"show": [["READY IN", "charge", "%.2fS"], ["SHOTS", "shots", "%d"], ["HIT EACH", "hit", "%.1f"]]},
	"barrage": {"name": "BARRAGE", "line": "THREE TUBES: SMALLER MISSILES, FASTER",
		"charge": [3.6, 3.2, 2.8], "hit": [6.0, 7.0, 8.0], "blast": [0.9, 1.0, 1.1], "tubes": 3, "push": 2.6,
		"show": [["READY IN", "charge", "%.1fS"], ["HIT EACH", "hit", "%d"], ["BLAST", "blast", "%.1f"]]},
	"pulse": {"name": "PULSE LASER", "line": "WEAKER BEAMS, FIRED FASTER",
		"charge": [2.4, 2.0, 1.6], "hit": [6.0, 7.0, 8.0], "push": 0.6, "width": 0.22,
		"show": [["READY IN", "charge", "%.1fS"], ["HIT", "hit", "%d"]]},
	"hunters": {"name": "HUNTERS", "line": "MISSILES THAT CHASE THEIR TARGET",
		"charge": [6.0, 5.4, 4.8], "hit": [14.0, 17.0, 20.0], "blast": [1.5, 1.7, 1.9], "push": 3.6, "chase": 6.0,
		"show": [["READY IN", "charge", "%.1fS"], ["HIT", "hit", "%d"], ["BLAST", "blast", "%.1f"]]},
	"chain": {"name": "CHAIN LASER", "line": "A BEAM THAT BOUNCES ON TO THE NEXT TOP",
		"charge": [7.0, 6.2, 5.4], "hit": [14.0, 17.0, 20.0], "bounces": [1, 2, 3], "range": 5.0, "push": 1.2, "warn": 0.6, "width": 0.3,
		"show": [["BOUNCES", "bounces", "%d"], ["READY IN", "charge", "%.1fS"], ["HIT", "hit", "%d"]]},
	"skylaser": {"name": "SKY LASER", "line": "LOBBED: LASERS DOWN AS IT FLIES OVER",
		"charge": [7.0, 6.2, 5.4], "hit": [10.0, 13.0, 16.0], "blast": [1.3, 1.5, 1.7], "zap": [4.0, 5.0, 6.0], "zap_every": 0.12, "zap_range": 1.8, "push": 3.0,
		"show": [["READY IN", "charge", "%.1fS"], ["ZAP", "zap", "%d"], ["BLAST HIT", "hit", "%d"]]},
	"blades": {"name": "BLADES", "line": "REACH AND HARDER HITS",
		"reach": [0.18, 0.26, 0.34], "atk": [1.3, 1.5, 1.7],
		"show": [["REACH", "reach", "+%.2f"], ["HITS", "atk", "X%.1f"]]},
	"magnet": {"name": "MAGNET", "line": "PULLS THEM IN",
		"pull": [1.6, 2.3, 3.0], "range": 4.5,
		"show": [["PULL", "pull", "%.1f"]]},
	"mines": {"name": "MINES", "line": "DROPPED BEHIND",
		"every": [3.0, 2.4, 1.9], "hit": [8.0, 10.0, 12.0], "push": 3.2, "most": 4,
		"show": [["EVERY", "every", "%.1fS"], ["HIT", "hit", "%d"]]},
	"guard": {"name": "GUARD", "line": "LOSES LESS TO HITS",
		"cut": [0.3, 0.45, 0.6],
		"show": [["BLOCKS", "cut", "%d%%"]]},
}


static func gear_val(id: String, key: String, level: int) -> float:
	var g: Variant = GEAR[id][key]
	if typeof(g) == TYPE_ARRAY:
		return g[clampi(level, 1, g.size()) - 1]
	return g


## How many levels a gear has (weapons 5, the rest 3).
static func gear_max(id: String) -> int:
	return 5 if id in WEAPONS else GEAR_MAX


## The combos that could be offered with this gear (both weapons in it, each
## at COMBO_FROM or more, the combo not had yet).
static func combos_for(gear: Dictionary) -> Array:
	var out := []
	for id in COMBOS:
		var pair: Array = COMBOS[id]
		if not gear.has(id) and int(gear.get(pair[0], 0)) >= COMBO_FROM and int(gear.get(pair[1], 0)) >= COMBO_FROM:
			out.append(id)
	return out


## Take a gear (or a level of it): a combo takes the place of its two.
static func take_gear(gear: Dictionary, id: String) -> void:
	if COMBOS.has(id) and not gear.has(id):
		for w in COMBOS[id]:
			gear.erase(w)
	gear[id] = int(gear.get(id, 0)) + 1


## Gear's numbers at a level - or from one level to the next ("2.6S>2.0S"):
## [what it's called, the number] each.
static func gear_lines(id: String, from_level: int, to_level: int) -> Array:
	var out := []
	for row in GEAR[id].show:
		var f: String = row[2]
		var a := gear_val(id, row[1], from_level)
		var b := gear_val(id, row[1], to_level)
		if row[1] == "cut":
			a *= 100.0
			b *= 100.0
		var txt: String = f % (int(b) if f.contains("%d") else b)
		if from_level > 0 and from_level != to_level:
			txt = (f % (int(a) if f.contains("%d") else a)) + ">" + txt
		out.append([row[0], txt])
	return out


## The other tops: their look (mass, drain, spin, drive, scale, colour) and gear.
const FOES := {
	"mini": {"name": "MINI", "mass": 0.45, "drain": 2.30, "spin": 50.0, "drive": 1.6, "scale": 0.62, "color": Color(0.55, 0.6, 0.65), "spikes": 4, "style": "fang", "gear": {}},
	"pip": {"name": "PIP", "mass": 0.85, "drain": 1.90, "spin": 72.0, "drive": 1.2, "scale": 1.0, "color": Color(0.45, 0.75, 0.4), "spikes": 5, "style": "hook", "gear": {}},
	"gunner": {"name": "GUNNER", "mass": 0.8, "drain": 1.90, "spin": 72.0, "drive": 1.0, "scale": 0.95, "color": Color(0.85, 0.75, 0.3), "spikes": 5, "style": "fang", "gear": {"rapid": 1}},
	"bomber": {"name": "BOMBER", "mass": 1.0, "drain": 1.80, "spin": 76.0, "drive": 0.8, "scale": 1.0, "color": Color(0.9, 0.45, 0.6), "spikes": 6, "style": "round", "gear": {"missiles": 1}},
	"bram": {"name": "BRAM", "mass": 1.5, "drain": 1.50, "spin": 80.0, "drive": 0.3, "scale": 1.15, "color": Color(0.4, 0.55, 0.85), "spikes": 7, "style": "round", "gear": {"guard": 1}},
	"okko": {"name": "OKKO", "mass": 1.0, "drain": 1.70, "spin": 80.0, "drive": 0.6, "scale": 1.0, "color": Color(0.7, 0.4, 0.8), "spikes": 6, "style": "hook", "gear": {"laser": 1}},
	"vex": {"name": "VEX", "mass": 0.8, "drain": 2.00, "spin": 78.0, "drive": 3.0, "scale": 0.95, "color": Color(0.3, 0.75, 0.75), "spikes": 3, "style": "fang", "gear": {"blades": 2}},
	"miner": {"name": "MINER", "mass": 0.9, "drain": 1.80, "spin": 75.0, "drive": 2.4, "scale": 0.95, "color": Color(0.6, 0.45, 0.3), "spikes": 5, "style": "round", "gear": {"mines": 1}},
	"raz": {"name": "RAZ", "mass": 2.0, "drain": 1.30, "spin": 120.0, "drive": 0.8, "scale": 1.45, "color": Color(0.85, 0.25, 0.25), "spikes": 7, "style": "hook", "gear": {"missiles": 2, "laser": 1, "guard": 1}},
}

## The run, in order: fights (whose tops), shops, the boss at the end.
const RUN := [
	{"kind": "fight", "foes": ["pip"]},
	{"kind": "fight", "foes": ["mini", "mini", "mini"]},
	{"kind": "fight", "foes": ["gunner"]},
	{"kind": "shop"},
	{"kind": "fight", "foes": ["mini", "mini", "mini", "mini", "mini"]},
	{"kind": "fight", "foes": ["bram", "miner"]},
	{"kind": "fight", "foes": ["okko"]},
	{"kind": "shop"},
	{"kind": "fight", "foes": ["vex", "bomber"]},
	{"kind": "fight", "foes": ["gunner", "mini", "mini", "mini", "mini"]},
	{"kind": "shop"},
	{"kind": "boss", "foes": ["raz"]},
]

## Gold for a fight won: a base and some for each top in it.
const GOLD := {"base": 6, "each": 2}
## The shop's prices.
const PRICES := {"gear": 14, "upgrade": 10, "stat": 9, "slot": 15, "heart": 8}


## The bowl's height at r from its middle.
static func bowl_height(r: float) -> float:
	return BOWL_K * minf(r, ARENA_R) * minf(r, ARENA_R)


# ── SWARM: steer your top through waves of tops ──────────────────────────────
## You steer (drag: a stick); spin is your health (only hits take it). Your
## gear fires by itself. Tops come at you in waves; knock them down or into
## the pits for experience and a little spin back. Level up: pick one of
## three - new gear, gear up a level, or a stacking boost. At BOSS_AT the
## boss comes; beat it and you've won.
const SWARM := {
	"spin": 80.0,  # your most spin (your health) to start
	"steer": 7.0,  # how hard you steer (m/s a second)
	"stick": 26.0,  # px of drag for full steer
	"charge": 0.45,  # your gear's charge times, x this (it fires a lot)
	"slots": 4,  # gear at most
	"pit": 0.35,  # falling in a pit costs this much of your most spin (you're dropped back in)
	"boss_at": 300.0,
	"most": 36,  # tops at most at once
	"slope": 0.4,  # how hard the hills pull the tops (x gravity)
	"xp": [4, 3],  # experience for level 2, then this much more each level
}
## Their tops: look, how fast they come at you (chase), experience for one;
## harmless ones don't take your spin when they bump into you.
const SWARM_FOES := {
	"mini": {"name": "MINI", "mass": 0.45, "drain": 0.0, "spin": 16.0, "drive": 0.0, "scale": 0.6, "color": Color(0.55, 0.6, 0.65), "spikes": 4, "style": "fang", "gear": {}, "chase": 3.2, "xp": 1, "harmless": true},
	"brute": {"name": "BRUTE", "mass": 1.3, "drain": 0.0, "spin": 45.0, "drive": 0.0, "scale": 1.05, "color": Color(0.45, 0.75, 0.4), "spikes": 6, "style": "round", "gear": {}, "chase": 2.4, "xp": 4},
	"gunner": {"name": "GUNNER", "mass": 0.8, "drain": 0.0, "spin": 30.0, "drive": 0.0, "scale": 0.9, "color": Color(0.85, 0.75, 0.3), "spikes": 5, "style": "fang", "gear": {"rapid": 1}, "chase": 2.0, "xp": 5},
	"bomber": {"name": "BOMBER", "mass": 1.0, "drain": 0.0, "spin": 35.0, "drive": 0.0, "scale": 1.0, "color": Color(0.9, 0.45, 0.6), "spikes": 6, "style": "round", "gear": {"missiles": 1}, "chase": 1.8, "xp": 6},
	"raz": {"name": "RAZ", "mass": 2.6, "drain": 0.0, "spin": 320.0, "drive": 0.0, "scale": 1.6, "color": Color(0.85, 0.25, 0.25), "spikes": 7, "style": "hook", "gear": {"missiles": 2, "laser": 1}, "chase": 2.6, "xp": 0},
}
## When each comes: from (seconds in), one every (seconds) - minis come in
## more at once as time goes on.
const SWARM_WAVES := {
	"mini": [0.0, 1.3],
	"brute": [50.0, 14.0],
	"gunner": [100.0, 18.0],
	"bomber": [160.0, 22.0],
}
## What you can start with (your first gear).
const SWARM_STARTS := WEAPONS  # (three of them, picked at random, offered)
## Boosts that stack (up to 5 each): what each one adds.
const SWARM_BOOSTS := {
	"power": {"name": "POWER", "line": "HITS HARDER", "each": 0.15, "show": "+%d%% HITS"},
	"heavy": {"name": "HEAVY", "line": "HEAVIER: KNOCKS HARDER", "each": 0.15, "show": "+%d%% WEIGHT"},
	"speed": {"name": "SPEED", "line": "STEERS FASTER", "each": 0.12, "show": "+%d%% STEER"},
	"spin": {"name": "MAX SPIN", "line": "MORE SPIN (HEALTH)", "each": 15.0, "show": "+%d SPIN"},
	"quick": {"name": "QUICK", "line": "GEAR READY SOONER", "each": 0.1, "show": "-%d%% CHARGE"},
	"leech": {"name": "LEECH", "line": "SPIN BACK FOR EACH KNOCKOUT", "each": 1.0, "show": "+%d PER KO"},
}
const BOOST_MAX := 5
## What gear does, said for SWARM where it differs.
const SWARM_LINES := {"laser": "A BEAM. HITS ALL IN ITS LINE", "missiles": "LOBBED. BLASTS AN AREA"}


# ── THE PIT: betting on tops ─────────────────────────────────────────────────
## You're a kid with a bit of money: each day ALLOWANCE more. Each day a card
## of fights (duels, then a free-for-all) between tops from the roster; bet on
## one, watch. The odds come from their records; win and you get your bet x
## the odds. Get to GOAL.
const PIT := {
	"start": 100,
	"allowance": 20,
	"goal": 1000000,
	"roster": 24,
	"history": 120,  # made-up fights before day 1 (so they've records)
	"between": 14,  # fights nobody watched, between days
	"duels": 3,  # (the powered league's card: then a free-for-all; the basic league: BASIC_DUELS)
	"basic_duels": 4,
	"speed": [2, 4],  # fights play at this many times (normal, fast)
	"pull": [0.5, 0.15],  # a pull to the middle (m/s a second), growing this much a second (so tops always meet)
	"ffa": [4, 6],  # tops in the free-for-all
	"cut": 0.1,  # the bookie's
	"elo_k": 40.0,
	"budget": [1.4, 2.6],  # a top's build: the share of size, blades, length, thickness it gets (of 4)
	"time": 45.0,  # a fight past this goes to the one spinning fastest
}
## The leagues (each a place in town): WOOD and METAL - plain tops of that,
## no weapons, duels; POWERED - weapons and gear, duels and a free-for-all
## (to get in: a deposit, once). Each league's on once a day.
const LEAGUES := {
	"wood": {"name": "WOOD LEAGUE", "line": "PLAIN WOODEN TOPS. DUELS.", "material": "wood", "deposit": 0},
	"metal": {"name": "METAL LEAGUE", "line": "PLAIN METAL TOPS. DUELS.", "material": "metal", "deposit": 0},
	"powered": {"name": "POWERED LEAGUE", "line": "WEAPONS AND GEAR. DUELS AND A FREE-FOR-ALL.", "material": "", "deposit": 300},
}
## POWERED tops are robots: a torso on the hub, with slots - two arms, two
## shoulders, a back. Every slot's filled (levels 1-3). The spinner's all the
## same size; the blades still differ.
const POWERED_SIZE := 1.05
const ROBOT_SLOTS := {"arm_l": "arm", "arm_r": "arm", "sh_l": "shoulder", "sh_r": "shoulder", "back": "back"}
const ROBOT_FOR := {"arm": ["rapid", "laser", "rockets", "axe", "fist", "spear"], "shoulder": ["missiles"], "back": ["back_missile"]}
const ROBOT_WEIGHT := 0.12  # the torso
## What each part does (levels 1-3). kind: shot (bullets), beam, rocket
## (flies straight, blows up), lob (arcs over, blows up), melee (swings at
## what's in reach). ammo: [shots, weight each] (none: no limit). recoil:
## pushed back; spin: spin it costs. weight: the part itself.
const ROBOT_PARTS := {
	"rapid": {"name": "RAPID", "kind": "shot", "charge": [1.6, 1.4, 1.2], "hit": [3.0, 3.5, 4.0], "shots": [1, 2, 2], "speed": 14.0, "push": 0.6,
		"ammo": [40, 0.004], "recoil": 0.12, "spin": 0.25, "weight": 0.04},
	"laser": {"name": "LASER", "kind": "beam", "charge": [10.0, 8.8, 7.6], "hit": [14.0, 18.0, 22.0], "width": 0.3, "warn": 0.6, "push": 1.2,
		"recoil": 0.5, "spin": 3.0, "weight": 0.05},
	"rockets": {"name": "ROCKETS", "kind": "rocket", "charge": [2.8, 2.4, 2.0], "hit": [5.0, 6.0, 7.0], "blast": [0.7, 0.8, 0.9], "speed": 9.0, "push": 1.6,
		"ammo": [8, 0.02], "recoil": 0.3, "spin": 0.8, "weight": 0.04},
	"axe": {"name": "AXE", "kind": "melee", "charge": [2.4, 2.1, 1.8], "hit": [9.0, 11.0, 13.0], "reach": 0.45, "push": 4.0,
		"recoil": 0.2, "spin": 1.2, "weight": 0.06},
	"fist": {"name": "FIST", "kind": "melee", "charge": [0.9, 0.8, 0.7], "hit": [3.0, 3.5, 4.0], "reach": 0.3, "push": 1.2,
		"recoil": 0.1, "spin": 0.3, "weight": 0.03},
	"spear": {"name": "SPEAR", "kind": "melee", "charge": [1.6, 1.4, 1.2], "hit": [5.0, 6.0, 7.0], "reach": 0.9, "push": 2.0,
		"recoil": 0.15, "spin": 0.6, "weight": 0.04},
	"punch": {"name": "PUNCH", "kind": "melee", "charge": [1.4], "hit": [1.5], "reach": 0.25, "push": 0.6,
		"recoil": 0.05, "spin": 0.2, "weight": 0.0},  # (an empty arm)
	"missiles": {"name": "MISSILES", "kind": "lob", "charge": [8.0, 7.0, 6.0], "hit": [12.0, 15.0, 18.0], "blast": [1.6, 1.8, 2.0], "chase": 1.5,
		"flight": 1.1, "push": 3.6, "ammo": [2, 0.08], "recoil": 0.6, "spin": 2.0, "weight": 0.05},
	"back_missile": {"name": "BACK MISSILE", "kind": "lob", "charge": [6.0, 5.5, 5.0], "hit": [22.0, 26.0, 30.0], "blast": [2.2, 2.4, 2.6], "lead": true,
		"flight": 1.5, "push": 5.0, "ammo": [1, 0.15], "recoil": 0.9, "spin": 2.5, "weight": 0.03},
	# ROBOT PIT: heads, back gear, specialised equipment (kind passive: does
	# something just by being there; boost: a burst of movement; shield: blocks shots from the front)
	"sensor": {"name": "SENSOR HEAD", "kind": "passive", "aim": [0.6, 0.5, 0.4], "lead": [2.0, 2.5, 3.0], "weight": 0.03},
	"radar": {"name": "RADAR HEAD", "kind": "passive", "chase": [2.0, 2.5, 3.0], "weight": 0.04},
	"laser_eye": {"name": "LASER EYE", "kind": "beam", "charge": [7.0, 6.2, 5.4], "hit": [6.0, 8.0, 10.0], "warn": 0.4, "push": 0.6,
		"recoil": 0.2, "spin": 1.0, "weight": 0.03},
	"armour": {"name": "ARMOUR HEAD", "kind": "passive", "guard": [0.1, 0.15, 0.2], "weight": 0.08},
	"power_bank": {"name": "POWER BANK", "kind": "passive", "spin_up": [0.12, 0.18, 0.24], "weight": 0.08},
	"booster": {"name": "BOOSTER", "kind": "boost", "charge": [4.0, 3.5, 3.0], "speed": [4.5, 5.2, 6.0], "spin": 1.5, "recoil": 0.0, "weight": 0.05},
	"ammo_bank": {"name": "AMMO BANK", "kind": "passive", "more": [0.5, 0.75, 1.0], "weight": 0.06},
	"homing_ammo": {"name": "HOMING AMMO", "kind": "passive", "turn": [2.5, 3.2, 4.0], "weight": 0.03},
	"piercing_ammo": {"name": "PIERCING AMMO", "kind": "passive", "weight": 0.03},
	"shield": {"name": "SHIELD", "kind": "shield", "cone": [0.55, 0.45, 0.35], "weight": 0.06},
}


## ROBOT PIT: two leagues, both robots. ELECTRIC: where you start (parts at
## levels 1-2); NUCLEAR: the big league (levels 2-3, more room for parts,
## more spin; a deposit to get in). glow: the reactor in the chest.
const ROBO_LEAGUES := {
	"electric": {"name": "ELECTRIC LEAGUE", "line": "ROBOT TOPS. DUELS AND A FREE-FOR-ALL.", "material": "", "deposit": 0,
		"levels": [1, 2], "cap": 0, "spin": 1.0, "glow": Color(0.4, 0.75, 1.0)},
	"nuclear": {"name": "NUCLEAR LEAGUE", "line": "BIGGER, STRONGER ROBOTS. A DEPOSIT TO GET IN.", "material": "", "deposit": 300,
		"levels": [2, 3], "cap": 6, "spin": 1.2, "glow": Color(0.5, 1.0, 0.35)},
}
## Frames: the slots a robot has, and how many points of parts it can carry
## (cap). Slot names: arm_*, sh_*, back*, head*.
const FRAMES := {
	"standard": {"name": "STANDARD", "slots": ["arm_l", "arm_r", "sh_l", "sh_r", "back", "head"], "cap": 15, "weight": 0.12},
	"four_arm": {"name": "FOUR-ARM", "slots": ["arm_l", "arm_r", "arm_l2", "arm_r2", "back", "head"], "cap": 15, "weight": 0.13},
	"gunner": {"name": "GUNNER", "slots": ["arm_l", "arm_r", "sh_l", "sh_r", "sh_l2", "sh_r2", "head"], "cap": 17, "weight": 0.13},
	"twin_head": {"name": "TWIN-HEAD", "slots": ["arm_l", "arm_r", "back", "head", "head2"], "cap": 13, "weight": 0.12},
	"no_arms": {"name": "NO-ARMS", "slots": ["back", "back2", "back3", "head"], "cap": 12, "weight": 0.1},
}
## What fits where (ROBOT PIT): weapons, and the specialised equipment any
## slot but a head can take instead.
const ROBO_FOR := {
	"arm": ["rapid", "laser", "rockets", "axe", "fist", "spear", "shield", "homing_ammo", "piercing_ammo"],
	"shoulder": ["missiles", "homing_ammo", "piercing_ammo"],
	"back": ["back_missile", "power_bank", "booster", "ammo_bank", "homing_ammo", "piercing_ammo"],
	"head": ["sensor", "radar", "laser_eye", "armour"],
}
## Each part's points (a frame's cap): +1 a level past the first.
const ROBO_COST := {"rapid": 2, "laser": 3, "rockets": 2, "axe": 2, "fist": 1, "spear": 2, "shield": 2, "missiles": 3,
	"back_missile": 3, "power_bank": 2, "booster": 2, "ammo_bank": 2, "homing_ammo": 2, "piercing_ammo": 2,
	"sensor": 2, "radar": 2, "laser_eye": 3, "armour": 2}


static func league(id: String) -> Dictionary:
	return LEAGUES[id] if LEAGUES.has(id) else ROBO_LEAGUES[id]


## Whether a league's tops are robots / carry weapons.
static func armed(id: String) -> bool:
	return id == "powered" or ROBO_LEAGUES.has(id)


## A slot's kind, from its name.
static func slot_kind(slot: String) -> String:
	if slot.begins_with("arm"):
		return "arm"
	if slot.begins_with("sh"):
		return "shoulder"
	if slot.begins_with("head"):
		return "head"
	return "back" if slot.begins_with("back") else ""


static func part_cost(id: String, level: int) -> int:
	return int(ROBO_COST.get(id, 2)) + level - 1


static func part_val(id: String, key: String, level: int) -> float:
	var g: Variant = ROBOT_PARTS[id][key]
	if typeof(g) == TYPE_ARRAY:
		return g[clampi(level, 1, g.size()) - 1]
	return g


## The most you can bet: more as you win bets (wins, the most).
const TESTING_MONEY := 100000  # testing mode (settings): what you start THE PIT with
const BET_CAPS := [[0, 20], [3, 50], [8, 100], [15, 250], [25, 1000], [40, 5000], [60, 25000], [90, 1000000000]]
## What a basic top's made of: its colour, and what it does to it - weight,
## how hard it hits, how much of a hit it shrugs off.
const MATERIALS := {
	"wood": {"name": "WOOD", "color": Color(0.62, 0.42, 0.24), "mass": 0.8, "atk": 1.0, "guard": 0.05},
	"metal": {"name": "METAL", "color": Color(0.72, 0.74, 0.8), "mass": 1.3, "atk": 1.15, "guard": 0.0},
}
## Owners: they launch the tops. STRENGTH: how hard (big shoulders, thick
## arms); NERVE: how steadily (a headband and a frown - or sweat and a wobbly
## mouth).
const OWNER_FIRST := ["BIG", "LITTLE", "OLD", "YOUNG", "MAD", "LUCKY", "SLOW", "QUICK", "AUNTIE", "UNCLE", "COUSIN", "DOC"]
const OWNER_NAME := ["SAL", "MO", "JUNE", "DEV", "RITA", "OZ", "NED", "LOU", "KAT", "BO", "TESS", "RAY", "IKE", "MAE", "GUS", "VI"]
const SKINS := [Color(0.98, 0.84, 0.7), Color(0.9, 0.7, 0.52), Color(0.72, 0.5, 0.34), Color(0.5, 0.33, 0.22), Color(0.36, 0.24, 0.16)]
const HAIRS := [Color(0.12, 0.1, 0.08), Color(0.4, 0.25, 0.12), Color(0.85, 0.7, 0.35), Color(0.7, 0.3, 0.15), Color(0.85, 0.85, 0.85)]
