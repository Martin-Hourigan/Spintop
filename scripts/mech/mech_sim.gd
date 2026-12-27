extends RefCounted
## MECH ARENA fight: two robots on spinners on a flat round floor. Each has
## HP (its armour) and spin (its power). HP to 0 = broken, spin to 0 =
## toppled; at the time limit the judges go on HP left.

const D = preload("res://scripts/mech/mech_data.gd")


class Bot:
	var name := ""
	var build := {}
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var face := 0.0
	var hp := 100.0
	var hp_max := 100.0
	var spin := 100.0
	var spin_max := 100.0
	var guard := 0.0
	var state := "ok"            # ok / broken / toppled
	var cd := {}                 # slot -> seconds until it can go again
	var ammo := {}               # slot -> rounds left
	var burst := {}              # slot -> shots left in this burst
	var wind := {}               # slot -> seconds until this swing / beam lands
	var aim := {}                # slot -> locked beam direction
	var anim := {}               # slot -> seconds since it last went (for the view)
	var flash := 0.0
	var strafe := 1.0
	var strafe_t := 0.0
	var wall_t := 0.0
	var spin_angle := 0.0

	func facing() -> Vector2:
		return Vector2(cos(face), sin(face))

	func part(slot: String) -> String:
		return build.parts.get(slot, "")

	func has(id: String) -> bool:
		return id in build.parts.values()

	func ok() -> bool:
		return state == "ok"


var bots: Array = []
var shots: Array = []      # {p, v, dmg, owner, blast, turn, pierce, left, kind}
var beams: Array = []      # {from, to, t, owner} (just for the view)
var blasts: Array = []     # {p, r, t}
var hits: Array = []       # {p, t} sparks for the view
var t := 0.0
var done := false
var winner := -1
var how := ""
var rng := RandomNumberGenerator.new()
var _clash_t := 0.0


func setup(a: Dictionary, b: Dictionary, league: String, seed_: int) -> void:
	rng.seed = seed_
	bots = [_make(a, league, Vector2(-2.6, 0.0), 0.0), _make(b, league, Vector2(2.6, 0.0), PI)]
	bots[1].strafe = -1.0


func _make(build: Dictionary, league: String, at: Vector2, face: float) -> Bot:
	var b := Bot.new()
	b.name = build.get("name", "")
	b.build = build
	b.p = at
	b.face = face
	var fr: Dictionary = D.FRAMES[build.frame]
	b.hp_max = fr.hp
	b.hp = b.hp_max
	b.spin_max = D.LEAGUES[league].spin
	var more := 1.0
	for slot in build.parts:
		var id: String = build.parts[slot]
		if id == "":
			continue
		var pd: Dictionary = D.PARTS[id]
		if id == "power_bank":
			b.spin_max += pd.spin
		elif id == "armour":
			b.guard += pd.guard
		elif id == "ammo_bank":
			more += pd.more
	b.spin = b.spin_max
	b.guard = minf(b.guard, 0.5)
	for slot in fr.slots:
		var pd := _pd(b, slot)
		b.cd[slot] = rng.randf_range(0.5, 2.0) if pd.has("cd") else 0.0
		if id_of(b, slot) == "back_missile":
			b.cd[slot] = pd.cd
		if pd.has("ammo"):
			b.ammo[slot] = int(ceil(pd.ammo * more))
		b.anim[slot] = 9.0
	return b


static func id_of(b: Bot, slot: String) -> String:
	var id: String = b.part(slot)
	if id == "" and D.slot_kind(slot) == "arm":
		return "punch"
	return id


func _pd(b: Bot, slot: String) -> Dictionary:
	var id := id_of(b, slot)
	if id == "punch":
		return D.PUNCH
	if id == "":
		return {}
	return D.PARTS[id]


func step(dt: float) -> void:
	if done:
		return
	t += dt
	for i in 2:
		var b: Bot = bots[i]
		var o: Bot = bots[1 - i]
		b.flash = maxf(0.0, b.flash - dt)
		b.spin_angle += dt * (4.0 + 20.0 * b.spin / b.spin_max) if b.ok() else dt * 1.0
		for slot in b.anim:
			b.anim[slot] += dt
		if not b.ok():
			b.v = b.v.move_toward(Vector2.ZERO, 3.0 * dt)
			continue
		_spin_down(b, dt)
		_turn(b, o, dt)
		_drive(b, o, dt)
		_weapons(b, o, dt)
	for b in bots:
		b.p += b.v * dt
		_wall(b, dt)
	_bump(dt)
	_shots_step(dt)
	for list in [beams, blasts, hits]:
		for e in list:
			e.t += dt
	beams = beams.filter(func(e): return e.t < 0.25)
	blasts = blasts.filter(func(e): return e.t < 0.5)
	hits = hits.filter(func(e): return e.t < 0.3)
	_check_end()


func _spin_down(b: Bot, dt: float) -> void:
	b.spin -= D.SPIN_DRAIN * dt
	if b.spin <= 0.0:
		b.spin = 0.0
		b.state = "toppled"


func _turn(b: Bot, o: Bot, dt: float) -> void:
	var want := (o.p - b.p).angle()
	b.face = rotate_toward(b.face, want, D.TURN * dt)


func _melee(b: Bot) -> bool:
	for slot in b.build.parts:
		var id: String = b.build.parts[slot]
		if id != "" and D.PARTS[id].kind == "melee":
			return true
	return false


## Does it still have something to shoot from range?
func _ranged(b: Bot) -> bool:
	for slot in D.FRAMES[b.build.frame].slots:
		var pd := _pd(b, slot)
		var k: String = pd.get("kind", "")
		if k == "beam":
			return true
		if k in ["gun", "rocket"] and b.ammo.get(slot, 0) > 0 and id_of(b, slot) != "back_missile":
			return true
	return false


func _drive(b: Bot, o: Bot, dt: float) -> void:
	var to := o.p - b.p
	var d := to.length()
	var dir := to / maxf(d, 0.001)
	var want := 3.4 if _ranged(b) and not _melee(b) else (2.6 if _ranged(b) else 1.0)
	b.strafe_t -= dt
	if b.strafe_t <= 0.0:
		b.strafe_t = rng.randf_range(2.5, 6.0)
		if rng.randf() < 0.5:
			b.strafe = -b.strafe
	var tangent := Vector2(-dir.y, dir.x) * b.strafe
	var radial := clampf((d - want) / 1.2, -1.0, 1.0)
	var desire := dir * radial + tangent * 0.6
	var r := b.p.length()
	if r > D.ARENA_R - 1.4:  # keep off the wall
		desire -= b.p / r * (r - (D.ARENA_R - 1.4)) * 1.5
	var sf := 0.4 + 0.6 * clampf(b.spin / b.spin_max, 0.0, 1.0)
	if desire.length() > 1.0:
		desire = desire.normalized()
	b.v = b.v.move_toward(desire * D.SPEED * sf, 2.5 * dt)
	# booster
	for slot in b.build.parts:
		if b.build.parts[slot] != "booster":
			continue
		b.cd[slot] -= dt
		if b.cd[slot] > 0.0:
			continue
		var pd: Dictionary = D.PARTS.booster
		var go := Vector2.ZERO
		for s in shots:
			if s.owner != b and s.blast > 0.0 and s.p.distance_to(b.p) < 2.0:
				var away: Vector2 = Vector2(-s.v.y, s.v.x).normalized()
				go = away if away.dot(b.p - s.p) > 0 else -away
				break
		if go == Vector2.ZERO and want <= 1.0 and d > 2.5:
			go = dir
		elif go == Vector2.ZERO and want > 1.0 and d < 1.8:
			go = -dir
		if go != Vector2.ZERO:
			b.v = go * pd.speed
			b.spin -= pd.spin
			b.cd[slot] = pd.cd
			b.anim[slot] = 0.0


func _weapons(b: Bot, o: Bot, dt: float) -> void:
	var to := o.p - b.p
	var d := to.length()
	var lined := b.facing().dot(to / maxf(d, 0.001))
	for slot in D.FRAMES[b.build.frame].slots:
		var pd := _pd(b, slot)
		var k: String = pd.get("kind", "")
		if not k in ["gun", "beam", "rocket", "melee"]:
			continue
		if b.wind.has(slot):  # a swing or beam on its way
			b.wind[slot] -= dt
			if b.wind[slot] <= 0.0:
				b.wind.erase(slot)
				if k == "melee":
					_swing(b, o, slot, pd)
				else:
					_beam(b, o, slot, pd)
			continue
		if b.burst.get(slot, 0) > 0:
			b.cd[slot] -= dt
			if b.cd[slot] <= 0.0:
				_fire(b, o, slot, pd)
				b.burst[slot] -= 1
				b.cd[slot] = pd.gap if b.burst[slot] > 0 else pd.cd
			continue
		b.cd[slot] -= dt
		if b.cd[slot] > 0.0:
			continue
		match k:
			"melee":
				if d < pd.range + 0.15 and lined > 0.6:
					b.wind[slot] = pd.wind
					b.anim[slot] = 0.0
			"beam":
				if d < pd.range and lined > 0.9:
					b.wind[slot] = pd.warn
					b.aim[slot] = b.facing()
					b.cd[slot] = pd.cd
					b.anim[slot] = 0.0
			"gun":
				if d < pd.range and lined > 0.85 and b.ammo.get(slot, 0) > 0:
					b.burst[slot] = mini(pd.burst, b.ammo[slot])
					b.cd[slot] = 0.0
			"rocket":
				if d < pd.range and d > 1.2 and lined > 0.7 and b.ammo.get(slot, 0) > 0:
					_fire(b, o, slot, pd)
					b.cd[slot] = pd.cd


## Fires one shot or rocket from this slot.
func _fire(b: Bot, o: Bot, slot: String, pd: Dictionary) -> void:
	b.ammo[slot] -= 1
	b.anim[slot] = 0.0
	var from := b.p + b.facing() * 0.5
	var aim_at := o.p
	var sensor := b.has("sensor")
	if pd.get("lead", false) or (sensor and pd.kind == "gun"):
		aim_at = o.p + o.v * (from.distance_to(o.p) / pd.speed)
	var dir := (aim_at - from).normalized()
	if pd.kind == "gun":
		var spread: float = pd.spread * (1.0 - (D.PARTS.sensor.spread if sensor else 0.0))
		dir = dir.rotated(rng.randf_range(-spread, spread))
	var turn: float = pd.get("turn", 0.0)
	if pd.kind == "rocket" and turn > 0.0 and b.has("radar"):
		turn *= D.PARTS.radar.turn
	if pd.kind == "gun" and b.has("homing_ammo"):
		turn = D.PARTS.homing_ammo.turn
	shots.append({"p": from, "v": dir * pd.speed, "dmg": pd.dmg, "owner": b, "target": o,
		"blast": pd.get("blast", 0.0), "turn": turn, "pierce": b.has("piercing_ammo") and pd.kind == "gun",
		"left": pd.range + 1.5, "kind": id_of(b, slot)})


func _swing(b: Bot, o: Bot, slot: String, pd: Dictionary) -> void:
	b.cd[slot] = pd.cd
	var to := o.p - b.p
	if to.length() < pd.range + D.BODY_R * 0.5 and b.facing().dot(to.normalized()) > 0.3:
		hurt(o, pd.dmg, false)
		o.v += to.normalized() * pd.push
		hits.append({"p": o.p - to.normalized() * D.BODY_R, "t": 0.0})


func _beam(b: Bot, o: Bot, slot: String, pd: Dictionary) -> void:
	var dir: Vector2 = b.aim[slot]
	var from := b.p + dir * 0.4
	var to := o.p - from
	var along := to.dot(dir)
	var off := absf(to.cross(dir))
	var end: Vector2 = from + dir * pd.range
	b.spin -= pd.spin
	b.anim[slot] = 0.0
	if along > 0.0 and along < pd.range and off < D.BODY_R:
		end = from + dir * along
		var pierce := b.has("piercing_ammo")
		if pierce or not _blocks(o, dir):
			hurt(o, pd.dmg, pierce)
		hits.append({"p": end, "t": 0.0})
	beams.append({"from": from, "to": end, "t": 0.0, "owner": b})


## A shield turns away shots and beams coming at its front.
func _blocks(b: Bot, travel: Vector2) -> bool:
	if not b.has("shield"):
		return false
	if b.facing().dot(-travel.normalized()) < D.PARTS.shield.cone:
		return false
	for slot in b.build.parts:
		if b.build.parts[slot] == "shield":
			b.anim[slot] = 0.0
	return true


func hurt(b: Bot, dmg: float, pierce: bool) -> void:
	if not b.ok():
		return
	if not pierce:
		dmg *= 1.0 - b.guard
	b.hp -= dmg
	b.spin -= dmg * 0.25
	b.flash = 0.12
	if b.hp <= 0.0:
		b.hp = 0.0
		b.state = "broken"


func _shots_step(dt: float) -> void:
	var keep := []
	for s in shots:
		var target: Bot = s.target
		if s.turn > 0.0 and target.ok():
			var want: float = (target.p - s.p).angle()
			var ang: float = s.v.angle()
			s.v = Vector2.from_angle(rotate_toward(ang, want, s.turn * dt)) * s.v.length()
		var move: Vector2 = s.v * dt
		s.p += move
		s.left -= move.length()
		var gone := false
		for b in bots:
			if b == s.owner or b.state == "broken":
				continue
			if s.p.distance_to(b.p) < D.BODY_R + 0.08:
				if s.blast > 0.0:
					_explode(s)
				elif s.pierce or not _blocks(b, s.v):
					hurt(b, s.dmg, s.pierce)
					hits.append({"p": s.p, "t": 0.0})
				else:
					hits.append({"p": s.p, "t": 0.0})
				gone = true
				break
		if not gone and (s.left <= 0.0 or s.p.length() > D.ARENA_R):
			if s.blast > 0.0:
				_explode(s)
			gone = true
		if not gone:
			keep.append(s)
	shots = keep


func _explode(s: Dictionary) -> void:
	blasts.append({"p": s.p, "r": s.blast, "t": 0.0})
	for b in bots:
		var d: float = b.p.distance_to(s.p) - D.BODY_R
		if d < s.blast:
			var f := 1.0 - 0.5 * clampf(d / s.blast, 0.0, 1.0)
			hurt(b, s.dmg * f, false)
			b.v += (b.p - s.p).normalized() * 1.5


func _wall(b: Bot, dt: float) -> void:
	b.wall_t -= dt
	var r := b.p.length()
	var edge := D.ARENA_R - D.BODY_R
	if r > edge:
		var n := b.p / r
		b.p = n * edge
		var vn := b.v.dot(n)
		if vn > 0.0:
			b.v -= n * vn * 1.6
			if b.wall_t <= 0.0 and b.ok():
				b.spin -= D.WALL_SPIN
				b.wall_t = 0.5


func _bump(dt: float) -> void:
	_clash_t -= dt
	var a: Bot = bots[0]
	var b: Bot = bots[1]
	var to := b.p - a.p
	var d := to.length()
	if d >= D.BODY_R * 2.0 or d < 0.0001:
		return
	var n := to / d
	var push := (D.BODY_R * 2.0 - d) * 0.5
	a.p -= n * push
	b.p += n * push
	var rel := (a.v - b.v).dot(n)
	if rel > 0.0:
		a.v -= n * rel
		b.v += n * rel
	a.v -= n * 0.8
	b.v += n * 0.8
	if _clash_t <= 0.0:
		_clash_t = 0.7
		hits.append({"p": a.p + n * D.BODY_R, "t": 0.0})
		for x in [a, b]:
			if x.ok():
				hurt(x, D.CLASH_DMG, true)
				x.spin -= D.CLASH_SPIN


func _check_end() -> void:
	var a: Bot = bots[0]
	var b: Bot = bots[1]
	for x in bots:
		if x.ok() and x.spin <= 0.0:
			x.spin = 0.0
			x.state = "toppled"
	if a.ok() and b.ok() and t < D.FIGHT_LIMIT:
		return
	done = true
	if a.ok() != b.ok():
		winner = 0 if a.ok() else 1
		how = bots[1 - winner].state.to_upper()
	else:
		winner = 0 if a.hp / a.hp_max >= b.hp / b.hp_max else 1
		how = "JUDGES"


## A rival's build: a frame, then every slot filled with something that fits,
## within the frame's capacity. Later rivals get closer to full capacity.
static func rival(league: String, index: int, seed_: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 7919 + index * 131 + (1000 if league == "nuclear" else 0)
	var frames: Array = ["standard"] if league == "electric" and index < 2 else D.FRAMES.keys()
	var frame: String = frames[r.randi() % frames.size()]
	var fr: Dictionary = D.FRAMES[frame]
	var cap: int = fr.cap - (D.LADDER - 1 - index) - (2 if league == "electric" else 0)
	var parts := {}
	var slots: Array = fr.slots.duplicate()
	for slot in slots:
		parts[slot] = ""
	# a weapon first, so nobody turns up with only passives
	var weapons := []
	for id in D.PARTS:
		if D.PARTS[id].kind in ["gun", "beam", "rocket", "melee"] and id != "laser_eye":
			weapons.append(id)
	var used := 0
	for slot in slots:
		var fit := weapons.filter(func(id): return D.fits(id, slot))
		if not fit.is_empty():
			var id: String = fit[r.randi() % fit.size()]
			parts[slot] = id
			used += D.PARTS[id].pts
			break
	for i in range(slots.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var tmp = slots[i]
		slots[i] = slots[j]
		slots[j] = tmp
	for slot in slots:
		if parts[slot] != "":
			continue
		var fit: Array = D.PARTS.keys().filter(func(id): return D.fits(id, slot) and D.PARTS[id].pts <= cap - used and (id in weapons or not id in parts.values()))
		if fit.is_empty():
			continue
		var id: String = fit[r.randi() % fit.size()]
		parts[slot] = id
		used += D.PARTS[id].pts
	var name: String = D.RIVAL_NAMES[(r.randi() + index) % D.RIVAL_NAMES.size()]
	return {"name": name, "frame": frame, "parts": parts, "blade": D.BLADES[r.randi() % D.BLADES.size()],
		"color": Color.from_hsv(r.randf(), r.randf_range(0.35, 0.6), r.randf_range(0.55, 0.8))}
