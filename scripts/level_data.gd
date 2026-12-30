class_name LevelData
extends RefCounted

## Faithful 6-Stage Remake of Spider-Man: Return of the Sinister Six (NES, 1992)
## Supercharged with 120 Hz Real Newtonian Pendulum Swinging, Wall-Crawling & IK Combat!
## Stage 1: Power Station (KEY -> Door -> Red Switch -> ELECTRO)
## Stage 2: Toxic Waste Dump (TNT + DETONATOR -> Wall Blast -> SANDMAN)
## Stage 3: House of Illusion (INFRARED GOGGLES -> Dark Room -> MYSTERIO + 3 Clones)
## Stage 4: High-Rise Rooftops (Crosswind Swings -> VULTURE)
## Stage 5: Forest & Cave Lair (Swinging Ravines -> HOBGOBLIN w/ Glider & Pumpkin Bombs)
## Stage 6: Doc Ock's Fortress (Medieval Castle -> DOCTOR OCTOPUS w/ 4 IK Tentacles)

const STAGE_META := [
	{"id": 0, "code": "STAGE 1", "boss_name": "ELECTRO", "title": "POWER STATION", "theme": "power", "wind_ms": 0.0, "intro": "Dr. Octopus united the Sinister Six! Grab the KEY, hit the red switch, and stop ELECTRO!"},
	{"id": 1, "code": "STAGE 2", "boss_name": "SANDMAN", "title": "TOXIC WASTE DUMP", "theme": "toxic", "wind_ms": 0.0, "intro": "Swing over acid pits! Collect TNT + DETONATOR to blast the wall and beat SANDMAN with punches!"},
	{"id": 2, "code": "STAGE 3", "boss_name": "MYSTERIO", "title": "HOUSE OF ILLUSION", "theme": "illusion", "wind_ms": 0.0, "intro": "Grab the INFRARED GOGGLES to see through the dark lab! Shatter 3 fake MYSTERIO clones!"},
	{"id": 3, "code": "STAGE 4", "boss_name": "VULTURE", "title": "HIGH-RISE ROOFTOPS", "theme": "rooftop", "wind_ms": -4.5, "intro": "Strong rooftop winds! Swing between towers and counter VULTURE's swoops with Jump-Kicks!"},
	{"id": 4, "code": "STAGE 5", "boss_name": "HOBGOBLIN", "title": "FOREST & CAVE LAIR", "theme": "forest", "wind_ms": 1.5, "intro": "Swing through the moonlit forest into the cave! Dodge HOBGOBLIN's pumpkin bombs!"},
	{"id": 5, "code": "STAGE 6", "boss_name": "DOC OCK", "title": "DOC OCK'S FORTRESS", "theme": "castle", "wind_ms": 0.0, "intro": "Final showdown in the fortress! Slip past DOC OCK's 4 steel tentacles and finish the Sinister Six!"},
]

static func _b(x: float, y: float, w: float, h: float, style: String, plat: bool = false) -> Dictionary:
	return {
		"x": x, "y": y, "w": w, "h": h, "style": style, "solid": true,
		"seed": int(absf(x * 13.7 + y * 3.1)), "is_platform": plat, "is_perch": plat,
		"has_water_tower": false, "has_spire": false, "billboard": "",
	}

static func _a(x: float, y: float) -> Dictionary:
	return {"x": x, "y": y, "type": "crane"}

static func _e(kind: String, x: float, y: float, min_x: float, max_x: float) -> Dictionary:
	var hp: int = 2
	if kind == "robot": hp = 3
	elif kind == "zombie": hp = 3
	elif kind == "turret": hp = 2
	elif kind == "slime": hp = 2
	elif kind == "guard": hp = 3
	return {
		"kind": kind, "x": x, "y": y, "base_x": x, "base_y": y,
		"min_x": min_x, "max_x": max_x, "vx": 75.0, "hp": hp, "max_hp": hp,
		"facing": -1, "alive": true, "webbed": 0.0, "hurt_timer": 0.0,
		"fire_timer": randf_range(1.2, 2.3), "phase": randf() * TAU,
	}

static func _pickup(kind: String, x: float, y: float, label: String = "") -> Dictionary:
	return {"kind": kind, "x": x, "y": y, "label": label, "taken": false, "phase": randf() * TAU}

static func _boss_base(kind: String, x: float, y: float, hp: int, arena_min: float, arena_max: float, floor_y: float) -> Dictionary:
	var b := {
		"kind": kind, "x": x, "y": y, "base_y": y, "vx": 0.0, "vy": 0.0,
		"hp": hp, "max_hp": hp, "arena_min": arena_min, "arena_max": arena_max,
		"floor_y": floor_y, "active": false, "defeated": false,
		"facing": -1, "timer": 1.6, "hurt_timer": 0.0, "webbed": 0.0, "phase": 0.0,
		"shielded": (kind == "electro"), "clones_left": (3 if kind == "mysterio" else 0),
		"state": "idle", "tentacles": [],
	}
	if kind == "doc_ock":
		b.tentacles = [
			{"side": -1, "idx": 0, "tx": x - 110.0, "ty": floor_y, "phase": 0.0, "attack": false},
			{"side": -1, "idx": 1, "tx": x - 80.0, "ty": y - 60.0, "phase": 1.6, "attack": false},
			{"side": 1, "idx": 2, "tx": x + 110.0, "ty": floor_y, "phase": 3.1, "attack": false},
			{"side": 1, "idx": 3, "tx": x + 80.0, "ty": y - 60.0, "phase": 4.5, "attack": false},
		]
	return b

static func build_stage(idx: int) -> Dictionary:
	var floor_y := 620.0
	var buildings: Array = []
	var anchors: Array = []
	var enemies: Array = []
	var pickups: Array = []
	var hazards: Array = []
	var gates: Array = []
	var switches: Array = []
	var dark_zone := {}
	var boss := {}
	var world_max_x := 3600.0
	var boss_trigger_x := 2780.0

	if idx == 0:
		# STAGE 1: POWER STATION — Street -> Plant -> Key -> Locked Door -> Red Switch -> ELECTRO!
		buildings.append(_b(0, floor_y, 1300, 320, "brick"))
		buildings.append(_b(1450, floor_y, 1320, 320, "power"))
		buildings.append(_b(2770, floor_y, 1280, 320, "power")) # Electro arena (extends past screen edge!)
		# Climbable walls & elevated catwalks
		buildings.append(_b(460, 450, 210, 24, "girder", true))
		buildings.append(_b(840, 380, 190, 24, "girder", true))
		buildings.append(_b(1140, 420, 120, 200, "brick")) # climbable wall!
		buildings.append(_b(1760, 440, 240, 24, "girder", true))
		buildings.append(_b(2180, 370, 210, 24, "girder", true))
		buildings.append(_b(3020, 450, 160, 24, "girder", true))
		buildings.append(_b(3340, 450, 160, 24, "girder", true))
		# Overhead crane anchors for real pendulum swinging!
		for ax in [350.0, 740.0, 1080.0, 1375.0, 1680.0, 2060.0, 2480.0, 2940.0, 3240.0, 3500.0]:
			anchors.append(_a(ax, 190.0))
		enemies = [
			_e("thug", 560, floor_y - 22, 340, 740),
			_e("turret", 920, 358, 920, 920),
			_e("thug", 1040, floor_y - 22, 860, 1120),
			_e("thug", 1640, floor_y - 22, 1480, 1840),
			_e("turret", 1880, 418, 1880, 1880),
			_e("thug", 2290, floor_y - 22, 2050, 2500),
			_e("thug", 2580, floor_y - 22, 2420, 2660),
		]
		pickups = [
			_pickup("web", 565, 422, "WEB +10"),
			_pickup("health", 1000, 350, "HP"),
			_pickup("web", 1880, 410, "WEB +10"),
			_pickup("key", 2590, floor_y - 24, "KEY"),
		]
		gates = [{"x": 2720.0, "y": 430.0, "w": 36.0, "h": 190.0, "needs": "key", "open": false, "kind": "door"}]
		switches = [{"x": 3100.0, "y": 422.0, "hit": false, "label": "SWITCH"}]
		boss = _boss_base("electro", 3340.0, 490.0, 60, 2820.0, 3610.0, floor_y)
		world_max_x = 3680.0
		boss_trigger_x = 2780.0

	elif idx == 1:
		# STAGE 2: TOXIC WASTE DUMP — Acid Pits + Robots + TNT + DETONATOR -> Wall Blast -> SANDMAN!
		buildings.append(_b(0, floor_y, 760, 320, "toxic"))
		buildings.append(_b(950, floor_y, 560, 320, "toxic"))
		buildings.append(_b(1700, floor_y, 520, 320, "toxic"))
		buildings.append(_b(2380, floor_y, 440, 320, "toxic"))
		buildings.append(_b(2820, floor_y, 1300, 320, "toxic")) # Sandman arena
		# Acid pits between islands
		hazards = [
			{"kind": "acid", "x": 760.0, "y": floor_y + 18.0, "w": 190.0, "h": 60.0},
			{"kind": "acid", "x": 1510.0, "y": floor_y + 18.0, "w": 190.0, "h": 60.0},
			{"kind": "acid", "x": 2220.0, "y": floor_y + 18.0, "w": 160.0, "h": 60.0},
		]
		buildings.append(_b(400, 450, 180, 24, "girder", true))
		buildings.append(_b(1120, 440, 190, 24, "girder", true))
		buildings.append(_b(1840, 430, 190, 24, "girder", true))
		buildings.append(_b(3060, 460, 150, 24, "girder", true))
		for ax in [310.0, 620.0, 855.0, 1240.0, 1605.0, 1980.0, 2300.0, 2650.0, 3050.0, 3380.0]:
			anchors.append(_a(ax, 185.0))
		enemies = [
			_e("robot", 520, floor_y - 22, 320, 700),
			_e("robot", 1180, floor_y - 22, 990, 1450),
			_e("turret", 1360, floor_y - 22, 1360, 1360),
			_e("robot", 1920, floor_y - 22, 1740, 2170),
			_e("robot", 2560, floor_y - 22, 2420, 2720),
		]
		pickups = [
			_pickup("web", 490, 420, "WEB +10"),
			_pickup("tnt", 1210, 410, "TNT"),
			_pickup("health", 1930, 400, "HP"),
			_pickup("detonator", 2520, floor_y - 24, "DET"),
			_pickup("web", 2680, floor_y - 24, "WEB +10"),
		]
		gates = [{"x": 2770.0, "y": 410.0, "w": 46.0, "h": 210.0, "needs": "tnt_det", "open": false, "kind": "wall"}]
		boss = _boss_base("sandman", 3360.0, floor_y - 34.0, 70, 2860.0, 3650.0, floor_y)
		world_max_x = 3720.0
		boss_trigger_x = 2830.0

	elif idx == 2:
		# STAGE 3: HOUSE OF ILLUSION — Left Goggles -> Pitch-Dark Room -> Zombies/Slime -> MYSTERIO (3 Clones)!
		buildings.append(_b(0, floor_y, 2750, 320, "illusion"))
		buildings.append(_b(2750, floor_y, 1320, 320, "illusion"))
		buildings.append(_b(110, 460, 180, 24, "girder", true)) # Goggles alcove left!
		buildings.append(_b(620, 430, 190, 24, "girder", true))
		buildings.append(_b(1180, 440, 200, 24, "girder", true))
		buildings.append(_b(1760, 420, 200, 24, "girder", true))
		buildings.append(_b(2280, 440, 180, 24, "girder", true))
		buildings.append(_b(3040, 460, 140, 24, "girder", true))
		buildings.append(_b(3340, 460, 140, 24, "girder", true))
		for ax in [350.0, 740.0, 1140.0, 1560.0, 1980.0, 2400.0, 2960.0, 3300.0]:
			anchors.append(_a(ax, 175.0))
		enemies = [
			_e("slime", 560, 490, 440, 780),
			_e("zombie", 980, floor_y - 22, 820, 1180),
			_e("slime", 1420, 480, 1280, 1620),
			_e("zombie", 1840, floor_y - 22, 1650, 2060),
			_e("zombie", 2260, floor_y - 22, 2080, 2560),
			_e("slime", 2460, 430, 2320, 2660),
		]
		pickups = [
			_pickup("goggles", 195, 430, "GOGGLES"),
			_pickup("web", 715, 400, "WEB +10"),
			_pickup("health", 1280, 410, "HP"),
			_pickup("web", 2370, 410, "WEB +10"),
		]
		dark_zone = {"min_x": 1060.0, "max_x": 2650.0}
		boss = _boss_base("mysterio", 3300.0, 500.0, 55, 2800.0, 3600.0, floor_y)
		world_max_x = 3670.0
		boss_trigger_x = 2780.0

	elif idx == 3:
		# STAGE 4: HIGH-RISE ROOFTOPS — Windy Gaps -> Thugs -> VULTURE Swoop Fight!
		var roofs := [[0.0, 540.0, 520.0], [720.0, 470.0, 420.0], [1340.0, 520.0, 460.0], [2000.0, 440.0, 420.0], [2620.0, 540.0, 1460.0]]
		for rf in roofs:
			buildings.append(_b(rf[0], rf[1], rf[2], 500.0, "rooftop"))
		buildings.append(_b(840, 320, 160, 22, "girder", true))
		buildings.append(_b(2120, 300, 160, 22, "girder", true))
		for ax in [610.0, 1020.0, 1240.0, 1660.0, 1900.0, 2510.0, 2900.0, 3220.0, 3480.0]:
			anchors.append(_a(ax, 150.0))
		enemies = [
			_e("thug", 400, 518, 220, 490),
			_e("thug", 930, 448, 760, 1100),
			_e("turret", 1560, 498, 1560, 1560),
			_e("thug", 1700, 498, 1400, 1760),
			_e("thug", 2240, 418, 2040, 2380),
		]
		pickups = [
			_pickup("web", 920, 292, "WEB +10"),
			_pickup("health", 1480, 490, "HP"),
			_pickup("web", 2200, 272, "WEB +10"),
		]
		boss = _boss_base("vulture", 3320.0, 340.0, 68, 2680.0, 3600.0, 540.0)
		world_max_x = 3680.0
		boss_trigger_x = 2660.0

	elif idx == 4:
		# STAGE 5: FOREST & CAVE LAIR — Ravine Swings -> Ambush Guards -> HOBGOBLIN!
		buildings.append(_b(0, floor_y, 700, 320, "forest"))
		buildings.append(_b(920, floor_y - 30, 520, 350, "forest"))
		buildings.append(_b(1660, floor_y, 480, 320, "castle"))
		buildings.append(_b(2360, floor_y, 380, 320, "castle"))
		buildings.append(_b(2740, floor_y, 1360, 320, "castle"))
		hazards = [
			{"kind": "spikes", "x": 700.0, "y": floor_y + 18.0, "w": 220.0, "h": 50.0},
			{"kind": "spikes", "x": 1440.0, "y": floor_y + 18.0, "w": 220.0, "h": 50.0},
			{"kind": "spikes", "x": 2140.0, "y": floor_y + 18.0, "w": 220.0, "h": 50.0},
		]
		buildings.append(_b(420, 450, 160, 22, "girder", true))
		buildings.append(_b(1100, 420, 170, 22, "girder", true))
		buildings.append(_b(1810, 440, 170, 22, "girder", true))
		buildings.append(_b(3040, 450, 150, 22, "girder", true))
		buildings.append(_b(3380, 450, 150, 22, "girder", true))
		for ax in [350.0, 810.0, 1180.0, 1550.0, 1900.0, 2250.0, 2600.0, 2980.0, 3280.0, 3540.0]:
			anchors.append(_a(ax, 170.0))
		enemies = [
			_e("thug", 480, floor_y - 22, 260, 640),
			_e("zombie", 1180, floor_y - 52, 960, 1380),
			_e("guard", 1900, floor_y - 22, 1700, 2080),
			_e("turret", 2560, floor_y - 22, 2560, 2560),
		]
		pickups = [
			_pickup("web", 500, 422, "WEB +10"),
			_pickup("health", 1185, 392, "HP"),
			_pickup("web", 1895, 412, "WEB +10"),
			_pickup("health", 2500, floor_y - 24, "HP"),
		]
		boss = _boss_base("hobgoblin", 3360.0, 360.0, 76, 2790.0, 3640.0, floor_y)
		world_max_x = 3700.0
		boss_trigger_x = 2780.0

	else:
		# STAGE 6: DOC OCK'S FORTRESS — Medieval Stone Castle -> Guards -> Final Boss DOCTOR OCTOPUS!
		buildings.append(_b(0, floor_y, 2680, 320, "castle"))
		buildings.append(_b(2680, floor_y, 1480, 320, "castle"))
		buildings.append(_b(2680, -280, 90, 620, "castle")) # Solid castle archway wall from ceiling!
		buildings.append(_b(420, 450, 180, 24, "girder", true))
		buildings.append(_b(940, 420, 180, 24, "girder", true))
		buildings.append(_b(1500, 440, 180, 24, "girder", true))
		buildings.append(_b(2060, 420, 180, 24, "girder", true))
		buildings.append(_b(2920, 430, 170, 24, "girder", true))
		buildings.append(_b(3380, 430, 170, 24, "girder", true))
		hazards = [
			{"kind": "spikes", "x": 760.0, "y": floor_y + 18.0, "w": 110.0, "h": 40.0},
			{"kind": "spikes", "x": 1820.0, "y": floor_y + 18.0, "w": 110.0, "h": 40.0},
		]
		for ax in [350.0, 815.0, 1260.0, 1875.0, 2320.0, 2940.0, 3220.0, 3500.0]:
			anchors.append(_a(ax, 170.0))
		enemies = [
			_e("guard", 520, floor_y - 22, 320, 720),
			_e("turret", 1030, 398, 1030, 1030),
			_e("robot", 1320, floor_y - 22, 920, 1600),
			_e("guard", 1620, floor_y - 22, 1400, 1790),
			_e("guard", 2180, floor_y - 22, 1980, 2500),
			_e("zombie", 2420, floor_y - 22, 2240, 2580),
		]
		pickups = [
			_pickup("web", 510, 422, "WEB +10"),
			_pickup("health", 1030, 392, "HP"),
			_pickup("web", 1590, 412, "WEB +10"),
			_pickup("health", 2150, 392, "HP"),
			_pickup("web", 2520, floor_y - 24, "WEB +10"),
		]
		boss = _boss_base("doc_ock", 3360.0, 495.0, 96, 2760.0, 3680.0, floor_y)
		world_max_x = 3760.0
		boss_trigger_x = 2780.0

	var spawn_y: float = 490.0 if idx == 3 else (floor_y - 28.0)
	return {
		"stage_idx": idx, "sandbox": false, "meta": STAGE_META[idx],
		"bounds": {"min_x": 0.0, "max_x": world_max_x, "min_y": -260.0, "street_y": 900.0},
		"spawn": Vector2(120.0, spawn_y), "floor_y": floor_y,
		"buildings": buildings, "anchors": anchors, "enemies": enemies,
		"pickups": pickups, "hazards": hazards, "gates": gates, "switches": switches,
		"dark_zone": dark_zone, "boss": boss, "boss_trigger_x": boss_trigger_x,
	}

static func create_sandbox_world() -> Dictionary:
	var w := {
		"stage_idx": -1, "sandbox": true,
		"meta": {"id": -1, "code": "FREE SWING", "boss_name": "", "title": "FREE SWING LAB", "theme": "rooftop", "wind_ms": 0.0, "intro": ""},
		"bounds": {"min_x": -2000.0, "max_x": 4600.0, "min_y": -560.0, "street_y": 920.0},
		"spawn": Vector2(200.0, 360.0), "floor_y": 920.0,
		"buildings": [], "anchors": [], "enemies": [], "pickups": [], "hazards": [], "gates": [], "switches": [],
		"dark_zone": {}, "boss": {}, "boss_trigger_x": 999999.0,
		"last_gen_right": 0.0, "last_gen_left": 0.0,
	}
	extend_sandbox_right(w, 4000.0)
	extend_sandbox_left(w, -1500.0)
	return w

static func extend_sandbox_right(w: Dictionary, target_x: float) -> void:
	var sy: float = w.bounds.street_y
	var x: float = w.last_gen_right
	var styles := ["brick", "rooftop", "power", "castle"]
	while x < target_x:
		var gap := randf_range(155.0, 300.0)
		var bw := randf_range(155.0, 290.0)
		var top_y := randf_range(240.0, 560.0)
		var b := _b(x, top_y, bw, sy - top_y + 80.0, styles[randi() % styles.size()])
		b.has_water_tower = randf() > 0.65
		b.has_spire = top_y < 390.0 and randf() > 0.5
		w.buildings.append(b)
		if randf() > 0.25:
			w.anchors.append(_a(x + bw + gap * 0.5, randf_range(95.0, 220.0)))
		x += bw + gap
	w.last_gen_right = x
	w.bounds.max_x = x + 400.0

static func extend_sandbox_left(w: Dictionary, target_x: float) -> void:
	var sy: float = w.bounds.street_y
	var x: float = w.last_gen_left
	var styles := ["brick", "rooftop", "power", "castle"]
	while x > target_x:
		var gap := randf_range(155.0, 300.0)
		var bw := randf_range(155.0, 290.0)
		x -= (bw + gap)
		var top_y := randf_range(240.0, 560.0)
		w.buildings.append(_b(x, top_y, bw, sy - top_y + 80.0, styles[randi() % styles.size()]))
		if randf() > 0.25:
			w.anchors.append(_a(x - gap * 0.5, randf_range(95.0, 220.0)))
	w.last_gen_left = x
	w.bounds.min_x = x - 400.0
