class_name LevelData
extends RefCounted

## Full 4-chapter story scripts, hand-crafted Manhattan levels, and Free Swing Lab chunk generator.

const CHAPTER_META := [
	{"id": 0, "code": "CH 1", "short": "THWIP!", "title": "THWIP!", "location": "MIDTOWN MANHATTAN • DUSK", "tod": "dusk", "wind_ms": 0.0, "objective": "Reach 3 emergency beacons & rescue the window washer"},
	{"id": 1, "code": "CH 2", "short": "STEEL", "title": "FALLING STEEL", "location": "DOWNTOWN CONSTRUCTION • SUNSET", "tod": "sunset", "wind_ms": 2.0, "objective": "Rescue 3 civilians & disable 4 Oscorp drones"},
	{"id": 2, "code": "CH 3", "short": "STORM", "title": "RED ALERT", "location": "OSCORP SPIRE • MIDNIGHT STORM", "tod": "storm", "wind_ms": -6.0, "objective": "Web-seal 4 arcing transformers & climb the Spire"},
	{"id": 3, "code": "CH 4", "short": "OCK", "title": "HEAVY IS THE HEAD", "location": "OSCORP FUSION CORE • DAWN", "tod": "dawn", "wind_ms": 1.0, "objective": "Web-tie Doc Ock's tentacles & slam his fusion core!"},
]

const INTRO_CUTSCENES := [
	[
		{"scene": "midtown_blackout", "speaker": "PETER PARKER", "sfx": "BZzzT!", "text": "Whoa—every block from Times Square to the Bugle just went dark. Aunt May, are you okay? That wasn't a normal blackout."},
		{"scene": "mask_on", "speaker": "SPIDER-MAN", "sfx": "THWIP!", "text": "Oscorp's fusion relay is glowing red over Midtown. Time to test the new high-tensile web formula. Feel the pendulum… trust the arc!"},
		{"scene": "swing_launch", "speaker": "SPIDER-MAN", "sfx": "WHOOOSH!", "text": "First stop: three emergency signal beacons across Midtown—and somebody's dangling off a crane up ahead! Let's fly."},
	],
	[
		{"scene": "crane_snap", "speaker": "J. JONAH JAMESON", "sfx": "CRAAACK!", "text": "BREAKING NEWS! Cranes are collapsing downtown and that wall-crawling MENACE is probably swinging right through the cables!"},
		{"scene": "ock_shadow", "speaker": "DOCTOR OCTOPUS", "sfx": "CLANK!", "text": "The city ignores my genius… until gravity itself bends to MY calculations. Run, little drones. Clear the skyline!"},
		{"scene": "spidey_dive", "speaker": "SPIDER-MAN", "sfx": "THWIP-ZIP!", "text": "Four steel arms and a grudge against Midtown? Yep, definitely Otto. I'll catch the falling crews, web the drones, and swing to the Bridge!"},
	],
	[
		{"scene": "storm_city", "speaker": "MARY JANE", "sfx": "KRAA-KOOM!", "text": "Peter! The thunderstorm's hitting 40 mph gusts! Power transformers all along the Oscorp Spire are arcing right into the street!"},
		{"scene": "wall_climb", "speaker": "SPIDER-MAN", "sfx": "ZZZAP!", "text": "These winds are pulling my swings sideways—gotta pump harder and keep my arcs tight. Web-seal all four transformers, then climb the Spire!"},
	],
	[
		{"scene": "ock_reveal", "speaker": "DOCTOR OCTOPUS", "sfx": "SHING!", "text": "You climbed through a hurricane for this, Spider-Man? Look at the sunrise—the power of the sun, right in the palm of my hand!"},
		{"scene": "spidey_stance", "speaker": "SPIDER-MAN", "sfx": "TING!", "text": "Otto, your inhibitor chip is fried—the core's ripping the skyline apart! I'll web-tie your arms, grab your debris, and wake you up!"},
	],
]

const OUTRO_CUTSCENES := [
	[
		{"scene": "ock_shadow", "speaker": "RADIO • DISPATCH", "sfx": "KSHHH!", "text": "All units—four metallic limbs just shattered the 60th floor of Oscorp Tower! Construction cranes are snapping downtown!"},
		{"scene": "spidey_perch", "speaker": "SPIDER-MAN", "sfx": "THWIP!", "text": "Not even time to grab a slice of pizza. Hang tight, downtown—your friendly neighborhood pendulum physicist is incoming!"},
	],
	[
		{"scene": "bridge_clash", "speaker": "DOCTOR OCTOPUS", "sfx": "CRASH!", "text": "Impressive reflexes, insect! Meet me at the Spire when the lightning strikes—if you can still climb!"},
		{"scene": "storm_city", "speaker": "SPIDER-MAN", "sfx": "KRAA-KOOM!", "text": "Good news: everyone's safe on solid concrete. Bad news: the sky just turned midnight-black and he's overloading the grid!"},
	],
	[
		{"scene": "spire_top", "speaker": "SPIDER-MAN", "sfx": "SNAP!", "text": "All four transformers insulated! Wait… the whole roof is vibrating. Here we go—Otto's right up there!"},
	],
	[
		{"scene": "dawn_rescue", "speaker": "OTTO OCTAVIUS", "sfx": "PING!", "text": "Peter…? What have I done… The core… pull the breaker—before it takes the city with it!"},
		{"scene": "dawn_swing", "speaker": "SPIDER-MAN", "sfx": "THWIP!", "text": "Gotcha, Doc. I won't let you fall. Hold on—New York's waking up, and the skyline's still standing."},
		{"scene": "epilogue_perch", "speaker": "SPIDER-MAN", "sfx": "FIN.", "text": "With great momentum comes great responsibility. Free Swing Lab unlocked—now go break some physics records!"},
	],
]

const STYLES := ["brick", "glass", "artdeco", "steel", "oscorp"]

static func _make_building(x: float, top_y: float, w: float, street_y: float, style: String, extra: Dictionary = {}) -> Dictionary:
	var b := {
		"x": x, "y": top_y, "w": w, "h": street_y - top_y + 80.0,
		"style": style, "solid": true, "seed": int(absf(x * 13.7 + top_y * 3.1)),
		"has_water_tower": false, "has_spire": false, "billboard": "",
		"is_platform": false, "is_perch": false,
	}
	for k in extra.keys():
		b[k] = extra[k]
	return b

static func _make_anchor(x: float, y: float) -> Dictionary:
	return {"x": x, "y": y, "type": "crane"}

static func build_chapter(idx: int) -> Dictionary:
	var street_y := 920.0
	var buildings: Array = []
	var anchors: Array = []
	var beacons: Array = []
	var rescues: Array = []
	var drones: Array = []
	var transformers: Array = []
	var radio: Array = []

	if idx == 0:
		var layout := [
			[0.0, 560.0, 260.0, "brick", {"has_water_tower": true}],
			[430.0, 480.0, 170.0, "glass", {}],
			[770.0, 580.0, 210.0, "artdeco", {"billboard": "BUGLE"}],
			[1160.0, 400.0, 185.0, "glass", {"has_spire": true}],
			[1530.0, 520.0, 220.0, "brick", {"has_water_tower": true}],
			[1940.0, 340.0, 190.0, "artdeco", {"has_spire": true}],
			[2340.0, 500.0, 240.0, "glass", {"billboard": "OSCORP"}],
			[2780.0, 370.0, 180.0, "steel", {"has_spire": true}],
			[3170.0, 470.0, 230.0, "brick", {"has_water_tower": true}],
			[3600.0, 320.0, 260.0, "oscorp", {"has_spire": true}],
			[4060.0, 460.0, 280.0, "artdeco", {"billboard": "MIDTOWN"}],
		]
		for row in layout:
			buildings.append(_make_building(row[0], row[1], row[2], street_y, row[3], row[4]))
		for ax in [[340.0, 250.0], [675.0, 210.0], [1060.0, 180.0], [1440.0, 230.0], [1830.0, 150.0], [2230.0, 210.0], [2670.0, 190.0], [3060.0, 220.0], [3480.0, 160.0], [3940.0, 200.0]]:
			anchors.append(_make_anchor(ax[0], ax[1]))
		beacons = [
			{"x": 1252.0, "y": 368.0, "collected": false, "label": "BEACON 1"},
			{"x": 2460.0, "y": 468.0, "collected": false, "label": "BEACON 2"},
			{"x": 3730.0, "y": 288.0, "collected": false, "label": "BEACON 3"},
		]
		rescues = [
			{"x": 1830.0, "y": 350.0, "anchor_x": 1830.0, "anchor_y": 150.0, "saved": false, "sway_phase": 0.0}
		]
		radio = [
			{"x": 320.0, "fired": false, "avatar": "MJ", "speaker": "MARY JANE", "text": "Hold SWING (or tap sky) to launch a web. Release near the bottom of the arc for APEX speed!"},
			{"x": 1080.0, "fired": false, "avatar": "SP", "speaker": "SPIDER-MAN", "text": "Hit a wall fast to Wall-Run straight up—or climb with the joystick and JUMP off!"},
			{"x": 1650.0, "fired": false, "avatar": "WW", "speaker": "WINDOW WASHER", "text": "Hey! My cable snapped! Swing over here, Spider-Man!"},
			{"x": 2800.0, "fired": false, "avatar": "JJ", "speaker": "J. JONAH JAMESON", "text": "Look at that masked menace swinging over Times Square! Somebody take his picture!"},
		]
		return {
			"chapter_idx": 0, "sandbox": false, "meta": CHAPTER_META[0],
			"bounds": {"min_x": -40.0, "max_x": 4380.0, "min_y": -360.0, "street_y": street_y},
			"spawn": Vector2(120.0, 500.0),
			"buildings": buildings, "anchors": anchors, "beacons": beacons, "rescues": rescues,
			"drones": drones, "transformers": transformers, "radio": radio,
			"goal_x": 4160.0, "goal_y": 428.0, "goal_active": false, "boss": {},
		}

	if idx == 1:
		var layout := [
			[0.0, 520.0, 240.0, "steel", {}],
			[420.0, 440.0, 170.0, "glass", {}],
			[790.0, 540.0, 200.0, "steel", {"billboard": "DANGER"}],
			[1200.0, 380.0, 180.0, "brick", {"has_water_tower": true}],
			[1590.0, 510.0, 210.0, "steel", {}],
			[2010.0, 330.0, 180.0, "glass", {"has_spire": true}],
			[2400.0, 490.0, 240.0, "artdeco", {}],
			[2850.0, 350.0, 175.0, "steel", {"has_spire": true}],
			[3240.0, 460.0, 210.0, "glass", {}],
			[3660.0, 390.0, 230.0, "oscorp", {"billboard": "BRIDGE"}],
			[4120.0, 500.0, 340.0, "steel", {}],
			[4560.0, 260.0, 110.0, "steel", {"has_spire": true}],
		]
		for row in layout:
			buildings.append(_make_building(row[0], row[1], row[2], street_y, row[3], row[4]))
		for g in [[560.0, 310.0, 150.0], [1380.0, 270.0, 160.0], [2630.0, 250.0, 160.0]]:
			buildings.append({"x": g[0], "y": g[1], "w": g[2], "h": 22.0, "style": "girder", "solid": true, "seed": 7, "has_water_tower": false, "has_spire": false, "billboard": "", "is_platform": true, "is_perch": true})
		for ax in [[330.0, 180.0], [640.0, 150.0], [1080.0, 140.0], [1460.0, 120.0], [1900.0, 130.0], [2290.0, 160.0], [2720.0, 120.0], [3130.0, 150.0], [3550.0, 130.0], [4000.0, 180.0], [4420.0, 170.0]]:
			anchors.append(_make_anchor(ax[0], ax[1]))
		rescues = [
			{"x": 640.0, "y": 360.0, "anchor_x": 640.0, "anchor_y": 150.0, "saved": false, "sway_phase": 0.4},
			{"x": 1900.0, "y": 340.0, "anchor_x": 1900.0, "anchor_y": 130.0, "saved": false, "sway_phase": 1.5},
			{"x": 3130.0, "y": 370.0, "anchor_x": 3130.0, "anchor_y": 150.0, "saved": false, "sway_phase": 2.3},
		]
		drones = [
			{"x": 1020.0, "y": 330.0, "base_x": 1020.0, "base_y": 330.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 1.8, "phase": 0.0},
			{"x": 1700.0, "y": 310.0, "base_x": 1700.0, "base_y": 310.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 2.1, "phase": 1.1},
			{"x": 2560.0, "y": 290.0, "base_x": 2560.0, "base_y": 290.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 1.9, "phase": 2.2},
			{"x": 3480.0, "y": 270.0, "base_x": 3480.0, "base_y": 270.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 1.6, "phase": 3.0},
		]
		radio = [
			{"x": 280.0, "fired": false, "avatar": "SP", "speaker": "SPIDER-MAN", "text": "Tap WEB to stun Oscorp drones—then ZIP or swing-kick straight through them!"},
			{"x": 1500.0, "fired": false, "avatar": "JJ", "speaker": "J. JONAH JAMESON", "text": "Wait… he actually caught that steelworker? Must be a publicity stunt!"},
			{"x": 3650.0, "fired": false, "avatar": "DO", "speaker": "DOCTOR OCTOPUS", "text": "Fascinating! You delay the inevitable. Come to the bridge, Peter!"},
		]
		return {
			"chapter_idx": 1, "sandbox": false, "meta": CHAPTER_META[1],
			"bounds": {"min_x": -40.0, "max_x": 4700.0, "min_y": -380.0, "street_y": street_y},
			"spawn": Vector2(110.0, 460.0),
			"buildings": buildings, "anchors": anchors, "beacons": beacons, "rescues": rescues,
			"drones": drones, "transformers": transformers, "radio": radio,
			"goal_x": 4280.0, "goal_y": 468.0, "goal_active": false, "boss": {},
		}

	if idx == 2:
		var layout := [
			[0.0, 560.0, 240.0, "oscorp", {}],
			[430.0, 480.0, 170.0, "glass", {}],
			[790.0, 420.0, 180.0, "steel", {"has_spire": true}],
			[1180.0, 520.0, 210.0, "artdeco", {}],
			[1580.0, 380.0, 190.0, "oscorp", {"billboard": "POWER"}],
			[1990.0, 450.0, 200.0, "steel", {}],
			[2400.0, 310.0, 190.0, "glass", {"has_spire": true}],
			[2810.0, 410.0, 200.0, "oscorp", {}],
			[3240.0, -180.0, 280.0, "oscorp", {"billboard": "OSCORP"}],
		]
		for row in layout:
			buildings.append(_make_building(row[0], row[1], row[2], street_y, row[3], row[4]))
		for g in [[3040.0, 360.0, 130.0], [3060.0, 40.0, 120.0], [3510.0, -20.0, 85.0]]:
			buildings.append({"x": g[0], "y": g[1], "w": g[2], "h": 22.0, "style": "girder", "solid": true, "seed": 11, "has_water_tower": false, "has_spire": false, "billboard": "", "is_platform": true, "is_perch": true})
		for ax in [[340.0, 190.0], [690.0, 160.0], [1080.0, 150.0], [1470.0, 140.0], [1880.0, 130.0], [2290.0, 120.0], [2700.0, 110.0], [3110.0, 160.0], [3110.0, -90.0], [3620.0, -120.0]]:
			anchors.append(_make_anchor(ax[0], ax[1]))
		transformers = [
			{"x": 880.0, "y": 382.0, "sealed": false, "hits": 0, "needed": 2},
			{"x": 1675.0, "y": 342.0, "sealed": false, "hits": 0, "needed": 2},
			{"x": 2495.0, "y": 272.0, "sealed": false, "hits": 0, "needed": 2},
			{"x": 3100.0, "y": 322.0, "sealed": false, "hits": 0, "needed": 2},
		]
		drones = [
			{"x": 1360.0, "y": 300.0, "base_x": 1360.0, "base_y": 300.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 1.7, "phase": 0.0},
			{"x": 2180.0, "y": 250.0, "base_x": 2180.0, "base_y": 250.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 1.9, "phase": 1.5},
			{"x": 2980.0, "y": 180.0, "base_x": 2980.0, "base_y": 180.0, "hp": 2, "webbed": 0.0, "alive": true, "fire_timer": 1.6, "phase": 2.5},
		]
		radio = [
			{"x": 260.0, "fired": false, "avatar": "MJ", "speaker": "MARY JANE", "text": "Strong headwind! Feel the storm pulling your webs—hit each arcing transformer twice with WEB!"},
			{"x": 1950.0, "fired": false, "avatar": "SP", "speaker": "SPIDER-MAN", "text": "Watch for lightning—just ahead is the Oscorp Spire!"},
			{"x": 3050.0, "fired": false, "avatar": "SP", "speaker": "SPIDER-MAN", "text": "Vertical climb time! Wall-Run up the Spire face or swing off the storm anchors!"},
		]
		return {
			"chapter_idx": 2, "sandbox": false, "meta": CHAPTER_META[2],
			"bounds": {"min_x": -40.0, "max_x": 3760.0, "min_y": -560.0, "street_y": street_y},
			"spawn": Vector2(110.0, 500.0),
			"buildings": buildings, "anchors": anchors, "beacons": beacons, "rescues": rescues,
			"drones": drones, "transformers": transformers, "radio": radio,
			"goal_x": 3380.0, "goal_y": -214.0, "goal_active": false, "boss": {},
		}

	# Chapter 4: Doctor Octopus Boss Arena
	var arena_y := 640.0
	buildings.append(_make_building(120.0, arena_y, 1080.0, street_y, "oscorp", {"billboard": "FUSION"}))
	buildings.append(_make_building(10.0, 120.0, 110.0, street_y, "steel", {"has_spire": true}))
	buildings.append(_make_building(1200.0, 120.0, 110.0, street_y, "steel", {"has_spire": true}))
	for g in [[240.0, 420.0, 170.0], [910.0, 420.0, 170.0]]:
		buildings.append({"x": g[0], "y": g[1], "w": g[2], "h": 22.0, "style": "girder", "solid": true, "seed": 19, "has_water_tower": false, "has_spire": false, "billboard": "", "is_platform": true, "is_perch": true})
	for ax in [[180.0, 150.0], [440.0, 130.0], [660.0, 105.0], [880.0, 130.0], [1140.0, 150.0]]:
		anchors.append(_make_anchor(ax[0], ax[1]))
	var boss := {
		"x": 820.0, "y": 500.0, "hp": 100, "max_hp": 100, "phase": 1,
		"state_timer": 1.8, "web_hits": 0, "stun_timer": 0.0, "hurt_timer": 0.0,
		"facing": -1, "defeated": false,
		"tentacles": [
			{"side": -1, "idx": 0, "tx": 660.0, "ty": 640.0, "phase": 0.0, "attack": false},
			{"side": -1, "idx": 1, "tx": 720.0, "ty": 440.0, "phase": 1.6, "attack": false},
			{"side": 1, "idx": 2, "tx": 960.0, "ty": 640.0, "phase": 3.1, "attack": false},
			{"side": 1, "idx": 3, "tx": 900.0, "ty": 440.0, "phase": 4.5, "attack": false},
		],
	}
	radio = [
		{"x": 180.0, "fired": false, "avatar": "SP", "speaker": "SPIDER-MAN", "text": "Hit Doc Ock 3× with WEB to jam his arms—then ZIP or swing-slam into him for massive speed damage!"},
	]
	return {
		"chapter_idx": 3, "sandbox": false, "meta": CHAPTER_META[3],
		"bounds": {"min_x": 0.0, "max_x": 1320.0, "min_y": -220.0, "street_y": street_y},
		"spawn": Vector2(260.0, 580.0),
		"buildings": buildings, "anchors": anchors, "beacons": beacons, "rescues": rescues,
		"drones": drones, "transformers": transformers, "radio": radio,
		"goal_x": 0.0, "goal_y": 0.0, "goal_active": false, "boss": boss,
	}

static func create_sandbox_world() -> Dictionary:
	var w := {
		"chapter_idx": -1, "sandbox": true,
		"meta": {"code": "LAB", "short": "FREE", "title": "FREE SWING LAB", "tod": "dusk", "wind_ms": 0.0, "objective": "Test real pendulum physics! Tap Hz for telemetry & sliders"},
		"bounds": {"min_x": -2000.0, "max_x": 5000.0, "min_y": -600.0, "street_y": 920.0},
		"spawn": Vector2(200.0, 420.0),
		"buildings": [], "anchors": [], "beacons": [], "rescues": [],
		"drones": [], "transformers": [], "radio": [],
		"goal_x": 0.0, "goal_y": 0.0, "goal_active": false, "boss": {},
		"last_gen_right": 0.0, "last_gen_left": 0.0,
	}
	extend_sandbox_right(w, 4200.0)
	extend_sandbox_left(w, -1600.0)
	return w

static func extend_sandbox_right(w: Dictionary, target_x: float) -> void:
	var street_y: float = w.bounds.street_y
	var x: float = w.last_gen_right
	var labels := ["BUGLE", "OSCORP", "MIDTOWN", "NYC"]
	while x < target_x:
		var gap := randf_range(155.0, 300.0)
		var bw := randf_range(155.0, 295.0)
		var top_y := randf_range(230.0, 570.0)
		var style: String = STYLES[randi() % STYLES.size()]
		var bb: String = labels[randi() % labels.size()] if randf() > 0.8 else ""
		w.buildings.append(_make_building(x, top_y, bw, street_y, style, {
			"has_water_tower": randf() > 0.65,
			"has_spire": top_y < 390.0 and randf() > 0.45,
			"billboard": bb,
		}))
		if randf() > 0.28:
			w.anchors.append(_make_anchor(x + bw + gap * 0.5, randf_range(95.0, 225.0)))
		x += bw + gap
	w.last_gen_right = x
	w.bounds.max_x = x + 400.0

static func extend_sandbox_left(w: Dictionary, target_x: float) -> void:
	var street_y: float = w.bounds.street_y
	var x: float = w.last_gen_left
	while x > target_x:
		var gap := randf_range(155.0, 300.0)
		var bw := randf_range(155.0, 295.0)
		x -= (bw + gap)
		var top_y := randf_range(230.0, 570.0)
		var style: String = STYLES[randi() % STYLES.size()]
		w.buildings.append(_make_building(x, top_y, bw, street_y, style, {
			"has_water_tower": randf() > 0.65,
			"has_spire": top_y < 390.0 and randf() > 0.45,
		}))
		if randf() > 0.3:
			w.anchors.append(_make_anchor(x - gap * 0.5, randf_range(95.0, 225.0)))
	w.last_gen_left = x
	w.bounds.min_x = x - 400.0
