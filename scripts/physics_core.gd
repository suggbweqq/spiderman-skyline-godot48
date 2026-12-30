class_name PhysicsCore
extends RefCounted

## Real Newtonian Physics Core for Spider-Man: Shattered Skyline (Godot 4.8)
## - Metric scale: 26 px = 1 meter, m = 72 kg, g = 19.6 m/s^2 (~2x Earth g for heroic swing arc timing)
## - Fixed timestep 120 Hz (set in project.godot)
## - Slack vs Taut inextensible/elastic web pendulum constraint
## - True tangential velocity preservation & real tension T = m*(v_t^2/L + g*cos(theta))
## - Multi-node Verlet catenary chain for web sagging, tension vibration & trailing broken strands
## - Quadratic aerodynamic drag with dynamic crosswind
## - Van der Waals wall crawling, kinetic Wall-Run conversion & rooftop corner auto-vault

const PX_PER_M := 26.0
const BASE_GRAVITY_M := 19.6
const PLAYER_MASS := 72.0
const FIXED_DT := 1.0 / 120.0


class VerletRope:
	extends RefCounted
	var count: int = 14
	var nodes: Array[Dictionary] = []
	var active: bool = false
	var pin_start: bool = true
	var pin_end: bool = true
	var rest_length: float = 100.0
	var fade: float = 1.0

	func _init(n: int = 14) -> void:
		count = n
		for i in count:
			nodes.append({"x": 0.0, "y": 0.0, "px": 0.0, "py": 0.0})

	func init_straight(x0: float, y0: float, x1: float, y1: float, rest_len: float) -> void:
		for i in count:
			var t := float(i) / float(count - 1)
			var x := lerpf(x0, x1, t)
			var y := lerpf(y0, y1, t)
			nodes[i] = {"x": x, "y": y, "px": x, "py": y}
		rest_length = rest_len if rest_len > 0.0 else Vector2(x1 - x0, y1 - y0).length()
		active = true
		pin_start = true
		pin_end = true
		fade = 1.0

	func clone_detached() -> VerletRope:
		var r := VerletRope.new(count)
		for i in count:
			r.nodes[i] = nodes[i].duplicate()
		r.rest_length = rest_length
		r.pin_start = false
		r.pin_end = false
		r.active = true
		r.fade = 1.0
		return r

	func step(dt: float, x0: float, y0: float, x1: float, y1: float, gravity_px: float, wind_px: float, tension_norm: float, slack_amount: float) -> void:
		if not active:
			return
		var seg_len := maxf(2.0, rest_length / float(count - 1))
		var dt2 := dt * dt
		var damping := 0.96

		if pin_start:
			nodes[0].x = x0; nodes[0].y = y0; nodes[0].px = x0; nodes[0].py = y0
		if pin_end:
			nodes[count - 1].x = x1; nodes[count - 1].y = y1; nodes[count - 1].px = x1; nodes[count - 1].py = y1

		var start_i := 1 if pin_start else 0
		var end_i := (count - 1) if pin_end else count
		var wf := 0.25 if (pin_start and pin_end) else 0.65
		for i in range(start_i, end_i):
			var nd := nodes[i]
			var vx: float = (nd.x - nd.px) * damping
			var vy: float = (nd.y - nd.py) * damping
			nd.px = nd.x
			nd.py = nd.y
			nd.x += vx + wind_px * wf * dt2 * 6.0
			nd.y += vy + gravity_px * 0.55 * dt2

		# High-tension micro vibration ripple when taut
		if pin_start and pin_end and tension_norm > 0.2 and slack_amount <= 2.0:
			var dx := x1 - x0
			var dy := y1 - y0
			var d := maxf(1.0, Vector2(dx, dy).length())
			var nx := -dy / d
			var ny := dx / d
			var vib := sin(Time.get_ticks_msec() * 0.045) * tension_norm * 1.8
			for i in range(1, count - 1):
				var s := sin((float(i) / float(count - 1)) * PI)
				nodes[i].x += nx * vib * s * 0.18
				nodes[i].y += ny * vib * s * 0.18

		var iters := 8 if (tension_norm > 0.05 and pin_start and pin_end) else 6
		for _k in iters:
			if pin_start:
				nodes[0].x = x0; nodes[0].y = y0
			if pin_end:
				nodes[count - 1].x = x1; nodes[count - 1].y = y1
			for i in (count - 1):
				var a := nodes[i]
				var b := nodes[i + 1]
				var dx: float = b.x - a.x
				var dy: float = b.y - a.y
				var dist := maxf(0.0001, Vector2(dx, dy).length())
				var diff := (dist - seg_len) / dist
				var a_fixed := pin_start and i == 0
				var b_fixed := pin_end and i + 1 == count - 1
				if a_fixed and not b_fixed:
					b.x -= dx * diff; b.y -= dy * diff
				elif not a_fixed and b_fixed:
					a.x += dx * diff; a.y += dy * diff
				elif not a_fixed and not b_fixed:
					a.x += dx * diff * 0.5; a.y += dy * diff * 0.5
					b.x -= dx * diff * 0.5; b.y -= dy * diff * 0.5


static func solve_2bone_ik(sx: float, sy: float, tx: float, ty: float, l1: float, l2: float, flip_bend: float = 1.0) -> Dictionary:
	var dx := tx - sx
	var dy := ty - sy
	var dist := Vector2(dx, dy).length()
	var max_r := l1 + l2 - 0.01
	var min_r := absf(l1 - l2) + 0.01
	dist = clampf(dist, min_r, max_r)
	var base_ang := atan2(dy, dx)
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var ang_a := acos(cos_a) * flip_bend
	return {
		"jx": sx + cos(base_ang + ang_a) * l1,
		"jy": sy + sin(base_ang + ang_a) * l1,
		"ex": sx + cos(base_ang) * dist,
		"ey": sy + sin(base_ang) * dist,
	}


static func raycast_aabb(x0: float, y0: float, x1: float, y1: float, box: Dictionary) -> Dictionary:
	var dx := x1 - x0
	var dy := y1 - y0
	var tmin := 0.0
	var tmax := 1.0
	var hit_nx := 0.0
	var hit_ny := 0.0
	var bx: float = box.x
	var by: float = box.y
	var bw: float = box.w
	var bh: float = box.h

	if absf(dx) < 0.000001:
		if x0 < bx or x0 > bx + bw:
			return {}
	else:
		var inv_d := 1.0 / dx
		var t1 := (bx - x0) * inv_d
		var t2 := (bx + bw - x0) * inv_d
		var n1 := -1.0
		if t1 > t2:
			var tmp := t1; t1 = t2; t2 = tmp; n1 = 1.0
		if t1 > tmin:
			tmin = t1; hit_nx = n1; hit_ny = 0.0
		if t2 < tmax:
			tmax = t2
		if tmin > tmax:
			return {}

	if absf(dy) < 0.000001:
		if y0 < by or y0 > by + bh:
			return {}
	else:
		var inv_d := 1.0 / dy
		var t1 := (by - y0) * inv_d
		var t2 := (by + bh - y0) * inv_d
		var n1 := -1.0
		if t1 > t2:
			var tmp := t1; t1 = t2; t2 = tmp; n1 = 1.0
		if t1 > tmin:
			tmin = t1; hit_nx = 0.0; hit_ny = n1
		if t2 < tmax:
			tmax = t2
		if tmin > tmax:
			return {}

	return {
		"t": tmin,
		"x": x0 + dx * tmin,
		"y": y0 + dy * tmin,
		"nx": hit_nx,
		"ny": hit_ny,
	}


static func get_shooting_hand_offset(player: Dictionary) -> Vector2:
	if player.web_attached:
		var dx: float = player.web_ax - player.x
		var dy: float = player.web_ay - player.y
		var d := maxf(1.0, Vector2(dx, dy).length())
		return Vector2((dx / d) * 16.0, (dy / d) * 16.0 - 5.0)
	return Vector2(player.facing * 12.0, -6.0)


static func find_best_swing_anchor(player: Dictionary, buildings: Array, anchors: Array, target_wx: float, target_wy: float, has_explicit: bool) -> Dictionary:
	var max_range := 540.0
	var min_range := 72.0

	if has_explicit:
		var dx := target_wx - float(player.x)
		var dy := target_wy - float(player.y)
		var d := maxf(1.0, Vector2(dx, dy).length())
		var reach := minf(max_range, maxf(d, 380.0))
		var end_x := float(player.x) + (dx / d) * reach
		var end_y := float(player.y) + (dy / d) * reach

		var best_hit: Dictionary = {}
		var best_t := 2.0
		for b in buildings:
			if not b.solid:
				continue
			var hit := raycast_aabb(player.x, player.y, end_x, end_y, b)
			if not hit.is_empty() and hit.t < best_t:
				var hd := Vector2(hit.x - player.x, hit.y - player.y).length()
				if hd >= min_range:
					best_t = hit.t
					best_hit = {"x": hit.x, "y": hit.y, "sky_anchor": false}
		if not best_hit.is_empty():
			return best_hit

		var best_a: Dictionary = {}
		var best_ad := 120.0
		for a in anchors:
			var da := Vector2(a.x - target_wx, a.y - target_wy).length()
			var dp := Vector2(a.x - player.x, a.y - player.y).length()
			if dp <= max_range and dp >= min_range and da < best_ad:
				best_ad = da
				best_a = {"x": a.x, "y": a.y, "sky_anchor": false}
		if not best_a.is_empty():
			return best_a

		if dy < 40.0:
			var sky_d := clampf(d, 220.0, 340.0)
			return {
				"x": float(player.x) + (dx / d) * sky_d,
				"y": minf(float(player.y) - 120.0, float(player.y) + (dy / d) * sky_d),
				"sky_anchor": true,
			}

	var dir: float = signf(player.vx) if absf(player.vx) > 70.0 else float(player.facing)
	var best_score := -1e9
	var best_cand: Dictionary = {}

	for a in anchors:
		var dx: float = a.x - player.x
		var dy: float = a.y - player.y
		var dist := Vector2(dx, dy).length()
		if dist > max_range or dist < min_range or dy > 45.0:
			continue
		var fwd := 2.1 if dx * dir > -25.0 else -0.6
		var score := fwd * 140.0 - absf(dist - 290.0) * 0.45 + (-dy) * 0.7 + 65.0
		if score > best_score:
			best_score = score
			best_cand = {"x": a.x, "y": a.y, "sky_anchor": false}

	for b in buildings:
		if not b.solid or b.is_platform:
			continue
		if b.x > player.x + max_range or b.x + b.w < player.x - max_range:
			continue
		var ax: float
		if dir >= 0.0:
			ax = clampf(player.x + dir * 210.0, b.x + 6.0, b.x + b.w - 6.0)
		else:
			ax = clampf(player.x + dir * 210.0, b.x + 6.0, b.x + b.w - 6.0)
		var ay: float = clampf(player.y - 165.0, b.y + 12.0, b.y + b.h * 0.45)
		var dx: float = ax - player.x
		var dy: float = ay - player.y
		var dist := Vector2(dx, dy).length()
		if dist > max_range or dist < min_range or dy > 20.0:
			continue
		var fwd := 2.0 if dx * dir > 15.0 else -0.5
		var score := fwd * 145.0 - absf(dist - 285.0) * 0.4 + (-dy) * 0.6
		if score > best_score:
			best_score = score
			best_cand = {"x": ax, "y": ay, "sky_anchor": false}

	if best_cand.is_empty():
		return {
			"x": float(player.x) + dir * 215.0,
			"y": minf(float(player.y) - 250.0, 120.0),
			"sky_anchor": true,
		}
	return best_cand


static func step_player(player: Dictionary, input: Vector2, buildings: Array, tuning: Dictionary, bounds: Dictionary, dt: float) -> Dictionary:
	var events := {"web_snap_vr": 0.0, "wall_stick": false, "wall_run": false, "land_strength": 0.0}
	var g_ms: float = BASE_GRAVITY_M * tuning.gravity_scale
	var g_px: float = g_ms * PX_PER_M
	var wind_px: float = tuning.wind_ms * PX_PER_M

	var prev_vx: float = player.vx
	var prev_vy: float = player.vy

	player.coyote_timer = maxf(0.0, player.coyote_timer - dt)
	player.wall_jump_lock = maxf(0.0, player.wall_jump_lock - dt)
	player.zip_timer = maxf(0.0, player.zip_timer - dt)
	player.hurt_timer = maxf(0.0, player.hurt_timer - dt)
	player.vault_timer = maxf(0.0, player.vault_timer - dt)
	player.sense_timer = maxf(0.0, player.sense_timer - dt)

	var on_wall: bool = player.wall_side != 0
	var is_climbing: bool = on_wall and not player.grounded and not player.web_attached and player.zip_timer <= 0.0

	if player.zip_timer > 0.0:
		var dx: float = player.zip_tx - player.x
		var dy: float = player.zip_ty - player.y
		var dist := maxf(1.0, Vector2(dx, dy).length())
		player.vx += (dx / dist) * 2600.0 * dt
		player.vy += (dy / dist) * 2600.0 * dt
		player.vx *= 0.992
		player.vy *= 0.992
		if dist < 42.0:
			player.zip_timer = 0.0
			if player.vy > -180.0:
				player.vy -= 260.0
	elif is_climbing:
		if player.wall_run_timer > 0.0:
			player.wall_run_timer -= dt
			player.vy = minf(player.vy, -440.0)
		else:
			var target_vy := input.y * 235.0 if absf(input.y) >= 0.08 else 0.0
			player.vy += (target_vy - player.vy) * minf(1.0, dt * 18.0)
		player.vx = float(player.wall_side) * 30.0
		if absf(player.vy) > 12.0:
			player.climb_phase += player.vy * dt * 0.065
		if input.x * float(player.wall_side) < -0.78 and absf(input.y) < 0.4 and player.wall_jump_lock <= 0.0:
			player.wall_side = 0
			player.vx = input.x * 160.0
	else:
		player.vy += g_px * dt
		if player.grounded:
			var target_vx := input.x * 340.0
			var accel := 2100.0 if absf(input.x) > 0.05 else 1900.0
			var diff := target_vx - float(player.vx)
			player.vx += signf(diff) * minf(absf(diff), accel * dt)
			if absf(player.vx) > 15.0:
				player.facing = 1 if player.vx > 0.0 else -1
				player.run_phase += player.vx * dt * 0.048
		elif player.web_attached and player.web_taut:
			# Real tangential pendulum pumping!
			var rx: float = player.x - player.web_ax
			var ry: float = player.y - player.web_ay
			var rlen := maxf(1.0, Vector2(rx, ry).length())
			var tx := ry / rlen
			var ty := -rx / rlen
			var sx := 1.0 if tx >= 0.0 else -1.0
			if absf(input.x) > 0.06:
				var vert_align := clampf(ry / rlen, 0.25, 1.0)
				var pump := 560.0 * absf(input.x) * (0.7 + 0.55 * vert_align)
				player.vx += signf(input.x) * tx * sx * pump * dt
				player.vy += signf(input.x) * ty * sx * pump * dt
				player.facing = 1 if input.x > 0.0 else -1

			# Angular momentum conservation when reeling in (L shrinks -> speed rises!)
			if input.y < -0.18:
				var old_l: float = player.web_length
				var new_l := maxf(76.0, old_l - 230.0 * absf(input.y) * dt)
				if new_l < old_l:
					player.web_length = new_l
					var ratio := minf(1.008, old_l / new_l)
					if Vector2(player.vx, player.vy).length() < 1050.0:
						player.vx *= ratio
						player.vy *= ratio
			elif input.y > 0.25:
				player.web_length = minf(540.0, player.web_length + 240.0 * input.y * dt)
		else:
			if player.wall_jump_lock <= 0.0:
				player.vx += input.x * 480.0 * dt
				if absf(input.x) > 0.15:
					player.facing = 1 if input.x > 0.0 else -1
			if input.y > 0.55 and player.vy > -40.0:
				player.vy += 300.0 * dt

		# Quadratic aerodynamic drag with real wind relative velocity!
		var rel_vx: float = player.vx - wind_px
		var rel_vy: float = player.vy
		var rel_spd := Vector2(rel_vx, rel_vy).length()
		var drag_c := (0.000018 if player.web_attached else 0.000028) * float(tuning.drag_scale)
		var drag_decel := drag_c * rel_spd
		player.vx -= rel_vx * drag_decel * dt
		player.vy -= rel_vy * drag_decel * dt

		if absf(wind_px) > 10.0 and not player.grounded:
			player.vx += wind_px * 0.28 * dt

	player.x += player.vx * dt
	player.y += player.vy * dt

	# REAL PENDULUM CONSTRAINT
	player.web_taut = false
	player.web_tension_n = 0.0
	player.web_angle_deg = 0.0

	if player.web_attached:
		var dx: float = player.x - player.web_ax
		var dy: float = player.y - player.web_ay
		var dist := maxf(0.0001, Vector2(dx, dy).length())
		var L: float = player.web_length
		player.web_angle_deg = rad_to_deg(atan2(dx, dy))
		var cos_theta := dy / dist

		if dist >= L:
			var was_taut: bool = player.web_was_taut
			player.web_taut = true
			player.web_was_taut = true
			var rx := dx / dist
			var ry := dy / dist
			var stretch := dist - L
			var vr: float = player.vx * rx + player.vy * ry
			var vtx: float = player.vx - vr * rx
			var vty: float = player.vy - vr * ry
			var vt_ms := Vector2(vtx, vty).length() / PX_PER_M
			var L_ms := maxf(0.5, L / PX_PER_M)

			# Exact Newton pendulum tension: T = m * (v_t^2 / L + g * cos(theta)) + damped elastic stretch
			var cent_t := PLAYER_MASS * (vt_ms * vt_ms / L_ms + g_ms * maxf(-0.5, cos_theta))
			var elas_t := minf(2600.0, stretch * (110.0 / maxf(0.15, float(tuning.web_elasticity) + 0.25)))
			player.web_tension_n = clampf(cent_t + elas_t, 0.0, 6200.0)

			var stiff := 1.0 - minf(0.88, float(tuning.web_elasticity) * 1.4)
			var correct := stretch * maxf(0.28, stiff)
			player.x -= rx * correct
			player.y -= ry * correct

			if vr > 0.0:
				var damp := 1.0 if stiff > 0.65 else 0.85
				player.vx -= rx * vr * damp
				player.vy -= ry * vr * damp
				if not was_taut and vr > 140.0:
					events.web_snap_vr = vr

			if stretch > 0.5:
				var k_spring := 28.0 + (1.0 - float(tuning.web_elasticity)) * 95.0
				player.vx -= rx * stretch * k_spring * dt
				player.vy -= ry * stretch * k_spring * dt

			if Vector2(player.vx, player.vy).length() > 65.0:
				player.facing = 1 if player.vx >= 0.0 else -1
		else:
			player.web_was_taut = false
	else:
		player.web_was_taut = false

	# Clamp max velocity
	var spd := Vector2(player.vx, player.vy).length()
	if spd > 1260.0:
		player.vx = (player.vx / spd) * 1260.0
		player.vy = (player.vy / spd) * 1260.0

	# Building Collisions + Wall Stick / Run / Perch
	var hw: float = player.w * 0.5
	var hh: float = player.h * 0.5
	var was_grounded: bool = player.grounded
	var prev_wall: int = player.wall_side
	player.grounded = false
	player.wall_side = 0
	player.perching = false

	for b in buildings:
		if not b.solid:
			continue
		if player.x + hw < b.x or player.x - hw > b.x + b.w or player.y + hh < b.y or player.y - hh > b.y + b.h:
			continue
		var ov_l: float = (player.x + hw) - b.x
		var ov_r: float = (b.x + b.w) - (player.x - hw)
		var ov_t: float = (player.y + hh) - b.y
		var ov_b: float = (b.y + b.h) - (player.y - hh)
		var mn := minf(minf(ov_l, ov_r), minf(ov_t, ov_b))

		if mn == ov_t and player.vy >= -40.0:
			var imp_vy: float = player.vy
			player.y = b.y - hh
			player.vy = 0.0
			player.grounded = true
			player.coyote_timer = 0.13
			player.wall_run_timer = 0.0
			var near_edge: bool = (player.x - b.x < 16.0) or ((b.x + b.w) - player.x < 16.0)
			if b.is_perch or (near_edge and absf(player.vx) < 40.0):
				player.perching = true
			if not was_grounded and imp_vy > 220.0:
				events.land_strength = minf(1.0, imp_vy / 820.0)
		elif mn == ov_b and player.vy < 0.0:
			player.y = b.y + b.h + hh
			player.vy = maxf(0.0, -player.vy * 0.15)
		elif mn == ov_l:
			player.x = b.x - hw
			var into: float = player.vx
			player.vx = 0.0
			if not player.grounded and player.wall_jump_lock <= 0.0:
				player.wall_side = 1
				player.facing = 1
				if prev_wall == 0:
					events.wall_stick = true
					if (into > 260.0 or player.vy < -220.0) and input.y < 0.3:
						player.wall_run_timer = 0.55
						events.wall_run = true
		elif mn == ov_r:
			player.x = b.x + b.w + hw
			var into: float = -player.vx
			player.vx = 0.0
			if not player.grounded and player.wall_jump_lock <= 0.0:
				player.wall_side = -1
				player.facing = -1
				if prev_wall == 0:
					events.wall_stick = true
					if (into > 260.0 or player.vy < -220.0) and input.y < 0.3:
						player.wall_run_timer = 0.55
						events.wall_run = true

	# Auto rooftop vault when climbing past top corner
	if prev_wall != 0 and player.wall_side == 0 and not player.grounded and player.vy < -60.0 and not player.web_attached:
		player.vy = minf(player.vy, -360.0)
		player.vx = float(prev_wall) * 220.0
		player.vault_timer = 0.28

	# World bounds
	if player.x < bounds.min_x + hw:
		player.x = bounds.min_x + hw
		if player.vx < 0.0: player.vx = 0.0
	if player.x > bounds.max_x - hw:
		player.x = bounds.max_x - hw
		if player.vx > 0.0: player.vx = 0.0
	if player.y < bounds.min_y:
		player.y = bounds.min_y
		if player.vy < 0.0: player.vy *= 0.2
	if player.y > bounds.street_y - hh:
		var imp_vy: float = player.vy
		player.y = bounds.street_y - hh
		player.vy = 0.0
		player.grounded = true
		player.coyote_timer = 0.13
		if not was_grounded and imp_vy > 220.0:
			events.land_strength = minf(1.0, imp_vy / 820.0)

	# Real Telemetry: G-Force, Speed m/s, Altitude m, KE, PE
	var ax_ms: float = ((player.vx - prev_vx) / dt) / PX_PER_M
	var ay_ms: float = ((player.vy - prev_vy) / dt) / PX_PER_M
	var felt_g := Vector2(ax_ms, ay_ms - g_ms).length() / g_ms
	player.g_force = player.g_force * 0.85 + minf(8.5, felt_g) * 0.15
	player.speed_ms = Vector2(player.vx, player.vy).length() / PX_PER_M
	player.altitude_m = maxf(0.0, (float(bounds.street_y) - (float(player.y) + hh)) / PX_PER_M)
	player.kinetic_e = 0.5 * PLAYER_MASS * float(player.speed_ms) * float(player.speed_ms)
	player.potential_e = PLAYER_MASS * g_ms * float(player.altitude_m)

	# Dynamic heroic body tilt & flip spin (keeps swinging upright & sleek, never awkwardly upside-down!)
	if player.web_attached and player.web_taut:
		var target_ang := clampf(float(player.web_angle_deg) * -0.011, -0.58, 0.58)
		player.body_angle += (target_ang - float(player.body_angle)) * minf(1.0, dt * 14.0)
		player.flip_spin *= 0.84
	elif player.grounded or player.wall_side != 0:
		player.body_angle *= 0.8
		player.flip_spin = 0.0
	else:
		if absf(player.flip_spin) > 0.2:
			player.body_angle += player.flip_spin * dt
			player.flip_spin *= 0.992
		else:
			var dive := clampf(float(player.vx) / 700.0, -0.65, 0.65)
			player.body_angle += (dive - float(player.body_angle)) * minf(1.0, dt * 6.0)

	# Step Verlet visual catenary rope
	if player.web_attached:
		var hand := get_shooting_hand_offset(player)
		var dist := Vector2(player.x + hand.x - player.web_ax, player.y + hand.y - player.web_ay).length()
		var rope: VerletRope = player.web_rope
		rope.rest_length = maxf(player.web_length, dist * 0.995)
		var tens_norm := clampf(float(player.web_tension_n) / 2800.0, 0.0, 1.0)
		rope.step(dt, player.web_ax, player.web_ay, player.x + hand.x, player.y + hand.y, g_px, wind_px, tens_norm, float(player.web_length) - dist)

	return events
