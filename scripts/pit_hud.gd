extends "res://scripts/hud.gd"
## THE PIT's screen: the day, your money, which fight along the top; before a
## fight, a name over each top and a panel - a row each (its record, its
## odds: tap to back it / look closer), your stake, BET or WATCH; while it's on,
## names and spin over the tops, your bet, a fast-forward; the result; the
## day's end.

const Roster = preload("res://scripts/roster.gd")
const WIN := Color(0.45, 0.85, 0.4)


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed:
			_tap(e.position)
		get_viewport().set_input_as_handled()


func menu_button() -> Rect2:
	return Rect2(4, 16, 34, 14)


func bet_panel() -> Rect2:
	var s := _size()
	return Rect2(4, s.y - 190, s.x - 8, 186)


func row_rects() -> Array:
	var pr := bet_panel()
	var out := []
	for i in game.nodes.size():
		out.append(Rect2(pr.position.x + 4, pr.position.y + 4 + i * 19, pr.size.x - 8, 17))
	return out


## The stake buttons: -10, -1, +1, +10, ALL.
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


func _tap(p: Vector2) -> void:
	match game.mode:
		"bet":
			if menu_button().grow(3).has_point(p):
				game.to_main_menu()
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
		"result", "dayend":
			if game.mode == "dayend" and menu_button().grow(3).has_point(p):
				game.to_main_menu()
				return
			game.next()


static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + "$" + s + out


func _draw() -> void:
	var s := _size()
	# along the top: the day, your money, which fight
	draw_rect(Rect2(0, 0, s.x, 14), Color(0, 0, 0, 0.55))
	_text(Vector2(5, 3), "DAY %d" % game.day, Pal.PAPER)
	var m := money(game.coins)
	_text(Vector2(s.x * 0.5 - _w(m) * 0.5, 3), m, Pal.GOLD)
	var ev: Dictionary = game.fight_now()
	var which := "FIGHT %d/%d" % [game.event + 1, game.card.size()]
	_text(Vector2(s.x - 5 - _w(which), 3), which, Pal.PAPER)
	match game.mode:
		"bet":
			_draw_bet(ev)
		"watch":
			_draw_tags(true)
			_draw_your_bet()
			_button(fast_button(), ">>" if not game.fast else "x3", Pal.GOLD if game.fast else Pal.PAPER_DARK)
		"result":
			_draw_tags(true)
			_draw_result()
		"dayend":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
			_back()
			_mid(s.y * 0.35, "END OF DAY %d" % game.day, Pal.GOLD, 2)
			_mid(s.y * 0.35 + 26, money(game.coins), Pal.PAPER, 2)
			_mid(s.y * 0.35 + 50, "TOMORROW: +%s ALLOWANCE" % money(Data.PIT.allowance), Pal.PAPER_DARK)
			_mid(s.y * 0.35 + 64, "GOAL: %s" % money(Data.PIT.goal), Pal.PAPER_DARK)
			if game.end_wait <= 0.0:
				_mid(s.y * 0.35 + 84, "TAP", Pal.PAPER)


func _back() -> void:
	var bb := menu_button()
	draw_rect(bb, Color(0, 0, 0, 0.45))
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


## Before a fight: what it is, the tops (a row each), your stake, BET / WATCH.
func _draw_bet(ev: Dictionary) -> void:
	_back()
	var s := _size()
	var title := "DUEL" if ev.kind == "duel" else "FREE-FOR-ALL"
	draw_rect(Rect2(0, 14, s.x, 22), Color(0, 0, 0, 0.4))
	_mid(18, title, Pal.GOLD, 2)
	_draw_tags(false)
	var pr := bet_panel()
	_paper(pr)
	var rr := row_rects()
	for i in rr.size():
		var r: Rect2 = rr[i]
		var e: Dictionary = game.roster[ev.tops[i]]
		var on: bool = game.pick == i
		draw_rect(r, Pal.GOLD if on else Pal.PAPER_DARK)
		draw_rect(r, Pal.INK, false, 1.0)
		draw_rect(Rect2(r.position + Vector2(4, 4), Vector2(9, 9)), game.nodes[i].color)
		_text(r.position + Vector2(17, 5), e.name, Pal.INK)
		var rec := "W%d  L%d" % [e.wins, e.losses]
		_text(Vector2(r.position.x + 108, r.position.y + 5), rec, Pal.PENCIL)
		var od := "x%.1f" % game.odds[i]
		_text(Vector2(r.end.x - 5 - _w(od), r.position.y + 5), od, Pal.INK)
	# the stake
	var sr := stake_rects()
	_text(Vector2(pr.position.x + 8, sr[0].position.y + 4), "BET " + money(game.stake), Pal.INK)
	var labels := ["-10", "-1", "+1", "+10", "ALL"]
	for k in sr.size():
		_button(sr[k], labels[k], Pal.PAPER_DARK)
	if game.pick >= 0:
		var back := roundi(game.stake * game.odds[game.pick])
		var line := "PAYS %s IF %s WINS" % [money(back), game.roster[ev.tops[game.pick]].name]
		_mid(sr[0].end.y + 6, line, Pal.PENCIL)
	else:
		_mid(sr[0].end.y + 6, "TAP A TOP TO BACK IT", Pal.PENCIL)
	_button(bet_button(), "BET", Pal.GOLD if game.can_bet() else Pal.PAPER)
	_button(watch_button(), "JUST WATCH", Pal.PAPER_DARK)


func _draw_your_bet() -> void:
	var s := _size()
	draw_rect(Rect2(0, s.y - 30, s.x, 30), Color(0, 0, 0, 0.5))
	var line := "NO BET"
	if not game.bet.is_empty():
		line = "%s ON %s AT x%.1f" % [money(game.bet.stake), game.nodes[game.bet.slot].nick, game.bet.odds]
	_text(Vector2(8, s.y - 19), line, Pal.PAPER)


func _draw_result() -> void:
	var s := _size()
	draw_rect(Rect2(0, s.y * 0.3, s.x, 76), Color(0, 0, 0, 0.6))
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
