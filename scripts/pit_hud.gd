extends "res://scripts/hud.gd"
## THE PIT's screen. The town: a map - your house (sleep) and the leagues
## (open today? the deposit?), your money, the most you can bet. Before a
## fight: a name over each top and a panel - a row each (its record, its
## odds: tap to look closer / back it; its owner shows), your stake (up to
## your limit), BET or JUST WATCH. While it's on: names and spin over the
## tops, your bet, FIRE (hold: your powered top fires), the speed. The
## result; that league done for today; the morning.

const Roster = preload("res://scripts/roster.gd")
const WIN := Color(0.45, 0.85, 0.4)
const GRASS := Color(0.36, 0.55, 0.3)
const ROAD := Color(0.42, 0.4, 0.38)


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if game.mode == "watch" and fire_button().grow(6).has_point(e.position) and game.can_fire_button():
			game.fire_held = e.pressed  # held down: it fires
			get_viewport().set_input_as_handled()
			return
		if not e.pressed:
			game.fire_held = false
			_tap(e.position)
		get_viewport().set_input_as_handled()


# ── Where things are ─────────────────────────────────────────────────────────

## On the bet screen: back to town.
func town_button() -> Rect2:
	return Rect2(4, 40, 44, 15)


func menu_button() -> Rect2:
	return Rect2(4, 16, 34, 14)


## The town's places: your house and the leagues.
func places() -> Dictionary:
	var s := _size()
	if game.leagues.has("electric"):  # (ROBOT PIT: its two leagues)
		return {
			"electric": Rect2(14, 110, 90, 66),
			"nuclear": Rect2(s.x - 104, 150, 90, 66),
			"home": Rect2(14, s.y - 118, 84, 62),
		}
	return {
		"wood": Rect2(14, 92, 84, 62),
		"metal": Rect2(s.x - 98, 92, 84, 62),
		"powered": Rect2(s.x * 0.5 - 52, 186, 104, 66),
		"home": Rect2(14, s.y - 118, 84, 62),
	}


func bet_panel() -> Rect2:
	var s := _size()
	return Rect2(4, s.y - 190, s.x - 8, 186)


func row_rects() -> Array:
	var pr := bet_panel()
	var out := []
	for i in game.nodes.size():
		out.append(Rect2(pr.position.x + 4, pr.position.y + 4 + i * 19, pr.size.x - 8, 17))
	return out


func stake_rects() -> Array:
	var pr := bet_panel()
	var y := pr.position.y + 4 + 6 * 19 + 4
	var out := []
	var w := 26.0
	var x0 := pr.end.x - 4 - 5 * w - 4 * 3
	for k in 5:
		out.append(Rect2(x0 + k * (w + 3), y, w, 16))
	return out


func bet_button() -> Rect2:
	var pr := bet_panel()
	return Rect2(pr.position.x + 8, pr.end.y - 26, pr.size.x * 0.5 - 12, 20)


func watch_button() -> Rect2:
	var pr := bet_panel()
	return Rect2(pr.get_center().x + 4, pr.end.y - 26, pr.size.x * 0.5 - 12, 20)


func fast_button() -> Rect2:
	var s := _size()
	return Rect2(s.x - 40, s.y - 26, 34, 20)


func fire_button() -> Rect2:
	var s := _size()
	return Rect2(s.x * 0.5 - 40, s.y - 74, 80, 40)


func owner_rect() -> Rect2:
	var s := _size()
	return Rect2(s.x - 140, bet_panel().position.y - 90, 136, 86)


func _tap(p: Vector2) -> void:
	match game.mode:
		"town":
			if menu_button().grow(3).has_point(p):
				game.to_main_menu()
				return
			var pl := places()
			for id in pl:
				if pl[id].has_point(p):
					if id == "home":
						game.sleep()
					else:
						game.go(id)
					return
		"bet":
			if town_button().grow(3).has_point(p):
				game.leave_league()
				return
			var rr := row_rects()
			for i in rr.size():
				if rr[i].has_point(p):
					game.choose(i)
					return
			var sr := stake_rects()
			var steps := [-10, -1, 1, 10]
			for k in sr.size():
				if sr[k].grow(2).has_point(p):
					if k == 4:
						game.all_in()
					else:
						game.add_stake(steps[k])
					return
			if bet_button().has_point(p):
				game.place_bet()
			elif watch_button().has_point(p):
				game.just_watch()
		"watch":
			if fast_button().grow(4).has_point(p):
				game.fast = not game.fast
		"result", "leagueend", "morning":
			game.next()


static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + "$" + s + out


# ── Drawing ──────────────────────────────────────────────────────────────────

func _draw() -> void:
	var s := _size()
	if game.mode == "town" or game.mode == "morning":
		_draw_town()
	# along the top: the day, your money, which fight
	draw_rect(Rect2(0, 0, s.x, 14), Color(0.05, 0.04, 0.06, 0.85))
	draw_rect(Rect2(0, 14, s.x, 1), Pal.GOLD.darkened(0.25))
	_text(Vector2(5, 3), "DAY %d" % game.day, Pal.PAPER)
	var m := money(game.coins)
	var mw := _w(m) + 12
	_box(Rect2(s.x * 0.5 - mw * 0.5, 1, mw, 12), Color(0.18, 0.14, 0.06), Pal.GOLD, 6, false)
	_text(Vector2(s.x * 0.5 - _w(m) * 0.5, 3), m, Pal.GOLD)
	var ev: Dictionary = game.fight_now()
	if not ev.is_empty():
		var which := "FIGHT %d/%d" % [game.event + 1, game.card.size()]
		_text(Vector2(s.x - 5 - _w(which), 3), which, Pal.PAPER)
	match game.mode:
		"bet":
			_draw_bet(ev)
		"watch":
			_draw_tags(false)  # (no spin bars: you judge how they're doing by looking)
			_draw_your_bet()
			_button(fast_button(), "x%d" % Data.PIT.speed[1 if game.fast else 0], Pal.GOLD if game.fast else Pal.PAPER_DARK)
			if game.can_fire_button():
				var fr := fire_button()
				var held: bool = game.fire_held
				draw_rect(Rect2(fr.position + Vector2(2, 2), fr.size), Pal.SHADOW)
				draw_rect(fr, Pal.RED if held else Pal.RED.darkened(0.35))
				draw_rect(fr, Pal.INK, false, 1.0)
				_center(fr, fr.position.y + 6, "FIRE", Pal.PAPER, 2)
				_center(fr, fr.position.y + 26, _ammo_line(), Pal.PAPER)
		"result":
			_draw_tags(false)
			_draw_result()
		"leagueend":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
			_mid(s.y * 0.36, "THAT'S ALL", Pal.GOLD, 2)
			_mid(s.y * 0.36 + 24, "AT THE " + Data.league(game.league).name + " TODAY", Pal.PAPER)
			_mid(s.y * 0.36 + 40, money(game.coins), Pal.PAPER, 2)
			if game.end_wait <= 0.0:
				_mid(s.y * 0.36 + 64, "TAP: BACK TO TOWN", Pal.PAPER_DARK)
		"morning":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.05, 0.15, 0.6))
			_mid(s.y * 0.36, "GOOD MORNING", Pal.GOLD, 2)
			_mid(s.y * 0.36 + 24, "DAY %d.  +%s ALLOWANCE" % [game.day, money(Data.PIT.allowance)], Pal.PAPER)
			_mid(s.y * 0.36 + 40, money(game.coins), Pal.PAPER, 2)
			if game.end_wait <= 0.0:
				_mid(s.y * 0.36 + 64, "TAP", Pal.PAPER_DARK)


## The town: grass, roads, your house, the leagues (open? done today? the
## deposit), your limit, the goal.
func _draw_town() -> void:
	var s := _size()
	draw_rect(Rect2(Vector2.ZERO, s), GRASS)
	for k in 40:  # tufts
		var tx := fmod(k * 53.7, s.x)
		var ty := fmod(k * 97.3, s.y)
		draw_rect(Rect2(tx, ty, 2, 1), GRASS.darkened(0.15))
	var pl := places()
	# roads: down the middle, across to each place
	draw_rect(Rect2(s.x * 0.5 - 8, 14, 16, s.y), ROAD)
	for id in pl:
		var c: Vector2 = pl[id].get_center()
		draw_rect(Rect2(minf(c.x, s.x * 0.5), c.y - 5, absf(c.x - s.x * 0.5), 10), ROAD)
	for tp in [Vector2(30, 58), Vector2(188, 60), Vector2(22, 178), Vector2(196, 176), Vector2(186, 290), Vector2(132, 300), Vector2(48, 250)]:  # trees
		draw_rect(Rect2(tp.x - 1.5, tp.y, 3, 7), Color(0.4, 0.26, 0.15))
		draw_circle(tp + Vector2(1, 1), 8, Color(0, 0, 0, 0.18))
		draw_circle(tp, 8, Color(0.2, 0.42, 0.2))
		draw_circle(tp + Vector2(-2.5, -2.5), 4, Color(0.32, 0.56, 0.3))
	for k in 12:  # the middle line
		draw_rect(Rect2(s.x * 0.5 - 1, 20 + k * 32, 2, 12), Pal.PAPER.darkened(0.2))
	_back()
	_mid(20, "TOWN", Pal.PAPER, 2)
	for id in pl:
		_draw_place(id, pl[id])
	# the most you can bet, the goal
	var nc: Array = game.next_cap()
	var line := "YOU CAN BET UP TO " + money(game.bet_cap())
	_box(Rect2(6, s.y - 46, s.x - 12, 42), Color(0.06, 0.05, 0.07, 0.8), Pal.GOLD.darkened(0.35), 8)
	_mid(s.y - 40, line, Pal.PAPER)
	if not nc.is_empty():
		_mid(s.y - 28, "WIN %d MORE BETS: UP TO %s" % [nc[0] - game.bet_wins, money(nc[1])], Pal.PAPER_DARK)
	_mid(s.y - 16, "GOAL: " + money(Data.PIT.goal), Pal.GOLD)


func _draw_place(id: String, r: Rect2) -> void:
	var home := id == "home"
	var wall: Color = Color(0.85, 0.78, 0.62) if home else {"wood": Color(0.62, 0.42, 0.24), "metal": Color(0.62, 0.65, 0.72), "powered": Color(0.55, 0.3, 0.6),
		"electric": Color(0.35, 0.5, 0.68), "nuclear": Color(0.45, 0.55, 0.3)}[id]
	var roof: Color = Color(0.7, 0.25, 0.2) if home else wall.darkened(0.4)
	var body := Rect2(r.position.x, r.position.y + 16, r.size.x, r.size.y - 16)
	draw_colored_polygon(PackedVector2Array([body.position + Vector2(4, body.size.y + 2), body.end + Vector2(6, 2), body.end + Vector2(6, -body.size.y + 4), body.position + Vector2(body.size.x, 2)]), Color(0, 0, 0, 0.25))  # its shadow
	draw_rect(body, wall)
	draw_rect(Rect2(body.position, Vector2(body.size.x, 2)), wall.lightened(0.25))
	for side in [-1, 1]:  # windows
		var wx: float = body.get_center().x + side * body.size.x * 0.3 - 5
		var lit := Color(1.0, 0.9, 0.55) if home or game.is_open(id) else Color(0.35, 0.4, 0.5)
		draw_rect(Rect2(wx, body.end.y - 15, 10, 9), Color(0.15, 0.12, 0.1))
		draw_rect(Rect2(wx + 1, body.end.y - 14, 8, 7), lit)
		draw_rect(Rect2(wx + 4.5, body.end.y - 14, 1, 7), Color(0.15, 0.12, 0.1))
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(-4, 17), r.position + Vector2(r.size.x * 0.5, 0), r.position + Vector2(r.size.x + 4, 17)]), roof)
	draw_line(r.position + Vector2(-4, 17), r.position + Vector2(r.size.x * 0.5, 0), roof.lightened(0.25), 1.5)
	draw_rect(Rect2(r.get_center().x - 7, r.end.y - 16, 14, 16), wall.darkened(0.5))  # the door
	draw_circle(Vector2(r.get_center().x + 4, r.end.y - 8), 1.2, Pal.GOLD)
	var name: String = "HOME" if home else Data.league(id).name.replace(" LEAGUE", "")
	_center(body, body.position.y + 4, name, Pal.INK)
	var status := ""
	var col := Pal.INK
	if home:
		status = "SLEEP"
	elif not game.is_open(id):
		status = "DONE TODAY"
		col = Pal.PENCIL
	elif not game.leagues[id].paid:
		status = "IN: " + money(Data.league(id).deposit)
		col = Pal.INK if game.can_enter(id) else Pal.RED
	else:
		status = "OPEN"
		col = Color(0.15, 0.45, 0.15)
	var pill := Rect2(body.position.x + 6, body.position.y + 15, body.size.x - 12, 12)
	_box(pill, Pal.PAPER, col.darkened(0.2), 6, false)
	_center(body, body.position.y + 17, status, col)


func _back() -> void:
	var bb := menu_button()
	_box(bb, Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.25), 6, false)
	_text(bb.position + Vector2(4, 4), "< MENU", Pal.PAPER)


## A name over each top (and its spin while it's on).
func _draw_tags(spin: bool) -> void:
	var cam: Camera3D = game.arena.camera
	for i in game.nodes.size():
		var t = game.nodes[i]
		if t.state == "out":
			continue
		var at: Vector2 = cam.unproject_position(t.global_position + Vector3(0, 1.4 * t.size, 0))
		var nm: String = t.nick
		var w := _w(nm) + 6
		var r := Rect2(at.x - w * 0.5, at.y - 16, w, 11)
		var mine: bool = not game.bet.is_empty() and game.bet.slot == i
		draw_rect(r, Color(0, 0, 0, 0.55))
		if mine:
			draw_rect(r, Pal.GOLD, false, 1.0)
		_text(r.position + Vector2(3, 2), nm, Pal.GOLD if mine else Pal.PAPER)
		if spin and (t.spinning() or t.state == "dropping"):
			var br := Rect2(at.x - 12, at.y - 3, 24, 3)
			draw_rect(br.grow(1), Pal.INK)
			_bar(br, t.spin / maxf(1.0, t.max_spin), t.color)


func _draw_bet(ev: Dictionary) -> void:
	var s := _size()
	var title: String = Data.league(game.league).name.replace(" LEAGUE", "") + (" DUEL" if ev.kind == "duel" else " FREE-FOR-ALL")
	draw_rect(Rect2(0, 14, s.x, 22), Color(0, 0, 0, 0.4))
	_mid(18, title, Pal.GOLD, 2)
	var tb := town_button()
	draw_rect(tb, Color(0, 0, 0, 0.5))
	_text(tb.position + Vector2(4, 4), "< TOWN", Pal.PAPER)
	_draw_tags(false)
	var pr := bet_panel()
	_paper(pr)
	var rr := row_rects()
	for i in rr.size():
		var r: Rect2 = rr[i]
		var e: Dictionary = game.roster[ev.tops[i]]
		var on: bool = game.pick == i
		if on:
			_box(r.grow(1.5), Color(0, 0, 0, 0), Pal.GOLD.lightened(0.3), 7, false, 2)
		_box(r, Pal.GOLD if on else Pal.PAPER_DARK.lightened(0.15), Pal.INK.lerp(Pal.PAPER_DARK, 0.4), 6, false)
		_box(Rect2(r.position + Vector2(4, 3.5), Vector2(10, 10)), game.nodes[i].color, Pal.INK, 5, false)
		_text(r.position + Vector2(18, 5), e.name, Pal.INK)
		var rec := "W%d  L%d" % [e.wins, e.losses]
		_text(Vector2(r.position.x + 108, r.position.y + 5), rec, Pal.PENCIL)
		var od := "x%.1f" % game.odds[i]
		var ow := _w(od) + 10
		var badge := Rect2(r.end.x - 4 - ow, r.position.y + 2.5, ow, 12)
		_box(badge, Color(0.12, 0.1, 0.12), Pal.GOLD.darkened(0.2), 6, false)
		_text(Vector2(badge.position.x + 5, r.position.y + 5), od, Pal.GOLD)
	var sr := stake_rects()
	_text(Vector2(pr.position.x + 8, sr[0].position.y + 0), "BET " + money(game.stake), Pal.INK)
	_text(Vector2(pr.position.x + 8, sr[0].position.y + 9), "MAX " + money(game.bet_cap()), Pal.PENCIL)
	var labels := ["-10", "-1", "+1", "+10", "MAX"]
	for k in sr.size():
		_button(sr[k], labels[k], Pal.PAPER_DARK)
	if game.pick >= 0:
		var back := roundi(game.stake * game.odds[game.pick])
		_mid(sr[0].end.y + 6, "PAYS %s IF %s WINS" % [money(back), game.roster[ev.tops[game.pick]].name], Pal.PENCIL)
	else:
		_mid(sr[0].end.y + 6, "TAP A TOP TO BACK IT", Pal.PENCIL)
	_button(bet_button(), "BET", Pal.GOLD if game.can_bet() else Pal.PAPER)
	_button(watch_button(), "JUST WATCH", Pal.PAPER_DARK)
	if game.pick >= 0:  # the one you're looking at: its owner, its tip, what it goes for
		var e2: Dictionary = game.roster[ev.tops[game.pick]]
		var orr := owner_rect()
		_paper(orr)
		draw_owner(orr.position + Vector2(24, orr.size.y - 6), e2.owner, 1.0)
		var x := orr.position.x + 48
		_text(Vector2(x, orr.position.y + 5), "OWNER", Pal.PENCIL)
		var on := _wrap(e2.owner.name, orr.size.x - 52)
		var y := orr.position.y + 15
		for k in on.size():
			_text(Vector2(x, y), on[k], Pal.INK)
			y += 10
		_text(Vector2(x, y + 2), Data.TIPS[e2.get("tip", "ball")].name + " TIP", Pal.PENCIL)
		_text(Vector2(x, y + 11), "CLOCKWISE" if e2.owner.get("clockwise", false) else "COUNTERCLOCKWISE", Pal.PENCIL)
		if not e2.gear.is_empty() or not e2.get("robot", {}).is_empty():
			var aim_lines := _wrap("GOES FOR " + Data.AIMS[e2.get("aim", "nearest")], orr.size.x - 52)
			for k in aim_lines.size():
				_text(Vector2(x, y + 21 + k * 9), aim_lines[k], Pal.PENCIL)


## Your powered top's shots left.
func _ammo_line() -> String:
	var t = game.nodes[game.bet.slot]
	if t.ammo.is_empty():
		return "HOLD"
	var bits := []
	for id in t.ammo:
		bits.append("%d" % t.ammo[id])
	return "SHOTS " + " / ".join(bits)


## An owner, from the waist up, standing at `foot` (bottom middle): broad
## and thick-armed if strong; a headband and a frown if steady, sweat and a
## wobbly mouth if not.
func draw_owner(foot: Vector2, o: Dictionary, k: float) -> void:
	var skin: Color = Data.SKINS[o.skin]
	var hair: Color = Data.HAIRS[o.hair]
	var shirt: Color = Data.PAINTS[o.shirt]
	var strong: float = o.strength
	var nerve: float = o.nerve
	var sw := (16.0 + 14.0 * strong) * k  # shoulders
	var arm := (3.0 + 5.0 * strong) * k
	var body_h := 22.0 * k
	var top := foot.y - body_h
	draw_rect(Rect2(foot.x - sw * 0.5, top, sw, body_h), shirt)
	draw_rect(Rect2(foot.x - sw * 0.5 - arm, top + 2 * k, arm, body_h - 2 * k), shirt.darkened(0.15))
	draw_rect(Rect2(foot.x + sw * 0.5, top + 2 * k, arm, body_h - 2 * k), shirt.darkened(0.15))
	draw_rect(Rect2(foot.x - sw * 0.5 - arm, foot.y - 4 * k, arm, 4 * k), skin)
	draw_rect(Rect2(foot.x + sw * 0.5, foot.y - 4 * k, arm, 4 * k), skin)
	draw_rect(Rect2(foot.x - 3 * k, top - 4 * k, 6 * k, 5 * k), skin.darkened(0.1))
	var hc := Vector2(foot.x, top - 12 * k)
	var hr := 9.0 * k
	draw_circle(hc, hr, skin)
	if not o.bald:
		draw_rect(Rect2(hc.x - hr, hc.y - hr, hr * 2, hr * 0.8), hair)
	if nerve > 0.65:  # a headband
		draw_rect(Rect2(hc.x - hr, hc.y - hr * 0.35, hr * 2, 2.5 * k), Color(0.85, 0.2, 0.2))
	var ey := hc.y + 0.5 * k
	for side in [-1, 1]:
		var ex: float = hc.x + side * 3.5 * k
		draw_rect(Rect2(ex - 1 * k, ey - 1 * k, 2 * k, 2 * k), Color(0.1, 0.08, 0.08))
		var slope: float = lerpf(-1.5, 2.0, nerve) * k
		draw_line(Vector2(ex - side * 2.5 * k, ey - 3.5 * k), Vector2(ex + side * 2.5 * k, ey - 3.5 * k - slope), hair.darkened(0.3), 1.2 * k)
	var my := hc.y + 4.5 * k
	if nerve > 0.4:
		draw_line(Vector2(hc.x - 3 * k, my), Vector2(hc.x + 3 * k, my), Color(0.3, 0.12, 0.1), 1.2 * k)
	else:
		draw_polyline(PackedVector2Array([Vector2(hc.x - 3 * k, my), Vector2(hc.x - 1 * k, my - 1 * k), Vector2(hc.x + 1 * k, my + 1 * k), Vector2(hc.x + 3 * k, my)]), Color(0.3, 0.12, 0.1), 1.2 * k)
	if nerve < 0.3:  # sweat
		draw_circle(Vector2(hc.x + hr * 0.9, hc.y - 2 * k), 1.6 * k, Color(0.6, 0.85, 1.0))


func _draw_your_bet() -> void:
	var s := _size()
	draw_rect(Rect2(0, s.y - 30, s.x, 30), Color(0, 0, 0, 0.5))
	var line := "NO BET"
	if not game.bet.is_empty() and game.bet.slot < game.nodes.size():
		line = "%s ON %s AT x%.1f" % [money(game.bet.stake), game.nodes[game.bet.slot].nick, game.bet.odds]
	_text(Vector2(8, s.y - 19), line, Pal.PAPER)


func _draw_result() -> void:
	var s := _size()
	_box(Rect2(10, s.y * 0.3 - 4, s.x - 20, 80), Color(0.06, 0.05, 0.07, 0.85), Pal.GOLD, 10, true, 2)
	if game.winner >= game.nodes.size():
		return
	var who: String = "A DRAW" if game.winner < 0 else game.nodes[game.winner].nick + " WINS"
	_mid(s.y * 0.3 + 8, who, Pal.GOLD, 2)
	var line := "NO BET"
	var col := Pal.PAPER
	if not game.bet.is_empty():
		if game.winner < 0:
			line = "YOUR BET BACK"
		elif game.bet.slot == game.winner:
			line = "YOU WIN " + money(game.payout)
			col = WIN
		else:
			line = "YOU LOSE " + money(game.bet.stake)
			col = Pal.RED
	_mid(s.y * 0.3 + 32, line, col, 2)
	if game.end_wait <= 0.0:
		_mid(s.y * 0.3 + 58, "TAP", Pal.PAPER_DARK)
