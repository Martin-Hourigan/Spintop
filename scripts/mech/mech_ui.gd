extends Control
## MECH ARENA screens, drawn over the 3D view.

const D = preload("res://scripts/mech/mech_data.gd")
const Pal = preload("res://scripts/pal.gd")

const SLOT_NAMES := {"arm_l": "LEFT ARM", "arm_r": "RIGHT ARM", "arm_l2": "LOW LEFT ARM", "arm_r2": "LOW RIGHT ARM",
	"sh_l": "LEFT SHOULDER", "sh_r": "RIGHT SHOULDER", "sh_l2": "BACK L SHOULDER", "sh_r2": "BACK R SHOULDER",
	"back": "BACK", "back2": "BACK 2", "back3": "BACK 3", "head": "HEAD", "head2": "HEAD 2"}

var g


func garage_rects() -> Dictionary:
	var slots := {}
	var y := 214.0
	for slot in D.FRAMES[g.player.frame].slots:
		slots[slot] = Rect2(8, y, 200, 13)
		y += 15
	return {"frame": Rect2(8, 194, 200, 16), "slots": slots, "shop": Rect2(8, 338, 56, 20),
		"fight": Rect2(70, 338, 138, 20), "menu": Rect2(8, 364, 56, 14)}


func shop_rects() -> Dictionary:
	var items := {}
	var y := 30.0
	for id in g.shop_items():
		items[id] = Rect2(8, y, 200, 12)
		y += 13
	return {"items": items, "back": Rect2(8, 362, 56, 16)}


func speed_rect() -> Rect2:
	return Rect2(172, 362, 36, 16)


func _txt(at: Vector2, s: String, col: Color, scale := 1) -> void:
	Pal.text(self, at.floor(), s, col, scale)


func _mid(r: Rect2, s: String, col: Color, scale := 1) -> void:
	_txt(Vector2(r.position.x + (r.size.x - Pal.width(s, scale)) * 0.5, r.position.y + (r.size.y - 5 * scale) * 0.5), s, col, scale)


func _panel(r: Rect2, bg: Color, edge: Color) -> void:
	draw_rect(r, bg)
	draw_rect(r, edge, false, 1.0)


func _button(r: Rect2, s: String, col: Color, on := true) -> void:
	_panel(r, col.darkened(0.65) if on else Color(0.1, 0.1, 0.12), col if on else g.DIM.darkened(0.4))
	_mid(r, s, col if on else g.DIM)


func _bar(r: Rect2, f: float, col: Color) -> void:
	draw_rect(r, Color(0.05, 0.05, 0.07))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(f, 0.0, 1.0), r.size.y)), col)
	draw_rect(r, Color(0, 0, 0, 0.6), false, 1.0)


func _draw() -> void:
	if g == null:
		return
	match g.screen:
		"garage":
			_garage()
		"shop":
			_shop()
		"fight", "result":
			_fight()


func _top() -> void:
	draw_rect(Rect2(0, 0, 216, 22), g.PANEL)
	draw_line(Vector2(0, 22), Vector2(216, 22), g.EDGE)
	_txt(Vector2(6, 4), "MECH ARENA", g.TEXT)
	var m := "$%d" % g.money
	_txt(Vector2(210 - Pal.width(m), 4), m, Color(0.95, 0.8, 0.45))
	var lg: Dictionary = D.LEAGUES[g.league]
	var line: String = lg.name + " LEAGUE   " + ("CHAMPION" if g.champion else "RIVAL %d OF %d" % [g.rung + 1, D.LADDER])
	_txt(Vector2(6, 13), line, lg.glow)


func _garage() -> void:
	_top()
	var r := garage_rects()
	_panel(Rect2(0, 188, 216, 196), g.PANEL, g.EDGE)
	var fr: Dictionary = D.FRAMES[g.player.frame]
	var used := D.points(g.player)
	_panel(r.frame, Color(0.18, 0.2, 0.26), g.EDGE)
	_txt(r.frame.position + Vector2(4, 6), "< " + fr.name + " >", g.TEXT)
	var cap := "HP %d   CAP %d/%d" % [fr.hp, used, fr.cap]
	_txt(Vector2(r.frame.end.x - 4 - Pal.width(cap), r.frame.position.y + 6), cap, g.GOOD if used <= fr.cap else g.WARN)
	for slot in r.slots:
		var rr: Rect2 = r.slots[slot]
		var id: String = g.player.parts[slot]
		draw_rect(rr, Color(1, 1, 1, 0.04))
		_txt(rr.position + Vector2(4, 4), SLOT_NAMES[slot], g.DIM)
		var nm: String = D.PARTS[id].name if id != "" else ("PUNCH" if D.slot_kind(slot) == "arm" else "-")
		_txt(Vector2(rr.end.x - 16 - Pal.width(nm), rr.position.y + 4), nm, g.TEXT if id != "" else g.DIM)
		if id != "":
			_txt(Vector2(rr.end.x - 8, rr.position.y + 4), str(D.PARTS[id].pts), Color(0.95, 0.8, 0.45))
	_button(r.shop, "SHOP", Color(0.95, 0.8, 0.45))
	var rv: Dictionary = g.next_rival()
	_button(r.fight, "FIGHT " + rv.name, g.GOOD)
	_button(r.menu, "MENU", g.DIM)
	# the rival, small
	_txt(Vector2(70, 366), D.FRAMES[rv.frame].name + " FRAME", g.DIM)


func _shop() -> void:
	_top()
	_panel(Rect2(0, 24, 216, 360), g.PANEL, g.EDGE)
	var r := shop_rects()
	for id in r.items:
		var rr: Rect2 = r.items[id]
		var is_frame: bool = D.FRAMES.has(id)
		var nm: String = (D.FRAMES[id].name + " FRAME") if is_frame else D.PARTS[id].name
		var price: int = D.FRAMES[id].price if is_frame else D.PARTS[id].price
		var have: bool = (id in g.frames) if is_frame else g.owned.get(id, 0) > 0
		var can: bool = g.money >= price and not (is_frame and have)
		draw_rect(rr, Color(1, 1, 1, 0.05) if can else Color(0, 0, 0, 0.1))
		_txt(rr.position + Vector2(4, 4), nm, g.TEXT if can else g.DIM)
		var where := ""
		if not is_frame:
			where = "/".join(D.PARTS[id].fits.map(func(k): return {"arm": "ARM", "sh": "SH", "back": "BACK", "head": "HEAD"}[k]))
			if g.owned.get(id, 0) > 0:
				where += "  X%d" % g.owned[id]
		elif have:
			where = "OWNED"
		_txt(Vector2(rr.position.x + 92, rr.position.y + 4), where, g.DIM)
		var ps := "$%d" % price
		_txt(Vector2(rr.end.x - 4 - Pal.width(ps), rr.position.y + 4), ps, Color(0.95, 0.8, 0.45) if can else g.DIM)
	_button(r.back, "BACK", g.DIM)


func _fight() -> void:
	var s = g.sim
	draw_rect(Rect2(0, 0, 216, 34), g.PANEL)
	draw_line(Vector2(0, 34), Vector2(216, 34), g.EDGE)
	for i in 2:
		var b = s.bots[i]
		var x := 6.0 if i == 0 else 114.0
		var col: Color = b.build.color.lightened(0.25)
		_txt(Vector2(x, 4), b.name, col)
		_bar(Rect2(x, 12, 96, 6), b.hp / b.hp_max, Color(0.55, 0.85, 0.5))
		_bar(Rect2(x, 21, 96, 4), b.spin / b.spin_max, Color(0.45, 0.8, 0.9))
		var st := "%d HP" % ceili(b.hp)
		_txt(Vector2(x + 96 - Pal.width(st), 4), st, g.DIM)
	var left := maxf(0.0, D.FIGHT_LIMIT - s.t)
	var clock := "%d" % ceili(left)
	_txt(Vector2(108 - Pal.width(clock) * 0.5, 28), clock, g.TEXT)
	_button(speed_rect(), "X%d" % g.speed, g.TEXT)
	if g.screen == "result":
		var won: bool = s.winner == 0
		var r := Rect2(18, 150, 180, 64)
		_panel(r, g.PANEL, g.GOOD if won else g.WARN)
		_mid(Rect2(r.position.x, r.position.y + 6, r.size.x, 12), "YOU WIN" if won else "YOU LOSE", g.GOOD if won else g.WARN, 2)
		var how: String = {"BROKEN": "BROKEN", "TOPPLED": "TOPPLED", "JUDGES": "ON THE JUDGES"}.get(s.how, s.how)
		var who: String = s.bots[1 - s.winner].name
		_mid(Rect2(r.position.x, r.position.y + 26, r.size.x, 8), (who + " " + how) if s.how != "JUDGES" else how, g.TEXT)
		_mid(Rect2(r.position.x, r.position.y + 38, r.size.x, 8), "+$%d" % g.prize, Color(0.95, 0.8, 0.45))
		_mid(Rect2(r.position.x, r.position.y + 52, r.size.x, 8), "TAP", g.DIM)
