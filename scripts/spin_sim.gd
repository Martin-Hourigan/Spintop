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
## Last one spinning wins.

const R := 82.0  # the pit's radius (px)
const MOAT := 14.0  # the moat round it (then the cage, then the crowd)
const PULL := 0.55  # the slope: towards the middle, per px out
const DRAG := 0.55
const OUT_SPEED := 70.0  # over the edge faster than this: out
const TIME := 45.0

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
		})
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
