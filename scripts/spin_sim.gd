extends RefCounted
## A SPIN CITY fight, in 2D (seen from above): a round pit that slopes to
## the middle; the tops drop in round its edge and go - each its own way
## (brutes charge, cowards keep away, the lazy drift, show-offs dash, wobblers
## wobble, the steady just spin). They clash (spikes hit harder, heavy ones
## shove, spinning opposite ways they grind), knock each other over the edge
## or spin down and topple. Three ways out: knocked over the edge - it drops
## whole into the moat round the pit; battered till it can't take any more -
## it SHATTERS into its parts (body shards, its cap, its tip, its spikes);
## run out of spin - it topples over. Now and then something daft happens (a pigeon
## wanders in, someone sneezes, a coin's thrown). A commentator calls it.
## Last one spinning wins. Each is a robot on its top: arms holding guns or
## melee weapons, missile pods on its shoulders, a big missile on its back -
## turning to face the nearest, shooting at it, swinging at anything in reach.

const R := 82.0  # the pit's radius (px)
const MOAT := 14.0  # the moat round it (then the cage, then the crowd)
const PULL := 0.55  # the slope: towards the middle, per px out
const DRAG := 0.55
const OUT_SPEED := 70.0  # over the edge faster than this: out
const TIME := 45.0
const Data = preload("res://scripts/data.gd")
const S := R / Data.ARENA_R  # THE PIT's sizes (metres) to the pit here (px)
const ROBOT_K := 1.15  # the robot, against the top's size
## Where each slot sits on the robot (top's radii; x: to its right, y: back
## from its front): the hands, the shoulder pods, the back.
const MOUNT := {"arm_l": Vector2(-0.75, -0.55), "arm_r": Vector2(0.75, -0.55), "sh_l": Vector2(-0.55, 0.0),
	"sh_r": Vector2(0.55, 0.0), "back": Vector2(0.0, 0.6)}

var rng := RandomNumberGenerator.new()
var tops: Array = []  # {e, p, v, spin, max_spin, hp, max_hp, r, reach, m, angle, state (in, out, down, broken), fly, lean, look, dash, drop}
var pieces: Array = []  # what's left of the ones that shattered: {kind, p, v, a, av, col, size, moat}
var t := 0.0
var lines: Array = []  # the commentary: [text, age]
var sparks: Array = []  # [p, v, life]
var pigeon := {}  # {p, v, life}
var coin := {}  # {p, v, life}
var ended := false
var winner := -1  # a place in tops (-1: nobody)
var _next_event := 8.0
var _said := {}  # what's been said about whom (not every frame)
var _pair_wait := {}
var shots: Array = []  # bullets and rockets: {p, v, owner, hit, push, blast, life}
var lobs: Array = []  # missiles: {a, to, p, z, t, flight, owner, target, chase, hit, blast, push, big}
var beams: Array = []  # lasers firing: [from, to, life]
var blasts: Array = []  # explosions: [p, radius, life]


func setup(entries: Array, seed_value: int) -> void:
	rng.seed = seed_value
	tops.clear()
	var n := entries.size()
	var turn := rng.randf() * TAU
	for i in n:
		var e: Dictionary = entries[i]
		var a := turn + TAU * i / n
		var r: float = e.r
		var max_spin: float = 100.0 * e.stamina
		var launched := rng.randf_range(0.75, 1.0) * max_spin
		var max_hp: float = 45.0 + 35.0 * e.weight  # how much it takes (the heavy ones, more)
		tops.append({
			"e": e, "p": Vector2(cos(a), sin(a)) * (R - 18.0), "v": Vector2(-sin(a), cos(a)) * 40.0 * e.dir - Vector2(cos(a), sin(a)) * 10.0,
			"spin": launched, "max_spin": max_spin, "hp": max_hp, "max_hp": max_hp, "drop": Vector2.ZERO, "r": r, "reach": r + e.spike_len * minf(1.0, e.spikes / 3.0),
			"m": (r / 12.0) * (r / 12.0) * e.weight, "angle": rng.randf() * TAU, "state": "in", "fly": 0.0,
			"lean": 0.0, "look": Vector2.RIGHT, "dash": rng.randf_range(1.0, 3.0), "z": 0.0,
			"robot": e.get("robot", {}), "face": a + PI, "charge": {}, "ammo": {}, "swing": {}, "warn": {},
		})
		var o: Dictionary = tops[-1]
		for slot in slots_of(o):
			o.charge[slot] = pv(o, slot, "charge") * rng.randf_range(0.4, 0.8)
			if Data.ROBOT_PARTS[part(o, slot)].has("ammo"):
				o.ammo[slot] = int(Data.ROBOT_PARTS[part(o, slot)].ammo[0])
	say("AND THEY'RE SPINNING!")


func say(s: String) -> void:
	lines.append([s, 0.0])
	while lines.size() > 4:
		lines.pop_front()


func alive() -> Array:
	return tops.filter(func(o): return o.state == "in")


func step(dt: float) -> void:
	if ended:  # (the ones knocked out still drop, the pieces still skid)
		_fallen(dt)
		_fx(dt)
		return
	t += dt
	for k in 4:
		_physics(dt / 4.0)
	_robots(dt)
	_shots(dt)
	_mishaps(dt)
	_fx(dt)
	var left := alive()
	if left.size() <= 1 or t >= TIME:
		ended = true
		if left.is_empty():
			winner = -1
			say("NOBODY'S LEFT SPINNING! A DRAW!")
		else:
			var best = left[0]
			for o in left:
				if o.spin > best.spin:
					best = o
			winner = tops.find(best)
			say("%s WINS!" % best.e.name if left.size() == 1 else "TIME! %s SPINS LONGEST!" % best.e.name)


## The ones out of it: dropping into the moat; the pieces of the shattered
## skidding to a stop (over the edge: into the moat too).
func _fallen(h: float) -> void:
	for o in tops:
		if o.state == "out":
			o.fly += h
			o.p = o.p.lerp(o.drop, minf(1.0, h * 10.0))
			o.angle += h * 4.0 * maxf(0.0, 1.0 - o.fly * 2.0)
	for pc in pieces:
		if pc.moat:
			continue
		pc.p += pc.v * h
		pc.v *= exp(-2.8 * h)
		pc.a += pc.av * h
		pc.av *= exp(-2.0 * h)
		if pc.p.length() > R:
			pc.moat = true
			pc.p = pc.p.normalized() * (R + rng.randf_range(2.0, MOAT - 2.0))


## Battered past what it can take: in bits - its body in shards, its cap,
## its tip, its spikes.
func _shatter(o: Dictionary, away: Vector2) -> void:
	o.state = "broken"
	var base: Vector2 = o.v * 0.4 + away * 30.0
	var col := Color(o.e.color)
	for k in 4:
		var a: float = o.angle + TAU * k / 4.0
		pieces.append({"kind": "shard", "p": o.p + Vector2(cos(a), sin(a)) * o.r * 0.4, "v": base + Vector2(cos(a), sin(a)) * rng.randf_range(40, 100),
			"a": a, "av": rng.randf_range(-12, 12), "col": col, "size": o.r, "moat": false})
	pieces.append({"kind": "cap", "p": o.p, "v": base + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(20, 60),
		"a": 0.0, "av": rng.randf_range(-6, 6), "col": col, "size": o.r * 0.45, "moat": false})
	pieces.append({"kind": "tip", "p": o.p, "v": base + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(50, 120),
		"a": 0.0, "av": rng.randf_range(-20, 20), "col": col.darkened(0.5), "size": 2.5, "moat": false})
	for k in mini(o.e.spikes, 6):
		var a2: float = o.angle + TAU * k / maxf(1.0, o.e.spikes)
		pieces.append({"kind": "spike", "p": o.p + Vector2(cos(a2), sin(a2)) * o.r, "v": base + Vector2(cos(a2), sin(a2)) * rng.randf_range(60, 130),
			"a": a2, "av": rng.randf_range(-25, 25), "col": col.darkened(0.35), "size": o.e.spike_len + 2.0, "moat": false})
	for slot in o.robot:  # its robot's parts: its weapons fly off too
		pieces.append({"kind": "part", "id": o.robot[slot][0], "p": o.p, "v": base + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(40, 110),
			"a": rng.randf() * TAU, "av": rng.randf_range(-15, 15), "col": Color(o.e.color2), "size": 4.0, "moat": false})
	for k in 14:
		sparks.append([o.p, Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(40, 120), rng.randf_range(0.3, 0.6)])
	say(_pick(["%s SMASHES TO BITS!", "%s FALLS APART!", "PIECES OF %s EVERYWHERE!"]) % o.e.name)


func _physics(h: float) -> void:
	_fallen(h)
	for o in tops:
		if o.state == "out" or o.state == "broken":
			continue
		if o.state == "down":
			o.v *= exp(-4.0 * h)
			o.p += o.v * h
			continue
		var frac: float = o.spin / o.max_spin
		var acc: Vector2 = -o.p * PULL  # the slope
		var near = _nearest(o)
		match o.e.trait:
			"brute":  # straight at the nearest
				if near != null:
					acc += (near.p - o.p).normalized() * 55.0 * frac
			"coward":  # away from the nearest, when it's close
				if near != null and near.p.distance_to(o.p) < 70.0:
					acc -= (near.p - o.p).normalized() * 45.0 * frac
			"lazy":
				acc *= 0.6
			"showoff":  # now and then, a dash
				o.dash -= h
				if o.dash <= 0.0:
					o.dash = rng.randf_range(1.5, 3.5)
					o.v += Vector2.RIGHT.rotated(rng.randf() * TAU) * 70.0
			"wobbler":
				acc += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 90.0
			"steady":
				acc += Vector2(-o.p.y, o.p.x).normalized() * 12.0 * o.e.dir  # round and round
		if frac < 0.25:  # slow: it wobbles about
			acc += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (0.25 - frac) * 260.0
		o.v += acc * h
		o.v *= exp(-DRAG * o.e.grip * h)
		o.p += o.v * h
		o.spin -= (2.2 / o.e.stamina + o.v.length() * 0.01) * h * (1.4 if o.e.trait == "showoff" else 1.0)
		o.angle += minf(o.spin * 0.25, 22.0) * h * o.e.dir
		o.lean = pow(1.0 - frac, 2.0) * 0.6
		if o.v.length() > 5.0:
			o.look = o.look.lerp(o.v.normalized(), h * 6.0).normalized()
		if o.spin <= 0.0:
			o.spin = 0.0
			o.state = "down"
			say(_pick(["%s TOPPLES OVER. GOODNIGHT!", "%s HAS RUN OUT OF SPIN.", "%s FALLS ASLEEP ON THE JOB."]) % o.e.name)
			continue
		# the edge: over it fast - out; else it bounces back
		var d: float = o.p.length()
		if d > R - o.r:
			var n: Vector2 = o.p / d
			var out: float = o.v.dot(n)
			if out > OUT_SPEED:  # over the edge: down into the moat
				o.state = "out"
				o.drop = n * (R + MOAT * 0.5)
				say(_pick(["%s IS OUT OF THE PIT!", "%s TUMBLES INTO THE MOAT!", "SPLOSH! %s'S IN THE MOAT!"]) % o.e.name)
				continue
			o.p = n * (R - o.r)
			if out > 0.0:
				o.v -= n * out * 1.6
			if out > OUT_SPEED * 0.6 and _once(o, "edge", 3.0):
				say("%s TEETERS ON THE EDGE!" % o.e.name)
	for key in _pair_wait.keys():
		_pair_wait[key] -= h
		if _pair_wait[key] <= 0.0:
			_pair_wait.erase(key)
	var all := alive()
	for i in all.size():
		for j in range(i + 1, all.size()):
			_clash(all[i], all[j])
	for thing in [pigeon, coin]:  # what's wandered / been thrown in: it shoves them
		if thing.is_empty():
			continue
		for o in all:
			var dd: Vector2 = o.p - thing.p
			if dd.length() < o.r + 5.0 and dd.length() > 0.01:
				o.v += dd.normalized() * 40.0
				o.spin -= 2.0


func _clash(a: Dictionary, b: Dictionary) -> void:
	var d: Vector2 = b.p - a.p
	var dist := d.length()
	var touch: float = a.reach + b.reach
	if dist >= touch or dist < 0.01:
		return
	var n := d / dist
	var push := touch - dist
	a.p -= n * push * b.m / (a.m + b.m)
	b.p += n * push * a.m / (a.m + b.m)
	var closing: float = (a.v - b.v).dot(n)
	var key := "%d:%d" % [tops.find(a), tops.find(b)]
	if closing <= 0.0 or _pair_wait.has(key):
		return
	_pair_wait[key] = 0.1
	var j: float = 1.8 * closing / (1.0 / a.m + 1.0 / b.m)
	a.v -= n * j / a.m
	b.v += n * j / b.m
	# their spins: thrown apart harder with spikes and spin; opposite spins grind (spin lost both ways)
	var grind: float = 1.3 if a.e.dir != b.e.dir else 1.0
	var spike_a: float = 1.0 + a.e.spikes * 0.08 * minf(1.0, a.e.spike_len / 4.0)
	var spike_b: float = 1.0 + b.e.spikes * 0.08 * minf(1.0, b.e.spike_len / 4.0)
	var kick_a: float = (25.0 + 55.0 * b.spin / b.max_spin) * b.e.atk * spike_b / a.m
	var kick_b: float = (25.0 + 55.0 * a.spin / a.max_spin) * a.e.atk * spike_a / b.m
	a.v -= n * kick_a
	b.v += n * kick_b
	var side := Vector2(-n.y, n.x)  # each carried along the way the other's spinning
	a.v += side * b.e.dir * 15.0 * b.spin / b.max_spin
	b.v -= side * a.e.dir * 15.0 * a.spin / a.max_spin
	var hard := closing * 0.05 + (kick_a + kick_b) * 0.02
	a.spin -= 0.6 * (2.0 + hard * 2.0) * b.e.atk * spike_b * grind * sqrt(b.m / a.m)
	b.spin -= 0.6 * (2.0 + hard * 2.0) * a.e.atk * spike_a * grind * sqrt(a.m / b.m)
	var at: Vector2 = (a.p + b.p) * 0.5
	# and it does damage: battered past what it can take, it shatters
	a.hp -= (2.0 + hard * 2.0) * b.e.atk * spike_b * grind * sqrt(b.m / a.m)
	b.hp -= (2.0 + hard * 2.0) * a.e.atk * spike_a * grind * sqrt(a.m / b.m)
	if a.hp <= 0.0:
		_shatter(a, -n)
	if b.hp <= 0.0:
		_shatter(b, n)
	for k in clampi(int(hard * 3.0), 3, 12):
		sparks.append([at, Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(30, 90), rng.randf_range(0.2, 0.45)])
	if hard > 2.5 and _once(a, "slam", 2.5):
		var big = a if a.m >= b.m else b
		var small = b if big == a else a
		say(_pick(["%s SLAMS INTO %s!", "%s SENDS %s FLYING!", "WHAM! %s CLOBBERS %s!"]) % [big.e.name, small.e.name])


# ── The robots ───────────────────────────────────────────────────────────────

## Its slots (an empty arm still punches).
func slots_of(o: Dictionary) -> Array:
	if o.robot.is_empty():
		return []
	var out: Array = o.robot.keys()
	for arm in ["arm_l", "arm_r"]:
		if not arm in out:
			out.append(arm)
	return out


func part(o: Dictionary, slot: String) -> String:
	return o.robot[slot][0] if o.robot.has(slot) else "punch"


func pv(o: Dictionary, slot: String, key: String) -> float:
	return Data.part_val(part(o, slot), key, int(o.robot[slot][1]) if o.robot.has(slot) else 1)


## Where a slot is in the pit (fwd: further out along where it faces).
func mount(o: Dictionary, slot: String, fwd := 0.0) -> Vector2:
	var f := Vector2.from_angle(o.face)
	var m: Vector2 = MOUNT[slot]
	return o.p + (f.rotated(PI / 2.0) * m.x - f * (m.y - fwd)) * o.r * ROBOT_K


func _robots(dt: float) -> void:
	for o in tops:
		for slot in o.swing.keys():
			o.swing[slot] = maxf(0.0, o.swing[slot] - dt * 3.0)
	for o in alive():
		if o.robot.is_empty():
			continue
		var near = _nearest(o)
		if near == null:
			continue
		var want: float = (near.p - o.p).angle()
		o.face = rotate_toward(o.face, want, dt * 4.0)
		for slot in slots_of(o):
			o.charge[slot] -= dt
			if o.warn.has(slot):  # a laser about to fire
				o.warn[slot] -= dt
				if o.warn[slot] <= 0.0:
					o.warn.erase(slot)
					_beam(o, slot)
				continue
			if o.charge[slot] > 0.0:
				continue
			var kind: String = Data.ROBOT_PARTS[part(o, slot)].kind
			if kind == "melee":  # swings at anything in reach
				for x in alive():
					if x != o and x.p.distance_to(o.p) - x.r - o.r * ROBOT_K < pv(o, slot, "reach") * S:
						_swing(o, slot, x)
						break
				continue
			if o.ammo.get(slot, 1) <= 0 or absf(angle_difference(o.face, want)) > 0.35:
				continue
			_fire(o, slot, near)


func _swing(o: Dictionary, slot: String, x: Dictionary) -> void:
	o.charge[slot] = pv(o, slot, "charge")
	o.swing[slot] = 1.0
	var dir: Vector2 = (x.p - o.p).normalized()
	x.v += dir * pv(o, slot, "push") * S
	o.spin -= pv(o, slot, "spin")
	var at: Vector2 = x.p - dir * x.r
	for k in 4:
		sparks.append([at, Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(30, 80), rng.randf_range(0.15, 0.3)])
	if part(o, slot) == "axe" and _once(o, "axe", 6.0):
		say(_pick(["%s TAKES AN AXE TO %s!", "CHOP! %s HACKS AT %s!"]) % [o.e.name, x.e.name])
	_hurt(x, pv(o, slot, "hit"), dir)


func _fire(o: Dictionary, slot: String, target: Dictionary) -> void:
	var id := part(o, slot)
	var kind: String = Data.ROBOT_PARTS[id].kind
	o.charge[slot] = pv(o, slot, "charge")
	o.swing[slot] = 1.0
	var f := Vector2.from_angle(o.face)
	if kind == "beam":  # a warning first, then it fires
		o.warn[slot] = pv(o, slot, "warn")
		return
	if o.ammo.has(slot):
		o.ammo[slot] -= 1
	o.v -= f * pv(o, slot, "recoil") * S
	o.spin -= pv(o, slot, "spin")
	match kind:
		"shot", "rocket":
			var n := int(pv(o, slot, "shots")) if kind == "shot" else 1
			for k in n:
				var d := f.rotated(rng.randf_range(-0.08, 0.08))
				shots.append({"p": mount(o, slot, 0.5), "v": d * pv(o, slot, "speed") * S, "owner": o, "hit": pv(o, slot, "hit"),
					"push": pv(o, slot, "push") * S, "blast": pv(o, slot, "blast") * S if kind == "rocket" else 0.0, "life": 1.6})
		"lob":
			var fl := pv(o, slot, "flight")
			var to: Vector2 = target.p
			if Data.ROBOT_PARTS[id].get("lead", false):  # where it's going
				to = target.p + target.v * fl
			var a := mount(o, slot)
			lobs.append({"a": a, "to": to, "p": a, "z": 0.0, "t": 0.0, "flight": fl, "owner": o, "target": target,
				"chase": Data.ROBOT_PARTS[id].get("chase", 0.0) * S, "hit": pv(o, slot, "hit"), "blast": pv(o, slot, "blast") * S,
				"push": pv(o, slot, "push") * S, "big": slot == "back"})
			if slot == "back" and _once(o, "back", 8.0):
				say("%s LAUNCHES ITS BIG MISSILE!" % o.e.name)


func _beam(o: Dictionary, slot: String) -> void:
	var f := Vector2.from_angle(o.face)
	var a := mount(o, slot, 0.5)
	var b := a + f * R * 2.0
	beams.append([a, b, 0.25])
	o.v -= f * pv(o, slot, "recoil") * S
	o.spin -= pv(o, slot, "spin")
	for x in alive():
		if x == o:
			continue
		var q := Geometry2D.get_closest_point_to_segment(x.p, a, b)
		if q.distance_to(x.p) < x.r + pv(o, slot, "width") * S * 0.5:
			x.v += f * pv(o, slot, "push") * S
			if _once(x, "lasered", 5.0):
				say("%s IS LASERED!" % x.e.name)
			_hurt(x, pv(o, slot, "hit"), f)


## Bullets, rockets, missiles on their way; lasers and blasts fading.
func _shots(dt: float) -> void:
	for sh in shots:
		sh.p += sh.v * dt
		sh.life -= dt
		for x in alive():
			if x != sh.owner and x.p.distance_to(sh.p) < x.r + 1.5:
				if sh.blast > 0.0:
					_explode(sh.p, sh.owner, sh.hit, sh.blast, sh.push)
				else:
					x.v += sh.v.normalized() * sh.push
					_hurt(x, sh.hit, sh.v.normalized())
				sh.life = -1.0
				break
		if sh.life <= 0.0 and sh.life > -1.0 and sh.blast > 0.0:
			_explode(sh.p, sh.owner, sh.hit, sh.blast, sh.push)
		if sh.p.length() > R + MOAT:
			sh.life = -1.0
	shots = shots.filter(func(sh): return sh.life > 0.0)
	for m in lobs:
		m.t += dt
		if m.chase > 0.0 and m.target.state == "in":  # (the shoulder ones home, a little)
			m.to = m.to.move_toward(m.target.p, m.chase * dt)
		var k: float = minf(1.0, m.t / m.flight)
		m.p = m.a.lerp(m.to, k)
		m.z = sin(PI * k) * (34.0 if m.big else 24.0)
		if k >= 1.0:
			_explode(m.to, m.owner, m.hit, m.blast, m.push)
	lobs = lobs.filter(func(m): return m.t < m.flight)
	for bm in beams:
		bm[2] -= dt
	beams = beams.filter(func(bm): return bm[2] > 0.0)
	for bl in blasts:
		bl[2] -= dt
	blasts = blasts.filter(func(bl): return bl[2] > 0.0)


func _explode(at: Vector2, owner: Dictionary, hit: float, blast: float, push: float) -> void:
	blasts.append([at, blast, 0.4])
	for k in 8:
		sparks.append([at, Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(30, 100), rng.randf_range(0.2, 0.45)])
	for x in alive():
		if x == owner:
			continue
		var d: Vector2 = x.p - at
		if d.length() < blast + x.r:
			var near := 1.0 - 0.5 * clampf(d.length() / (blast + x.r), 0.0, 1.0)
			var dir := d.normalized() if d.length() > 0.01 else Vector2.RIGHT.rotated(rng.randf() * TAU)
			x.v += dir * push * near
			if hit >= 12.0 and _once(x, "blasted", 4.0):
				say(_pick(["BOOM! %s IS HIT!", "%s CATCHES A MISSILE!", "KABOOM! RIGHT ON %s!"]) % x.e.name)
			_hurt(x, hit * near, dir)


## A hit from a weapon: it takes it off what it can take (and shatters at none).
func _hurt(x: Dictionary, hit: float, dir: Vector2) -> void:
	if x.state != "in":
		return
	x.hp -= hit
	if x.hp <= 0.0:
		_shatter(x, dir)


func _nearest(o: Dictionary):
	var best = null
	var bd := INF
	for x in tops:
		if x != o and x.state == "in":
			var dd: float = x.p.distance_to(o.p)
			if dd < bd:
				bd = dd
				best = x
	return best


## Something daft, now and then; and remarks on what they're doing.
func _mishaps(dt: float) -> void:
	_next_event -= dt
	if _next_event <= 0.0:
		_next_event = rng.randf_range(7.0, 12.0)
		match rng.randi() % 3:
			0:
				var a := rng.randf() * TAU
				pigeon = {"p": Vector2(cos(a), sin(a)) * R, "v": -Vector2(cos(a), sin(a)).rotated(rng.randf_range(-0.4, 0.4)) * 22.0, "life": 9.0}
				say("A PIGEON HAS WANDERED INTO THE PIT!")
			1:
				var left := alive()
				if not left.is_empty():
					var o = left[rng.randi() % left.size()]
					o.v += Vector2.RIGHT.rotated(rng.randf() * TAU) * 60.0
					say("SOMEONE SNEEZES! %s IS STARTLED!" % o.e.name)
			2:
				var a2 := rng.randf() * TAU
				coin = {"p": Vector2(cos(a2), sin(a2)) * (R - 10.0), "v": -Vector2(cos(a2), sin(a2)) * 80.0, "life": 4.0}
				say("A COIN IS THROWN IN FROM THE CROWD!")
	for o in alive():  # their ways
		match o.e.trait:
			"coward":
				var near = _nearest(o)
				if near != null and near.p.distance_to(o.p) < 50.0 and _once(o, "hide", 8.0):
					say("%s IS TRYING TO HIDE!" % o.e.name)
			"lazy":
				if t > 6.0 and _once(o, "lazy", 12.0):
					say("%s DOESN'T LOOK BOTHERED." % o.e.name)
			"showoff":
				if _once(o, "show", 10.0) and t > 3.0:
					say("%s IS SHOWING OFF!" % o.e.name)
		if o.spin / o.max_spin < 0.2 and _once(o, "wobble", 20.0):
			say("%s IS WOBBLING BADLY!" % o.e.name)


func _once(o: Dictionary, what: String, every: float) -> bool:
	var key: String = o.e.name + what
	if _said.get(key, -INF) > t - every:
		return false
	_said[key] = t
	return true


func _pick(options: Array) -> String:
	return options[rng.randi() % options.size()]


func _fx(dt: float) -> void:
	for s in sparks:
		s[0] += s[1] * dt
		s[2] -= dt
	sparks = sparks.filter(func(s): return s[2] > 0.0)
	for l in lines:
		l[1] += dt
	for thing in ["pigeon", "coin"]:
		var d: Dictionary = get(thing)
		if d.is_empty():
			continue
		d.life -= dt
		d.p += d.v * dt
		if thing == "coin":
			d.v *= exp(-2.5 * dt)
		if d.life <= 0.0 or d.p.length() > R + 20.0:
			set(thing, {})
