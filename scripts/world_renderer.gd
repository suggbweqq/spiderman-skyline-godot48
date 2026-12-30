class_name WorldRenderer
extends Control

## AAA 2D Renderer for Spider-Man: Return of the Sinister Six (Godot 4.8 ARM64)
## Renders all 6 iconic themed stages, Infrared Goggles dark lab overlay, 6 distinct bosses,
## street enemies, classic pickups/keys/doors, Verlet catenary webs & 2-bone IK Spider-Man.

const INK := Color("0f1018")
const CRIMSON := Color("e11d38")
const BLUE := Color("2563eb")
const BLUE_DARK := Color("1d4ed8")
const GOLD := Color("facc15")
const CYAN := Color("38bdf8")

const THEMES := {
	"power": {"top": Color("141b33"), "mid": Color("2a3a5e"), "bot": Color("475569"), "far": Color("1e293b"), "win": Color("fde047")},
	"toxic": {"top": Color("071c15"), "mid": Color("0f3b28"), "bot": Color("1d5e35"), "far": Color("0b291d"), "win": Color("4ade80")},
	"illusion": {"top": Color("1d0f33"), "mid": Color("3b1763"), "bot": Color("6b21a8"), "far": Color("2e104d"), "win": Color("e879f9")},
	"rooftop": {"top": Color("1e2749"), "mid": Color("b53f4b"), "bot": Color("ffb347"), "far": Color("3f1f38"), "win": Color("fef08a")},
	"forest": {"top": Color("081224"), "mid": Color("112936"), "bot": Color("1c3d2d"), "far": Color("0d211b"), "win": Color("fde68a")},
	"castle": {"top": Color("100f1c"), "mid": Color("271c36"), "bot": Color("472b3e"), "far": Color("1a1526"), "win": Color("fb923c")},
}

var game_state: Dictionary = {}
var _far_layer: Array = []
var _far_span: float = 2800.0
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	var x := -300.0
	for _i in 30:
		var bw := randf_range(70.0, 160.0)
		var bh := randf_range(120.0, 290.0)
		_far_layer.append({"x": x, "w": bw, "h": bh, "spire": randf() > 0.65, "seed": randf() * 100.0})
		x += bw + randf_range(10.0, 26.0)
	_far_span = x + 300.0

func _draw() -> void:
	if game_state.is_empty():
		return
	var w: float = size.x
	var h: float = size.y
	var world: Dictionary = game_state.world
	var p: Dictionary = game_state.player
	var cam: Dictionary = game_state.cam
	var t: float = game_state.time
	var theme_key: String = world.meta.theme
	var pal: Dictionary = THEMES.get(theme_key, THEMES["power"])
	var has_goggles: bool = game_state.has_goggles

	# 1. Sky / Background Gradient
	var s1 := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.56), Vector2(0, h * 0.56)])
	draw_polygon(s1, PackedColorArray([pal.top, pal.top, pal.mid, pal.mid]))
	var s2 := PackedVector2Array([Vector2(0, h * 0.56), Vector2(w, h * 0.56), Vector2(w, h), Vector2(0, h)])
	draw_polygon(s2, PackedColorArray([pal.mid, pal.mid, pal.bot, pal.bot]))

	# Moon / Sun / Spotlight
	if theme_key == "rooftop" or theme_key == "forest" or theme_key == "castle":
		var mx: float = w * 0.78 - fmod(float(cam.x) * 0.01, w * 0.25)
		var mc: Color = Color("fef08a") if theme_key == "rooftop" else Color("e2e8f0")
		draw_circle(Vector2(mx, h * 0.22), 72.0, Color(mc.r, mc.g, mc.b, 0.16))
		draw_circle(Vector2(mx, h * 0.22), 34.0, mc)

	# 2. Parallax Skyline / Forest Trees / Castle Towers
	var shift := fmod(fmod(float(cam.x) * 0.15, _far_span) + _far_span, _far_span)
	var wc: Color = Color(pal.win.r, pal.win.g, pal.win.b, 0.28)
	for rep in range(-1, 2):
		for b in _far_layer:
			var bx: float = float(b.x) - shift + float(rep) * _far_span
			if bx + float(b.w) < -40.0 or bx > w + 40.0:
				continue
			var bh: float = float(b.h) + h * 0.12
			var by: float = h - bh
			if theme_key == "forest":
				var tx: float = bx + float(b.w) * 0.5
				draw_rect(Rect2(tx - 10, by + 60, 20, bh), Color("291d14"))
				draw_colored_polygon(PackedVector2Array([Vector2(tx - 58, by + 110), Vector2(tx, by), Vector2(tx + 58, by + 110)]), pal.far)
			else:
				draw_rect(Rect2(bx, by, b.w, bh), pal.far)
				if b.spire:
					draw_rect(Rect2(bx + float(b.w) * 0.45, by - 28, 6, 28), pal.far)
				var wy: float = by + 18.0
				while wy < h - 22.0:
					var wx: float = bx + 12.0
					while wx < bx + float(b.w) - 14.0:
						if int(wx * 11.0 + wy * 7.0 + float(b.seed)) % 5 < 2:
							draw_rect(Rect2(wx, wy, 6.0, 8.0), wc)
						wx += 18.0
					wy += 22.0

	# World Transform
	var shake: float = game_state.screen_shake
	var zoom: float = cam.zoom
	var sx: float = (randf() - 0.5) * shake
	var sy: float = (randf() - 0.5) * shake
	draw_set_transform(Vector2(w * 0.5 + sx, h * 0.5 + sy) - Vector2(cam.x, cam.y) * zoom, 0.0, Vector2(zoom, zoom))

	var half_w: float = (w * 0.5) / zoom + 280.0
	var vmin_x: float = float(cam.x) - half_w
	var vmax_x: float = float(cam.x) + half_w

	# 3. Hazards (Acid Pits / Castle Spikes)
	for hz in world.hazards:
		_draw_hazard(hz, t)

	# 4. Swing Anchors
	for a in world.anchors:
		if float(a.x) < vmin_x or float(a.x) > vmax_x:
			continue
		_draw_anchor(a, t)

	# 5. Platforms & Walls
	for b in world.buildings:
		if float(b.x) + float(b.w) < vmin_x or float(b.x) > vmax_x:
			continue
		_draw_building(b, pal, t)

	# 6. Locked Doors / Blast Walls (solid reinforced masonry overhead wall!) & Red Switch
	for g in world.gates:
		if not g.open:
			var gx: float = float(g.x); var gw: float = float(g.w); var gy: float = float(g.y)
			draw_rect(Rect2(gx - 8.0, -260.0, gw + 16.0, gy + 260.0), Color("283142"))
			draw_rect(Rect2(gx - 8.0, -260.0, gw + 16.0, gy + 260.0), INK, false, 3.5)
			var by: float = -220.0
			while by < gy - 12.0:
				draw_line(Vector2(gx - 6.0, by), Vector2(gx + gw + 6.0, by), Color("475569"), 2.0)
				by += 32.0
			_draw_gate(g, t)
	for sw in world.switches:
		_draw_switch(sw, t)

	# 7. Pickups (KEY, TNT, DET, GOGGLES, WEB +10, HP)
	for pk in world.pickups:
		if not pk.taken:
			_draw_pickup(pk, t)

	# 8. Reticle for next Swing Web
	var aim: Dictionary = game_state.aim_anchor
	if not aim.is_empty() and not p.web_attached:
		_draw_reticle(float(aim.x), float(aim.y), t)

	# 9. Street Enemies
	for e in world.enemies:
		if e.alive:
			_draw_enemy(e, t)

	# 10. Boss (All 6 Sinister Six Villains!)
	var boss: Dictionary = world.boss
	if not boss.is_empty() and not boss.defeated:
		_draw_boss(boss, t)

	# 11. Trailing broken webs + Active Verlet swing web
	for tr in game_state.trailing_ropes:
		if tr.active:
			_draw_verlet_rope(tr, 0.0, float(tr.fade) * 0.72, false)
	if p.web_attached:
		var tn := clampf(float(p.web_tension_n) / 2800.0, 0.0, 1.0)
		_draw_verlet_rope(p.web_rope, tn, 1.0, p.web_taut)
		draw_circle(Vector2(p.web_ax, p.web_ay), 5.0 + tn * 2.0, INK)
		draw_circle(Vector2(p.web_ax, p.web_ay), 3.2 + tn * 1.5, Color.WHITE)

	# 12. Articulated 2-Bone IK Spider-Man (with Punch, Jump-Kick, Crouch!)
	_draw_spiderman(p, t)

	# 13. Web Bolts & Enemy Projectiles
	for wb in game_state.web_bolts:
		var wp := Vector2(wb.x, wb.y)
		var wt := Vector2(float(wb.x) - float(wb.vx) * 0.02, float(wb.y) - float(wb.vy) * 0.02)
		draw_line(wt, wp, INK, 6.0)
		draw_line(wt, wp, Color.WHITE, 3.0)
		draw_circle(wp, 5.0, Color("e0f2fe"))
	for es in game_state.enemy_shots:
		var ep := Vector2(es.x, es.y)
		var rr: float = float(es.get("r", 7.0))
		draw_circle(ep, rr + 2.5, INK)
		draw_circle(ep, rr, es.get("color", Color("f43f5e")))
		if es.get("kind", "") == "pumpkin":
			draw_rect(Rect2(ep.x - 3, ep.y - rr - 4, 6, 5), Color("22c55e"))
			draw_circle(ep + Vector2(-3, -1), 2.0, GOLD)
			draw_circle(ep + Vector2(3, -1), 2.0, GOLD)
		else:
			draw_circle(ep, rr * 0.45, Color("fef08a"))

	# 14. Particles & Floating Comic Text
	for pt in game_state.particles:
		var a := clampf(float(pt.life) / float(pt.max_life), 0.0, 1.0)
		var col: Color = pt.color
		col.a = a
		if pt.get("shape", "") == "ring":
			draw_arc(Vector2(pt.x, pt.y), float(pt.size) * (1.8 - a), 0.0, TAU, 24, col, 3.5 * a)
		else:
			draw_circle(Vector2(pt.x, pt.y), float(pt.size) * a + 0.5, col)
	for ft in game_state.floating_texts:
		var a := clampf(float(ft.life) / 0.3, 0.0, 1.0)
		var fc: Color = ft.color
		fc.a = a
		var fsize: int = int(ft.get("size", 20))
		var fpos := Vector2(float(ft.x) - float(ft.text.length()) * float(fsize) * 0.25, float(ft.y))
		draw_string(_font, fpos + Vector2(2, 2), ft.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.05, 0.06, 0.09, a))
		draw_string(_font, fpos, ft.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, fc)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 15. Stage 3 House of Illusion: Pitch-Dark Room vs Infrared Goggles Night Vision!
	var dz: Dictionary = world.dark_zone
	if not dz.is_empty() and float(p.x) > float(dz.min_x) and float(p.x) < float(dz.max_x):
		if has_goggles:
			draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.85, 0.35, 0.14))
		else:
			draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.01, 0.06, 0.80))
			draw_string(_font, Vector2(w * 0.5 - 125.0, h * 0.22), "TOO DARK! FIND GOGGLES!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)

	# 16. Crosswind rain/streaks on Stage 4 Rooftops
	if theme_key == "rooftop" and absf(float(game_state.wind_ms)) > 2.0:
		var ws: float = float(game_state.wind_ms)
		for i in 18:
			var wy: float = fmod(i * 47.0 + t * 20.0, h)
			var wx: float = fmod(i * 193.0 + t * ws * 90.0 + 4000.0, w)
			draw_line(Vector2(wx, wy), Vector2(wx + 42.0, wy), Color(1, 1, 1, 0.16), 1.5)

func _draw_hazard(hz: Dictionary, t: float) -> void:
	var r := Rect2(hz.x, hz.y, hz.w, hz.h)
	if hz.kind == "acid":
		draw_rect(r, Color("15803d"))
		draw_rect(Rect2(hz.x, hz.y, hz.w, 10.0), Color("4ade80"))
		var x: float = float(hz.x) + 14.0
		while x < float(hz.x) + float(hz.w) - 10.0:
			var bob := sin(t * 5.0 + x * 0.1) * 4.0
			draw_circle(Vector2(x, float(hz.y) + bob), 5.0, Color("86efac"))
			x += 26.0
	else:
		draw_rect(r, Color("1e293b"))
		var x: float = float(hz.x)
		while x < float(hz.x) + float(hz.w) - 10.0:
			draw_colored_polygon(PackedVector2Array([Vector2(x, float(hz.y) + 18.0), Vector2(x + 9.0, float(hz.y) - 6.0), Vector2(x + 18.0, float(hz.y) + 18.0)]), Color("cbd5e1"))
			x += 18.0

func _draw_anchor(a: Dictionary, t: float) -> void:
	var p := Vector2(a.x, a.y)
	draw_line(Vector2(a.x, float(a.y) - 220.0), p, Color(0.06, 0.07, 0.1, 0.65), 4.0)
	draw_line(Vector2(a.x, float(a.y) - 220.0), p, Color("94a3b8"), 2.0)
	var pulse := 1.0 + sin(t * 4.0 + float(a.x) * 0.01) * 0.08
	draw_circle(p, 10.0 * pulse, INK)
	draw_circle(p, 7.5 * pulse, GOLD)
	draw_circle(p, 2.8, INK)

func _draw_building(b: Dictionary, pal: Dictionary, t: float) -> void:
	var rect := Rect2(b.x, b.y, b.w, b.h)
	if b.style == "girder":
		draw_rect(rect, Color("b45309"))
		draw_rect(rect, INK, false, 3.0)
		var gx: float = float(b.x)
		while gx < float(b.x) + float(b.w) - 16.0:
			draw_line(Vector2(gx, float(b.y) + float(b.h) - 2), Vector2(gx + 10, float(b.y) + 3), Color("fbbf24"), 2.0)
			draw_line(Vector2(gx + 10, float(b.y) + 3), Vector2(gx + 20, float(b.y) + float(b.h) - 2), Color("fbbf24"), 2.0)
			gx += 20.0
		return
	var col := Color("475569")
	var trim := Color("94a3b8")
	if b.style == "brick": col = Color("7c2d2a"); trim = Color("b45309")
	elif b.style == "power": col = Color("334155"); trim = GOLD
	elif b.style == "toxic": col = Color("1f3a30"); trim = Color("22c55e")
	elif b.style == "illusion": col = Color("3b1d5e"); trim = Color("d946ef")
	elif b.style == "rooftop": col = Color("2b3e5c"); trim = Color("cbd5e1")
	elif b.style == "forest": col = Color("3b2a1c"); trim = Color("16a34a")
	elif b.style == "castle": col = Color("3f3d4d"); trim = Color("94a3b8")
	draw_rect(rect, col)
	draw_rect(rect, INK, false, 3.5)
	draw_rect(Rect2(float(b.x) - 2, b.y, float(b.w) + 4, 10.0), trim)
	draw_rect(Rect2(float(b.x) - 2, b.y, float(b.w) + 4, 10.0), INK, false, 2.5)
	# Subtle stone/tile pattern
	if b.style == "castle":
		var tx: float = float(b.x) + 40.0
		while tx < float(b.x) + float(b.w) - 40.0:
			if int(tx) % 240 < 40:
				var fy: float = float(b.y) - 55.0
				draw_rect(Rect2(tx - 4, fy + 16, 8, 39), Color("78350f"))
				draw_circle(Vector2(tx, fy + 10 + sin(t * 14.0 + tx) * 2.0), 8.0, Color("fb923c"))
				draw_circle(Vector2(tx, fy + 10), 4.0, GOLD)
			tx += 180.0
	elif b.style == "rooftop" and float(b.h) > 100.0:
		var wy: float = float(b.y) + 26.0
		while wy < float(b.y) + float(b.h) - 60.0:
			var wx: float = float(b.x) + 20.0
			while wx < float(b.x) + float(b.w) - 24.0:
				var wc: Color = pal.win if (int(wx + wy) % 3 == 0) else Color("111827")
				draw_rect(Rect2(wx, wy, 14, 18), wc)
				wx += 28.0
			wy += 32.0

func _draw_gate(g: Dictionary, _t: float) -> void:
	var r := Rect2(g.x, g.y, g.w, g.h)
	var col := Color("94a3b8") if g.kind == "door" else Color("78716c")
	draw_rect(r, col)
	draw_rect(r, INK, false, 4.0)
	if g.kind == "door":
		draw_circle(Vector2(float(g.x) + float(g.w) * 0.5, float(g.y) + float(g.h) * 0.55), 7.0, GOLD)
		draw_string(_font, Vector2(float(g.x) - 10, float(g.y) - 10), "KEY!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
	else:
		draw_line(Vector2(g.x, g.y), Vector2(float(g.x) + float(g.w), float(g.y) + float(g.h)), Color("ef4444"), 3.0)
		draw_string(_font, Vector2(float(g.x) - 22, float(g.y) - 10), "TNT+DET", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GOLD)

func _draw_switch(sw: Dictionary, _t: float) -> void:
	var col := Color("22c55e") if sw.hit else Color("ef4444")
	draw_rect(Rect2(float(sw.x) - 14, float(sw.y) - 22, 28, 50), Color("334155"))
	draw_rect(Rect2(float(sw.x) - 14, float(sw.y) - 22, 28, 50), INK, false, 3.0)
	draw_circle(Vector2(sw.x, float(sw.y) - 2), 9.5, INK)
	draw_circle(Vector2(sw.x, float(sw.y) - 2), 7.0, col)
	draw_string(_font, Vector2(float(sw.x) - 24, float(sw.y) - 32), "ON" if sw.hit else "HIT ME!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GOLD)

func _draw_pickup(pk: Dictionary, t: float) -> void:
	var py: float = float(pk.y) + sin(t * 5.0 + float(pk.phase)) * 5.0
	var p := Vector2(pk.x, py)
	draw_circle(p, 17.0, Color(1, 1, 1, 0.16))
	if pk.kind == "web":
		draw_rect(Rect2(p.x - 10, p.y - 12, 20, 24), Color("e0f2fe"))
		draw_rect(Rect2(p.x - 10, p.y - 12, 20, 24), INK, false, 2.5)
		draw_line(p + Vector2(-7, -4), p + Vector2(7, 4), BLUE, 2.5)
		draw_line(p + Vector2(7, -4), p + Vector2(-7, 4), BLUE, 2.5)
	elif pk.kind == "health":
		draw_circle(p, 12.0, INK)
		draw_circle(p, 9.5, CRIMSON)
		draw_rect(Rect2(p.x - 2, p.y - 6, 4, 12), Color.WHITE)
		draw_rect(Rect2(p.x - 6, p.y - 2, 12, 4), Color.WHITE)
	elif pk.kind == "key":
		draw_circle(p + Vector2(-6, 0), 7.0, GOLD)
		draw_arc(p + Vector2(-6, 0), 7.0, 0.0, TAU, 14, INK, 2.5)
		draw_rect(Rect2(p.x + 1, p.y - 3, 15, 6), GOLD)
		draw_rect(Rect2(p.x + 11, p.y + 3, 4, 5), GOLD)
	elif pk.kind == "tnt":
		draw_rect(Rect2(p.x - 11, p.y - 11, 22, 22), Color("ef4444"))
		draw_rect(Rect2(p.x - 11, p.y - 11, 22, 22), INK, false, 2.5)
		draw_string(_font, p + Vector2(-9, 4), "TNT", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
	elif pk.kind == "detonator":
		draw_rect(Rect2(p.x - 12, p.y - 4, 24, 16), Color("92400e"))
		draw_rect(Rect2(p.x - 12, p.y - 4, 24, 16), INK, false, 2.5)
		draw_line(p + Vector2(0, -4), p + Vector2(0, -14), INK, 3.0)
		draw_rect(Rect2(p.x - 9, p.y - 16, 18, 5), GOLD)
	elif pk.kind == "goggles":
		draw_circle(p + Vector2(-7, 0), 7.0, Color("22c55e"))
		draw_circle(p + Vector2(7, 0), 7.0, Color("22c55e"))
		draw_arc(p + Vector2(-7, 0), 7.0, 0.0, TAU, 14, INK, 2.5)
		draw_arc(p + Vector2(7, 0), 7.0, 0.0, TAU, 14, INK, 2.5)
	if pk.label != "":
		draw_string(_font, p + Vector2(-20, -20), pk.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GOLD)

func _draw_reticle(x: float, y: float, t: float) -> void:
	var r := 12.0 + sin(t * 9.0) * 2.0
	draw_arc(Vector2(x, y), r, 0.0, TAU, 18, Color(1.0, 0.85, 0.1, 0.78), 2.5)

func _draw_verlet_rope(rope: PhysicsCore.VerletRope, tn: float, alpha: float, taut: bool) -> void:
	var pts := PackedVector2Array()
	for nd in rope.nodes:
		pts.append(Vector2(nd.x, nd.y))
	if pts.size() < 2:
		return
	draw_polyline(pts, Color(INK.r, INK.g, INK.b, alpha), 5.2 + tn * 2.0, true)
	var ic: Color = Color("e0f2fe") if (taut and tn > 0.5) else Color.WHITE
	ic.a = alpha
	draw_polyline(pts, ic, 2.6 + tn * 1.2, true)

func _draw_enemy(e: Dictionary, t: float) -> void:
	var p := Vector2(e.x, e.y)
	var body_c := Color("475569")
	if e.kind == "thug": body_c = Color("dc2626")
	elif e.kind == "robot": body_c = Color("64748b")
	elif e.kind == "slime": body_c = Color("22c55e")
	elif e.kind == "zombie": body_c = Color("65a30d")
	elif e.kind == "turret": body_c = Color("eab308")
	elif e.kind == "guard": body_c = Color("1e3a8a")
	if float(e.hurt_timer) > 0.0:
		body_c = Color.WHITE

	# Crisp Enemy Facial Features (no blank circles!)
	if e.kind == "slime":
		draw_circle(p, 17.0, INK)
		draw_circle(p, 14.0, body_c)
		draw_circle(p + Vector2(-4, -3), 3.0, Color.WHITE)
		draw_circle(p + Vector2(5, -3), 3.0, Color.WHITE)
		draw_circle(p + Vector2(-4, -3), 1.3, INK)
		draw_circle(p + Vector2(5, -3), 1.3, INK)
	elif e.kind == "turret":
		draw_rect(Rect2(p.x - 14, p.y - 12, 28, 34), INK)
		draw_rect(Rect2(p.x - 11, p.y - 9, 22, 28), body_c)
		draw_rect(Rect2(p.x + (float(e.facing) * 8 - 8), p.y - 5, 16, 6), Color("334155"))
		draw_circle(p + Vector2(float(e.facing) * 12, -2), 5.5, Color("ef4444"))
	else:
		draw_rect(Rect2(p.x - 11, p.y - 10, 22, 26), body_c)
		draw_rect(Rect2(p.x - 11, p.y - 10, 22, 26), INK, false, 2.8)
		draw_rect(Rect2(p.x - 11, p.y + 5, 22, 4), INK)
		draw_circle(p + Vector2(0, -18), 9.5, Color("84cc16") if e.kind == "zombie" else (Color("94a3b8") if e.kind == "robot" else Color("fed7aa")))
		draw_arc(p + Vector2(0, -18), 9.5, 0.0, TAU, 16, INK, 2.4)
		var ef: float = float(e.facing)
		draw_circle(p + Vector2(ef * 3.5, -19), 2.2, Color("ef4444") if e.kind == "robot" else INK)
		draw_line(p + Vector2(ef * 1.0, -14), p + Vector2(ef * 6.0, -14), INK, 1.8)
		var leg := sin(t * 9.0 + float(e.phase)) * 6.0
		draw_line(p + Vector2(-5, 16), p + Vector2(-5 + leg, 24), INK, 5.0)
		draw_line(p + Vector2(5, 16), p + Vector2(5 - leg, 24), INK, 5.0)
	if float(e.webbed) > 0.0:
		draw_line(p + Vector2(-16, -12), p + Vector2(16, 14), Color.WHITE, 2.8)
		draw_line(p + Vector2(16, -12), p + Vector2(-16, 14), Color.WHITE, 2.8)

func _draw_boss(b: Dictionary, t: float) -> void:
	var bp := Vector2(b.x, b.y)
	var flash: bool = float(b.hurt_timer) > 0.0
	var k: String = b.kind

	if k == "electro":
		if b.shielded:
			draw_arc(bp, 42.0 + sin(t * 10.0) * 3.0, 0.0, TAU, 24, CYAN, 4.0)
		draw_rect(Rect2(bp.x - 18, bp.y - 18, 36, 48), Color.WHITE if flash else Color("15803d"))
		draw_rect(Rect2(bp.x - 18, bp.y - 18, 36, 48), INK, false, 3.0)
		draw_circle(bp + Vector2(0, -28), 14.0, Color("facc15"))
		draw_arc(bp + Vector2(0, -28), 14.0, 0.0, TAU, 16, INK, 2.8)
		# Lightning mask prongs!
		for s in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([bp + Vector2(s * 6, -38), bp + Vector2(s * 20, -56), bp + Vector2(s * 14, -30)]), GOLD)
	elif k == "sandman":
		var col := Color.WHITE if flash else Color("d97706")
		draw_rect(Rect2(bp.x - 24, bp.y - 26, 48, 60), col)
		draw_rect(Rect2(bp.x - 24, bp.y - 26, 48, 60), INK, false, 3.5)
		draw_rect(Rect2(bp.x - 24, bp.y - 8, 48, 8), Color("15803d"))
		draw_rect(Rect2(bp.x - 24, bp.y + 8, 48, 8), Color("15803d"))
		draw_circle(bp + Vector2(0, -38), 15.0, Color("fbbf24"))
		draw_arc(bp + Vector2(0, -38), 15.0, 0.0, TAU, 16, INK, 3.0)
	elif k == "mysterio":
		var is_fake: bool = int(b.clones_left) > 0
		var col := Color.WHITE if flash else (Color(0.58, 0.2, 0.92, 0.75) if is_fake else Color("7e22ce"))
		draw_colored_polygon(PackedVector2Array([bp + Vector2(-24, 34), bp + Vector2(-14, -20), bp + Vector2(14, -20), bp + Vector2(24, 34)]), col)
		draw_rect(Rect2(bp.x - 16, bp.y - 18, 32, 42), Color("16a34a"))
		draw_circle(bp + Vector2(0, -30), 15.5, Color("e2e8f0"))
		draw_arc(bp + Vector2(0, -30), 15.5, 0.0, TAU, 20, INK, 2.8)
		if is_fake:
			draw_string(_font, bp + Vector2(-24, -54), "CLONE %d" % int(b.clones_left), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GOLD)
	elif k == "vulture":
		var flap := sin(t * 14.0) * 18.0
		draw_colored_polygon(PackedVector2Array([bp + Vector2(-12, -8), bp + Vector2(-58, -22 + flap), bp + Vector2(-42, 14)]), Color("22c55e"))
		draw_colored_polygon(PackedVector2Array([bp + Vector2(12, -8), bp + Vector2(58, -22 + flap), bp + Vector2(42, 14)]), Color("22c55e"))
		draw_rect(Rect2(bp.x - 15, bp.y - 16, 30, 40), Color.WHITE if flash else Color("15803d"))
		draw_rect(Rect2(bp.x - 15, bp.y - 16, 30, 40), INK, false, 3.0)
		draw_circle(bp + Vector2(0, -26), 12.0, Color("fed7aa"))
		draw_arc(bp + Vector2(0, -26), 12.0, 0.0, TAU, 16, INK, 2.5)
	elif k == "hobgoblin":
		# Goblin Glider
		draw_colored_polygon(PackedVector2Array([bp + Vector2(-34, 24), bp + Vector2(34, 24), bp + Vector2(22, 34), bp + Vector2(-22, 34)]), Color("64748b"))
		draw_colored_polygon(PackedVector2Array([bp + Vector2(-22, 22), bp + Vector2(-14, -22), bp + Vector2(14, -22), bp + Vector2(22, 22)]), Color("f97316"))
		draw_rect(Rect2(bp.x - 14, bp.y - 16, 28, 36), Color.WHITE if flash else Color("1d4ed8"))
		draw_rect(Rect2(bp.x - 14, bp.y - 16, 28, 36), INK, false, 2.8)
		draw_circle(bp + Vector2(0, -28), 12.0, Color("f97316"))
		draw_arc(bp + Vector2(0, -28), 12.0, 0.0, TAU, 16, INK, 2.5)
		draw_circle(bp + Vector2(-4, -28), 2.5, GOLD)
		draw_circle(bp + Vector2(4, -28), 2.5, GOLD)
	else:
		# Doc Ock's 4 Curved Segmented 2-Bone IK Steel Tentacles w/ Snapping Tri-Claws!
		for tt in b.tentacles:
			var sx: float = float(b.x) + float(tt.side) * 16.0
			var sy: float = float(b.y) - 6.0 + float(int(tt.idx) % 2) * 14.0
			var flip: float = float(tt.side) * (1.0 if int(tt.idx) % 2 == 0 else -1.0)
			var ik := PhysicsCore.solve_2bone_ik(sx, sy, float(tt.tx), float(tt.ty), 98.0, 96.0, flip)
			var p0 := Vector2(sx, sy)
			var p1 := Vector2(ik.jx, ik.jy)
			var p2 := Vector2(ik.ex, ik.ey)
			# Smooth quadratic curve segments for organic menacing metal tentacles
			var curve := PackedVector2Array()
			for step_i in 13:
				var u: float = float(step_i) / 12.0
				var q: Vector2 = p0.lerp(p1, u).lerp(p1.lerp(p2, u), u)
				curve.append(q)
			draw_polyline(curve, INK, 16.0, true)
			draw_polyline(curve, Color("64748b"), 9.5, true)
			# Metallic ring segments along tentacle
			for seg_i in range(1, 12, 2):
				draw_circle(curve[seg_i], 5.2, Color("94a3b8"))
				draw_arc(curve[seg_i], 5.2, 0.0, TAU, 10, INK, 1.5)
			# Tri-claw pincer jaws pointing along tentacle end tangent!
			var tangent := (p2 - curve[10]).normalized()
			var perp := Vector2(-tangent.y, tangent.x)
			var claw_c: Color = Color("ef4444") if tt.attack else Color("cbd5e1")
			var jaw_l := PackedVector2Array([p2 + perp * 4.0, p2 + tangent * 18.0 + perp * 11.0, p2 + tangent * 11.0 + perp * 2.0])
			var jaw_r := PackedVector2Array([p2 - perp * 4.0, p2 + tangent * 18.0 - perp * 11.0, p2 + tangent * 11.0 - perp * 2.0])
			draw_colored_polygon(jaw_l, claw_c); draw_polyline(jaw_l, INK, 2.0)
			draw_colored_polygon(jaw_r, claw_c); draw_polyline(jaw_r, INK, 2.0)
			draw_circle(p2, 6.0, INK); draw_circle(p2, 3.8, Color("10b981"))
		# Trench coat + harness + bowl cut + green goggles
		draw_colored_polygon(PackedVector2Array([bp + Vector2(-22, -20), bp + Vector2(22, -20), bp + Vector2(28, 30), bp + Vector2(-28, 30)]), Color.WHITE if flash else Color("065f46"))
		draw_polyline(PackedVector2Array([bp + Vector2(-22, -20), bp + Vector2(22, -20), bp + Vector2(28, 30), bp + Vector2(-28, 30), bp + Vector2(-22, -20)]), INK, 3.2)
		draw_rect(Rect2(bp.x - 16, bp.y + 4, 32, 10), GOLD)
		draw_circle(bp + Vector2(0, -2), 7.0, Color("ef4444"))
		draw_circle(bp + Vector2(0, -32), 14.0, Color("fed7aa"))
		draw_arc(bp + Vector2(0, -32), 14.0, 0.0, TAU, 16, INK, 2.8)
		draw_arc(bp + Vector2(0, -34), 14.5, PI, TAU, 16, Color("3f2e22"), 9.0)
		draw_circle(bp + Vector2(-5.5, -29), 4.8, INK); draw_circle(bp + Vector2(-5.5, -29), 3.4, Color("22c55e"))
		draw_circle(bp + Vector2(5.5, -29), 4.8, INK); draw_circle(bp + Vector2(5.5, -29), 3.4, Color("22c55e"))

	if float(b.webbed) > 0.0:
		draw_line(bp + Vector2(-24, -18), bp + Vector2(24, 24), Color.WHITE, 3.2)
		draw_line(bp + Vector2(24, -18), bp + Vector2(-24, 24), Color.WHITE, 3.2)

func _draw_spiderman(p: Dictionary, t: float) -> void:
	if float(p.hurt_timer) > 0.0 and int(t * 20.0) % 2 == 0:
		return
	var pos := Vector2(p.x, p.y)
	var f: float = float(p.facing)
	var ang: float = float(p.body_angle)
	if float(p.sense_timer) > 0.0:
		for i in 6:
			var a := -PI * 0.85 + float(i) * 0.34
			draw_line(pos + Vector2(cos(a) * 20, -14 + sin(a) * 20), pos + Vector2(cos(a) * 34, -14 + sin(a) * 34), GOLD, 2.8)

	var rot := func(v: Vector2) -> Vector2:
		return pos + v.rotated(ang)

	var hip := Vector2(0.0, 5.0)
	var sh := Vector2(f * 2.0, -9.0)
	if p.crouching:
		hip = Vector2(0.0, 12.0); sh = Vector2(f * 3.0, 1.0)
	elif int(p.wall_side) != 0 and not p.grounded:
		sh = Vector2(float(p.wall_side) * 3.0, -8.0); hip = Vector2(-float(p.wall_side) * 1.0, 7.0)

	var l_hand := sh + Vector2(f * 12, 6)
	var r_hand := sh + Vector2(-f * 10, 8)
	var l_foot := hip + Vector2(-f * 8, 18)
	var r_foot := hip + Vector2(f * 10, 16)

	if float(p.attack_timer) > 0.0:
		if p.crouching:
			# Low classic Spider-Man crouch-sweep kick!
			r_foot = hip + Vector2(f * 26.0, 8.0)
			l_foot = hip + Vector2(-f * 9.0, 9.0)
			r_hand = sh + Vector2(-f * 10.0, 8.0)
		elif p.grounded:
			# Crisp classic Spider-Man straight punch!
			r_hand = sh + Vector2(f * 24.0, -1.0)
			l_hand = sh + Vector2(-f * 12.0, 6.0)
			r_foot = hip + Vector2(f * 13.0, 16.0)
		else:
			# Iconic Flying Aerial Jump-Kick!
			r_foot = hip + Vector2(f * 25.0, 2.0)
			l_foot = hip + Vector2(-f * 11.0, 12.0)
			r_hand = sh + Vector2(-f * 13.0, 4.0)
	elif p.web_attached:
		var wa := atan2(float(p.web_ay) - float(p.y), float(p.web_ax) - float(p.x)) - ang
		r_hand = sh + Vector2(cos(wa) * 19.0, sin(wa) * 19.0)
		l_hand = sh + Vector2(-f * 14.0, 6.0)
		l_foot = hip + Vector2(-f * 14.0, 11.0)
		r_foot = hip + Vector2(f * 8.0, 14.0)
	elif int(p.wall_side) != 0 and not p.grounded:
		var ws: float = float(p.wall_side)
		var s1 := sin(float(p.climb_phase))
		var s2 := sin(float(p.climb_phase) + PI)
		l_hand = Vector2(ws * 13.0, sh.y - 6.0 + s1 * 9.0)
		r_hand = Vector2(ws * 14.0, sh.y - 6.0 + s2 * 9.0)
		l_foot = Vector2(ws * 12.0, hip.y + 10.0 + s2 * 9.0)
		r_foot = Vector2(ws * 13.0, hip.y + 10.0 + s1 * 9.0)
	elif p.crouching:
		l_hand = Vector2(f * 10, 19); r_hand = Vector2(f * 15, 19)
		l_foot = Vector2(-f * 9, 20); r_foot = Vector2(f * 4, 20)
	elif p.grounded and absf(float(p.vx)) > 25.0:
		var st := sin(float(p.run_phase))
		var op := sin(float(p.run_phase) + PI)
		l_foot = Vector2(hip.x + st * 14.0, 20.0 - maxf(0.0, st) * 5.0)
		r_foot = Vector2(hip.x + op * 14.0, 20.0 - maxf(0.0, op) * 5.0)
		l_hand = Vector2(sh.x + op * 12.0, sh.y + 8.0)
		r_hand = Vector2(sh.x + st * 12.0, sh.y + 8.0)
	elif not p.grounded:
		l_hand = Vector2(sh.x - f * 14, sh.y - 7)
		r_hand = Vector2(sh.x + f * 15, sh.y - 5)
		l_foot = Vector2(hip.x - f * 11, hip.y + 13)
		r_foot = Vector2(hip.x + f * 11, hip.y + 10)

	_draw_ik_limb(rot, hip, l_foot, 11.0, 11.0, -f, BLUE_DARK, CRIMSON, 5.2)
	_draw_ik_limb(rot, sh, l_hand, 9.5, 9.5, f, BLUE_DARK, CRIMSON, 4.6)

	var torso := PackedVector2Array([rot.call(sh + Vector2(-7, -2)), rot.call(sh + Vector2(7, -2)), rot.call(hip + Vector2(5.5, 3)), rot.call(hip + Vector2(-5.5, 3))])
	draw_colored_polygon(torso, CRIMSON)
	draw_polyline(PackedVector2Array([torso[0], torso[1], torso[2], torso[3], torso[0]]), INK, 2.8)
	draw_circle(rot.call((sh + hip) * 0.5), 2.5, INK)

	_draw_ik_limb(rot, hip, r_foot, 11.0, 11.0, -f, BLUE, CRIMSON, 5.4)
	_draw_ik_limb(rot, sh, r_hand, 9.5, 9.5, f, BLUE, CRIMSON, 4.8)

	# Classic Spider-Man heroic comic head + crisp slanted almond white lens eye!
	var head: Vector2 = rot.call(sh + Vector2(f * 1.5, -11.0))
	draw_circle(head, 11.0, INK)
	draw_circle(head, 9.0, CRIMSON)
	var eye_p := PackedVector2Array([
		rot.call(sh + Vector2(f * 1.8, -9.8)),
		rot.call(sh + Vector2(f * 6.8, -15.0)),
		rot.call(sh + Vector2(f * 8.6, -12.2)),
		rot.call(sh + Vector2(f * 5.8, -8.5)),
	])
	draw_colored_polygon(eye_p, Color.WHITE)
	draw_polyline(PackedVector2Array([eye_p[0], eye_p[1], eye_p[2], eye_p[3], eye_p[0]]), INK, 1.8)

func _draw_ik_limb(rot: Callable, origin: Vector2, target: Vector2, l1: float, l2: float, flip: float, c_up: Color, c_low: Color, width: float) -> void:
	var ik := PhysicsCore.solve_2bone_ik(origin.x, origin.y, target.x, target.y, l1, l2, flip)
	var p0: Vector2 = rot.call(origin)
	var p1: Vector2 = rot.call(Vector2(ik.jx, ik.jy))
	var p2: Vector2 = rot.call(Vector2(ik.ex, ik.ey))
	draw_polyline(PackedVector2Array([p0, p1, p2]), INK, width + 4.0, true)
	draw_line(p0, p1, c_up, width, true)
	draw_line(p1, p2, c_low, width, true)
