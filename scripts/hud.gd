extends Control
## Everything on screen that isn't the arena, drawn as pixel art over it: the
## menu; the run's strip (hearts, gold, which fight); your top before a fight
## (stats, gear slots) and who's next; the launch's power meter; a spin bar
## over every top; how a fight ended; the rewards and the shop, each showing
## what it changes. Taps go to the game.

const Pal = preload("res://scripts/pal.gd")
const Data = preload("res://scripts/data.gd")

var game
const NEW := Color(0.45, 0.8, 0.35)  # what an upgrade adds
const SWARM_ON := false  # the SWARM mode on the menu (off for now; its code's kept)
const LADDER_ON := false  # the ladder on the menu (off for now; THE PIT is the game)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # smooth text


var _holding := false  # a finger down aiming


## Taps; and while aiming, a finger down / dragged shows the aim, up uses it.
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if _aim_point(e.position):
				_holding = true
				game.aim_to(game.bowl_point(e.position))
		elif _holding:
			_holding = false
			game.release_aim(game.bowl_point(e.position))
		else:
			_tap(e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _holding:
		game.aim_to(game.bowl_point(e.position))
		get_viewport().set_input_as_handled()


## Whether a finger down here is aiming (not on a button).
func _aim_point(p: Vector2) -> bool:
	if game.mode != "clash" or game.paused or game.aiming == "":
		return false
	if pause_button().grow(4).has_point(p):
		return false
	for r in action_rects().values():
		if r.grow(2).has_point(p):
			return false
	return true


func _size() -> Vector2:
	return Vector2(get_viewport_rect().size)


# ── Where things are ─────────────────────────────────────────────────────────

func menu_buttons() -> Dictionary:
	var s := _size()
	var out := {}
	var y := s.y * 0.5 + (40 if LADDER_ON else 0)
	if game.run_going and LADDER_ON:
		out["continue"] = Rect2(s.x * 0.5 - 50, y, 100, 22)
		y += 28
	out["play"] = Rect2(s.x * 0.5 - 50, y, 100, 22)
	if not LADDER_ON:
		out["true"] = Rect2(s.x * 0.5 - 50, y + 30, 100, 22)
		out["city"] = Rect2(s.x * 0.5 - 50, y + 70, 100, 22)
		out["mech"] = Rect2(s.x * 0.5 - 50, y + 110, 100, 22)
		y += 120
	if SWARM_ON:
		out["swarm"] = Rect2(s.x * 0.5 - 50, y + 28, 100, 22)
		y += 28
	out["update"] = Rect2(s.x * 0.5 - 60, y + 34, 120, 16)
	out["settings"] = Rect2(s.x * 0.5 - 60, y + 54, 120, 16)
	return out


## The settings panel (over the menu): testing mode, BACK.
func settings_rects() -> Dictionary:
	var s := _size()
	return {"panel": Rect2(14, s.y * 0.5 - 60, s.x - 28, 120), "testing": Rect2(28, s.y * 0.5 - 22, s.x - 56, 26),
		"back": Rect2(s.x * 0.5 - 40, s.y * 0.5 + 26, 80, 20)}


## Top-left before a fight / in the shop: back to the menu.
func back_button() -> Rect2:
	return Rect2(4, 16, 34, 14)


func panel_rect() -> Rect2:
	var s := _size()
	return Rect2(6, s.y - 124, s.x - 12, 120)


func slot_rects() -> Array:
	var pr := panel_rect()
	var w := floorf((pr.size.x - 16) / 3.0)
	var out := []
	for i in Data.SLOTS[1]:
		out.append(Rect2(pr.position.x + 6 + i * (w + 2), pr.position.y + 54, w, 26))
	return out


func fight_button() -> Rect2:
	var s := _size()
	return Rect2(s.x * 0.5 - 40, s.y - 30, 80, 20)


## Along the bottom in the clash: DASH and your aimed gear.
func action_rects() -> Dictionary:
	var s := _size()
	var ids: Array = game.actions()
	var w := floorf((s.x - 12 - (ids.size() - 1) * 4) / ids.size())
	w = minf(w, 60.0)
	var x0 := roundf(s.x * 0.5 - (ids.size() * w + (ids.size() - 1) * 4) * 0.5)
	var out := {}
	for i in ids.size():
		out[ids[i]] = Rect2(x0 + i * (w + 4), s.y - 40, w, 32)
	return out


## Before a fight, by FIGHT: to the paint screen.
## Before a fight, by FIGHT: to the workshop.
func workshop_button() -> Rect2:
	var s := _size()
	return Rect2(8, s.y - 28, 58, 16)


## The workshop's panel (both tabs).
func paint_panel() -> Rect2:
	var s := _size()
	return Rect2(6, s.y - 232, s.x - 12, 228)


func tab_rects() -> Dictionary:
	var pr := paint_panel()
	return {"shape": Rect2(pr.position.x, pr.position.y - 17, 72, 17), "paint": Rect2(pr.position.x + 74, pr.position.y - 17, 72, 17)}


## The SHAPE tab's rows: each a - button, the middle (its steps), a + button.
func shape_rows() -> Dictionary:
	var pr := paint_panel()
	var out := {}
	for i in Data.SHAPE_ORDER.size():
		var y := pr.position.y + 22 + i * 19
		out[Data.SHAPE_ORDER[i]] = {
			"minus": Rect2(pr.position.x + 62, y, 18, 15),
			"mid": Rect2(pr.position.x + 84, y, pr.size.x - 84 - 52, 15),
			"plus": Rect2(pr.end.x - 48, y, 18, 15),
		}
	return out


## A row of colour swatches (0: the main colour, 1: the second).
func swatches(row: int) -> Array:
	var pr := paint_panel()
	var n: int = Data.PAINTS.size()
	var w := floorf((pr.size.x - 12 - (n - 1) * 2) / n)
	var out := []
	for i in n:
		out.append(Rect2(pr.position.x + 6 + i * (w + 2), pr.position.y + 16 + row * 30, w, 14))
	return out


func pattern_arrows() -> Array:
	var pr := paint_panel()
	return [Rect2(pr.position.x + 6, pr.position.y + 76, 28, 16), Rect2(pr.end.x - 34, pr.position.y + 76, 28, 16)]


func icon_rects() -> Array:
	var pr := paint_panel()
	var n: int = Data.ICON_ORDER.size()
	var w := floorf((pr.size.x - 12 - (n - 1) * 2) / n)
	var out := []
	for i in n:
		out.append(Rect2(pr.position.x + 6 + i * (w + 2), pr.position.y + 106, w, w))
	return out


func done_button() -> Rect2:
	var pr := paint_panel()
	return Rect2(pr.get_center().x - 40, pr.end.y - 22, 80, 18)


func pause_button() -> Rect2:
	return Rect2(_size().x - 18, 16, 14, 14)


func pause_buttons() -> Dictionary:
	var s := _size()
	var y := s.y * 0.5 - 30
	return {
		"resume": Rect2(s.x * 0.5 - 50, y, 100, 22),
		"restart": Rect2(s.x * 0.5 - 50, y + 28, 100, 22),
		"menu": Rect2(s.x * 0.5 - 50, y + 56, 100, 22),
	}


func reward_rects() -> Array:
	var s := _size()
	var out := []
	var w := floorf((s.x - 16) / 3.0)
	for i in game.offers.size():
		out.append(Rect2(4 + i * (w + 4), s.y * 0.5 - 40, w, 120))
	return out


func shop_rects() -> Array:
	var out := []
	for i in game.offers.size():
		out.append(Rect2(8, 74 + i * 30, _size().x - 16, 27))
	return out


func leave_button() -> Rect2:
	var s := _size()
	return Rect2(s.x * 0.5 - 40, s.y - 30, 80, 20)


func _tap(p: Vector2) -> void:
	if game.paused:
		var pb := pause_buttons()
		if pb.resume.has_point(p):
			game.pause(false)
		elif pb.restart.has_point(p):
			game.restart()
		elif pb.menu.has_point(p):
			game.to_menu()
		return
	if game.mode in ["aim", "power", "clash"] and pause_button().grow(4).has_point(p):
		game.pause(true)
		return
	if game.mode == "clash":  # (it plays itself)
		return
	match game.mode:
		"menu":
			if game.settings_open:
				var sr := settings_rects()
				if sr.testing.has_point(p):
					game.toggle_testing()
				elif sr.back.has_point(p):
					game.settings_open = false
				return
			var mb := menu_buttons()
			load("res://scripts/pit.gd").test_mode = game.testing
			if mb.has("settings") and mb.settings.grow(2).has_point(p):
				game.settings_open = true
			elif mb.has("continue") and mb["continue"].has_point(p):
				game.continue_run()
			elif mb.play.has_point(p):
				if LADDER_ON:
					game.play()
				else:
					load("res://scripts/pit.gd").true_sim = false
					get_tree().change_scene_to_file("res://scenes/pit.tscn")
			elif mb.has("true") and mb["true"].has_point(p):  # THE PIT, the tops real 3D bodies
				load("res://scripts/pit.gd").true_sim = true
				get_tree().change_scene_to_file("res://scenes/pit.tscn")
			elif mb.has("mech") and mb.mech.has_point(p):  # MECH ARENA: build one robot, fight up the ladder
				load("res://scripts/mech/mech_mode.gd").testing = game.testing
				get_tree().change_scene_to_file("res://scenes/mech.tscn")
			elif mb.has("city") and mb.city.has_point(p):  # SPIN CITY: the betting hall
				load("res://scripts/spincity.gd").test_mode = game.testing
				get_tree().change_scene_to_file("res://scenes/spincity.tscn")
			elif mb.has("swarm") and mb.swarm.has_point(p):
				get_tree().change_scene_to_file("res://scenes/swarm.tscn")
			elif mb.update.grow(3).has_point(p):
				game.update_tap()
		"prefight":
			if back_button().grow(3).has_point(p):
				game.to_menu()
			elif workshop_button().grow(2).has_point(p):
				game.open_workshop()
			elif fight_button().grow(3).has_point(p):
				game.fight()
		"workshop":
			var tr := tab_rects()
			for key in tr:
				if tr[key].has_point(p):
					game.tab = key
					return
			if done_button().grow(3).has_point(p):
				game.close_workshop()
				return
			if game.tab == "shape":
				var rows := shape_rows()
				for key in rows:
					if rows[key].minus.grow(2).has_point(p):
						game.shape_step(key, -1)
					elif rows[key].plus.grow(2).has_point(p):
						game.shape_step(key, 1)
				return
			for row in 2:
				var sw := swatches(row)
				for i in sw.size():
					if sw[i].grow(1).has_point(p):
						game.set_paint("color" if row == 0 else "color2", i)
						return
			var pa := pattern_arrows()
			if pa[0].grow(3).has_point(p):
				game.cycle_pattern(-1)
			elif pa[1].grow(3).has_point(p):
				game.cycle_pattern(1)
			var ir := icon_rects()
			for i in ir.size():
				if ir[i].grow(1).has_point(p):
					game.set_paint("icon", Data.ICON_ORDER[i])
		"reward":
			var rr := reward_rects()
			for i in rr.size():
				if rr[i].has_point(p):
					game.take(i)
		"start":
			var sr := reward_rects()
			for i in sr.size():
				if sr[i].has_point(p):
					game.take_start(i)
		"shop":
			if back_button().grow(3).has_point(p):
				game.to_menu()
				return
			var sr := shop_rects()
			for i in sr.size():
				if sr[i].has_point(p):
					game.buy(i)
					return
			if leave_button().grow(3).has_point(p):
				game.leave_shop()
		_:
			game.tap()


# ── Drawing helpers ──────────────────────────────────────────────────────────

## Text: a plain bold font (the phone's own, else a common one). Sizes 1-3 are
## small (most text), titles, big headings; `at` is the top-left.
const SIZES := {1: 8, 2: 14, 3: 22}
static var _font: Font


static func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Segoe UI", "Arial", "Helvetica", "sans-serif"])
		sf.font_weight = 700
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font = sf
	return _font


func _w(s: String, scale := 1) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[scale]).x


func _text(at: Vector2, s: String, col: Color, scale := 1) -> void:
	var size: int = SIZES[scale]
	var pos := Vector2(at.x, at.y + roundf(size * 0.74))
	if scale >= 2:  # (titles: an outline, a drop shadow - they stand off whatever's behind)
		draw_string(font(), pos + Vector2(0, 1.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.45))
		draw_string_outline(font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4 if scale >= 3 else 3, Color(0.08, 0.06, 0.05, 0.85))
	draw_string(font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _mid(y: float, s: String, col: Color, scale := 1) -> void:
	_text(Vector2(_size().x * 0.5 - _w(s, scale) * 0.5, y), s, col, scale)


func _center(r: Rect2, y: float, s: String, col: Color, scale := 1) -> void:
	_text(Vector2(r.get_center().x - _w(s, scale) * 0.5, y), s, col, scale)


## A rounded box: its colour, its edge, how round, a soft shadow under it.
func _box(r: Rect2, bg: Color, edge := Color(0, 0, 0, 0.5), radius := 5, shadow := true, edge_w := 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0, 2)
	draw_style_box(sb, r)


## A card / panel: rounded, a soft shadow, a light line along its top.
func _paper(r: Rect2, tint := Pal.PAPER) -> void:
	_box(r, tint, tint.darkened(0.55), 6)
	draw_rect(Rect2(r.position + Vector2(5, 1.5), Vector2(r.size.x - 10, 1)), Color(1, 1, 1, 0.35))


## A button: raised (a darker lip under it), a shine on its top half.
func _button(r: Rect2, label: String, tint: Color) -> void:
	_box(Rect2(r.position + Vector2(0, 2), r.size), tint.darkened(0.45), Color(0, 0, 0, 0.55), 6)
	_box(r, tint, tint.darkened(0.5), 6, false)
	_box(Rect2(r.position + Vector2(2, 1.5), Vector2(r.size.x - 4, r.size.y * 0.45)), Color(1, 1, 1, 0.22), Color(0, 0, 0, 0), 4, false, 0)
	var ink := Pal.INK if tint.get_luminance() > 0.45 else Pal.PAPER
	_center(r, r.get_center().y - 3, label, ink)


func _bar(r: Rect2, frac: float, col: Color) -> void:
	_box(r, Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), 2, false, 0)
	var f := clampf(frac, 0.0, 1.0)
	if f > 0.0:
		_box(Rect2(r.position, Vector2(maxf(r.size.y, roundf(r.size.x * f)), r.size.y)), col, Color(0, 0, 0, 0), 2, false, 0)


## Lines of at most w pixels.
func _wrap(s: String, w: float) -> Array:
	var out := []
	var line := ""
	for word in s.split(" "):
		var t := word if line == "" else line + " " + word
		if _w(t) > w and line != "":
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out


## A stat's level as pips: lit up to `level`, the next `plus` in green.
func _pips(at: Vector2, level: int, plus := 0, on := Data.PLAYER_COLOR) -> void:
	for k in Data.STAT_MAX:
		var c := Color(0, 0, 0, 0.25)
		if k < level:
			c = on
		elif k < level + plus:
			c = NEW
		draw_rect(Rect2(at + Vector2(k * 6, 0), Vector2(5, 5)), c)


func _heart(at: Vector2, full: bool) -> void:
	var c := Pal.RED if full else Color(1, 1, 1, 0.2)
	draw_rect(Rect2(at + Vector2(0, 1), Vector2(7, 3)), c)
	draw_rect(Rect2(at + Vector2(1, 0), Vector2(2, 1)), c)
	draw_rect(Rect2(at + Vector2(4, 0), Vector2(2, 1)), c)
	draw_rect(Rect2(at + Vector2(1, 4), Vector2(5, 1)), c)
	draw_rect(Rect2(at + Vector2(2, 5), Vector2(3, 1)), c)
	draw_rect(Rect2(at + Vector2(3, 6), Vector2(1, 1)), c)


func _coin(at: Vector2, n: int) -> void:
	draw_rect(Rect2(at + Vector2(1, 0), Vector2(4, 6)), Pal.GOLD)
	draw_rect(Rect2(at + Vector2(0, 1), Vector2(6, 4)), Pal.GOLD)
	draw_rect(Rect2(at + Vector2(2, 2), Vector2(2, 2)), Pal.GOLD.darkened(0.3))
	_text(at + Vector2(9, 0), str(n), Pal.GOLD)


# ── Drawing ──────────────────────────────────────────────────────────────────

func _draw() -> void:
	var s := _size()
	match game.mode:
		"menu":
			_draw_menu()
			return
		"run_over":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.5))
			_mid(s.y * 0.4, "RUN OVER", Pal.RED, 3)
			_mid(s.y * 0.4 + 26, "REACHED FIGHT %d OF %d" % [game.stage + 1, Data.RUN.size()], Pal.PAPER)
			_mid(s.y * 0.4 + 40, "TAP", Pal.PAPER_DARK)
			return
		"champion":
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.5))
			_mid(s.y * 0.4, "CHAMPION", Pal.GOLD, 3)
			_mid(s.y * 0.4 + 26, "THE WHOLE RUN BEATEN", Pal.PAPER)
			_mid(s.y * 0.4 + 40, "TAP", Pal.PAPER_DARK)
			return
	_draw_strip()
	match game.mode:
		"prefight":
			_draw_prefight()
		"workshop":
			_draw_workshop()
		"reward", "start":
			_draw_reward()
		"shop":
			_draw_shop()
		"aim":
			_draw_bars()
			_mid(s.y - 40, "TAP", Pal.PAPER, 2)
		"power":
			_draw_bars()
			var bar := Rect2(20, s.y - 36, s.x - 40, 12)
			draw_rect(bar.grow(1), Pal.INK)
			_bar(bar, game.power, Data.PLAYER_COLOR)
			var z0: float = bar.position.x + bar.size.x * Data.PERFECT[0]
			var z1: float = bar.position.x + bar.size.x * Data.PERFECT[1]
			draw_rect(Rect2(z0, bar.position.y - 3, z1 - z0, bar.size.y + 6), Pal.GOLD, false, 1.0)
			_mid(s.y - 52, "TAP", Pal.PAPER)
		"clash":
			_draw_bars()
		"fight_end":
			_draw_bars()
			var word: String = "YOU WIN" if game.won else {"out": "OUT!", "spin": "SPUN OUT", "time": "TOO SLOW"}.get(game.result, "YOU LOSE")
			_mid(s.y * 0.34, word, Pal.GOLD if game.won else Pal.RED, 3)
			if game.won:
				_coin(Vector2(s.x * 0.5 - 12, s.y * 0.34 + 22), game.gold_won)
			elif game.hearts > 0:
				_mid(s.y * 0.34 + 22, "A HEART LOST. TRY AGAIN", Pal.PAPER)
			if game.end_wait <= 0.0:
				_mid(s.y * 0.34 + 36, "TAP", Pal.PAPER_DARK)
	if game.mode in ["aim", "power", "clash"]:
		var pr := pause_button()
		draw_rect(pr, Color(0, 0, 0, 0.45))
		draw_rect(Rect2(pr.position + Vector2(4, 3), Vector2(2, 8)), Pal.PAPER)
		draw_rect(Rect2(pr.position + Vector2(8, 3), Vector2(2, 8)), Pal.PAPER)
	if game.paused:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.55))
		_mid(s.y * 0.5 - 56, "PAUSED", Pal.PAPER, 2)
		var pb := pause_buttons()
		_button(pb.resume, "RESUME", Pal.GOLD)
		_button(pb.restart, "RESTART", Pal.PAPER_DARK)
		_button(pb.menu, "MAIN MENU", Pal.PAPER_DARK)


## Along the top: hearts, gold, which fight.
func _draw_strip() -> void:
	var s := _size()
	draw_rect(Rect2(0, 0, s.x, 12), Color(0, 0, 0, 0.45))
	for k in Data.HEARTS:
		_heart(Vector2(4 + k * 9, 3), game.hearts > k)
	_coin(Vector2(36, 3), game.gold)
	var where: String = ("BOSS" if game.node().kind == "boss" else ("SHOP" if game.node().kind == "shop" else "FIGHT")) + " %d/%d" % [game.stage + 1, Data.RUN.size()]
	_text(Vector2(s.x - 4 - _w(where), 4), where, Pal.PAPER)


## DASH and your aimed gear: charging (filling), ready (gold), being aimed.
func _draw_actions() -> void:
	var ar := action_rects()
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 110.0)
	for id in ar:
		var r: Rect2 = ar[id]
		var ready: bool = game.you.ready(id)
		var full: float = game.you.charge_time(id)
		var k: float = 1.0 - game.you.charge.get(id, 0.0) / maxf(0.01, full)
		var tint := Pal.PAPER_DARK
		if game.aiming == id:
			tint = Pal.PAPER
		elif ready:
			tint = Pal.GOLD.lerp(Pal.PAPER, pulse * 0.35)
		_paper(r, tint)
		if not ready:
			draw_rect(Rect2(r.position.x + 1, r.end.y - 1 - roundf((r.size.y - 2) * k), r.size.x - 2, roundf((r.size.y - 2) * k)), Color(1, 1, 1, 0.3))
		var label: String = "DASH" if id == "dash" else Data.GEAR[id].name
		_center(r, r.position.y + 7, label, Pal.INK if ready else Pal.PENCIL)
		if id != "dash":
			_center(r, r.position.y + 18, "LV%d" % game.gear[id], Pal.PENCIL)
		if game.aiming == id:
			draw_rect(r.grow(2), Data.PLAYER_COLOR, false, 2.0)


## While aiming: a line from your top to where it's aimed (to the rim for a
## laser), or the blast's circle for a missile.
func _draw_aim() -> void:
	if game.aiming == "":
		return
	var s := _size()
	_mid(42, "AIM", Pal.PAPER, 2)
	if not game.aim_shown:
		return
	var cam: Camera3D = game.arena.camera
	var from: Vector2 = game.you.p
	var to: Vector2 = game.aim_at
	var sp := func(q: Vector2) -> Vector2: return cam.unproject_position(Vector3(q.x, Data.bowl_height(q.length()) + 0.4, q.y))
	var col := Data.PLAYER_COLOR
	match game.aiming:
		"missiles":
			var blast := Data.gear_val("missiles", "blast", game.gear.missiles)
			var c3 := Vector3(to.x, Data.bowl_height(to.length()), to.y)
			var c: Vector2 = cam.unproject_position(c3)
			var r: float = c.distance_to(cam.unproject_position(c3 + cam.global_basis.x * blast))  # the orb, as it looks
			draw_arc(c, r, 0.0, TAU, 40, col, 1.5)
			draw_circle(c, r, Color(col, 0.12))
			_dashed(sp.call(from), sp.call(to), col)
		"laser":
			var d := (to - from).normalized()
			draw_line(sp.call(from), sp.call(game._to_rim(from, d)), Color(1, 0.3, 0.25, 0.9), 1.5)
		_:
			_dashed(sp.call(from), sp.call(to), col)
			draw_circle(sp.call(to), 2.5, col)


func _dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var n := int(a.distance_to(b) / 6.0)
	for k in n:
		if k % 2 == 0:
			draw_line(a.lerp(b, k / float(n)), a.lerp(b, (k + 1) / float(n)), col, 1.5)


## A spin bar over every top still going.
func _draw_bars() -> void:
	var cam: Camera3D = game.arena.camera
	for t in game.tops():
		if t.state != "spinning" and t.state != "idle":
			continue
		var at: Vector2 = cam.unproject_position(t.global_position + Vector3(0, 1.4 * t.size, 0))
		var w := roundf(16.0 * t.size) + 4.0
		var r := Rect2(at.x - w * 0.5, at.y - 4, w, 3)
		draw_rect(r.grow(1), Pal.INK)
		_bar(r, t.spin / maxf(1.0, t.max_spin), Data.PLAYER_COLOR if t.team == 0 else Pal.RED)


## The main menu.
func _draw_menu() -> void:
	var s := _size()
	for k in 8:  # a dark band behind the name, fading down
		draw_rect(Rect2(0, k * 9, s.x, 9), Color(0, 0, 0, 0.55 - k * 0.06))
	_mid(14, "SPINTOP", Pal.GOLD, 3)
	var line_w := _w("SPINTOP", 3) + 20
	draw_rect(Rect2(s.x * 0.5 - line_w * 0.5, 40, line_w, 1.5), Pal.GOLD)
	_mid(46, "PICK A TOP. BET. WATCH IT FIGHT.", Pal.PAPER)
	var mb := menu_buttons()
	var first: Rect2 = mb.values()[0]
	var last: Rect2 = mb.settings
	_box(Rect2(first.position.x - 14, first.position.y - 12, first.size.x + 28, last.end.y - first.position.y + 22), Color(0.08, 0.07, 0.09, 0.72), Pal.GOLD.darkened(0.3), 10)
	if mb.has("continue"):
		_button(mb["continue"], "CONTINUE", Pal.GOLD)
		_button(mb.play, "NEW RUN", Pal.PAPER_DARK)
	else:
		_button(mb.play, "LADDER" if SWARM_ON else "PLAY", Pal.GOLD)
	if not LADDER_ON:
		_button(mb.play, "PLAY", Pal.GOLD)
		_button(mb["true"], "TRUE SIM", Color(0.3, 0.55, 0.75))
		_center(mb["true"], mb["true"].end.y + 3, "REAL 3D PHYSICS", Pal.PAPER_DARK)
		_button(mb.city, "SPIN CITY", Color(0.9, 0.4, 0.65))
		_center(mb.city, mb.city.end.y + 3, "THE BETTING HALL", Pal.PAPER_DARK)
		_button(mb.mech, "MECH ARENA", Color(0.5, 0.8, 0.75))
		_center(mb.mech, mb.mech.end.y + 3, "BUILD A ROBOT", Pal.PAPER_DARK)
	if mb.has("swarm"):
		_button(mb.swarm, "SWARM", Pal.GOLD)
	var u: Rect2 = mb.update
	_box(u, Color(1, 1, 1, 0.08), Pal.PAPER_DARK, 8, false)
	_center(u, u.position.y + 4, game.update_label(), Pal.PAPER)
	var ver: String = "V" + game.Update.current()
	_text(Vector2(s.x - 6 - _w(ver), s.y - 12), ver, Pal.PAPER_DARK)
	var st: Rect2 = mb.settings
	_box(st, Color(1, 1, 1, 0.08), Pal.PAPER_DARK, 8, false)
	_center(st, st.position.y + 4, "SETTINGS", Pal.PAPER)
	if game.testing:
		_text(Vector2(6, s.y - 12), "TESTING MODE", Pal.GOLD)
	if game.settings_open:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6))
		var sr := settings_rects()
		_paper(sr.panel)
		_center(sr.panel, sr.panel.position.y + 8, "SETTINGS", Pal.INK, 2)
		var tr: Rect2 = sr.testing
		_box(tr, Pal.GOLD if game.testing else Pal.PAPER_DARK, Pal.INK.lerp(Pal.PAPER_DARK, 0.4), 6, false)
		_text(tr.position + Vector2(8, 4), "TESTING MODE", Pal.INK)
		_text(tr.position + Vector2(8, 14), "$100,000, NO BET LIMIT", Pal.PENCIL)
		var onoff := "ON" if game.testing else "OFF"
		_text(Vector2(tr.end.x - 8 - _w(onoff, 2), tr.position.y + 6), onoff, Pal.INK, 2)
		_button(sr.back, "BACK", Pal.GOLD)


func _back() -> void:
	var bb := back_button()
	draw_rect(bb, Color(0, 0, 0, 0.45))
	_text(bb.position + Vector2(4, 4), "< MENU", Pal.PAPER)


## Before a fight: who's next, your top (stats, slots), FIGHT.
func _draw_prefight() -> void:
	_back()
	var boss: bool = game.node().kind == "boss"
	_mid(36, "BOSS" if boss else "NEXT FIGHT", Pal.RED if boss else Pal.GOLD, 2)
	_mid(54, game.foes_text(), Pal.PAPER)
	_draw_top_panel()
	var f := fight_button()
	_paper(f, Pal.GOLD)
	_center(f, f.position.y + 4, "FIGHT", Pal.INK, 2)
	_button(workshop_button(), "WORKSHOP", Pal.PAPER_DARK)


## The paint screen: two rows of colours, the pattern, the icon, DONE.
## The workshop: its tabs, the panel, SHAPE or PAINT, DONE.
func _draw_workshop() -> void:
	_mid(36, "WORKSHOP", Pal.GOLD, 2)
	var pr := paint_panel()
	var tr := tab_rects()
	for key in tr:
		var on: bool = game.tab == key
		draw_rect(tr[key], Pal.PAPER if on else Pal.PAPER_DARK)
		draw_rect(tr[key], Pal.INK, false, 1.0)
		_center(tr[key], tr[key].position.y + 5, key.to_upper(), Pal.INK if on else Pal.PENCIL)
	_paper(pr)
	if game.tab == "shape":
		_draw_shape()
	else:
		_draw_paint()
	_button(done_button(), "DONE", Pal.GOLD)


## SHAPE: the material it takes (a pip a point, of your cap); a row each:
## - and + (a pip a step: each one a point) or < and > for the free choices;
## what it makes your top (against how it was when you came in).
func _draw_shape() -> void:
	var pr := paint_panel()
	var x0 := pr.position.x + 6
	var rows := shape_rows()
	var used: int = Data.points(game.shape)
	var cap: int = game.material_cap()
	var flash: bool = game.material_flash > 0.0 and int(game.material_flash * 10.0) % 2 == 0
	_text(Vector2(x0, pr.position.y + 6), "MATERIAL", Pal.RED if flash else Pal.INK)
	var mx: float = rows.size.minus.position.x
	for k in cap:
		var c := Pal.GOLD.darkened(0.1) if k < used else Color(0, 0, 0, 0.15)
		if flash:
			c = Pal.RED if k < used else Color(1, 0, 0, 0.25)
		draw_rect(Rect2(mx + k * 7, pr.position.y + 7, 5, 7), c)
	var mt := "%d/%d" % [used, cap]
	_text(Vector2(pr.end.x - 6 - _w(mt), pr.position.y + 6), mt, Pal.RED if flash else Pal.INK)
	for key in Data.SHAPE_ORDER:
		var row: Dictionary = rows[key]
		var costed: bool = key in Data.SHAPE_COSTED
		var steps: Array = Data.SHAPE_STEPS[key]
		var at := Data.step_of(key, game.shape[key])
		_text(Vector2(x0, row.mid.position.y + 3), Data.SHAPE_NAMES[key], Pal.PENCIL)
		var can_down: bool = not costed or at > 0
		var can_up: bool = not costed or (at < steps.size() - 1 and used < cap)
		_button(row.minus, "-" if costed else "<", Pal.PAPER_DARK if can_down else Pal.PAPER)
		_button(row.plus, "+" if costed else ">", Pal.PAPER_DARK if can_up else Pal.PAPER)
		var mid: Rect2 = row.mid
		if costed:  # a pip a step up (a point each)
			var n := steps.size() - 1
			var pw := floorf((mid.size.x - (n - 1) * 2) / n)
			var x := mid.position.x + roundf((mid.size.x - (n * pw + (n - 1) * 2)) * 0.5)
			for k in n:
				draw_rect(Rect2(x + k * (pw + 2), mid.position.y + 4, pw, 7), Data.PLAYER_COLOR if k < at else Color(0, 0, 0, 0.15))
		else:
			_center(mid, mid.position.y + 3, _shape_value(key), Pal.INK)
		if costed:
			var vt := _shape_value(key)
			_text(Vector2(pr.end.x - 6 - _w(vt), mid.position.y + 3), vt, Pal.INK)
	# what it makes your top, against how it was
	var now := Data.shape_stats(game.shape, game.stats)
	var was := Data.shape_stats(game.shape_before, game.stats)
	var bars := [["ATTACK", "atk", 2.0], ["DEFENCE", "guard", 0.3], ["WEIGHT", "mass", 2.4], ["SPIN TIME", "time", 90.0]]
	now.time = now.spin / now.drain
	was.time = was.spin / was.drain
	var y := pr.position.y + 22 + Data.SHAPE_ORDER.size() * 19 + 4
	var bx: float = mx
	var bw: float = pr.end.x - 6 - bx
	for row in bars:
		var a: float = clampf(was[row[1]] / row[2], 0.0, 1.0)
		var b: float = clampf(now[row[1]] / row[2], 0.0, 1.0)
		_text(Vector2(x0, y), row[0], Pal.PENCIL)
		var br := Rect2(bx, y + 1, bw, 6)
		draw_rect(br, Color(0, 0, 0, 0.15))
		draw_rect(Rect2(br.position, Vector2(roundf(br.size.x * minf(a, b)), br.size.y)), Pal.PENCIL)
		if b > a:
			draw_rect(Rect2(br.position.x + roundf(br.size.x * a), br.position.y, roundf(br.size.x * (b - a)), br.size.y), NEW)
		elif b < a:
			draw_rect(Rect2(br.position.x + roundf(br.size.x * b), br.position.y, roundf(br.size.x * (a - b)), br.size.y), Pal.RED)
		y += 11


func _shape_value(key: String) -> String:
	var v: float = game.shape[key]
	match key:
		"size":
			return "%d%%" % roundi(v * 100.0)
		"blades":
			return str(roundi(v))
		"style":
			return ["ROUND", "HOOK", "FANG"][Data.step_of(key, v)]
		"rim":
			return ["CENTRE", "MIDDLE", "RIM"][Data.step_of(key, v)]
	return "%d%%" % roundi(v * 100.0)


## PAINT: two rows of colours, the pattern, the icon.
func _draw_paint() -> void:
	var pr := paint_panel()
	var x0 := pr.position.x + 6
	for row in 2:
		_text(Vector2(x0, pr.position.y + 5 + row * 30), "COLOUR" if row == 0 else "SECOND COLOUR", Pal.PENCIL)
		var picked: int = game.paint.color if row == 0 else game.paint.color2
		var sw := swatches(row)
		for i in sw.size():
			draw_rect(sw[i], Data.PAINTS[i])
			draw_rect(sw[i], Pal.INK, false, 1.0)
			if i == picked:
				draw_rect(sw[i].grow(2), Pal.INK, false, 2.0)
	_text(Vector2(x0, pr.position.y + 65), "PATTERN", Pal.PENCIL)
	var pa := pattern_arrows()
	_button(pa[0], "<", Pal.PAPER_DARK)
	_button(pa[1], ">", Pal.PAPER_DARK)
	_center(pr, pa[0].position.y + 4, game.paint.pattern.to_upper(), Pal.INK)
	_text(Vector2(x0, pr.position.y + 96), "ICON", Pal.PENCIL)
	var ir := icon_rects()
	for i in ir.size():
		var r: Rect2 = ir[i]
		var id: String = Data.ICON_ORDER[i]
		draw_rect(r, Pal.PAPER_DARK if id != game.paint.icon else Pal.PAPER)
		draw_rect(r, Pal.INK, false, 1.0 if id != game.paint.icon else 2.0)
		if id == "":
			_center(r, r.position.y + r.size.y * 0.5 - 4, "-", Pal.PENCIL)
			continue
		var rows: Array = Data.ICONS[id]
		var px := floorf((r.size.x - 2) / 11.0)
		var o := r.position + ((r.size - Vector2(11, 11) * px) * 0.5).floor()
		for y in rows.size():
			for x in rows[y].length():
				if rows[y][x] == "#":
					draw_rect(Rect2(o + Vector2(x, y) * px, Vector2(px, px)), Pal.INK)


## Your top: its three stats and its gear slots.
func _draw_top_panel() -> void:
	var pr := panel_rect()
	_paper(pr)
	var y := pr.position.y + 6
	for st in Data.STATS:
		var lvl: int = game.stats[st]
		_text(Vector2(pr.position.x + 6, y), Data.STAT_NAMES[st], Pal.PENCIL)
		_pips(Vector2(pr.position.x + 50, y), lvl)
		var num: Array = Data.stat_number(st, lvl)
		var txt: String = num[0] + " " + num[1]
		_text(Vector2(pr.end.x - 6 - _w(txt), y), txt, Pal.PENCIL)
		y += 10
	_text(Vector2(pr.position.x + 6, pr.position.y + 44), "GEAR", Pal.PENCIL)
	var ids: Array = game.gear.keys()
	var sr := slot_rects()
	for i in sr.size():
		var r: Rect2 = sr[i]
		if i >= game.slots:
			draw_rect(r, Color(0, 0, 0, 0.08))
			draw_rect(r, Pal.PAPER_DARK, false, 1.0)
			_center(r, r.position.y + 10, "LOCKED", Pal.PAPER_DARK)
		elif i < ids.size():
			draw_rect(r, Pal.PAPER_DARK)
			draw_rect(r, Pal.INK, false, 1.0)
			_center(r, r.position.y + 5, Data.GEAR[ids[i]].name, Pal.INK)
			_center(r, r.position.y + 15, "LV%d" % game.gear[ids[i]], Pal.PENCIL)
		else:
			draw_rect(r, Pal.INK, false, 1.0)
			_center(r, r.position.y + 10, "EMPTY", Pal.PENCIL)


## What an offer is called and what it does / changes, as lines:
## [text, colour] each.
func _offer_lines(o: Dictionary, w: float) -> Array:
	var out := []
	match o.kind:
		"stat":
			var lvl: int = game.stats[o.id]
			var a: Array = Data.stat_number(o.id, lvl)
			var b: Array = Data.stat_number(o.id, lvl + 1)
			out.append(["LV%d>%d" % [lvl, lvl + 1], NEW])
			out.append([a[0], Pal.PENCIL])
			out.append([a[1] + ">" + b[1], Pal.INK])
		"gear":
			var lvl: int = int(game.gear.get(o.id, 0))
			if lvl == 0 and Data.COMBOS.has(o.id):
				var pair: Array = Data.COMBOS[o.id]
				out.append(["COMBO", NEW])
				out.append([Data.GEAR[pair[0]].name + " + " + Data.GEAR[pair[1]].name, Pal.INK])
				for line in _wrap(Data.GEAR[o.id].line, w):
					out.append([line, Pal.PENCIL])
			elif lvl == 0:
				out.append(["NEW", NEW])
				for line in _wrap(Data.GEAR[o.id].line, w):
					out.append([line, Pal.PENCIL])
			else:
				out.append(["LV%d>%d" % [lvl, lvl + 1], NEW])
			for pair in Data.gear_lines(o.id, lvl, lvl + 1):
				out.append([pair[0], Pal.PENCIL])
				out.append([pair[1], Pal.INK])
		"dash":
			var dl: int = game.dash_lv
			out.append(["LV%d>%d" % [dl, dl + 1], NEW])
			out.append(["SPEED", Pal.PENCIL])
			out.append(["%.1f>%.1f" % [Data.DASH.speed[dl - 1], Data.DASH.speed[dl]], Pal.INK])
			out.append(["READY IN", Pal.PENCIL])
			out.append(["%.0fS>%.0fS" % [Data.DASH.charge[dl - 1], Data.DASH.charge[dl]], Pal.INK])
		"slot":
			out.append(["ONE MORE GEAR", Pal.PENCIL])
			out.append(["%d>%d SLOTS" % [game.slots, game.slots + 1], Pal.INK])
		"heart":
			out.append(["A HEART BACK", Pal.PENCIL])
	return out


func _offer_name(o: Dictionary) -> String:
	match o.kind:
		"stat":
			return "+1 " + Data.STAT_NAMES[o.id]
		"gear":
			return Data.GEAR[o.id].name
		"slot":
			return "+1 SLOT"
		"dash":
			return "DASH"
	return "+1 HEART"


## A fight won: pick one of three. Each card shows what it changes.
func _draw_reward() -> void:
	var s := _size()
	_mid(s.y * 0.5 - 70, "PICK YOUR WEAPON" if game.mode == "start" else "PICK ONE", Pal.GOLD, 2)
	var rr := reward_rects()
	for i in rr.size():
		var o: Dictionary = game.offers[i]
		var r: Rect2 = rr[i]
		_paper(r)
		_center(r, r.position.y + 5, _offer_name(o), Pal.INK)
		draw_rect(Rect2(r.position.x + 4, r.position.y + 13, r.size.x - 8, 1), Pal.PAPER_DARK)
		var y := r.position.y + 18
		if o.kind == "stat":
			_pips(Vector2(r.get_center().x - 24, y), game.stats[o.id], 1)
			y += 10
		for line in _offer_lines(o, r.size.x - 8):
			_center(r, y, line[0], line[1])
			y += 9


## The shop: rows to buy (each shows what it changes), LEAVE.
func _draw_shop() -> void:
	var s := _size()
	_back()
	_mid(36, "SHOP", Pal.GOLD, 2)
	_mid(54, "TAP TO BUY", Pal.PAPER_DARK)
	var sr := shop_rects()
	for i in sr.size():
		var o: Dictionary = game.offers[i]
		var r: Rect2 = sr[i]
		var sold: bool = o.get("sold", false)
		var ok: bool = game.can_buy(i)
		_paper(r, Pal.PAPER if ok else Pal.PAPER_DARK)
		var ink := Pal.INK if not sold else Pal.PENCIL
		_text(r.position + Vector2(5, 5), _offer_name(o), ink)
		var bits := []
		for line in _offer_lines(o, 999):
			if line[1] == Pal.INK and not bits.is_empty():  # a number: with its name
				bits[-1] = bits[-1] + " " + line[0]
			else:
				bits.append(line[0])
		var need := ""
		if not sold and o.kind == "gear" and not game.gear.has(o.id) and game.free_slots() <= 0:
			need = "NO SLOT"
		var room: float = r.size.x - 10 - (_w(need) + 6 if need != "" else 0)
		var detail := ""
		for b in bits:  # whole words only, as many as fit
			var t: String = b if detail == "" else detail + "  " + b
			if _w(t) > room:
				break
			detail = t
		_text(r.position + Vector2(5, 16), detail, Pal.PENCIL)
		if sold:
			_text(Vector2(r.end.x - 5 - _w("SOLD"), r.position.y + 10), "SOLD", Pal.PENCIL)
		else:
			if need != "":
				_text(Vector2(r.end.x - 5 - _w(need), r.position.y + 16), need, Pal.RED)
			_coin(Vector2(r.end.x - 26, r.position.y + 5), o.price)
	_draw_top_panel_small()
	var lb := leave_button()
	_button(lb, "LEAVE", Pal.GOLD)


## In the shop, under the rows: your stats and gear in one line each.
func _draw_top_panel_small() -> void:
	var s := _size()
	var y := s.y - 62
	var x := 8.0
	for st in Data.STATS:
		_text(Vector2(x, y), Data.STAT_NAMES[st], Pal.PAPER_DARK)
		_text(Vector2(x + _w(Data.STAT_NAMES[st]) + 3, y), str(game.stats[st]), Pal.PAPER)
		x += _w(Data.STAT_NAMES[st]) + 16
	var bits := []
	for id in game.gear:
		bits.append("%s %d" % [Data.GEAR[id].name, game.gear[id]])
	var line := "GEAR %d/%d: " % [game.gear.size(), game.slots] + ("  ".join(bits) if not bits.is_empty() else "NONE")
	_text(Vector2(8, y + 10), line, Pal.PAPER_DARK)
