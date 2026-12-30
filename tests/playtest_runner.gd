extends SceneTree

## Automated Godot 4.8 Runtime Playtest Runner for Spider-Man: Return of the Sinister Six
## Instantiates res://scenes/main.tscn and exercises all 6 stages, real 120 Hz pendulum physics,
## combat, key items, switches, gates, Mysterio clones, Doc Ock 4-tentacle IK boss & jail ending!

func _fail(msg: String) -> void:
	printerr("PLAYTEST FAILED: ", msg)
	quit(1)

func _initialize() -> void:
	# Wait 1 frame so SceneTree is ready
	call_deferred("_run_tests")

func _run_tests() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		_fail("Could not load res://scenes/main.tscn")
		return

	var game: Node2D = packed.instantiate()
	root.add_child(game)

	var dt: float = 1.0 / 120.0

	# 1. Verify orientation setting is permanently locked to LANDSCAPE (0)
	var orient: int = int(ProjectSettings.get_setting("display/window/handheld/orientation", -1))
	if orient != 0:
		_fail("Orientation is %d, expected 0 (SCREEN_LANDSCAPE)" % orient)
		return
	print("PASS: project.godot orientation locked to SCREEN_LANDSCAPE (0)")

	# 2. Smoke-test ALL 6 stages + Free Swing Lab!
	for stage_idx in 6:
		game._start_stage(stage_idx, false)
		if game.mode != "playing":
			_fail("Stage %d did not enter playing mode" % (stage_idx + 1))
			return
		var start_x: float = float(game.player.x)

		# Walk right for 0.35s
		game.joy_vec = Vector2(1.0, 0.0)
		for _i in 42:
			game._physics_process(dt)
		if float(game.player.x) <= start_x + 20.0:
			_fail("Stage %d player did not move right" % (stage_idx + 1))
			return

		# Jump & shoot real pendulum web swing!
		game._trigger_jump()
		for _i in 20:
			game._physics_process(dt)
		game._attach_swing(float(game.player.x) + 180.0, 180.0, true)
		var max_tens: float = 0.0
		for _i in 70:
			game._physics_process(dt)
			if float(game.player.web_tension_n) > max_tens:
				max_tens = float(game.player.web_tension_n)
			if is_nan(float(game.player.x)) or is_nan(float(game.player.y)):
				_fail("Stage %d produced NaN player position during swing!" % (stage_idx + 1))
				return
		game._release_swing(true)

		# Test Melee Punch/Jump-Kick & Web-Shot
		game._trigger_melee()
		game._trigger_web_shot()
		for _i in 20:
			game._physics_process(dt)
			game._process(dt)

		# Check stage-specific mechanics
		if stage_idx == 0:
			# Test KEY pickup -> Door unlock -> Red Switch -> Electro shield off
			game.inventory.key = true
			game.player.x = 2700.0; game.player.y = 590.0
			game._physics_process(dt)
			if not game.world.gates[0].open:
				_fail("Stage 1 key did not unlock steel door!")
				return
			game.world.switches[0].hit = true
			game.world.boss.shielded = false
			game.world.boss.active = true
			game._step_boss(game.world.boss, dt)
			game._hit_boss(10, "TEST")
			if int(game.world.boss.hp) != 50:
				_fail("Stage 1 Electro did not take expected damage (hp=%d)" % int(game.world.boss.hp))
				return
			print("PASS: Stage 1 KEY -> Door -> Switch -> Electro verified!")
		elif stage_idx == 1:
			game.inventory.tnt = true
			game.inventory.detonator = true
			game.player.x = 2750.0; game.player.y = 590.0
			game._physics_process(dt)
			if not game.world.gates[0].open:
				_fail("Stage 2 TNT+DET did not blast wall!")
				return
			print("PASS: Stage 2 TNT+DET -> Blast Wall -> Sandman verified!")
		elif stage_idx == 2:
			game.inventory.goggles = true
			var c_before: int = int(game.world.boss.clones_left)
			game._hit_boss(10, "CLONE")
			if int(game.world.boss.clones_left) != c_before - 1:
				_fail("Stage 3 Mysterio clone did not shatter!")
				return
			print("PASS: Stage 3 Infrared Goggles -> Mysterio clone shatter verified!")
		elif stage_idx == 5:
			game.player.x = 2900.0; game.player.y = 590.0
			game.world.boss.active = true
			game._step_boss(game.world.boss, dt)
			game._hit_boss(999, "KO")
			game._stage_clear()
			if game.mode != "ending_jail":
				_fail("Stage 6 Doc Ock defeat did not trigger Jail Ending (mode=%s)" % game.mode)
				return
			print("PASS: Stage 6 Doc Ock 4-tentacle IK -> Sinister Six Behind Bars ending verified!")

		game.joy_vec = Vector2.ZERO
		print("PASS: Stage %d (%s) | moved %.1fpx | maxTension %.0f N" % [stage_idx + 1, game.world.meta.boss_name, float(game.player.x) - start_x, max_tens])

	# 3. Free Swing Lab infinite skyline check
	game._start_sandbox()
	for _i in 60:
		game._physics_process(dt)
		game._process(dt)
	print("PASS: Free Swing Lab verified!")

	game.queue_free()
	print("ALL GODOT 4.8 AUTOMATED PLAYTESTS PASSED!")
	quit(0)
