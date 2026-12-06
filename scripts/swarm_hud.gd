extends "res://scripts/hud.gd"
## SWARM's screen: picking your first gear; the time, knockouts, your level
## and experience along the top; your spin (health) and gear along the bottom;
## bars over the bigger tops (and the boss's along the top); the stick while
## you steer; level ups; the end. A finger down anywhere in play steers: drag
## from where it went down.

var _steering := false
var _stick_from := Vector2.ZERO
var _stick_at := Vector2.ZERO


func pause_button() -> Rect2:
	return Rect2(_size().x - 18, 20, 14, 14)


func swarm_pause_buttons() -> Dictionary:
	var s := _size()
	return {"resume": Rect2(s.x * 0.5 - 50, s.y * 0.5 - 20, 100, 22), "menu": Rect2(s.x * 0.5 - 50, s.y * 0.5 + 8, 100, 22)}


## The cards offered (first gear, level ups): one under another.
func pick_rects() -> Array:
	var s := _size()
	var n: int = game.picks.size()
	var y0 := roundf(s.y * 0.5 - n * 23 + 10)
	var out := []
	for i in n:
		out.append(Rect2(12, y0 + i * 46, s.x - 24, 40))
	return out


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if game.mode == "play" and not game.paused and not pause_button().grow(4).has_point(e.position):
				_steering = true
				_stick_from = e.position
				_stick_at = e.position
				game.steer = Vector2.ZERO
		elif _steering:
			_steering = false
			game.steer = Vector2.ZERO
		else:
			_tap(e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _steering:
		_stick_at = e.position
		var stick: float = Data.SWARM.stick
		game.steer = (_stick_at - _stick_from).limit_length(stick) / stick  # screen down = +z: the camera looks north
		get_viewport().set_input_as_handled()


func _tap(p: Vector2) -> void:
	if game.paused:
		var pb := swarm_pause_buttons()
		if pb.resume.has_point(p):
			game.pause(false)
		elif pb.menu.has_point(p):
			game.to_main_menu()
		return
	match game.mode:
		"pick", "level":
			var pr := pick_rects()
			for i in pr.size():
				if pr[i].has_point(p):
					game.take_pick(i)
					return
		"play":
			if pause_button().grow(4).has_point(p):
				game.pause(true)
		"over", "won":
			if game.end_wait <= 0.0:
				game.to_main_menu()


func _clock(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _draw() -> void:
	var s := _size()
	if game.mode == "pick":
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.35))
		_mid(30, "SWARM", Pal.GOLD, 3)
		_mid(58, "PICK YOUR FIRST GEAR", Pal.PAPER)
		_draw_picks()
		return
	# along the top: time, knockouts, level, experience
	draw_rect(Rect2(0, 0, s.x, 15), Color(0, 0, 0, 0.5))
	_text(Vector2(5, 4), _clock(game.time), Pal.PAPER)
	var ko := "KO %d" % game.kills
	_text(Vector2(s.x * 0.5 - _w(ko) * 0.5, 4), ko, Pal.PAPER)
	var lv := "LV %d" % game.level
	_text(Vector2(s.x - 5 - _w(lv), 4), lv, Pal.GOLD)
	_bar(Rect2(0, 15, s.x, 3), float(game.xp) / game.need(), Color(0.45, 0.75, 1.0))
	# the boss
	if game.boss != null and is_instance_valid(game.boss) and game.boss.spinning():
		_text(Vector2(6, 40), "RAZ", Pal.RED)
		_bar(Rect2(32, 41, s.x - 60, 6), game.boss.spin / game.boss.max_spin, Pal.RED)
	_draw_foe_bars()
	# along the bottom: your gear, your spin
	var x := 6.0
	for id in game.gear:
		var label := "%s %d" % [Data.GEAR[id].name, game.gear[id]]
		var w := _w(label) + 8
		var r := Rect2(x, s.y - 34, w, 13)
		draw_rect(r, Color(0, 0, 0, 0.45))
		if game.you.charge.has(id):
			var k: float = 1.0 - game.you.charge[id] / maxf(0.01, game.you.charge_time(id))
			draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * k), r.size.y)), Color(1, 1, 1, 0.18))
		_text(r.position + Vector2(4, 3), label, Pal.PAPER)
		x += w + 3
	var frac: float = game.you.spin / maxf(1.0, game.you.max_spin)
	var low: bool = frac < 0.3 and int(Time.get_ticks_msec() / 200) % 2 == 0
	draw_rect(Rect2(0, s.y - 20, s.x, 20), Color(0, 0, 0, 0.4))
	_text(Vector2(6, s.y - 17), "SPIN", Pal.RED if low else Pal.PAPER)
	var sb := Rect2(36, s.y - 16, s.x - 42, 8)
	draw_rect(sb.grow(1), Pal.INK)
	_bar(sb, frac, Pal.RED if low else Data.PLAYER_COLOR)
	# the stick
	if _steering:
		var stick: float = Data.SWARM.stick
		draw_arc(_stick_from, stick, 0.0, TAU, 32, Color(1, 1, 1, 0.35), 1.5)
		draw_circle(_stick_from + (_stick_at - _stick_from).limit_length(stick), 6.0, Color(1, 1, 1, 0.5))
	if game.mode == "play":
		var pr := pause_button()
		draw_rect(pr, Color(0, 0, 0, 0.45))
		draw_rect(Rect2(pr.position + Vector2(4, 3), Vector2(2, 8)), Pal.PAPER)
		draw_rect(Rect2(pr.position + Vector2(8, 3), Vector2(2, 8)), Pal.PAPER)
	match game.mode:
		"level":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.45))
			_mid(pick_rects()[0].position.y - 30, "LEVEL UP", Pal.GOLD, 2)
			_draw_picks()
		"over", "won":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.45))
			_mid(s.y * 0.38, "YOU WIN" if game.mode == "won" else "SPUN OUT", Pal.GOLD if game.mode == "won" else Pal.RED, 3)
			_mid(s.y * 0.38 + 28, "%s   KO %d   LV %d" % [_clock(game.time), game.kills, game.level], Pal.PAPER)
			if game.end_wait <= 0.0:
				_mid(s.y * 0.38 + 44, "TAP", Pal.PAPER_DARK)
	if game.paused:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
		_mid(s.y * 0.5 - 50, "PAUSED", Pal.PAPER, 2)
		var pb := swarm_pause_buttons()
		_button(pb.resume, "RESUME", Pal.GOLD)
		_button(pb.menu, "MAIN MENU", Pal.PAPER_DARK)


## A spin bar over each of the bigger tops.
func _draw_foe_bars() -> void:
	var cam: Camera3D = game.arena.camera
	for t in game.foes:
		if not t.spinning() or t.max_spin < 30.0:
			continue
		var at: Vector2 = cam.unproject_position(t.global_position + Vector3(0, 1.4 * t.size, 0))
		var w := roundf(16.0 * t.size) + 4.0
		var r := Rect2(at.x - w * 0.5, at.y - 4, w, 3)
		draw_rect(r.grow(1), Pal.INK)
		_bar(r, t.spin / maxf(1.0, t.max_spin), Pal.RED)


## The cards: what each is, what it does, what it changes.
func _draw_picks() -> void:
	var pr := pick_rects()
	for i in pr.size():
		var o: Dictionary = game.picks[i]
		var r: Rect2 = pr[i]
		_paper(r)
		var name := ""
		var line := ""
		var change := ""
		if o.kind == "gear":
			var lvl: int = int(game.gear.get(o.id, 0))
			name = Data.GEAR[o.id].name
			line = Data.SWARM_LINES.get(o.id, Data.GEAR[o.id].line)
			var lines: Array = Data.gear_lines(o.id, lvl, lvl + 1)
			change = "NEW" if lvl == 0 else "LV%d>%d  %s %s" % [lvl, lvl + 1, lines[0][0], lines[0][1]]
			if lvl == 0 and Data.COMBOS.has(o.id):
				var pair: Array = Data.COMBOS[o.id]
				change = "COMBO: %s + %s" % [Data.GEAR[pair[0]].name, Data.GEAR[pair[1]].name]
		else:
			var b: Dictionary = Data.SWARM_BOOSTS[o.id]
			var n: int = int(game.boosts.get(o.id, 0))
			name = b.name
			line = b.line
			var each: float = b.each * (1.0 if o.id == "spin" or o.id == "leech" else 100.0)
			change = "%d>%d  " % [n, n + 1] + (b.show % roundi(each * (n + 1)))
		_text(r.position + Vector2(6, 5), name, Pal.INK, 1)
		_text(Vector2(r.end.x - 6 - _w(change), r.position.y + 5), change, NEW)
		_text(r.position + Vector2(6, 21), line, Pal.PENCIL)
