class_name WorldRenderer
extends Control

## High-speed Comic-Book 2D Vector Renderer for Godot 4.8 (GL Compatibility)
## Draws parallax Manhattan skylines, skyscrapers, Verlet catenary webs, 2-bone IK Spider-Man,
## Doc Ock's 4 IK steel tentacles, weather, lightning, speed lines & comic SFX popups.

const INK := Color("0f1018")
const CRIMSON := Color("e11d38")
const BLUE := Color("2563eb")
const BLUE_DARK := Color("1d4ed8")
const GOLD := Color("facc15")
const CYAN := Color("38bdf8")

const TOD_PALETTES := {
	"dusk": {"sky_top": Color("161b3e"), "sky_mid": Color("512a5c"), "sky_bot": Color("f07152"), "sun": Color("ffd166"), "far": Color("261e42"), "mid": Color("1a1d38"), "win": Color("fde68a")},
	"sunset": {"sky_top": Color("1e2749"), "sky_mid": Color("b53f4b"), "sky_bot": Color("ffb347"), "sun": Color("fff1a8"), "far": Color("47253e"), "mid": Color("2a1c36"), "win": Color("fef08a")},
	"storm": {"sky_top": Color("080d1a"), "sky_mid": Color("152238"), "sky_bot": Color("29405c"), "sun": Color("94a3b8"), "far": Color("0f172a"), "mid": Color("0a1020"), "win": Color("67e8f9")},
	"dawn": {"sky_top": Color("1e3a5f"), "sky_mid": Color("e07a5f"), "sky_bot": Color("ffe599"), "sun": Color("fffbeb"), "far": Color("3d3354"), "mid": Color("27233f"), "win": Color("fef3c7")},
}

var game_state: Dictionary = {}
var _far_layer: Array = []
var _mid_layer: Array = []
var _far_span: float = 2800.0
var _mid_span: float = 2600.0
var _rain: Array = []
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_far_layer = _gen_parallax(28, 0.35)
	_far_span = float(_far_layer[-1].x + _far_layer[-1].w + 200.0)
	_mid_layer = _gen_parallax(26, 0.65)
	_mid_span = float(_mid_layer[-1].x + _mid_layer[-1].w + 200.0)
	for i in 105:
		_rain.append({"x": randf(), "y": randf(), "len": randf_range(12.0, 26.0), "spd": randf_range(0.7, 1.25)})

func _gen_parallax(count: int, bias: float) -> Array:
	var arr: Array = []
	var x := -300.0
	for i in count:
		var bw := randf_range(65.0, 165.0)
		var bh := (randf_range(120.0, 350.0)) * bias + 70.0
		arr.append({"x": x, "w": bw, "h": bh, "spire": randf() > 0.72, "seed": randf() * 100.0})
		x += bw + randf_range(8.0, 28.0)
	return arr

func _draw() -> void:
	if game_state.is_empty():
		return
	var sz := size
	var w := sz.x
	var h := sz.y
	var world: Dictionary = game_state.world
	var p: Dictionary = game_state.player
	var cam: Dictionary = game_state.cam
	var t: float = game_state.time
	var tod: String = game_state.tod
	var wind_ms: float = game_state.wind_ms
	var pal: Dictionary = TOD_PALETTES.get(tod, TOD_PALETTES["dusk"])

	# 1. Sky vertical gradient quad
	var sky_pts := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.58), Vector2(0, h * 0.58)])
	draw_polygon(sky_pts, PackedColorArray([pal.sky_top, pal.sky_top, pal.sky_mid, pal.sky_mid]))
	var sky_pts2 := PackedVector2Array([Vector2(0, h * 0.58), Vector2(w, h * 0.58), Vector2(w, h), Vector2(0, h)])
	draw_polygon(sky_pts2, PackedColorArray([pal.sky_mid, pal.sky_mid, pal.sky_bot, pal.sky_bot]))

	# Sun disc
	if tod != "storm":
		var sun_x := w * 0.76 - fmod(cam.x * 0.012, w * 0.25)
		var sun_y := h * 0.24
		draw_circle(Vector2(sun_x, sun_y), 95.0, Color(pal.sun.r, pal.sun.g, pal.sun.b, 0.16))
		draw_circle(Vector2(sun_x, sun_y), 58.0, Color(pal.sun.r, pal.sun.g, pal.sun.b, 0.30))
		draw_circle(Vector2(sun_x, sun_y), 34.0, pal.sun)

	# 2. Parallax Manhattan Skylines
	_draw_parallax(w, h, _far_layer, _far_span, cam.x * 0.09, pal.far, pal.win, 0.24, t, 0.5)
	_draw_parallax(w, h, _mid_layer, _mid_span, cam.x * 0.22, pal.mid, pal.win, 0.40, t, 0.9)

	var lflash: float = game_state.lightning_flash
	if lflash > 0.02:
		draw_rect(Rect2(0, 0, w, h), Color(0.88, 0.95, 1.0, lflash * 0.45))

	# Camera World Transform
	var shake: float = game_state.screen_shake
	var sx := (randf() - 0.5) * shake
	var sy := (randf() - 0.5) * shake
	var zoom: float = cam.zoom
	draw_set_transform(Vector2(w * 0.5 + sx, h * 0.5 + sy) - Vector2(cam.x, cam.y) * zoom, 0.0, Vector2(zoom, zoom))

	var half_w := (w * 0.5) / zoom + 260.0
	var vmin_x: float = cam.x - half_w
	var vmax_x: float = cam.x + half_w

	# 3. Street & moving yellow cabs
	_draw_street(world.bounds.street_y, vmin_x, vmax_x, t)

	# 4. Swing Anchors
	for a in world.anchors:
		if a.x < vmin_x or a.x > vmax_x:
			continue
		_draw_anchor(a, t)

	# 5. Skyscrapers
	for b in world.buildings:
		if b.x + b.w < vmin_x or b.x > vmax_x:
			continue
		_draw_building(b, pal, t)

	# 6. Story items
	for bc in world.beacons:
		if not bc.collected:
			_draw_beacon(bc, t)
	for r in world.rescues:
		if not r.saved:
			_draw_rescue(r, t)
	for tf in world.transformers:
		_draw_transformer(tf, t)
	if world.goal_active and world.goal_x != 0.0:
		_draw_goal(world.goal_x, world.goal_y, t)

	# 7. Target Reticle
	var aim: Dictionary = game_state.aim_anchor
	if not aim.is_empty() and not p.web_attached:
		_draw_reticle(aim.x, aim.y, t, aim.get("sky_anchor", false))

	# 8. Drones & Doc Ock Boss
	for d in world.drones:
		if d.alive:
			_draw_drone(d, t)
	var boss: Dictionary = world.boss
	if not boss.is_empty() and boss.hp > 0:
		_draw_doc_ock(boss, t)

	# 9. Debris
	for db in game_state.debris:
		_draw_debris(db)

	# 10. Trailing broken webs
	for tr in game_state.trailing_ropes:
		if tr.active:
			_draw_verlet_rope(tr, 0.0, tr.fade * 0.72, false)

	# 11. Active Swing Web & Zip Twin Webs
	if p.web_attached:
		var t_norm := clampf(float(p.web_tension_n) / 2800.0, 0.0, 1.0)
		_draw_verlet_rope(p.web_rope, t_norm, 1.0, p.web_taut)
		draw_circle(Vector2(p.web_ax, p.web_ay), 4.5 + t_norm * 2.5, INK)
		draw_circle(Vector2(p.web_ax, p.web_ay), 3.0 + t_norm * 2.0, Color.WHITE)
	if p.zip_timer > 0.0:
		var zt := Vector2(p.zip_tx, p.zip_ty)
		draw_line(Vector2(p.x - 10, p.y - 6), zt, INK, 5.0)
		draw_line(Vector2(p.x + 10, p.y - 6), zt, INK, 5.0)
		draw_line(Vector2(p.x - 10, p.y - 6), zt, Color("e0f2fe"), 2.4)
		draw_line(Vector2(p.x + 10, p.y - 6), zt, Color("e0f2fe"), 2.4)

	# 12. Articulated 2-Bone IK Spider-Man!
	_draw_spiderman(p, t)

	# 13. Web Bolts & Enemy Shots
	for wb in game_state.web_bolts:
		var pos := Vector2(wb.x, wb.y)
		var tail := Vector2(wb.x - wb.vx * 0.02, wb.y - wb.vy * 0.02)
		draw_line(tail, pos, INK, 5.5)
		draw_line(tail, pos, Color.WHITE, 2.8)
		draw_circle(pos, 4.5, Color("e0f2fe"))
	for es in game_state.enemy_shots:
		var ep := Vector2(es.x, es.y)
		var rr: float = es.get("r", 6.0)
		draw_circle(ep, rr + 2.0, INK)
		draw_circle(ep, rr, es.get("color", Color("f43f5e")))
		draw_circle(ep, rr * 0.45, Color("fef08a"))

	# 14. Particles
	for pt in game_state.particles:
		var a := clampf(pt.life / pt.max_life, 0.0, 1.0)
		var col: Color = pt.color
		col.a = a
		if pt.get("shape", "") == "ring":
			draw_arc(Vector2(pt.x, pt.y), pt.size * (1.8 - a), 0.0, TAU, 24, col, 3.0 * a)
		else:
			draw_circle(Vector2(pt.x, pt.y), pt.size * a + 0.5, col)

	# 15. Floating Comic SFX
	for ft in game_state.floating_texts:
		var a := clampf(ft.life / 0.3, 0.0, 1.0)
		var fc: Color = ft.color
		fc.a = a
		var fsize: int = ft.get("size", 20)
		var pos := Vector2(ft.x - float(ft.text.length()) * fsize * 0.25, ft.y)
		draw_string(_font, pos + Vector2(2, 2), ft.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.05, 0.06, 0.09, a))
		draw_string(_font, pos, ft.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, fc)

	# Reset to screen space
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 16. Speed Lines
	if p.speed_ms > 23.0:
		var amt := clampf((p.speed_ms - 23.0) / 18.0, 0.0, 1.0)
		for i in 14:
			var ly := fmod(i * 67.0 + sin(t * 14.0 + i) * 20.0, h)
			var lx := fmod(i * 213.0 - t * 1300.0 + 4000.0, w + 200.0) - 100.0
			draw_line(Vector2(lx, ly), Vector2(lx + 70.0 + amt * 80.0, ly), Color(1, 1, 1, amt * 0.32), 2.0)

	# 17. Storm Rain slanted by real wind
	if tod == "storm":
		var slant := wind_ms * 2.2
		var rc := Color(0.73, 0.90, 1.0, 0.44)
		for d in _rain:
			var rx := fmod(d.x * w + t * wind_ms * 48.0 + 4000.0, w)
			var ry := fmod(d.y * h + t * 860.0 * d.spd, h)
			draw_line(Vector2(rx, ry), Vector2(rx + slant, ry + d.len), rc, 1.5)

	# 18. Objective Arrow
	var target: Dictionary = game_state.objective_target
	if not target.is_empty():
		var scr := Vector2((target.x - cam.x) * zoom + w * 0.5, (target.y - cam.y) * zoom + h * 0.5)
		if scr.x < 30 or scr.x > w - 30 or scr.y < 30 or scr.y > h - 30:
			var ang := atan2(scr.y - h * 0.5, scr.x - w * 0.5)
			var ex := clampf(w * 0.5 + cos(ang) * w * 0.42, 42.0, w - 42.0)
			var ey := clampf(h * 0.5 + sin(ang) * h * 0.36, 72.0, h - 90.0)
			var tip := Vector2(ex, ey) + Vector2(cos(ang), sin(ang)) * 14.0
			var l := Vector2(ex, ey) + Vector2(cos(ang + 2.4), sin(ang + 2.4)) * 11.0
			var r_pt := Vector2(ex, ey) + Vector2(cos(ang - 2.4), sin(ang - 2.4)) * 11.0
			draw_colored_polygon(PackedVector2Array([tip, l, r_pt]), GOLD)
			draw_polyline(PackedVector2Array([tip, l, r_pt, tip]), INK, 2.5)

func _draw_parallax(w: float, h: float, layer: Array, span: float, off_x: float, col: Color, win_col: Color, alpha: float, t: float, sy_scale: float) -> void:
	var shift := fmod(fmod(off_x, span) + span, span)
	var wc := Color(win_col.r, win_col.g, win_col.b, alpha)
	for rep in range(-1, 2):
		for b in layer:
			var bx: float = b.x - shift + rep * span
			if bx + b.w < -40.0 or bx > w + 40.0:
				continue
			var bh: float = b.h * sy_scale + h * 0.14
			var by := h - bh
			draw_rect(Rect2(bx, by, b.w, bh), col)
			if b.spire:
				draw_rect(Rect2(bx + b.w * 0.48, by - 26.0, 3.0, 26.0), col)
				if sin(t * 3.0 + b.seed) > 0.3:
					draw_circle(Vector2(bx + b.w * 0.48 + 1.5, by - 26.0), 2.5, Color("ef4444"))
			var wy := by + 16.0
			while wy < h - 18.0:
				var wx := bx + 10.0
				while wx < bx + b.w - 10.0:
					if int(wx * 13.0 + wy * 7.0 + b.seed) % 5 < 2:
						draw_rect(Rect2(wx, wy, 4.0, 6.0), wc)
					wx += 16.0
				wy += 20.0

func _draw_street(street_y: float, vmin_x: float, vmax_x: float, t: float) -> void:
	draw_rect(Rect2(vmin_x - 200.0, street_y, vmax_x - vmin_x + 400.0, 300.0), Color("181c28"))
	draw_rect(Rect2(vmin_x - 200.0, street_y, vmax_x - vmin_x + 400.0, 12.0), Color("475569"))
	var start := floorf(vmin_x / 380.0) * 380.0
	var x := start
	while x < vmax_x + 380.0:
		var cx := x + fmod(t * 95.0, 380.0)
		draw_rect(Rect2(cx, street_y - 12.0, 34.0, 12.0), GOLD)
		draw_rect(Rect2(cx, street_y - 12.0, 34.0, 12.0), INK, false, 2.0)
		draw_rect(Rect2(cx + 6.0, street_y - 19.0, 20.0, 7.0), GOLD)
		x += 380.0

func _draw_anchor(a: Dictionary, t: float) -> void:
	var p := Vector2(a.x, a.y)
	draw_line(Vector2(a.x, a.y - 260.0), p, Color(0.06, 0.07, 0.1, 0.7), 4.0)
	draw_line(Vector2(a.x, a.y - 260.0), p, Color("94a3b8"), 2.0)
	var pulse := 1.0 + sin(t * 4.0 + a.x * 0.01) * 0.08
	draw_circle(p, 11.0 * pulse, INK)
	draw_circle(p, 8.5 * pulse, GOLD)
	draw_circle(p, 3.0, INK)

func _draw_building(b: Dictionary, pal: Dictionary, t: float) -> void:
	var rect := Rect2(b.x, b.y, b.w, b.h)
	if b.style == "girder":
		draw_rect(rect, Color("b45309"))
		draw_rect(rect, INK, false, 3.0)
		var gx: float = b.x
		while gx < b.x + b.w - 16.0:
			draw_line(Vector2(gx, b.y + b.h - 2.0), Vector2(gx + 10.0, b.y + 3.0), Color("fbbf24"), 2.0)
			draw_line(Vector2(gx + 10.0, b.y + 3.0), Vector2(gx + 20.0, b.y + b.h - 2.0), Color("fbbf24"), 2.0)
			gx += 20.0
		return

	var base_col := Color("374151")
	if b.style == "brick": base_col = Color("6b3230")
	elif b.style == "glass": base_col = Color("214468")
	elif b.style == "steel": base_col = Color("36414d")
	elif b.style == "oscorp": base_col = Color("163d40")

	draw_rect(rect, base_col)
	draw_rect(rect, INK, false, 3.5)
	var trim := Color("10b981") if b.style == "oscorp" else Color("94a3b8")
	draw_rect(Rect2(b.x - 3.0, b.y, b.w + 6.0, 9.0), trim)
	draw_rect(Rect2(b.x - 3.0, b.y, b.w + 6.0, 9.0), INK, false, 2.5)

	var wy: float = b.y + 24.0
	var seed_i: int = b.seed
	while wy < b.y + b.h - 80.0:
		var wx: float = b.x + 16.0
		while wx < b.x + b.w - 20.0:
			var hsh := int(wx * 31.0 + wy * 17.0 + seed_i) % 11
			var wc: Color = pal.win if hsh < 3 else (Color(0.06, 0.72, 0.5, 0.24) if b.style == "oscorp" else Color("111827"))
			draw_rect(Rect2(wx, wy, 12.0, 16.0), wc)
			wx += 24.0
		wy += 28.0

	if b.has_water_tower:
		var tx: float = b.x + b.w * 0.65
		draw_line(Vector2(tx - 10, b.y), Vector2(tx - 6, b.y - 24), INK, 2.5)
		draw_line(Vector2(tx + 10, b.y), Vector2(tx + 6, b.y - 24), INK, 2.5)
		draw_rect(Rect2(tx - 13, b.y - 48, 26, 26), Color("78350f"))
		draw_rect(Rect2(tx - 13, b.y - 48, 26, 26), INK, false, 2.5)
		draw_colored_polygon(PackedVector2Array([Vector2(tx - 15, b.y - 48), Vector2(tx, b.y - 62), Vector2(tx + 15, b.y - 48)]), Color("451a03"))

	if b.has_spire:
		var sx: float = b.x + b.w * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(sx - 10, b.y), Vector2(sx, b.y - 78), Vector2(sx + 10, b.y)]), Color("cbd5e1"))
		if sin(t * 4.0 + seed_i) > 0.0:
			draw_circle(Vector2(sx, b.y - 78), 4.5, Color("ef4444"))

	if b.billboard != "":
		var bx: float = b.x + b.w * 0.5 - 48.0
		var by: float = b.y - 44.0
		draw_rect(Rect2(bx + 12, b.y - 14, 5, 16), INK)
		draw_rect(Rect2(bx + 78, b.y - 14, 5, 16), INK)
		var bg := Color("065f46") if (b.billboard == "OSCORP" or b.billboard == "FUSION") else CRIMSON
		draw_rect(Rect2(bx, by, 96, 30), bg)
		draw_rect(Rect2(bx, by, 96, 30), INK, false, 3.0)
		draw_string(_font, Vector2(bx + 12, by + 20), b.billboard, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("fef08a"))

func _draw_beacon(bc: Dictionary, t: float) -> void:
	var pulse := 1.0 + sin(t * 6.0) * 0.22
	draw_rect(Rect2(bc.x - 16, bc.y - 160, 32, 160), Color(0.22, 0.74, 0.97, 0.28))
	draw_arc(Vector2(bc.x, bc.y), 18.0 * pulse, 0.0, TAU, 24, CYAN, 3.0)
	draw_circle(Vector2(bc.x, bc.y), 13.0, INK)
	draw_circle(Vector2(bc.x, bc.y), 10.5, CYAN)
	draw_string(_font, Vector2(bc.x - 24, bc.y - 26), bc.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

func _draw_rescue(r: Dictionary, t: float) -> void:
	draw_line(Vector2(r.anchor_x, r.anchor_y), Vector2(r.x, r.y - 10), GOLD, 2.5)
	draw_rect(Rect2(r.x - 8, r.y - 8, 16, 20), Color("fb923c"))
	draw_rect(Rect2(r.x - 8, r.y - 8, 16, 20), INK, false, 2.5)
	draw_circle(Vector2(r.x, r.y - 16), 8.0, Color("fed7aa"))
	draw_arc(Vector2(r.x, r.y - 16), 8.0, 0.0, TAU, 16, INK, 2.0)
	var wv := sin(t * 9.0 + r.sway_phase) * 8.0
	draw_line(Vector2(r.x - 7, r.y - 4), Vector2(r.x - 18, r.y - 16 + wv * 0.5), INK, 4.0)
	draw_line(Vector2(r.x + 7, r.y - 4), Vector2(r.x + 18, r.y - 16 - wv * 0.5), INK, 4.0)
	draw_rect(Rect2(r.x - 22, r.y - 48, 44, 16), Color("ef4444"))
	draw_rect(Rect2(r.x - 22, r.y - 48, 44, 16), INK, false, 2.0)
	draw_string(_font, Vector2(r.x - 15, r.y - 36), "HELP!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

func _draw_transformer(tf: Dictionary, _t: float) -> void:
	var c := Color("e2e8f0") if tf.sealed else Color("334155")
	draw_rect(Rect2(tf.x - 18, tf.y - 24, 36, 48), c)
	draw_rect(Rect2(tf.x - 18, tf.y - 24, 36, 48), INK, false, 3.0)
	if not tf.sealed:
		for i in 3:
			draw_line(Vector2(tf.x, tf.y - 10), Vector2(tf.x + randf_range(-20, 20), tf.y - 36 + randf_range(-14, 14)), CYAN, 2.5)
		draw_string(_font, Vector2(tf.x - 24, tf.y - 44), "WEB %d/%d" % [tf.hits, tf.needed], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GOLD)
	else:
		draw_line(Vector2(tf.x - 18, tf.y - 20), Vector2(tf.x + 18, tf.y + 18), Color.WHITE, 3.0)
		draw_line(Vector2(tf.x + 18, tf.y - 20), Vector2(tf.x - 18, tf.y + 18), Color.WHITE, 3.0)
		draw_string(_font, Vector2(tf.x - 22, tf.y - 38), "SEALED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("10b981"))

func _draw_goal(x: float, y: float, t: float) -> void:
	var pulse := 1.0 + sin(t * 7.0) * 0.16
	draw_rect(Rect2(x - 24, y - 220, 48, 220), Color(0.98, 0.8, 0.08, 0.3))
	draw_arc(Vector2(x, y), 22.0 * pulse, 0.0, TAU, 24, GOLD, 4.0)
	var pts := PackedVector2Array([Vector2(x, y - 24), Vector2(x + 14, y - 4), Vector2(x, y + 16), Vector2(x - 14, y - 4)])
	draw_colored_polygon(pts, CRIMSON)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), INK, 3.0)
	draw_string(_font, Vector2(x - 16, y - 34), "NEXT!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

func _draw_reticle(x: float, y: float, t: float, is_sky: bool) -> void:
	var r := 13.0 + sin(t * 9.0) * 2.0
	var c := Color(1, 1, 1, 0.65) if is_sky else GOLD
	draw_arc(Vector2(x, y), r, 0.0, TAU, 20, c, 2.5)
	for i in 4:
		var ang := t * 2.1 + i * PI * 0.5
		draw_line(Vector2(x + cos(ang) * (r - 4), y + sin(ang) * (r - 4)), Vector2(x + cos(ang) * (r + 5), y + sin(ang) * (r + 5)), c, 2.5)

func _draw_verlet_rope(rope: PhysicsCore.VerletRope, t_norm: float, alpha: float, is_taut: bool) -> void:
	var pts := PackedVector2Array()
	for nd in rope.nodes:
		pts.append(Vector2(nd.x, nd.y))
	if pts.size() < 2:
		return
	var ocol := Color(INK.r, INK.g, INK.b, alpha)
	var inner := Color("e0f2fe") if (is_taut and t_norm > 0.5) else Color.WHITE
	inner.a = alpha
	draw_polyline(pts, ocol, 5.2 + t_norm * 2.0, true)
	draw_polyline(pts, inner, 2.6 + t_norm * 1.3, true)

func _draw_drone(d: Dictionary, t: float) -> void:
	var p := Vector2(d.x, d.y)
	draw_circle(p + Vector2(0, 14), 8.0, Color("e0f2fe") if d.webbed > 0.0 else Color("10b981"))
	draw_circle(p, 18.0, INK)
	draw_circle(p, 15.0, Color("1e293b"))
	draw_circle(p + Vector2(sin(t * 4.0 + d.phase) * 5.0, 0), 5.5, Color("94a3b8") if d.webbed > 0.0 else Color("ef4444"))
	if d.webbed > 0.0:
		draw_line(p + Vector2(-18, -10), p + Vector2(18, 10), Color.WHITE, 2.6)
		draw_line(p + Vector2(18, -10), p + Vector2(-18, 10), Color.WHITE, 2.6)

func _draw_debris(db: Dictionary) -> void:
	var p := Vector2(db.x, db.y)
	var r: float = db.r
	var col := CYAN if db.reflected else Color("64748b")
	draw_rect(Rect2(p.x - r, p.y - r * 0.8, r * 2.0, r * 1.6), col)
	draw_rect(Rect2(p.x - r, p.y - r * 0.8, r * 2.0, r * 1.6), INK, false, 3.0)

func _draw_doc_ock(boss: Dictionary, _t: float) -> void:
	# 4 Articulated 2-Bone IK Steel Tentacles!
	for tt in boss.tentacles:
		var sx: float = boss.x + tt.side * 16.0
		var sy: float = boss.y - 6.0 + (tt.idx % 2) * 14.0
		var flip: float = tt.side * (1.0 if tt.idx % 2 == 0 else -1.0)
		var ik := PhysicsCore.solve_2bone_ik(sx, sy, tt.tx, tt.ty, 98.0, 96.0, flip)
		var pts := PackedVector2Array([Vector2(sx, sy), Vector2(ik.jx, ik.jy), Vector2(ik.ex, ik.ey)])
		draw_polyline(pts, INK, 17.0, true)
		draw_polyline(pts, Color("94a3b8") if boss.stun_timer > 0.0 else Color("64748b"), 10.0, true)
		draw_circle(Vector2(ik.jx, ik.jy), 7.5, INK)
		draw_circle(Vector2(ik.jx, ik.jy), 5.0, CYAN if boss.stun_timer > 0.0 else Color("10b981"))
		var claw_col := Color("ef4444") if tt.attack else Color("e2e8f0")
		draw_circle(Vector2(ik.ex, ik.ey), 9.0, INK)
		draw_circle(Vector2(ik.ex, ik.ey), 6.5, claw_col)

	var bp := Vector2(boss.x, boss.y)
	draw_circle(bp, 42.0, Color(0.22, 0.74, 0.97, 0.25) if boss.stun_timer > 0.0 else Color(0.98, 0.8, 0.08, 0.22))
	var coat := PackedVector2Array([bp + Vector2(-20, -18), bp + Vector2(20, -18), bp + Vector2(26, 26), bp + Vector2(-26, 26)])
	draw_colored_polygon(coat, Color("064e3b"))
	draw_polyline(PackedVector2Array([coat[0], coat[1], coat[2], coat[3], coat[0]]), INK, 3.5)
	draw_circle(bp + Vector2(0, -2), 8.0, CYAN if boss.stun_timer > 0.0 else Color("ef4444"))
	draw_circle(bp + Vector2(0, -30), 14.0, Color("fed7aa"))
	draw_arc(bp + Vector2(0, -30), 14.0, 0.0, TAU, 20, INK, 2.8)
	draw_circle(bp + Vector2(-5.5, -28), 4.8, CYAN if boss.stun_timer > 0.0 else Color("22c55e"))
	draw_circle(bp + Vector2(5.5, -28), 4.8, CYAN if boss.stun_timer > 0.0 else Color("22c55e"))
	if boss.stun_timer > 0.0:
		draw_line(bp + Vector2(-24, -14), bp + Vector2(24, 18), Color.WHITE, 3.0)
		draw_line(bp + Vector2(24, -14), bp + Vector2(-24, 18), Color.WHITE, 3.0)
		draw_string(_font, bp + Vector2(-24, -56), "HIT HIM!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
	elif boss.web_hits > 0:
		draw_string(_font, bp + Vector2(-22, -52), "WEB %d/3" % boss.web_hits, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("e0f2fe"))

func _draw_spiderman(p: Dictionary, t: float) -> void:
	var pos := Vector2(p.x, p.y)
	var f: float = p.facing
	var ang: float = p.body_angle

	# Spider-Sense jagged lines
	if p.sense_timer > 0.0:
		var sa := clampf(p.sense_timer * 2.0, 0.0, 1.0)
		var sc := Color(GOLD.r, GOLD.g, GOLD.b, sa)
		for i in 6:
			var a := -PI * 0.85 + i * 0.34
			var p1 := pos + Vector2(cos(a) * 20.0, -14.0 + sin(a) * 20.0)
			var p2 := pos + Vector2(cos(a) * 34.0, -14.0 + sin(a) * 34.0)
			draw_line(p1, p2, sc, 2.8)

	var rot := func(v: Vector2) -> Vector2:
		return pos + v.rotated(ang)

	var hip := Vector2(0.0, 5.0)
	var sh := Vector2(f * 2.0, -9.0)
	if p.perching:
		hip = Vector2(0.0, 10.0); sh = Vector2(f * 4.0, -1.0)
	elif p.wall_side != 0 and not p.grounded:
		sh = Vector2(p.wall_side * 3.0, -8.0); hip = Vector2(-p.wall_side * 1.0, 7.0)

	var l_hand := sh + Vector2(f * 12, 6)
	var r_hand := sh + Vector2(-f * 10, 8)
	var l_foot := hip + Vector2(-f * 8, 18)
	var r_foot := hip + Vector2(f * 10, 16)

	if p.web_attached:
		var wa := atan2(p.web_ay - p.y, p.web_ax - p.x) - ang
		r_hand = sh + Vector2(cos(wa) * 19.0, sin(wa) * 19.0)
		var gt := clampf(p.g_force / 3.5, 0.0, 1.0)
		l_hand = sh + Vector2(-f * 14.0, 6.0 + sin(t * 8.0) * 2.0)
		l_foot = hip + Vector2(-f * (15.0 - gt * 7.0), 12.0 - gt * 6.0)
		r_foot = hip + Vector2(f * (6.0 + gt * 4.0), 15.0 - gt * 9.0)
	elif p.wall_side != 0 and not p.grounded:
		var ws: float = p.wall_side
		var s1 := sin(p.climb_phase)
		var s2 := sin(p.climb_phase + PI)
		l_hand = Vector2(ws * 13.0, sh.y - 6.0 + s1 * 9.0)
		r_hand = Vector2(ws * 14.0, sh.y - 6.0 + s2 * 9.0)
		l_foot = Vector2(ws * 12.0, hip.y + 10.0 + s2 * 9.0)
		r_foot = Vector2(ws * 13.0, hip.y + 10.0 + s1 * 9.0)
	elif p.perching:
		l_hand = Vector2(f * 10.0, 18.0); r_hand = Vector2(f * 15.0, 17.0)
		l_foot = Vector2(-f * 9.0, 20.0); r_foot = Vector2(f * 4.0, 20.0)
	elif p.grounded:
		if absf(p.vx) > 25.0:
			var st := sin(p.run_phase)
			var op := sin(p.run_phase + PI)
			l_foot = Vector2(hip.x + st * 14.0, 20.0 - maxf(0.0, st) * 5.0)
			r_foot = Vector2(hip.x + op * 14.0, 20.0 - maxf(0.0, op) * 5.0)
			l_hand = Vector2(sh.x + op * 12.0, sh.y + 8.0)
			r_hand = Vector2(sh.x + st * 12.0, sh.y + 8.0)
		else:
			l_foot = Vector2(-7.0, 20.0); r_foot = Vector2(7.0, 20.0)
			l_hand = Vector2(-10.0, sh.y + 12.0); r_hand = Vector2(10.0, sh.y + 12.0)
	else:
		var fs := clampf(absf(p.vy) / 500.0, 0.0, 1.0)
		l_hand = Vector2(sh.x - f * (13.0 + fs * 5.0), sh.y - 8.0 + fs * 4.0)
		r_hand = Vector2(sh.x + f * (14.0 + fs * 4.0), sh.y - 6.0)
		l_foot = Vector2(hip.x - f * (11.0 + fs * 4.0), hip.y + 14.0 - fs * 4.0)
		r_foot = Vector2(hip.x + f * (12.0 - fs * 3.0), hip.y + 10.0)

	_draw_ik_limb(rot, hip, l_foot, 11.0, 11.0, -f, BLUE_DARK, CRIMSON, 5.2)
	_draw_ik_limb(rot, sh, l_hand, 9.5, 9.5, f, BLUE_DARK, CRIMSON, 4.6)

	var torso := PackedVector2Array([rot.call(sh + Vector2(-7, -2)), rot.call(sh + Vector2(7, -2)), rot.call(hip + Vector2(5.5, 3)), rot.call(hip + Vector2(-5.5, 3))])
	draw_colored_polygon(torso, CRIMSON)
	draw_polyline(PackedVector2Array([torso[0], torso[1], torso[2], torso[3], torso[0]]), INK, 2.8)
	draw_circle(rot.call((sh + hip) * 0.5), 2.5, INK)

	_draw_ik_limb(rot, hip, r_foot, 11.0, 11.0, -f, BLUE, CRIMSON, 5.4)
	_draw_ik_limb(rot, sh, r_hand, 9.5, 9.5, f, BLUE, CRIMSON, 4.8)

	var head: Vector2 = rot.call(sh + Vector2(f * 1.5, -9.5))
	draw_circle(head, 10.0, INK)
	draw_circle(head, 8.2, CRIMSON)
	var squint := 1.25 if p.sense_timer > 0.0 else (0.7 if p.g_force > 2.2 else 1.0)
	var eye_c: Vector2 = rot.call(sh + Vector2(f * 5.2, -10.5))
	draw_circle(eye_c, 3.6 * squint, INK)
	draw_circle(eye_c, 2.6 * squint, Color.WHITE)

func _draw_ik_limb(rot: Callable, origin: Vector2, target: Vector2, l1: float, l2: float, flip: float, c_up: Color, c_low: Color, width: float) -> void:
	var ik := PhysicsCore.solve_2bone_ik(origin.x, origin.y, target.x, target.y, l1, l2, flip)
	var p0: Vector2 = rot.call(origin)
	var p1: Vector2 = rot.call(Vector2(ik.jx, ik.jy))
	var p2: Vector2 = rot.call(Vector2(ik.ex, ik.ey))
	draw_polyline(PackedVector2Array([p0, p1, p2]), INK, width + 4.0, true)
	draw_line(p0, p1, c_up, width, true)
	draw_line(p1, p2, c_low, width, true)
