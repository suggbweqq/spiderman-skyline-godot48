extends SceneTree

## Real Visual Screenshot Playtest for Godot 4.8 (1280x720 Landscape under xvfb + Mesa OpenGL)
## Captures 10 real rendered PNG frames so every screen, HUD, round button, web swing & boss can be visually inspected!

var out_dir: String = "build/screenshots"
var game: Node2D
var step: int = 0
var frames_wait: int = 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_start")

func _start() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		printerr("FAILED to load main.tscn")
		quit(1)
		return
	game = packed.instantiate()
	root.add_child(game)
	root.size = Vector2i(1280, 720)
	step = 0
	frames_wait = 18

func _save(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		printerr("NULL image for ", name)
		return
	var path: String = out_dir + "/" + name
	var err: Error = img.save_png(path)
	print("SAVED %s (%dx%d, err=%d)" % [path, img.get_width(), img.get_height(), err])

func _tick_phys(count: int) -> void:
	var dt: float = 1.0 / 120.0
	for _i in count:
		game._physics_process(dt)
	game._process(1.0 / 60.0)

func _process(_delta: float) -> bool:
	if game == null:
		return false
	frames_wait -= 1
	if frames_wait > 0:
		return false

	match step:
		0:
			# 01: Main Menu with live auto-swinging Spider-Man!
			_tick_phys(40)
			_save("01_menu.png")
			# Enter Stage 1
			game._start_stage(0, false)
			game.joy_vec = Vector2.ZERO
			_tick_phys(8)
			frames_wait = 4
		1:
			# 02: Stage 1 Start — HUD, Energy Squares, Round Buttons, Joystick, Thugs
			_save("02_stage1_start.png")
			# Run + Jump + Swing mid-air!
			game.joy_vec = Vector2(1.0, 0.0)
			_tick_phys(25)
			game._trigger_jump()
			_tick_phys(18)
			game._attach_swing(float(game.player.x) + 190.0, 190.0, true)
			_tick_phys(48)
			game.show_telemetry = true
			game.tele_box.visible = true
			game._process(1.0 / 60.0)
			frames_wait = 4
		2:
			# 03: Stage 1 Mid-Air REAL Pendulum Swing + Telemetry Hz HUD!
			_save("03_stage1_swing.png")
			game._release_swing(false)
			game.show_telemetry = false
			game.tele_box.visible = false
			game.joy_vec = Vector2.ZERO
			# Jump right to Electro Arena!
			game.player.x = 3020.0; game.player.y = 580.0
			game.world.boss.active = true
			game.boss_box.visible = true
			game.lbl_boss_name.text = "ELECTRO"
			game.bar_boss.max_value = game.world.boss.max_hp
			game.bar_boss.value = game.world.boss.hp
			_tick_phys(45)
			game.cam.x = 3200.0; game.cam.y = 430.0
			frames_wait = 4
		3:
			# 04: Stage 1 Electro Boss + Red Switch!
			_save("04_stage1_electro.png")
			# Stage 2: Toxic Waste Dump
			game._start_stage(1, false)
			game.player.x = 800.0; game.player.y = 390.0
			game._attach_swing(855.0, 185.0, true)
			_tick_phys(35)
			game.cam.x = 880.0; game.cam.y = 440.0
			frames_wait = 4
		4:
			# 05: Stage 2 Toxic Waste Dump (acid pit + robots + swing)
			_save("05_stage2_toxic.png")
			# Stage 3: House of Illusion (with Mysterio!)
			game._start_stage(2, false)
			game.inventory.goggles = true
			game.player.x = 3000.0; game.player.y = 580.0
			game.world.boss.active = true
			game.boss_box.visible = true
			game.lbl_boss_name.text = "MYSTERIO"
			game.bar_boss.max_value = game.world.boss.max_hp
			game.bar_boss.value = game.world.boss.hp
			_tick_phys(30)
			game.cam.x = 3180.0; game.cam.y = 430.0
			frames_wait = 4
		5:
			# 06: Stage 3 Mysterio Illusion Boss!
			_save("06_stage3_mysterio.png")
			# Stage 4: Rooftops + Vulture swoop!
			game._start_stage(3, false)
			game.player.x = 2940.0; game.player.y = 500.0
			game.world.boss.active = true
			game.world.boss.phase = 0.0
			game.boss_box.visible = true
			game.lbl_boss_name.text = "VULTURE"
			game.bar_boss.max_value = game.world.boss.max_hp
			game.bar_boss.value = game.world.boss.hp
			_tick_phys(30)
			game.cam.x = 3160.0; game.cam.y = 390.0
			frames_wait = 4
		6:
			# 07: Stage 4 Vulture Rooftop Boss!
			_save("07_stage4_vulture.png")
			# Stage 5: Forest & Cave + Hobgoblin!
			game._start_stage(4, false)
			game.player.x = 3020.0; game.player.y = 580.0
			game.world.boss.active = true
			game.boss_box.visible = true
			game.lbl_boss_name.text = "HOBGOBLIN"
			game.bar_boss.max_value = game.world.boss.max_hp
			game.bar_boss.value = game.world.boss.hp
			_tick_phys(30)
			game.cam.x = 3200.0; game.cam.y = 420.0
			frames_wait = 4
		7:
			# 08: Stage 5 Hobgoblin Glider & Pumpkin Bombs!
			_save("08_stage5_hobgoblin.png")
			# Stage 6: Doc Ock's Castle Fortress!
			game._start_stage(5, false)
			game.player.x = 2980.0; game.player.y = 580.0
			game.world.boss.active = true
			game.boss_box.visible = true
			game.lbl_boss_name.text = "DOC OCK"
			game.bar_boss.max_value = game.world.boss.max_hp
			game.bar_boss.value = game.world.boss.hp
			_tick_phys(40)
			game.cam.x = 3200.0; game.cam.y = 420.0
			frames_wait = 4
		8:
			# 09: Stage 6 Doc Ock 4-Tentacle IK Boss!
			_save("09_stage6_doc_ock.png")
			# Trigger Sinister Six Behind Bars ending!
			game.current_stage = 5
			game._stage_clear()
			game._process(1.0 / 60.0)
			frames_wait = 4
		9:
			# 10: Sinister Six Behind Bars Ending!
			_save("10_ending_jail.png")
			print("ALL 10 VISUAL SCREENSHOTS CAPTURED!")
			quit(0)

	step += 1
	return false
