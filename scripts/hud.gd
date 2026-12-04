extends Control
## Everything on screen that isn't the arena, drawn as pixel art over it: the
## two tops' spin and points along the top; the garage; the launch's power
## meter; nudges and RUSH in the clash; how a round ended; the rewards.
## Taps and swipes go to the game.

const Pal = preload("res://scripts/pal.gd")
const Data = preload("res://scripts/data.gd")
const TopScript = preload("res://scripts/top.gd")

var game
var _down_at := Vector2.ZERO
var _down := false
const SWIPE := 10.0  # px: a touch that moves this far is a swipe, not a tap


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_down = true
			_down_at = e.position
		elif _down:
			_down = false
			var moved: Vector2 = e.position - _down_at
			if moved.length() >= SWIPE and game.mode == "clash" and not game.paused:
				game.nudge(moved)
			else:
				_tap(e.position)
		get_viewport().set_input_as_handled()


func _size() -> Vector2:
	return Vector2(get_viewport_rect().size)


# ── Where things are ─────────────────────────────────────────────────────────

func garage_rows() -> Dictionary:
	var s := _size()
	var out := {}
	for k in Data.KINDS.size():
		out[Data.KINDS[k]] = Rect2(10, s.y - 118 + k * 22, s.x - 20, 19)
	return out


func fight_button() -> Rect2:
	var s := _size()
	return Rect2(s.x * 0.5 - 40, s.y - 27, 80, 20)


## The main menu's buttons (CONTINUE only with a run going).
func menu_buttons() -> Dictionary:
	var s := _size()
	var out := {}
	var y := s.y * 0.5 + 40
	if game.run_going:
		out["continue"] = Rect2(s.x * 0.5 - 50, y, 100, 22)
		y += 28
	out["play"] = Rect2(s.x * 0.5 - 50, y, 100, 22)
	out["update"] = Rect2(s.x * 0.5 - 60, y + 34, 120, 16)
	return out


## Top-left in the garage: back to the menu.
func back_button() -> Rect2:
	return Rect2(4, 4, 34, 14)


## Under the top bar in a match: pause.
func pause_button() -> Rect2:
	return Rect2(_size().x * 0.5 - 7, 28, 14, 14)


## The pause panel's buttons.
func pause_buttons() -> Dictionary:
	var s := _size()
	var y := s.y * 0.5 - 30
	return {
		"resume": Rect2(s.x * 0.5 - 50, y, 100, 22),
		"give_up": Rect2(s.x * 0.5 - 50, y + 28, 100, 22),
		"menu": Rect2(s.x * 0.5 - 50, y + 56, 100, 22),
	}


func rush_button() -> Rect2:
	var s := _size()
	return Rect2(s.x - 70, s.y - 34, 60, 24)


func reward_rects() -> Array:
	var s := _size()
	var out := []
	var w := floorf((s.x - 24) / 3.0)
	for i in game.rewards.size():
		out.append([game.rewards[i], Rect2(8 + i * (w + 4), s.y * 0.5 - 50, w, 100)])
	return out


func _tap(p: Vector2) -> void:
	if game.paused:
		var pb := pause_buttons()
		if pb.resume.has_point(p):
			game.pause(false)
		elif pb.give_up.has_point(p):
			game.give_up()
		elif pb.menu.has_point(p):
			game.give_up()
			game.to_menu()
		return
	if game.mode in ["aim", "power", "clash", "round_end"] and pause_button().grow(4).has_point(p):
		game.pause(true)
		return
	match game.mode:
		"menu":
			var mb := menu_buttons()
			if mb.has("continue") and mb["continue"].has_point(p):
				game.continue_run()
			elif mb.play.has_point(p):
				game.play()
			elif mb.update.grow(3).has_point(p):
				game.update_tap()
		"garage":
			if back_button().grow(3).has_point(p):
				game.to_menu()
				return
			var rows := garage_rows()
			for kind in rows:
				if rows[kind].has_point(p):
					game.cycle(kind)
					return
			if fight_button().has_point(p):
				game.start_match()
		"clash":
			if rush_button().grow(4).has_point(p):
				game.rush()
		"reward":
			for r in reward_rects():
				if r[1].has_point(p):
					game.take(r[0])
		_:
			game.tap()


# ── Drawing ────────────────────────────────────────────────────────────────────

func _text(at: Vector2, s: String, col: Color, scale := 1) -> void:
	Pal.text(self, at, s, col, scale)


func _mid(y: float, s: String, col: Color, scale := 1) -> void:
	_text(Vector2(roundf(_size().x * 0.5 - Pal.width(s, scale) * 0.5), y), s, col, scale)


func _paper(r: Rect2, tint := Pal.PAPER) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Pal.SHADOW)
	draw_rect(r, tint)
	draw_rect(r, Pal.INK, false, 1.0)


func _bar(r: Rect2, frac: float, col: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * clampf(frac, 0.0, 1.0)), r.size.y)), col)


func _draw() -> void:
	var s := _size()
	match game.mode:
		"menu":
			_draw_menu()
			return
		"garage":
			_draw_garage()
			return
		"reward":
			_draw_reward()
			return
		"champion":
			_mid(s.y * 0.4, "CHAMPION", Pal.GOLD, 3)
			_mid(s.y * 0.4 + 26, "EVERY OPPONENT BEATEN", Pal.PAPER)
			_mid(s.y * 0.4 + 40, "TAP", Pal.PAPER_DARK)
			return
	_draw_top_bar()
	match game.mode:
		"aim":
			_mid(s.y - 40, "TAP", Pal.PAPER, 2)
		"power":
			var bar := Rect2(20, s.y - 36, s.x - 40, 12)
			draw_rect(bar.grow(1), Pal.INK)
			_bar(bar, game.power, Data.PLAYER_COLOR)
			var z0: float = bar.position.x + bar.size.x * Data.PERFECT[0]
			var z1: float = bar.position.x + bar.size.x * Data.PERFECT[1]
			draw_rect(Rect2(z0, bar.position.y - 3, z1 - z0, bar.size.y + 6), Pal.GOLD, false, 1.0)
			_mid(s.y - 52, "TAP", Pal.PAPER)
		"clash":
			_draw_clash()
		"round_end", "match_end":
			_draw_clash()
			var word: String = {"out": "OUT!", "spin": "SPUN OUT", "break": "BREAK!", "draw": "DRAW"}.get(game.result, "")
			if game.mode == "match_end":
				word = "YOU WIN" if game.result_you else "YOU LOSE"
			var col: Color = Pal.GOLD if game.result_you else (Pal.PAPER if game.result == "draw" else Pal.RED)
			_mid(s.y * 0.36, word, col, 3)
			if game.mode == "round_end" and game.result != "draw":
				_mid(s.y * 0.36 + 22, ("+%d YOU" if game.result_you else "+%d " + game.opponent().name) % Data.POINTS[game.result], Pal.PAPER)
			if game.end_wait <= 0.0:
				_mid(s.y * 0.36 + 36, "TAP", Pal.PAPER_DARK)
	if game.mode in ["aim", "power", "clash", "round_end"]:
		var pr := pause_button()
		draw_rect(pr, Color(0, 0, 0, 0.45))
		draw_rect(Rect2(pr.position + Vector2(4, 3), Vector2(2, 8)), Pal.PAPER)
		draw_rect(Rect2(pr.position + Vector2(8, 3), Vector2(2, 8)), Pal.PAPER)
	if game.paused:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
		_mid(s.y * 0.5 - 56, "PAUSED", Pal.PAPER, 2)
		var pb := pause_buttons()
		_button(pb.resume, "RESUME", Pal.GOLD)
		_button(pb.give_up, "GIVE UP", Pal.PAPER_DARK)
		_button(pb.menu, "MAIN MENU", Pal.PAPER_DARK)


func _button(r: Rect2, label: String, tint: Color) -> void:
	_paper(r, tint)
	_text(Vector2(roundf(r.get_center().x - Pal.width(label) * 0.5), roundf(r.get_center().y - 3)), label, Pal.INK)


## The main menu: the name, PLAY (CONTINUE), updates, the version.
func _draw_menu() -> void:
	var s := _size()
	draw_rect(Rect2(0, 0, s.x, 64), Color(0, 0, 0, 0.35))
	_mid(16, "SPINTOP", Pal.GOLD, 3)
	_mid(42, "LAUNCH. CLASH. KNOCK THEM OUT.", Pal.PAPER)
	var mb := menu_buttons()
	draw_rect(Rect2(0, mb.values()[0].position.y - 8, s.x, s.y), Color(0, 0, 0, 0.35))
	if mb.has("continue"):
		_button(mb["continue"], "CONTINUE", Pal.GOLD)
		_button(mb.play, "NEW RUN", Pal.PAPER_DARK)
	else:
		_button(mb.play, "PLAY", Pal.GOLD)
	var u: Rect2 = mb.update
	draw_rect(u, Pal.PAPER_DARK, false, 1.0)
	_text(Vector2(roundf(u.get_center().x - Pal.width(game.update_label()) * 0.5), u.position.y + 5), game.update_label(), Pal.PAPER_DARK)
	_text(Vector2(4, s.y - 10), "V" + game.Update.current(), Pal.PAPER_DARK)


## Along the top: your spin and burst, theirs, and the points each.
func _draw_top_bar() -> void:
	var s := _size()
	var half := floorf(s.x * 0.5)
	for side in 2:
		var t = game.you if side == 0 else game.foe
		var x0: float = 6.0 if side == 0 else half + 4.0
		var w: float = half - 10.0
		var name: String = "YOU" if side == 0 else game.opponent().name
		_text(Vector2(x0, 6), name, Data.PLAYER_COLOR if side == 0 else game.opponent().color)
		for k in Data.TO_WIN:  # points
			var lit: bool = game.points[side] > k
			draw_rect(Rect2(x0 + w - (Data.TO_WIN - k) * 7, 6, 5, 5), Pal.GOLD if lit else Color(1, 1, 1, 0.25))
		_bar(Rect2(x0, 15, w, 5), t.spin / maxf(1.0, t.max_spin), Pal.PAPER)
		_bar(Rect2(x0, 22, w, 2), t.burst / Data.BURST, Pal.RED)


## In the clash: your nudges left, the rush meter, RUSH when it's full.
func _draw_clash() -> void:
	var s := _size()
	for k in Data.NUDGE.charges:
		var lit: bool = game.nudges > k
		draw_rect(Rect2(10 + k * 9, s.y - 22, 6, 6), Data.PLAYER_COLOR if lit else Color(1, 1, 1, 0.2))
	_bar(Rect2(10, s.y - 12, 60, 4), game.meter / float(Data.RUSH.hits), Pal.GOLD)
	if game.can_rush():
		var r := rush_button()
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		_paper(r, Pal.GOLD.lerp(Pal.PAPER, pulse * 0.5))
		_text(r.position + Vector2(r.size.x * 0.5 - Pal.width("RUSH", 2) * 0.5, 7), "RUSH", Pal.INK, 2)


## The garage: who's next, your parts (tap a row for the next you own), what
## they add up to, FIGHT.
func _draw_garage() -> void:
	var s := _size()
	_mid(10, "GARAGE", Pal.GOLD, 2)
	var bb := back_button()
	draw_rect(bb, Color(0, 0, 0, 0.45))
	_text(bb.position + Vector2(4, 4), "< MENU", Pal.PAPER)
	_mid(30, "NEXT: " + game.opponent().name + " - %d OF %d" % [game.rung + 1, Data.OPPONENTS.size()], Pal.PAPER)
	var rows := garage_rows()
	var panel := Rect2(6, rows.ring.position.y - 46, s.x - 12, s.y - rows.ring.position.y + 42)
	_paper(panel)
	var st: Dictionary = TopScript.stats_of(game.parts)
	var y: float = panel.position.y + 6
	var bx: float = panel.position.x + 52
	for k in st:
		_text(Vector2(panel.position.x + 6, y), k, Pal.PENCIL)
		_bar(Rect2(bx, y, panel.size.x - 62, 5), st[k], Data.PLAYER_COLOR.darkened(0.15))
		y += 10
	for kind in rows:
		var r: Rect2 = rows[kind]
		draw_rect(r, Pal.PAPER_DARK)
		draw_rect(r, Pal.INK, false, 1.0)
		_text(r.position + Vector2(4, 7), kind.to_upper(), Pal.PENCIL)
		var part: Dictionary = Data.part(kind, game.parts[kind])
		_text(r.position + Vector2(52, 7), part.name.to_upper(), Pal.INK)
		var n: int = game.owned.filter(func(id): return Data.kind_of(id) == kind).size()
		if n > 1:
			_text(Vector2(r.end.x - 14, r.position.y + 7), ">", Pal.INK)
	var f := fight_button()
	_paper(f, Pal.GOLD)
	_text(f.position + Vector2(f.size.x * 0.5 - Pal.width("FIGHT", 2) * 0.5, 4), "FIGHT", Pal.INK, 2)


## A part won: three to choose from.
func _draw_reward() -> void:
	var s := _size()
	_mid(s.y * 0.5 - 76, "A NEW PART", Pal.GOLD, 2)
	for r in reward_rects():
		var id: String = r[0]
		var rc: Rect2 = r[1]
		_paper(rc)
		var kind := Data.kind_of(id)
		var part: Dictionary = Data.part(kind, id)
		_text(rc.position + Vector2(4, 4), kind.to_upper(), Pal.PENCIL)
		_text(rc.position + Vector2(4, 13), part.name.to_upper(), Pal.INK)
		var lines := []
		match kind:
			"ring":
				lines = ["ATTACK %.1f" % part.atk, "DEFENCE %.1f" % part.def, "BOUNCE %.1f" % part.bounce]
			"weight":
				lines = ["MASS %.2f" % part.mass, "STAMINA %.2f" % part.stamina]
			"tip":
				lines = ["GRIP %.1f" % part.grip, "DRIVE %.1f" % part.drive, "DRAIN %.2f" % part.drain]
		for k in lines.size():
			_text(rc.position + Vector2(4, 28 + k * 8), lines[k], Pal.PENCIL)
