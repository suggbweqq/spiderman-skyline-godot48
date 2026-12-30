extends Node2D

## Spider-Man: Return of the Sinister Six — AAA Godot 4.8 Remake (ARM64 Android 12–17)
## Fullscreen Landscape • Round Touch Buttons • 120 Hz Real Pendulum Physics • 6 Stages & 6 Bosses!

const SAVE_PATH := "user://sinister6_save.json"
const INK := Color("0f1018")
const CRIMSON := Color("e11d38")
const NAVY := Color("14224a")
const GOLD := Color("facc15")
const PAPER := Color("fff8e7")
const CYAN := Color("38bdf8")

var sound: SoundEngine
var renderer: WorldRenderer
var ui_layer: CanvasLayer
var ui_root: Control

var mode: String = "menu" # menu, intro, playing, paused, end, ending_jail
var is_sandbox: bool = false
var current_stage: int = 0
var unlocked_stage: int = 0
var tuning: Dictionary = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": 0.0, "web_elasticity": 0.14}
var show_telemetry: bool = false

# Classic Sinister Six Player State
var score: int = 0
var web_shots: int = 20
var energy_squares: int = 4
var max_energy_squares: int = 4
var next_bonus_score: int = 1000
var inventory: Dictionary = {"key": false, "tnt": false, "detonator": false, "goggles": false}

var world: Dictionary = {}
var player: Dictionary = {}
var cam: Dictionary = {"x": 200.0, "y": 420.0, "zoom": 1.0}
var sim_time: float = 0.0
var hitstop: float = 0.0
var screen_shake: float = 0.0

var particles: Array = []
var floating_texts: Array = []
var web_bolts: Array = []
var enemy_shots: Array = []
var trailing_ropes: Array = []
var aim_anchor: Dictionary = {}

# Round Multi-Touch Controls (finger-tracked so buttons NEVER stick on Android!)
var joy_active: bool = false
var joy_touch_idx: int = -1
var joy_center: Vector2 = Vector2.ZERO
var joy_vec: Vector2 = Vector2.ZERO
var swing_touch_idx: int = -1
var btn_swing: bool = false
var swing_held_prev: bool = false
var sky_touch_idx: int = -1
var sky_touch_world: Vector2 = Vector2.ZERO
var last_safe_pos: Vector2 = Vector2(120.0, 560.0)
var b_swing_btn: Button
var b_jump_btn: Button
var b_hit_btn: Button
var b_web_btn: Button

# UI Refs
var menu_panel: Control
var btn_continue: Button
var stage_buttons: Array[Button] = []
var hud_root: Control
var lbl_stage: Label
var lbl_score: Label
var lbl_web: Label
var lbl_items: Label
var squares_row: HBoxContainer
var boss_box: Control
var lbl_boss_name: Label
var bar_boss: ProgressBar
var tele_box: Control
var lbl_tele_stats: Label
var sandbox_sliders: Control
var joy_base: Panel
var joy_knob: Panel
var damage_flash: ColorRect
var intro_panel: Control
var lbl_intro_title: Label
var lbl_intro_boss: Label
var lbl_intro_text: Label
var pause_panel: Control
var end_panel: Control
var lbl_end_title: Label
var lbl_end_sub: Label
var btn_end_primary: Button
var btn_mute: Button
var jail_panel: Control

func _ready() -> void:
	# Permanently lock Android screen orientation to Landscape (no portrait rotation ever!)
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	_load_save()
	sound = SoundEngine.new()
	add_child(sound)

	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ui_root)

	renderer = WorldRenderer.new()
	renderer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(renderer)

	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(0.88, 0.11, 0.22, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(damage_flash)

	_build_ui()
	_apply_safe_area()

	world = LevelData.build_stage(0)
	player = _create_player(world.spawn.x, world.spawn.y)
	cam = {"x": 420.0, "y": 410.0, "zoom": 1.0}
	_refresh_menu()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if mode == "playing": _toggle_pause(true)
		elif mode == "paused": _toggle_pause(false)
		elif mode == "menu": get_tree().quit()

func _apply_safe_area() -> void:
	if OS.has_feature("mobile"):
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		var win: Vector2i = DisplayServer.window_get_size()
		if win.x > 0 and safe.size.x > 0:
			hud_root.offset_left = maxf(10.0, float(safe.position.x) * 0.45)
			hud_root.offset_right = -maxf(10.0, float(win.x - safe.end.x) * 0.45)

func _style_box(bg: Color, border_col: Color = INK, border: int = 3, radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border_col
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0.05, 0.06, 0.09, 0.85)
	s.shadow_offset = Vector2(2, 3)
	s.content_margin_left = 8; s.content_margin_right = 8; s.content_margin_top = 5; s.content_margin_bottom = 5
	return s

func _round_btn(text: String, bg: Color, sz: float, fg: Color = Color.WHITE, font_size: int = 13) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	var rad: int = int(sz * 0.5)
	var n_col := Color(bg.r, bg.g, bg.b, 0.86)
	b.add_theme_stylebox_override("normal", _style_box(n_col, Color.WHITE, 3, rad))
	b.add_theme_stylebox_override("hover", _style_box(bg.lightened(0.12), Color.WHITE, 3, rad))
	b.add_theme_stylebox_override("pressed", _style_box(bg.darkened(0.18), GOLD, 4, rad))
	return b

func _menu_btn(text: String, bg: Color, fg: Color = Color.WHITE, font_size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_stylebox_override("normal", _style_box(bg, INK, 3, 8))
	b.add_theme_stylebox_override("hover", _style_box(bg.lightened(0.1), INK, 3, 8))
	b.add_theme_stylebox_override("pressed", _style_box(bg.darkened(0.15), INK, 3, 8))
	return b

func _build_ui() -> void:
	# --- FULLSCREEN LANDSCAPE MENU ---
	menu_panel = CenterContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(menu_panel)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	card.add_theme_stylebox_override("panel", _style_box(Color(PAPER.r, PAPER.g, PAPER.b, 0.86), INK, 4, 12))
	menu_panel.add_child(card)
	var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 8); card.add_child(mv)
	var badge := Label.new()
	badge.text = "RETURN OF THE SINISTER SIX • GODOT 4.8 ARM64"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 11); badge.add_theme_color_override("font_color", NAVY)
	mv.add_child(badge)
	var title := Label.new()
	title.text = "SPIDER-MAN\nSINISTER SIX"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", CRIMSON)
	title.add_theme_color_override("font_outline_color", INK)
	title.add_theme_constant_override("outline_size", 6)
	mv.add_child(title)
	var sub := Label.new()
	sub.text = "6 Classic Stages • 6 Bosses • Punch, Jump-Kick & 120 Hz Real Web-Swing Physics!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12); sub.add_theme_color_override("font_color", NAVY)
	mv.add_child(sub)

	var btn_row := HBoxContainer.new(); btn_row.add_theme_constant_override("separation", 8); mv.add_child(btn_row)
	var b_start := _menu_btn("▶ PLAY ALL 6 STAGES", CRIMSON, Color.WHITE, 16)
	b_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_start.pressed.connect(func(): _start_new_game())
	btn_row.add_child(b_start)
	btn_continue = _menu_btn("↺ CONTINUE", GOLD, INK, 15)
	btn_continue.pressed.connect(func(): _start_stage(unlocked_stage, true))
	btn_row.add_child(btn_continue)
	var b_free := _menu_btn("✦ FREE SWING", NAVY, Color.WHITE, 15)
	b_free.pressed.connect(func(): _start_sandbox())
	btn_row.add_child(b_free)

	var srow := HBoxContainer.new(); srow.add_theme_constant_override("separation", 5); mv.add_child(srow)
	for i in 6:
		var m: Dictionary = LevelData.STAGE_META[i]
		var sb := _menu_btn("S%d\n%s" % [i + 1, m.boss_name], Color.WHITE, INK, 10)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var si: int = i
		sb.pressed.connect(func(): _start_stage(si, true))
		srow.add_child(sb)
		stage_buttons.append(sb)

	# --- FULLSCREEN HUD ---
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.visible = false
	ui_root.add_child(hud_root)

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 10; top.offset_top = 8; top.offset_right = -10
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(top)

	# Classic NES-Style Energy Squares + Web Fluid + Key Items
	var hud_card := PanelContainer.new()
	hud_card.add_theme_stylebox_override("panel", _style_box(Color(0.05, 0.06, 0.11, 0.84), GOLD, 2, 6))
	top.add_child(hud_card)
	var hv := VBoxContainer.new(); hv.add_theme_constant_override("separation", 3); hud_card.add_child(hv)
	var r1 := HBoxContainer.new(); r1.add_theme_constant_override("separation", 10); hv.add_child(r1)
	lbl_stage = Label.new(); lbl_stage.add_theme_font_size_override("font_size", 11); lbl_stage.add_theme_color_override("font_color", GOLD); r1.add_child(lbl_stage)
	lbl_score = Label.new(); lbl_score.add_theme_font_size_override("font_size", 11); lbl_score.add_theme_color_override("font_color", Color.WHITE); r1.add_child(lbl_score)
	var r2 := HBoxContainer.new(); r2.add_theme_constant_override("separation", 8); hv.add_child(r2)
	squares_row = HBoxContainer.new(); squares_row.add_theme_constant_override("separation", 3); r2.add_child(squares_row)
	lbl_web = Label.new(); lbl_web.add_theme_font_size_override("font_size", 11); lbl_web.add_theme_color_override("font_color", CYAN); r2.add_child(lbl_web)
	lbl_items = Label.new(); lbl_items.add_theme_font_size_override("font_size", 11); lbl_items.add_theme_color_override("font_color", Color("4ade80")); r2.add_child(lbl_items)

	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE; top.add_child(spacer)

	# Boss Bar (Center Top)
	boss_box = PanelContainer.new()
	boss_box.custom_minimum_size = Vector2(240, 0)
	boss_box.add_theme_stylebox_override("panel", _style_box(Color(0.05, 0.06, 0.11, 0.90), CRIMSON, 2, 6))
	boss_box.visible = false
	top.add_child(boss_box)
	var bv := VBoxContainer.new(); bv.add_theme_constant_override("separation", 2); boss_box.add_child(bv)
	lbl_boss_name = Label.new(); lbl_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_boss_name.add_theme_font_size_override("font_size", 11); lbl_boss_name.add_theme_color_override("font_color", GOLD); bv.add_child(lbl_boss_name)
	bar_boss = ProgressBar.new(); bar_boss.custom_minimum_size = Vector2(220, 11); bar_boss.show_percentage = false
	bar_boss.add_theme_stylebox_override("background", _style_box(Color("1e293b"), Color.WHITE, 1, 2))
	bar_boss.add_theme_stylebox_override("fill", _style_box(CRIMSON, INK, 0, 1)); bv.add_child(bar_boss)

	var sp2 := Control.new(); sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE; top.add_child(sp2)

	# Compact Round Top-Right Utility Buttons
	var b_hz := _round_btn("Hz", Color("1e293b"), 38.0, CYAN, 11)
	b_hz.pressed.connect(func():
		show_telemetry = not show_telemetry
		tele_box.visible = show_telemetry
	)
	top.add_child(b_hz)
	btn_mute = _round_btn("SFX", Color("1e293b"), 38.0, GOLD, 9)
	btn_mute.pressed.connect(func():
		sound.set_muted(not sound.muted)
		btn_mute.text = "OFF" if sound.muted else "SFX"
	)
	top.add_child(btn_mute)
	var b_pause := _round_btn("II", Color("1e293b"), 38.0, Color.WHITE, 12)
	b_pause.pressed.connect(func(): _toggle_pause(true))
	top.add_child(b_pause)

	# Telemetry Panel
	tele_box = PanelContainer.new()
	tele_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tele_box.offset_left = -206; tele_box.offset_right = -10; tele_box.offset_top = 58
	tele_box.add_theme_stylebox_override("panel", _style_box(Color(0.04, 0.07, 0.14, 0.88), CYAN, 2, 6))
	tele_box.visible = false
	hud_root.add_child(tele_box)
	var tv := VBoxContainer.new(); tele_box.add_child(tv)
	lbl_tele_stats = Label.new(); lbl_tele_stats.add_theme_font_size_override("font_size", 11); lbl_tele_stats.add_theme_color_override("font_color", Color.WHITE); tv.add_child(lbl_tele_stats)
	sandbox_sliders = VBoxContainer.new(); sandbox_sliders.visible = false; tv.add_child(sandbox_sliders)
	_add_slider("Gravity", "gravity_scale", 0.4, 1.8, 0.05)
	_add_slider("Drag", "drag_scale", 0.2, 2.5, 0.1)
	_add_slider("Wind m/s", "wind_ms", -12.0, 12.0, 1.0)
	_add_slider("Elastic", "web_elasticity", 0.02, 0.6, 0.02)

	# --- ROUND VIRTUAL JOYSTICK (Bottom-Left) ---
	joy_base = Panel.new()
	joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joy_base.offset_left = 22; joy_base.offset_top = -152; joy_base.offset_right = 152; joy_base.offset_bottom = -22
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.add_theme_stylebox_override("panel", _style_box(Color(0.05, 0.06, 0.12, 0.40), Color(1, 1, 1, 0.78), 3, 65))
	hud_root.add_child(joy_base)

	joy_knob = Panel.new()
	joy_knob.size = Vector2(54, 54); joy_knob.position = Vector2(38, 38)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_knob.add_theme_stylebox_override("panel", _style_box(Color(CRIMSON.r, CRIMSON.g, CRIMSON.b, 0.90), Color.WHITE, 3, 27))
	joy_base.add_child(joy_knob)

	# --- ROUND TRANSLUCENT ACTION BUTTONS (Bottom-Right Arc Layout, Multi-Touch Tracked!) ---
	b_swing_btn = _round_btn("SWING", CRIMSON, 88.0, Color.WHITE, 14)
	b_swing_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_swing_btn.offset_left = -108; b_swing_btn.offset_top = -108; b_swing_btn.offset_right = -20; b_swing_btn.offset_bottom = -20
	b_swing_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_swing_btn.focus_mode = Control.FOCUS_NONE
	hud_root.add_child(b_swing_btn)

	b_jump_btn = _round_btn("JUMP", Color("2563eb"), 72.0, Color.WHITE, 12)
	b_jump_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_jump_btn.offset_left = -194; b_jump_btn.offset_top = -92; b_jump_btn.offset_right = -122; b_jump_btn.offset_bottom = -20
	b_jump_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_jump_btn.focus_mode = Control.FOCUS_NONE
	hud_root.add_child(b_jump_btn)

	b_hit_btn = _round_btn("KICK", GOLD, 70.0, INK, 12)
	b_hit_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_hit_btn.offset_left = -100; b_hit_btn.offset_top = -192; b_hit_btn.offset_right = -30; b_hit_btn.offset_bottom = -122
	b_hit_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hit_btn.focus_mode = Control.FOCUS_NONE
	hud_root.add_child(b_hit_btn)

	b_web_btn = _round_btn("WEB", Color("f8fafc"), 66.0, INK, 12)
	b_web_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_web_btn.offset_left = -186; b_web_btn.offset_top = -176; b_web_btn.offset_right = -120; b_web_btn.offset_bottom = -110
	b_web_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_web_btn.focus_mode = Control.FOCUS_NONE
	hud_root.add_child(b_web_btn)

	# --- STAGE INTRO CARD ---
	intro_panel = CenterContainer.new(); intro_panel.set_anchors_preset(Control.PRESET_FULL_RECT); intro_panel.visible = false; ui_root.add_child(intro_panel)
	var ic := PanelContainer.new(); ic.custom_minimum_size = Vector2(490, 0); ic.add_theme_stylebox_override("panel", _style_box(PAPER, INK, 5, 10)); intro_panel.add_child(ic)
	var iv := VBoxContainer.new(); iv.add_theme_constant_override("separation", 8); ic.add_child(iv)
	lbl_intro_title = Label.new(); lbl_intro_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_intro_title.add_theme_font_size_override("font_size", 26); lbl_intro_title.add_theme_color_override("font_color", CRIMSON); iv.add_child(lbl_intro_title)
	lbl_intro_boss = Label.new(); lbl_intro_boss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_intro_boss.add_theme_font_size_override("font_size", 15); lbl_intro_boss.add_theme_color_override("font_color", NAVY); iv.add_child(lbl_intro_boss)
	lbl_intro_text = Label.new(); lbl_intro_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl_intro_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_intro_text.add_theme_font_size_override("font_size", 15); lbl_intro_text.add_theme_color_override("font_color", INK); iv.add_child(lbl_intro_text)
	var b_go := _menu_btn("▶  LET'S GO!", CRIMSON, Color.WHITE, 18)
	b_go.pressed.connect(func(): intro_panel.visible = false; hud_root.visible = true; mode = "playing")
	iv.add_child(b_go)

	# --- PAUSE ---
	pause_panel = CenterContainer.new(); pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT); pause_panel.visible = false; ui_root.add_child(pause_panel)
	var pc := PanelContainer.new(); pc.custom_minimum_size = Vector2(290, 0); pc.add_theme_stylebox_override("panel", _style_box(PAPER, INK, 4, 10)); pause_panel.add_child(pc)
	var pv := VBoxContainer.new(); pv.add_theme_constant_override("separation", 8); pc.add_child(pv)
	var pt := Label.new(); pt.text = "PAUSED"; pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; pt.add_theme_font_size_override("font_size", 24); pt.add_theme_color_override("font_color", NAVY); pv.add_child(pt)
	var b_res := _menu_btn("RESUME", CRIMSON); b_res.pressed.connect(func(): _toggle_pause(false)); pv.add_child(b_res)
	var b_rst := _menu_btn("RESTART STAGE", NAVY); b_rst.pressed.connect(func(): pause_panel.visible = false; _start_stage(current_stage, false)); pv.add_child(b_rst)
	var b_mm := _menu_btn("MAIN MENU", Color("e2e8f0"), INK); b_mm.pressed.connect(func(): _go_menu()); pv.add_child(b_mm)

	# --- END / STAGE CLEAR ---
	end_panel = CenterContainer.new(); end_panel.set_anchors_preset(Control.PRESET_FULL_RECT); end_panel.visible = false; ui_root.add_child(end_panel)
	var ec := PanelContainer.new(); ec.custom_minimum_size = Vector2(360, 0); ec.add_theme_stylebox_override("panel", _style_box(PAPER, INK, 4, 10)); end_panel.add_child(ec)
	var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 8); ec.add_child(ev)
	lbl_end_title = Label.new(); lbl_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl_end_title.add_theme_font_size_override("font_size", 24); lbl_end_title.add_theme_color_override("font_color", CRIMSON); ev.add_child(lbl_end_title)
	lbl_end_sub = Label.new(); lbl_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl_end_sub.add_theme_font_size_override("font_size", 14); lbl_end_sub.add_theme_color_override("font_color", NAVY); ev.add_child(lbl_end_sub)
	btn_end_primary = _menu_btn("NEXT STAGE ▶", CRIMSON); ev.add_child(btn_end_primary)
	var b_emm := _menu_btn("MAIN MENU", NAVY); b_emm.pressed.connect(func(): _go_menu()); ev.add_child(b_emm)

	# --- ICONIC SINISTER SIX BEHIND BARS ENDING ---
	jail_panel = CenterContainer.new(); jail_panel.set_anchors_preset(Control.PRESET_FULL_RECT); jail_panel.visible = false; ui_root.add_child(jail_panel)
	var jc := PanelContainer.new(); jc.custom_minimum_size = Vector2(560, 0); jc.add_theme_stylebox_override("panel", _style_box(Color("111827"), GOLD, 5, 10)); jail_panel.add_child(jc)
	var jv := VBoxContainer.new(); jv.add_theme_constant_override("separation", 10); jc.add_child(jv)
	var jt := Label.new(); jt.text = "CONGRATULATIONS!\nTHE SINISTER SIX ARE BEHIND BARS!"; jt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jt.add_theme_font_size_override("font_size", 24); jt.add_theme_color_override("font_color", GOLD); jv.add_child(jt)
	var grid := HBoxContainer.new(); grid.add_theme_constant_override("separation", 6); grid.alignment = BoxContainer.ALIGNMENT_CENTER; jv.add_child(grid)
	for vname in ["ELECTRO", "SANDMAN", "MYSTERIO", "VULTURE", "HOBGOBLIN", "DOC OCK"]:
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _style_box(Color("334155"), Color("94a3b8"), 3, 4))
		var cl := Label.new(); cl.text = "||| \n%s\n |||" % vname; cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.add_theme_font_size_override("font_size", 10); cl.add_theme_color_override("font_color", Color.WHITE)
		cell.add_child(cl); grid.add_child(cell)
	var js := Label.new(); js.text = "New York City is safe again — thanks to Spider-Man!"; js.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	js.add_theme_font_size_override("font_size", 14); js.add_theme_color_override("font_color", CYAN); jv.add_child(js)
	var b_done := _menu_btn("MAIN MENU / FREE SWING", CRIMSON); b_done.pressed.connect(func(): _go_menu()); jv.add_child(b_done)

func _add_slider(txt: String, key: String, mn: float, mx: float, step: float) -> void:
	var l := Label.new(); l.text = "%s: %.2f" % [txt, float(tuning[key])]; l.add_theme_font_size_override("font_size", 9); l.add_theme_color_override("font_color", GOLD); sandbox_sliders.add_child(l)
	var sl := HSlider.new(); sl.min_value = mn; sl.max_value = mx; sl.step = step; sl.value = float(tuning[key])
	sl.value_changed.connect(func(v: float): tuning[key] = v; l.text = "%s: %.2f" % [txt, v])
	sandbox_sliders.add_child(sl)

func _rebuild_energy_squares() -> void:
	for c in squares_row.get_children():
		c.queue_free()
	for i in max_energy_squares:
		var sq := ColorRect.new()
		sq.custom_minimum_size = Vector2(14, 14)
		sq.color = GOLD if i < energy_squares else Color("334155")
		squares_row.add_child(sq)

func _add_score(pts: int) -> void:
	score += pts
	while score >= next_bonus_score:
		next_bonus_score += 1000
		if max_energy_squares < 7:
			max_energy_squares += 1
		energy_squares = mini(max_energy_squares, energy_squares + 1)
		sound.play("pickup")
		_spawn_text(player.x, player.y - 42, "+1 ENERGY!", GOLD, 17)
		_rebuild_energy_squares()

func _start_new_game() -> void:
	score = 0; web_shots = 20; energy_squares = 4; max_energy_squares = 4; next_bonus_score = 1000
	_start_stage(0, true)

func _start_stage(idx: int, show_intro: bool) -> void:
	is_sandbox = false
	current_stage = idx
	world = LevelData.build_stage(idx)
	tuning = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": world.meta.wind_ms, "web_elasticity": 0.14}
	inventory = {"key": false, "tnt": false, "detonator": false, "goggles": false}
	energy_squares = max_energy_squares
	last_safe_pos = world.spawn
	_reset_entities()
	menu_panel.visible = false; end_panel.visible = false; pause_panel.visible = false; jail_panel.visible = false; sandbox_sliders.visible = false
	boss_box.visible = false
	lbl_stage.text = "%s • %s" % [world.meta.code, world.meta.title]
	_rebuild_energy_squares()
	if show_intro:
		mode = "intro"; hud_root.visible = false; intro_panel.visible = true
		lbl_intro_title.text = "%s: %s" % [world.meta.code, world.meta.title]
		lbl_intro_boss.text = "BOSS: %s" % world.meta.boss_name
		lbl_intro_text.text = world.meta.intro
	else:
		mode = "playing"; hud_root.visible = true

func _start_sandbox() -> void:
	is_sandbox = true
	world = LevelData.create_sandbox_world()
	tuning = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": 0.0, "web_elasticity": 0.14}
	_reset_entities()
	menu_panel.visible = false; end_panel.visible = false; pause_panel.visible = false; jail_panel.visible = false; boss_box.visible = false
	hud_root.visible = true; show_telemetry = true; tele_box.visible = true; sandbox_sliders.visible = true
	lbl_stage.text = "FREE SWING LAB"
	mode = "playing"

func _go_menu() -> void:
	mode = "menu"; world = LevelData.build_stage(0); _reset_entities()
	hud_root.visible = false; pause_panel.visible = false; end_panel.visible = false; intro_panel.visible = false; jail_panel.visible = false
	menu_panel.visible = true; sound.update_continuous(0.0, 0.0, false, false); _refresh_menu()

func _toggle_pause(p: bool) -> void:
	if mode != "playing" and mode != "paused": return
	mode = "paused" if p else "playing"
	pause_panel.visible = p
	if p: sound.update_continuous(0.0, 0.0, false, false)

func _create_player(x: float, y: float) -> Dictionary:
	return {
		"x": x, "y": y, "w": 22.0, "h": 40.0, "vx": 0.0, "vy": 0.0, "facing": 1,
		"grounded": false, "wall_side": 0, "perching": false, "crouching": false,
		"coyote_timer": 0.0, "wall_jump_lock": 0.0, "wall_run_timer": 0.0, "vault_timer": 0.0,
		"zip_timer": 0.0, "zip_tx": 0.0, "zip_ty": 0.0, "hurt_timer": 0.0, "sense_timer": 0.0,
		"attack_timer": 0.0, "attack_cd": 0.0, "shot_cd": 0.0,
		"climb_phase": 0.0, "run_phase": 0.0, "body_angle": 0.0, "flip_spin": 0.0,
		"speed_ms": 0.0, "g_force": 1.0, "altitude_m": 0.0, "kinetic_e": 0.0, "potential_e": 0.0,
		"web_attached": false, "web_ax": 0.0, "web_ay": 0.0, "web_length": 200.0,
		"web_taut": false, "web_was_taut": false, "web_tension_n": 0.0, "web_angle_deg": 0.0,
		"web_rope": PhysicsCore.VerletRope.new(14),
	}

func _reset_entities() -> void:
	player = _create_player(world.spawn.x, world.spawn.y)
	cam = {"x": float(player.x) + 180.0, "y": float(player.y) - 60.0, "zoom": 1.0}
	particles.clear(); floating_texts.clear(); web_bolts.clear(); enemy_shots.clear(); trailing_ropes.clear()
	btn_swing = false; swing_held_prev = false; sky_touch_idx = -1; screen_shake = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if mode != "playing": return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: _trigger_jump()
			KEY_J, KEY_Z: _trigger_melee()
			KEY_F, KEY_X: _trigger_web_shot()
			KEY_P, KEY_ESCAPE: _toggle_pause(true)
	elif event is InputEventScreenTouch:
		if event.pressed:
			var jr: Rect2 = joy_base.get_global_rect().grow(30.0)
			var r_swing: Rect2 = b_swing_btn.get_global_rect().grow(14.0)
			var r_jump: Rect2 = b_jump_btn.get_global_rect().grow(12.0)
			var r_hit: Rect2 = b_hit_btn.get_global_rect().grow(12.0)
			var r_web: Rect2 = b_web_btn.get_global_rect().grow(12.0)
			if r_swing.has_point(event.position):
				swing_touch_idx = event.index; btn_swing = true
				b_swing_btn.modulate = Color(1.15, 1.15, 0.85, 1.0)
			elif r_jump.has_point(event.position):
				_trigger_jump()
				b_jump_btn.modulate = Color(1.15, 1.15, 0.85, 1.0)
			elif r_hit.has_point(event.position):
				_trigger_melee()
				b_hit_btn.modulate = Color(1.15, 1.15, 0.85, 1.0)
			elif r_web.has_point(event.position):
				_trigger_web_shot()
				b_web_btn.modulate = Color(1.15, 1.15, 0.85, 1.0)
			elif jr.has_point(event.position) and not joy_active:
				joy_active = true; joy_touch_idx = event.index; joy_center = jr.get_center(); _update_joy(event.position)
			elif event.position.y > 68.0 and sky_touch_idx == -1:
				sky_touch_idx = event.index; sky_touch_world = _screen_to_world(event.position)
		else:
			if event.index == swing_touch_idx:
				swing_touch_idx = -1; btn_swing = false
				b_swing_btn.modulate = Color.WHITE
			elif event.index == joy_touch_idx:
				joy_active = false; joy_touch_idx = -1; joy_vec = Vector2.ZERO; joy_knob.position = Vector2(38, 38)
			elif event.index == sky_touch_idx:
				sky_touch_idx = -1
			b_jump_btn.modulate = Color.WHITE; b_hit_btn.modulate = Color.WHITE; b_web_btn.modulate = Color.WHITE
	elif event is InputEventScreenDrag:
		if event.index == joy_touch_idx: _update_joy(event.position)
		elif event.index == sky_touch_idx: sky_touch_world = _screen_to_world(event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed: sky_touch_idx = 99; sky_touch_world = _screen_to_world(event.position)
			elif sky_touch_idx == 99: sky_touch_idx = -1

func _update_joy(pos: Vector2) -> void:
	var d := pos - joy_center
	if d.length() > 40.0: d = d.normalized() * 40.0
	joy_vec = d / 40.0
	joy_knob.position = Vector2(38, 38) + d

func _screen_to_world(sp: Vector2) -> Vector2:
	return (sp - get_viewport_rect().size * 0.5) / float(cam.zoom) + Vector2(cam.x, cam.y)

func _trigger_jump() -> void:
	if mode != "playing": return
	if player.web_attached:
		_release_swing(true); return
	if int(player.wall_side) != 0 and not player.grounded:
		player.vx = -float(player.wall_side) * 390.0; player.vy = -540.0
		player.wall_side = 0; player.wall_jump_lock = 0.18; player.flip_spin = -float(player.facing) * 9.0
		sound.play("jump_wall")
	elif player.grounded or float(player.coyote_timer) > 0.0:
		player.vy = -560.0; player.grounded = false; player.coyote_timer = 0.0
		if absf(float(player.vx)) > 160.0: player.flip_spin = float(player.facing) * 8.5
		sound.play("jump")

func _trigger_melee() -> void:
	if mode != "playing" or float(player.attack_cd) > 0.0: return
	player.attack_timer = 0.24; player.attack_cd = 0.26
	var is_air: bool = not player.grounded
	sound.play("kick" if is_air else "punch")
	var hx: float = float(player.x) + float(player.facing) * (42.0 if player.crouching else 38.0)
	var hy: float = float(player.y) + (12.0 if player.crouching else (4.0 if is_air else -2.0))

	# Hit Red Switch (Stage 1 Electro!)
	for sw in world.switches:
		if not sw.hit and Vector2(hx - float(sw.x), hy - float(sw.y)).length() < 46.0:
			sw.hit = true; sound.play("switch")
			if not world.boss.is_empty(): world.boss.shielded = false
			_spawn_text(sw.x, float(sw.y) - 34, "SHIELD OFF!", GOLD, 18)

	# Hit Enemies
	for e in world.enemies:
		if e.alive and Vector2(hx - float(e.x), hy - float(e.y)).length() < 46.0:
			var dmg: int = 2 if is_air else 1
			e.hp -= dmg; e.hurt_timer = 0.16; hitstop = 0.035; screen_shake = 5.0; sound.play("hit")
			_spawn_ring(e.x, e.y, GOLD, 22.0)
			_spawn_text(e.x, float(e.y) - 24, "KICK!" if is_air else "POW!", GOLD, 16)
			if e.hp <= 0:
				e.alive = false; _add_score(150)

	# Hit Sinister Six Boss
	var boss: Dictionary = world.boss
	if not boss.is_empty() and not boss.defeated and Vector2(hx - float(boss.x), hy - float(boss.y)).length() < 58.0:
		if boss.shielded:
			sound.play("zap"); _spawn_text(boss.x, float(boss.y) - 52, "HIT SWITCH!", CYAN, 15)
		else:
			var dmg: int = (12 if is_air else 9) if boss.kind == "sandman" else (11 if is_air else 8)
			_hit_boss(dmg, "KICK!" if is_air else "POW!")

func _trigger_web_shot() -> void:
	if mode != "playing" or float(player.shot_cd) > 0.0: return
	if not is_sandbox and web_shots <= 0:
		sound.play("snap"); _spawn_text(player.x, float(player.y) - 28, "NO WEB!", CRIMSON, 14); return
	if not is_sandbox: web_shots -= 1
	player.shot_cd = 0.22
	var dir := Vector2(float(player.facing), 0.0)
	web_bolts.append({"x": float(player.x) + dir.x * 20.0, "y": float(player.y) - 4.0, "vx": dir.x * 980.0, "vy": 0.0, "life": 0.85})
	sound.play("thwip_high")

func _attach_swing(wx: float, wy: float, explicit: bool) -> void:
	var a := PhysicsCore.find_best_swing_anchor(player, world.buildings, world.anchors, wx, wy, explicit)
	if a.is_empty(): return
	var d := Vector2(float(a.x) - float(player.x), float(a.y) - float(player.y)).length()
	player.web_attached = true; player.web_ax = a.x; player.web_ay = a.y
	player.web_length = clampf(d * 0.88, 82.0, 420.0); player.web_was_taut = false; player.wall_side = 0
	var hand := PhysicsCore.get_shooting_hand_offset(player)
	player.web_rope.init_straight(float(a.x), float(a.y), float(player.x) + hand.x, float(player.y) + hand.y, player.web_length)
	sound.play("thwip", randf_range(0.95, 1.09))

func _release_swing(with_boost: bool) -> void:
	if not player.web_attached: return
	trailing_ropes.append(player.web_rope.clone_detached())
	if trailing_ropes.size() > 4: trailing_ropes.pop_front()
	var spd := Vector2(player.vx, player.vy).length()
	var sweet: bool = player.web_taut and spd > 400.0 and float(player.web_angle_deg) > -25.0 and float(player.web_angle_deg) < 58.0 and float(player.vy) < 150.0
	if sweet or with_boost:
		player.vx *= (1.14 if sweet else 1.05)
		player.vy = minf(float(player.vy) - (140.0 if sweet else 95.0), -260.0)
		player.flip_spin = (1.0 if float(player.vx) >= 0.0 else -1.0) * 11.0
		sound.play("boost_apex" if sweet else "boost_ok")
		if sweet: _spawn_text(player.x, float(player.y) - 34, "APEX!", GOLD, 18)
	player.web_attached = false; player.web_taut = false; player.web_tension_n = 0.0

func _physics_process(dt: float) -> void:
	if mode == "menu":
		sim_time += dt
		# Live auto-swinging Spider-Man demo on the Main Menu!
		if not player.web_attached and float(player.y) > 430.0 and float(player.vy) > 0.0:
			_attach_swing(float(player.x) + 210.0, 175.0, false)
		elif player.web_attached and float(player.web_angle_deg) > 32.0 and float(player.vy) < 0.0:
			_release_swing(false)
		if float(player.x) > 2500.0:
			player.x = 180.0; player.y = 380.0; player.vx = 280.0; player.vy = 0.0; player.web_attached = false
		PhysicsCore.step_player(player, Vector2(0.75, 0.0), world.buildings, tuning, world.bounds, dt)
		cam.x = lerpf(float(cam.x), float(player.x) + 120.0, minf(1.0, dt * 4.0))
		cam.y = lerpf(float(cam.y), 390.0, minf(1.0, dt * 4.0))
		return
	if mode != "playing": return
	if hitstop > 0.0: hitstop -= dt; return

	sim_time += dt
	player.attack_timer = maxf(0.0, float(player.attack_timer) - dt)
	player.attack_cd = maxf(0.0, float(player.attack_cd) - dt)
	player.shot_cd = maxf(0.0, float(player.shot_cd) - dt)

	var inp := joy_vec
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): inp.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): inp.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): inp.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): inp.y += 1.0
	inp = Vector2(clampf(inp.x, -1.0, 1.0), clampf(inp.y, -1.0, 1.0))
	player.crouching = player.grounded and inp.y > 0.55 and not player.web_attached

	var swing_held: bool = btn_swing or Input.is_key_pressed(KEY_SHIFT) or (sky_touch_idx != -1)
	if swing_held and not swing_held_prev:
		_attach_swing(sky_touch_world.x, sky_touch_world.y, sky_touch_idx != -1)
	elif not swing_held and swing_held_prev:
		_release_swing(false)
	swing_held_prev = swing_held

	# Block closed gates FULL HEIGHT (y=-260 down to floor) so you cannot swing over locked doors/walls!
	var solid_list: Array = world.buildings.duplicate()
	for g in world.gates:
		if not g.open:
			var dist_g := absf(float(player.x) - (float(g.x) + float(g.w) * 0.5))
			if dist_g < 64.0 and float(player.y) > float(g.y) - 24.0:
				if g.needs == "key" and inventory.key:
					g.open = true; sound.play("door"); _spawn_text(g.x, float(g.y) - 18, "UNLOCKED!", GOLD, 18)
				elif g.needs == "tnt_det" and inventory.tnt and inventory.detonator:
					g.open = true; sound.play("explode"); screen_shake = 12.0; _spawn_text(g.x, float(g.y) - 18, "BOOM!", GOLD, 22)
				else:
					solid_list.append({"x": g.x, "y": -260.0, "w": g.w, "h": float(g.y) + float(g.h) + 260.0, "solid": true, "is_platform": false, "is_perch": false})
			else:
				solid_list.append({"x": g.x, "y": -260.0, "w": g.w, "h": float(g.y) + float(g.h) + 260.0, "solid": true, "is_platform": false, "is_perch": false})

	var ev := PhysicsCore.step_player(player, inp, solid_list, tuning, world.bounds, dt)
	if float(ev.wall_run): _spawn_text(player.x, float(player.y) - 24, "WALL-RUN!", CYAN, 15)
	if float(ev.land_strength) > 0.0: sound.play("impact", 0.95, lerpf(-16.0, -4.0, float(ev.land_strength)))

	if is_sandbox:
		if float(player.x) > float(world.last_gen_right) - 1400.0: LevelData.extend_sandbox_right(world, float(world.last_gen_right) + 2200.0)
		if float(player.x) < float(world.last_gen_left) + 1400.0: LevelData.extend_sandbox_left(world, float(world.last_gen_left) - 2200.0)

	aim_anchor = PhysicsCore.find_best_swing_anchor(player, world.buildings, world.anchors, 0.0, 0.0, false)
	_step_gameplay(dt)

	# Smooth camera clamped cleanly inside stage bounds
	var tx: float = clampf(float(player.x) + clampf(float(player.vx) * 0.25, -140.0, 200.0), float(world.bounds.min_x) + 320.0, float(world.bounds.max_x) - 320.0)
	var ty: float = clampf(float(player.y) - 65.0, 120.0, 440.0)
	if is_sandbox:
		tx = float(player.x) + clampf(float(player.vx) * 0.3, -160.0, 220.0)
		ty = float(player.y) - 30.0
	cam.x = lerpf(float(cam.x), tx, minf(1.0, dt * 6.5))
	cam.y = lerpf(float(cam.y), ty, minf(1.0, dt * 5.5))
	cam.zoom = lerpf(float(cam.zoom), 1.04 - clampf((float(player.speed_ms) - 15.0) * 0.008, 0.0, 0.22), minf(1.0, dt * 3.5))

func _step_gameplay(dt: float) -> void:
	# Pickups (auto-collect on touch OR pressing down!)
	for pk in world.pickups:
		if pk.taken: continue
		if Vector2(float(player.x) - float(pk.x), float(player.y) - float(pk.y)).length() < 42.0:
			pk.taken = true; sound.play("pickup")
			if pk.kind == "web": web_shots += 10; _spawn_text(pk.x, float(pk.y) - 24, "WEB +10", CYAN, 15)
			elif pk.kind == "health": energy_squares = mini(max_energy_squares, energy_squares + 2); _rebuild_energy_squares(); _spawn_text(pk.x, float(pk.y) - 24, "+ENERGY", Color("4ade80"), 15)
			elif pk.kind == "key": inventory.key = true; _spawn_text(pk.x, float(pk.y) - 24, "GOT KEY!", GOLD, 17)
			elif pk.kind == "tnt": inventory.tnt = true; _spawn_text(pk.x, float(pk.y) - 24, "GOT TNT!", GOLD, 17)
			elif pk.kind == "detonator": inventory.detonator = true; _spawn_text(pk.x, float(pk.y) - 24, "GOT DET!", GOLD, 17)
			elif pk.kind == "goggles": inventory.goggles = true; _spawn_text(pk.x, float(pk.y) - 24, "GOGGLES!", Color("4ade80"), 17)

	# Track safe grounded checkpoint for instant rescue from pits/acid/spikes
	if player.grounded and float(player.y) < 650.0:
		var safe_now: bool = true
		for hz in world.hazards:
			if float(player.x) > float(hz.x) - 18.0 and float(player.x) < float(hz.x) + float(hz.w) + 18.0:
				safe_now = false; break
		if safe_now:
			last_safe_pos = Vector2(float(player.x), float(player.y) - 24.0)

	# Hazards (Acid / Spikes) — rescue back toward last_safe_pos instead of infinite bounce loop!
	for hz in world.hazards:
		if float(player.x) > float(hz.x) and float(player.x) < float(hz.x) + float(hz.w) and float(player.y) + 18.0 > float(hz.y):
			_damage_player(1, float(hz.x))
			if mode == "playing":
				player.x = last_safe_pos.x; player.y = last_safe_pos.y - 30.0
				player.vx = 0.0; player.vy = -180.0
				_spawn_text(player.x, float(player.y) - 26, "WEB SAVE!", CYAN, 15)

	# Stage 4 Rooftops pit rescue (prevent soft-lock between tall buildings!)
	if int(world.stage_idx) == 3 and float(player.y) > 740.0:
		_damage_player(1, float(player.x))
		if mode == "playing":
			player.x = last_safe_pos.x; player.y = last_safe_pos.y - 40.0
			player.vx = 0.0; player.vy = -220.0
			_spawn_text(player.x, float(player.y) - 26, "WEB SAVE!", CYAN, 15)

	# Web bolts (also flips Electro's red switch from range!)
	for i in range(web_bolts.size() - 1, -1, -1):
		var wb: Dictionary = web_bolts[i]
		wb.x = float(wb.x) + float(wb.vx) * dt; wb.life = float(wb.life) - dt
		var hit: bool = false
		for sw in world.switches:
			if not sw.hit and Vector2(float(wb.x) - float(sw.x), float(wb.y) - float(sw.y)).length() < 34.0:
				sw.hit = true; sound.play("switch")
				if not world.boss.is_empty(): world.boss.shielded = false
				_spawn_text(sw.x, float(sw.y) - 34, "SHIELD OFF!", GOLD, 18)
				hit = true; break
		if not hit:
			for e in world.enemies:
				if e.alive and Vector2(float(wb.x) - float(e.x), float(wb.y) - float(e.y)).length() < 32.0:
					e.webbed = 3.0; e.hp -= 1; sound.play("hit")
					if e.hp <= 0: e.alive = false; _add_score(150); _spawn_text(e.x, float(e.y) - 20, "KO!", CYAN, 16)
					hit = true; break
		if not hit and not world.boss.is_empty() and not world.boss.defeated:
			var b: Dictionary = world.boss
			if Vector2(float(wb.x) - float(b.x), float(wb.y) - float(b.y)).length() < 42.0:
				if b.shielded: sound.play("zap")
				elif b.kind == "sandman": _spawn_text(b.x, float(b.y) - 48, "USE PUNCH!", GOLD, 14)
				else: _hit_boss(8, "WEB HIT!"); b.webbed = 1.2
				hit = true
		if hit or float(wb.life) <= 0.0:
			web_bolts.remove_at(i)

	# Enemies AI
	for e in world.enemies:
		if not e.alive: continue
		e.phase = float(e.phase) + dt
		e.hurt_timer = maxf(0.0, float(e.hurt_timer) - dt)
		if float(e.webbed) > 0.0:
			e.webbed = float(e.webbed) - dt
		else:
			if e.kind == "slime":
				e.y = float(e.base_y) + sin(float(e.phase) * 2.5) * 32.0
				e.x = float(e.base_x) + cos(float(e.phase) * 1.3) * 54.0
			elif e.kind != "turret":
				e.x = float(e.x) + float(e.vx) * dt
				if float(e.x) < float(e.min_x): e.vx = absf(float(e.vx))
				elif float(e.x) > float(e.max_x): e.vx = -absf(float(e.vx))
				e.facing = 1 if float(e.vx) >= 0.0 else -1
			if e.kind in ["turret", "robot"]:
				if Vector2(float(player.x) - float(e.x), float(player.y) - float(e.y)).length() < 480.0:
					e.fire_timer = float(e.fire_timer) - dt
					if float(e.fire_timer) <= 0.0:
						e.fire_timer = 2.4
						var dir := Vector2(float(player.x) - float(e.x), float(player.y) - float(e.y)).normalized()
						enemy_shots.append({"x": e.x, "y": e.y, "vx": dir.x * 320.0, "vy": dir.y * 320.0, "r": 6.0, "life": 2.2, "color": Color("f43f5e")})
						sound.play("zap")
		if Vector2(float(player.x) - float(e.x), float(player.y) - float(e.y)).length() < 30.0:
			if float(player.attack_timer) > 0.0:
				e.alive = false; _add_score(150); sound.play("hit"); _spawn_text(e.x, float(e.y) - 22, "SMASH!", GOLD, 16)
			elif float(e.webbed) <= 0.0:
				_damage_player(1, float(e.x))

	# Boss Trigger & All 6 Sinister Six Boss AI!
	var boss: Dictionary = world.boss
	if not boss.is_empty() and not boss.defeated:
		if not boss.active and float(player.x) >= float(world.boss_trigger_x):
			boss.active = true; boss_box.visible = true
			lbl_boss_name.text = world.meta.boss_name
			bar_boss.max_value = boss.max_hp; bar_boss.value = boss.hp
		if boss.active:
			_step_boss(boss, dt)

	# Enemy Projectiles (now collide cleanly with floors/walls + Hobgoblin arcing Pumpkin Bombs!)
	for i in range(enemy_shots.size() - 1, -1, -1):
		var es: Dictionary = enemy_shots[i]
		es.x = float(es.x) + float(es.vx) * dt
		es.y = float(es.y) + float(es.vy) * dt
		var hit_wall: bool = false
		if es.get("kind", "") == "pumpkin":
			es.vy = float(es.vy) + 460.0 * dt
			if float(es.y) > float(world.floor_y) - 8.0:
				sound.play("explode"); _spawn_ring(es.x, es.y, Color("f97316"), 38.0); enemy_shots.remove_at(i); continue
		else:
			for bld in world.buildings:
				if not bld.is_platform and float(es.x) > float(bld.x) and float(es.x) < float(bld.x) + float(bld.w) and float(es.y) > float(bld.y) and float(es.y) < float(bld.y) + float(bld.h):
					hit_wall = true; break
		if hit_wall:
			enemy_shots.remove_at(i); continue
		es.life = float(es.life) - dt
		var dp := Vector2(float(es.x) - float(player.x), float(es.y) - float(player.y)).length()
		if dp < 120.0 and dp > 35.0 and float(player.sense_timer) <= 0.0:
			player.sense_timer = 0.6; sound.play("sense")
		if dp < 24.0:
			_damage_player(1, float(es.x)); enemy_shots.remove_at(i)
		elif float(es.life) <= 0.0:
			enemy_shots.remove_at(i)

func _step_boss(b: Dictionary, dt: float) -> void:
	b.phase = float(b.phase) + dt
	b.hurt_timer = maxf(0.0, float(b.hurt_timer) - dt)
	b.webbed = maxf(0.0, float(b.webbed) - dt)
	b.timer = float(b.timer) - dt
	var k: String = b.kind
	var cx: float = (float(b.arena_min) + float(b.arena_max)) * 0.5
	var dir := Vector2(float(player.x) - float(b.x), float(player.y) - float(b.y)).normalized()

	if k == "electro":
		b.x = cx + sin(float(b.phase) * 0.9) * 240.0
		b.y = (float(b.base_y) - 70.0 + sin(float(b.phase) * 2.1) * 45.0) if not b.shielded else (float(b.floor_y) - 34.0)
		if float(b.timer) <= 0.0:
			b.timer = 1.8
			enemy_shots.append({"x": b.x, "y": b.y, "vx": dir.x * 350.0, "vy": dir.y * 350.0, "r": 8.0, "color": CYAN, "life": 2.4})
			sound.play("zap")
	elif k == "sandman":
		b.x = cx + sin(float(b.phase) * 1.1) * 230.0
		b.y = float(b.floor_y) - 34.0
		if float(b.timer) <= 0.0:
			b.timer = 2.0
			enemy_shots.append({"x": b.x, "y": float(b.y) - 18.0, "vx": dir.x * 310.0, "vy": -80.0, "r": 10.0, "color": Color("d97706"), "life": 2.6})
	elif k == "mysterio":
		b.x = cx + sin(float(b.phase) * 1.35) * 250.0
		b.y = float(b.floor_y) - 36.0 + sin(float(b.phase) * 2.5) * 22.0
		if float(b.timer) <= 0.0:
			b.timer = 1.9
			enemy_shots.append({"x": b.x, "y": b.y, "vx": dir.x * 330.0, "vy": dir.y * 330.0, "r": 8.0, "color": Color("c026d3"), "life": 2.4})
			sound.play("zap")
	elif k == "vulture":
		# TRUE classic parabolic dive swoops: LOW in center (Jump-Kick zone!), HIGH at edges!
		b.x = cx + sin(float(b.phase) * 1.1) * 290.0
		b.y = 505.0 - pow(sin(float(b.phase) * 1.1), 2.0) * 215.0
	elif k == "hobgoblin":
		b.x = cx + sin(float(b.phase) * 0.95) * 270.0
		b.y = 340.0 + sin(float(b.phase) * 2.0) * 38.0
		if float(b.timer) <= 0.0:
			b.timer = 1.75
			enemy_shots.append({"kind": "pumpkin", "x": b.x, "y": float(b.y) + 18.0, "vx": dir.x * 260.0, "vy": -160.0, "r": 10.0, "color": Color("f97316"), "life": 3.0})
			sound.play("thwip", 0.7)
	else:
		# Doc Ock w/ 4 live IK steel tentacles!
		b.x = cx + sin(float(b.phase) * 0.8) * 250.0
		b.y = float(b.floor_y) - 96.0 + cos(float(b.phase) * 1.6) * 30.0
		if float(b.timer) <= 0.0:
			b.timer = 1.85
			enemy_shots.append({"x": b.x, "y": b.y, "vx": dir.x * 355.0, "vy": dir.y * 355.0, "r": 9.0, "color": Color("10b981"), "life": 2.5})
			sound.play("zap")
		for i in b.tentacles.size():
			var tt: Dictionary = b.tentacles[i]
			tt.phase = float(tt.phase) + dt * 2.4
			var near: bool = Vector2(float(player.x) - float(b.x), float(player.y) - float(b.y)).length() < 240.0 and i == 0
			tt.attack = near
			var tx: float = float(player.x) if near else (float(b.x) + float(tt.side) * (120.0 + sin(float(tt.phase)) * 38.0))
			var ty: float = float(player.y) if near else (float(b.floor_y) if int(tt.idx) % 2 == 0 else (float(b.y) - 55.0 + cos(float(tt.phase)) * 40.0))
			tt.tx = lerpf(float(tt.tx), tx, minf(1.0, dt * 6.5)); tt.ty = lerpf(float(tt.ty), ty, minf(1.0, dt * 6.5))

	# Contact check (flying swing kick OR melee attack hits boss!)
	if Vector2(float(player.x) - float(b.x), float(player.y) - float(b.y)).length() < 48.0 and float(player.hurt_timer) <= 0.0:
		if float(player.attack_timer) > 0.0 or float(player.speed_ms) > 19.0:
			if not b.shielded:
				_hit_boss(11, "SLAM!")
				player.vx = (1.0 if float(player.x) >= float(b.x) else -1.0) * 320.0; player.vy = -340.0
		else:
			_damage_player(1, float(b.x))

func _hit_boss(dmg: int, label: String) -> void:
	var b: Dictionary = world.boss
	if b.defeated: return
	if b.kind == "mysterio" and int(b.clones_left) > 0:
		b.clones_left = int(b.clones_left) - 1
		b.hurt_timer = 0.2; sound.play("explode"); _spawn_ring(b.x, b.y, Color("d946ef"), 42.0)
		_spawn_text(b.x, float(b.y) - 44, "POOF! ILLUSION!", GOLD, 18)
		# Teleport Mysterio to opposite side of arena!
		var mid_x: float = (float(b.arena_min) + float(b.arena_max)) * 0.5
		b.x = (float(b.arena_max) - 90.0) if float(b.x) < mid_x else (float(b.arena_min) + 90.0)
		b.phase = float(b.phase) + PI
		_spawn_ring(b.x, b.y, Color("22c55e"), 32.0)
		return
	b.hp = maxi(0, int(b.hp) - dmg); b.hurt_timer = 0.18
	hitstop = 0.045; screen_shake = 10.0; sound.play("hit")
	_spawn_ring(b.x, b.y, GOLD, 36.0); _spawn_text(b.x, float(b.y) - 44, label, GOLD, 20)
	bar_boss.value = b.hp
	if int(b.hp) <= 0:
		b.defeated = true; enemy_shots.clear(); _add_score(500); sound.play("boss_ko")
		_spawn_ring(b.x, b.y, Color.WHITE, 70.0)
		get_tree().create_timer(0.85).timeout.connect(func():
			if mode == "playing": _stage_clear()
		)

func _damage_player(squares: int, sx: float) -> void:
	if float(player.hurt_timer) > 0.0 or is_sandbox: return
	energy_squares = maxi(0, energy_squares - squares)
	_rebuild_energy_squares()
	player.hurt_timer = 1.05
	player.vx = (1.0 if float(player.x) >= sx else -1.0) * 260.0; player.vy = -220.0
	if player.web_attached: _release_swing(false)
	hitstop = 0.045; screen_shake = 11.0; sound.play("hurt")
	damage_flash.color.a = 0.45
	if energy_squares <= 0:
		_show_end(false)

func _stage_clear() -> void:
	_save_progress(mini(5, current_stage + 1))
	if current_stage >= 5:
		mode = "ending_jail"; hud_root.visible = false; jail_panel.visible = true
	else:
		_show_end(true)

func _show_end(victory: bool) -> void:
	mode = "end"; hud_root.visible = false; end_panel.visible = true
	sound.update_continuous(0.0, 0.0, false, false)
	for c in btn_end_primary.pressed.get_connections():
		btn_end_primary.pressed.disconnect(c.callable)
	if not victory:
		lbl_end_title.text = "KNOCKED OUT!"
		lbl_end_sub.text = "Try again and beat %s!" % world.meta.boss_name
		btn_end_primary.text = "RETRY STAGE ↺"
		btn_end_primary.pressed.connect(func(): energy_squares = max_energy_squares; _start_stage(current_stage, false))
	else:
		lbl_end_title.text = "%s DEFEATED!" % world.meta.boss_name
		lbl_end_sub.text = "Score: %d • Web Shots Carried: %d" % [score, web_shots]
		btn_end_primary.text = "STAGE %d ▶" % (current_stage + 2)
		btn_end_primary.pressed.connect(func(): _start_stage(current_stage + 1, true))

func _spawn_ring(x: float, y: float, col: Color, sz: float) -> void:
	particles.append({"x": x, "y": y, "size": sz, "color": col, "shape": "ring", "life": 0.34, "max_life": 0.34})

func _spawn_text(x: float, y: float, txt: String, col: Color, sz: int = 18) -> void:
	floating_texts.append({"x": x, "y": y, "vy": -55.0, "text": txt, "color": col, "size": sz, "life": 0.78})

func _process(dt: float) -> void:
	if screen_shake > 0.0: screen_shake = maxf(0.0, screen_shake - dt * 26.0)
	if damage_flash.color.a > 0.0: damage_flash.color.a = maxf(0.0, damage_flash.color.a - dt * 2.0)

	var g_px: float = PhysicsCore.BASE_GRAVITY_M * PhysicsCore.PX_PER_M * float(tuning.gravity_scale)
	var w_px: float = float(tuning.wind_ms) * PhysicsCore.PX_PER_M
	for i in range(trailing_ropes.size() - 1, -1, -1):
		trailing_ropes[i].fade = float(trailing_ropes[i].fade) - dt * 1.4
		trailing_ropes[i].step(dt, 0, 0, 0, 0, g_px, w_px, 0.0, 10.0)
		if float(trailing_ropes[i].fade) <= 0.0: trailing_ropes.remove_at(i)
	for i in range(particles.size() - 1, -1, -1):
		particles[i].life = float(particles[i].life) - dt
		if float(particles[i].life) <= 0.0: particles.remove_at(i)
	for i in range(floating_texts.size() - 1, -1, -1):
		floating_texts[i].y = float(floating_texts[i].y) + float(floating_texts[i].vy) * dt
		floating_texts[i].life = float(floating_texts[i].life) - dt
		if float(floating_texts[i].life) <= 0.0: floating_texts.remove_at(i)

	if mode == "playing":
		lbl_score.text = "PTS %d" % score
		lbl_web.text = "WEB: %s" % ("∞" if is_sandbox else str(web_shots))
		var items: Array[String] = []
		if inventory.key: items.append("KEY")
		if inventory.tnt: items.append("TNT")
		if inventory.detonator: items.append("DET")
		if inventory.goggles: items.append("GOGGLES")
		lbl_items.text = " • ".join(items)
		sound.update_continuous(player.speed_ms, player.web_tension_n, player.web_attached and player.web_taut, true)
		if show_telemetry:
			lbl_tele_stats.text = "Speed: %.1f m/s\nTension: %d N\nG-Force: %.1f G\nAngle: %d°\nKE: %.0f J | PE: %.0f J" % [
				player.speed_ms, int(player.web_tension_n), player.g_force, int(player.web_angle_deg), player.kinetic_e, player.potential_e
			]

	renderer.game_state = {
		"world": world, "player": player, "cam": cam, "time": sim_time,
		"wind_ms": tuning.wind_ms, "screen_shake": screen_shake,
		"has_goggles": inventory.goggles,
		"aim_anchor": aim_anchor if mode == "playing" else {},
		"particles": particles, "floating_texts": floating_texts,
		"web_bolts": web_bolts, "enemy_shots": enemy_shots, "trailing_ropes": trailing_ropes,
	}
	renderer.queue_redraw()

func _load_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			var data: Variant = JSON.parse_string(f.get_as_text())
			if typeof(data) == TYPE_DICTIONARY:
				unlocked_stage = clampi(int(data.get("unlocked", 0)), 0, 5)

func _save_progress(st: int) -> void:
	unlocked_stage = maxi(unlocked_stage, mini(5, st))
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"unlocked": unlocked_stage}))

func _refresh_menu() -> void:
	btn_continue.visible = unlocked_stage > 0
	btn_continue.text = "↺ STAGE %d" % (unlocked_stage + 1)
