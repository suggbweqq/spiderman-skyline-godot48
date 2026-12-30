extends Node2D

## Spider-Man: Shattered Skyline — Godot 4.8 (ARM64 Android 12–17)
## Main controller managing fixed-timestep 120Hz real physics, full 4-chapter story,
## comic cutscenes, Doctor Octopus boss fight, Free Swing Lab telemetry/sliders,
## multi-touch Android controls, and edge-to-edge safe area insets.

const SAVE_PATH := "user://save.json"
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

# Mode & State
var mode: String = "menu" # menu, cutscene, playing, paused, end
var is_sandbox: bool = false
var current_chapter: int = 0
var unlocked_chapter: int = 0
var tuning: Dictionary = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": 0.0, "web_elasticity": 0.14}
var tod: String = "dusk"
var show_telemetry: bool = false

var world: Dictionary = {}
var player: Dictionary = {}
var cam: Dictionary = {"x": 200.0, "y": 420.0, "zoom": 0.94}
var sim_time: float = 0.0
var hitstop: float = 0.0
var screen_shake: float = 0.0
var lightning_flash: float = 0.0
var lightning_timer: float = 4.2

var particles: Array = []
var floating_texts: Array = []
var web_bolts: Array = []
var enemy_shots: Array = []
var debris: Array = []
var trailing_ropes: Array = []
var aim_anchor: Dictionary = {}

# Stats
var max_speed_ms: float = 0.0
var max_tension_n: float = 0.0
var flow_score: int = 0
var apex_count: int = 0

# Input state
var joy_active := false
var joy_touch_idx := -1
var joy_center := Vector2.ZERO
var joy_vec := Vector2.ZERO
var btn_swing := false
var swing_held_prev := false
var sky_touch_idx := -1
var sky_touch_world := Vector2.ZERO

# Cutscenes & Radio
var cs_queue: Array = []
var cs_idx: int = 0
var cs_callback: Callable
var radio_timer: float = 0.0

# UI References
var menu_panel: Control
var btn_continue: Button
var chap_buttons: Array[Button] = []
var hud_root: Control
var lbl_chapter: Label
var lbl_hp: Label
var bar_hp: ProgressBar
var bar_web: ProgressBar
var lbl_objective: Label
var boss_box: Control
var bar_boss: ProgressBar
var lbl_boss_phase: Label
var radio_box: Control
var lbl_radio_speaker: Label
var lbl_radio_text: Label
var tele_box: Control
var lbl_tele_state: Label
var lbl_tele_stats: Label
var sandbox_sliders: Control
var joy_knob: Panel
var joy_base: Panel
var touch_root: Control
var cs_panel: Control
var lbl_cs_header: Label
var lbl_cs_sfx: Label
var lbl_cs_speaker: Label
var lbl_cs_text: Label
var btn_cs_next: Button
var pause_panel: Control
var end_panel: Control
var lbl_end_title: Label
var lbl_end_sub: Label
var lbl_end_stats: Label
var btn_end_primary: Button
var btn_mute: Button
var btn_tele: Button
var damage_flash: ColorRect

func _ready() -> void:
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

	world = LevelData.build_chapter(0)
	player = _create_player(world.spawn.x, world.spawn.y)
	cam = {"x": player.x + 120.0, "y": player.y - 30.0, "zoom": 0.85}
	_refresh_menu()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if mode == "playing":
			_toggle_pause(true)
		elif mode == "paused":
			_toggle_pause(false)
		elif mode == "menu":
			get_tree().quit()

func _apply_safe_area() -> void:
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var win_sz := DisplayServer.window_get_size()
		if win_sz.x > 0 and safe.size.x > 0:
			var pad_l := maxf(12.0, float(safe.position.x) * 0.5)
			var pad_r := maxf(12.0, float(win_sz.x - safe.end.x) * 0.5)
			hud_root.offset_left = pad_l
			hud_root.offset_right = -pad_r

func _comic_style(bg: Color, border_col: Color = INK, border: int = 3, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border_col
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.shadow_color = INK
	s.shadow_size = 0
	s.shadow_offset = Vector2(3, 3)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

func _make_comic_btn(text: String, bg: Color, fg: Color = Color.WHITE, font_size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_stylebox_override("normal", _comic_style(bg))
	b.add_theme_stylebox_override("hover", _comic_style(bg.lightened(0.1)))
	b.add_theme_stylebox_override("pressed", _comic_style(bg.darkened(0.15)))
	return b

func _build_ui() -> void:
	# --- MAIN MENU ---
	menu_panel = CenterContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(menu_panel)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(470, 0)
	card.add_theme_stylebox_override("panel", _comic_style(PAPER, INK, 4, 8))
	menu_panel.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var badge := Label.new()
	badge.text = "GODOT 4.8 • ARM64 ANDROID 12–17 • PHYSICS EDITION"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", CRIMSON)
	vbox.add_child(badge)

	var title := Label.new()
	title.text = "SPIDER-MAN\nSHATTERED SKYLINE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", CRIMSON)
	title.add_theme_color_override("font_outline_color", INK)
	title.add_theme_constant_override("outline_size", 6)
	vbox.add_child(title)

	var tag := Label.new()
	tag.text = "Real pendulum tension, catenary webs, 2-bone IK climbing & 4-chapter story vs Doctor Octopus."
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.add_theme_font_size_override("font_size", 13)
	tag.add_theme_color_override("font_color", NAVY)
	vbox.add_child(tag)

	var btn_play := _make_comic_btn("▶  START STORY", CRIMSON, Color.WHITE, 18)
	btn_play.pressed.connect(func(): _start_chapter(0, true))
	vbox.add_child(btn_play)

	btn_continue = _make_comic_btn("↺  CONTINUE", GOLD, INK, 16)
	btn_continue.pressed.connect(func(): _start_chapter(unlocked_chapter, true))
	vbox.add_child(btn_continue)

	var btn_free := _make_comic_btn("✦  FREE SWING LAB", NAVY, Color.WHITE, 16)
	btn_free.pressed.connect(func(): _start_sandbox())
	vbox.add_child(btn_free)

	var chap_row := HBoxContainer.new()
	chap_row.add_theme_constant_override("separation", 6)
	chap_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(chap_row)
	for i in 4:
		var m: Dictionary = LevelData.CHAPTER_META[i]
		var cb := _make_comic_btn("%s\n%s" % [m.code, m.short], Color.WHITE, INK, 11)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ci := i
		cb.pressed.connect(func():
			if ci <= unlocked_chapter:
				_start_chapter(ci, true)
			else:
				sound.play("snap")
		)
		chap_row.add_child(cb)
		chap_buttons.append(cb)

	# --- HUD ---
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.visible = false
	ui_root.add_child(hud_root)

	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 12; top_bar.offset_top = 10; top_bar.offset_right = -12
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(top_bar)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 5)
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(left_col)

	var stat_card := PanelContainer.new()
	stat_card.custom_minimum_size = Vector2(210, 0)
	stat_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stat_card.add_theme_stylebox_override("panel", _comic_style(PAPER, INK, 3, 4))
	left_col.add_child(stat_card)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	stat_card.add_child(sv)

	var lr := HBoxContainer.new()
	sv.add_child(lr)
	lbl_chapter = Label.new()
	lbl_chapter.text = "CH 1 • THWIP!"
	lbl_chapter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_chapter.add_theme_font_size_override("font_size", 11)
	lbl_chapter.add_theme_color_override("font_color", INK)
	lr.add_child(lbl_chapter)
	lbl_hp = Label.new()
	lbl_hp.text = "100"
	lbl_hp.add_theme_font_size_override("font_size", 11)
	lbl_hp.add_theme_color_override("font_color", CRIMSON)
	lr.add_child(lbl_hp)

	bar_hp = ProgressBar.new()
	bar_hp.custom_minimum_size = Vector2(180, 10)
	bar_hp.show_percentage = false
	bar_hp.add_theme_stylebox_override("background", _comic_style(Color("1e293b"), INK, 2, 2))
	bar_hp.add_theme_stylebox_override("fill", _comic_style(CRIMSON, INK, 0, 1))
	sv.add_child(bar_hp)

	bar_web = ProgressBar.new()
	bar_web.custom_minimum_size = Vector2(180, 7)
	bar_web.show_percentage = false
	bar_web.add_theme_stylebox_override("background", _comic_style(Color("1e293b"), INK, 1, 2))
	bar_web.add_theme_stylebox_override("fill", _comic_style(CYAN, INK, 0, 1))
	sv.add_child(bar_web)

	var obj_panel := PanelContainer.new()
	obj_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	obj_panel.add_theme_stylebox_override("panel", _comic_style(Color(0.06, 0.06, 0.1, 0.88), CRIMSON, 2, 4))
	left_col.add_child(obj_panel)
	lbl_objective = Label.new()
	lbl_objective.add_theme_font_size_override("font_size", 12)
	lbl_objective.add_theme_color_override("font_color", GOLD)
	obj_panel.add_child(lbl_objective)

	var right_btns := HBoxContainer.new()
	right_btns.add_theme_constant_override("separation", 6)
	right_btns.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_bar.add_child(right_btns)

	btn_tele = _make_comic_btn("Hz", PAPER, INK, 14)
	btn_tele.custom_minimum_size = Vector2(44, 40)
	btn_tele.pressed.connect(func():
		show_telemetry = not show_telemetry
		tele_box.visible = show_telemetry
	)
	right_btns.add_child(btn_tele)

	btn_mute = _make_comic_btn("SFX", PAPER, INK, 12)
	btn_mute.custom_minimum_size = Vector2(48, 40)
	btn_mute.pressed.connect(func():
		sound.set_muted(not sound.muted)
		btn_mute.text = "OFF" if sound.muted else "SFX"
	)
	right_btns.add_child(btn_mute)

	var btn_pause := _make_comic_btn("II", PAPER, INK, 14)
	btn_pause.custom_minimum_size = Vector2(42, 40)
	btn_pause.pressed.connect(func(): _toggle_pause(true))
	right_btns.add_child(btn_pause)

	# Boss bar
	boss_box = PanelContainer.new()
	boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_box.offset_left = -165; boss_box.offset_right = 165; boss_box.offset_top = 12
	boss_box.add_theme_stylebox_override("panel", _comic_style(Color(0.06, 0.06, 0.1, 0.92), GOLD, 3, 4))
	boss_box.visible = false
	hud_root.add_child(boss_box)
	var bv := VBoxContainer.new()
	boss_box.add_child(bv)
	lbl_boss_phase = Label.new()
	lbl_boss_phase.text = "DOCTOR OCTOPUS • PHASE 1"
	lbl_boss_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_boss_phase.add_theme_font_size_override("font_size", 11)
	lbl_boss_phase.add_theme_color_override("font_color", GOLD)
	bv.add_child(lbl_boss_phase)
	bar_boss = ProgressBar.new()
	bar_boss.custom_minimum_size = Vector2(280, 12)
	bar_boss.show_percentage = false
	bar_boss.add_theme_stylebox_override("background", _comic_style(Color("1e293b"), Color.WHITE, 2, 2))
	bar_boss.add_theme_stylebox_override("fill", _comic_style(Color("22c55e"), INK, 0, 1))
	bv.add_child(bar_boss)

	# Radio Banner
	radio_box = PanelContainer.new()
	radio_box.offset_left = 14; radio_box.offset_top = 112; radio_box.custom_minimum_size = Vector2(320, 0)
	radio_box.add_theme_stylebox_override("panel", _comic_style(PAPER, INK, 3, 5))
	radio_box.visible = false
	hud_root.add_child(radio_box)
	var rv := VBoxContainer.new()
	radio_box.add_child(rv)
	lbl_radio_speaker = Label.new()
	lbl_radio_speaker.add_theme_font_size_override("font_size", 10)
	lbl_radio_speaker.add_theme_color_override("font_color", CRIMSON)
	rv.add_child(lbl_radio_speaker)
	lbl_radio_text = Label.new()
	lbl_radio_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_radio_text.custom_minimum_size = Vector2(300, 0)
	lbl_radio_text.add_theme_font_size_override("font_size", 12)
	lbl_radio_text.add_theme_color_override("font_color", INK)
	rv.add_child(lbl_radio_text)

	# Physics Telemetry Panel + Sandbox Sliders
	tele_box = PanelContainer.new()
	tele_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tele_box.offset_left = -222; tele_box.offset_right = -12; tele_box.offset_top = 58
	tele_box.add_theme_stylebox_override("panel", _comic_style(Color(0.04, 0.07, 0.14, 0.90), CYAN, 2, 4))
	tele_box.visible = false
	hud_root.add_child(tele_box)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tele_box.add_child(tv)
	lbl_tele_state = Label.new()
	lbl_tele_state.text = "PHYSICS TELEMETRY"
	lbl_tele_state.add_theme_font_size_override("font_size", 11)
	lbl_tele_state.add_theme_color_override("font_color", CYAN)
	tv.add_child(lbl_tele_state)
	lbl_tele_stats = Label.new()
	lbl_tele_stats.add_theme_font_size_override("font_size", 11)
	lbl_tele_stats.add_theme_color_override("font_color", Color.WHITE)
	tv.add_child(lbl_tele_stats)

	sandbox_sliders = VBoxContainer.new()
	sandbox_sliders.add_theme_constant_override("separation", 2)
	sandbox_sliders.visible = false
	tv.add_child(sandbox_sliders)
	_add_slider("Gravity", "gravity_scale", 0.4, 1.8, 0.05)
	_add_slider("Drag", "drag_scale", 0.2, 2.5, 0.1)
	_add_slider("Wind m/s", "wind_ms", -12.0, 12.0, 1.0)
	_add_slider("Elasticity", "web_elasticity", 0.02, 0.6, 0.02)

	var tod_row := HBoxContainer.new()
	tod_row.add_theme_constant_override("separation", 3)
	sandbox_sliders.add_child(tod_row)
	for td in ["dusk", "sunset", "storm", "dawn"]:
		var tb := _make_comic_btn(td.capitalize(), Color("1e293b"), Color.WHITE, 9)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var td_cap: String = td
		tb.pressed.connect(func(): tod = td_cap)
		tod_row.add_child(tb)

	# Touch Controls (Joystick + 4 Action Buttons)
	touch_root = Control.new()
	touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(touch_root)

	joy_base = Panel.new()
	joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joy_base.offset_left = 24; joy_base.offset_top = -152; joy_base.offset_right = 144; joy_base.offset_bottom = -32
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.add_theme_stylebox_override("panel", _comic_style(Color(0.05, 0.06, 0.1, 0.45), Color(1, 1, 1, 0.72), 3, 60))
	touch_root.add_child(joy_base)

	joy_knob = Panel.new()
	joy_knob.size = Vector2(48, 48)
	joy_knob.position = Vector2(36, 36)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_knob.add_theme_stylebox_override("panel", _comic_style(CRIMSON, Color.WHITE, 3, 24))
	joy_base.add_child(joy_knob)

	var b_swing := _make_comic_btn("SWING", CRIMSON, Color.WHITE, 14)
	b_swing.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_swing.offset_left = -108; b_swing.offset_top = -108; b_swing.offset_right = -20; b_swing.offset_bottom = -20
	b_swing.button_down.connect(func(): btn_swing = true)
	b_swing.button_up.connect(func(): btn_swing = false)
	touch_root.add_child(b_swing)

	var b_jump := _make_comic_btn("JUMP", Color("2563eb"), Color.WHITE, 12)
	b_jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_jump.offset_left = -194; b_jump.offset_top = -92; b_jump.offset_right = -120; b_jump.offset_bottom = -26
	b_jump.button_down.connect(func(): _trigger_jump())
	touch_root.add_child(b_jump)

	var b_zip := _make_comic_btn("ZIP", GOLD, INK, 12)
	b_zip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_zip.offset_left = -98; b_zip.offset_top = -182; b_zip.offset_right = -30; b_zip.offset_bottom = -118
	b_zip.button_down.connect(func(): _trigger_zip())
	touch_root.add_child(b_zip)

	var b_web := _make_comic_btn("WEB", Color("e2e8f0"), INK, 12)
	b_web.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_web.offset_left = -186; b_web.offset_top = -172; b_web.offset_right = -118; b_web.offset_bottom = -108
	b_web.button_down.connect(func(): _trigger_web_shot())
	touch_root.add_child(b_web)

	# --- COMIC CUTSCENE MODAL ---
	cs_panel = CenterContainer.new()
	cs_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	cs_panel.visible = false
	ui_root.add_child(cs_panel)
	var cc := PanelContainer.new()
	cc.custom_minimum_size = Vector2(560, 0)
	cc.add_theme_stylebox_override("panel", _comic_style(PAPER, INK, 5, 8))
	cs_panel.add_child(cc)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	cc.add_child(cv)
	var ch := HBoxContainer.new()
	cv.add_child(ch)
	lbl_cs_header = Label.new()
	lbl_cs_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_cs_header.add_theme_font_size_override("font_size", 12)
	lbl_cs_header.add_theme_color_override("font_color", NAVY)
	ch.add_child(lbl_cs_header)
	lbl_cs_sfx = Label.new()
	lbl_cs_sfx.add_theme_font_size_override("font_size", 22)
	lbl_cs_sfx.add_theme_color_override("font_color", CRIMSON)
	ch.add_child(lbl_cs_sfx)
	lbl_cs_speaker = Label.new()
	lbl_cs_speaker.add_theme_font_size_override("font_size", 14)
	lbl_cs_speaker.add_theme_color_override("font_color", CRIMSON)
	cv.add_child(lbl_cs_speaker)
	lbl_cs_text = Label.new()
	lbl_cs_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_cs_text.custom_minimum_size = Vector2(520, 88)
	lbl_cs_text.add_theme_font_size_override("font_size", 17)
	lbl_cs_text.add_theme_color_override("font_color", INK)
	cv.add_child(lbl_cs_text)
	var cf := HBoxContainer.new()
	cf.add_theme_constant_override("separation", 10)
	cv.add_child(cf)
	var b_skip := _make_comic_btn("SKIP", Color("e2e8f0"), INK, 14)
	b_skip.pressed.connect(func(): _finish_cutscene())
	cf.add_child(b_skip)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cf.add_child(sp)
	btn_cs_next = _make_comic_btn("NEXT ▶", CRIMSON, Color.WHITE, 14)
	btn_cs_next.pressed.connect(func(): _advance_cutscene())
	cf.add_child(btn_cs_next)

	# --- PAUSE MODAL ---
	pause_panel = CenterContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.visible = false
	ui_root.add_child(pause_panel)
	var pc := PanelContainer.new(); pc.custom_minimum_size = Vector2(310, 0)
	pc.add_theme_stylebox_override("panel", _comic_style(PAPER, INK, 4, 8))
	pause_panel.add_child(pc)
	var pv := VBoxContainer.new(); pv.add_theme_constant_override("separation", 8); pc.add_child(pv)
	var pt := Label.new(); pt.text = "PAUSED"; pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pt.add_theme_font_size_override("font_size", 26); pt.add_theme_color_override("font_color", NAVY); pv.add_child(pt)
	var b_res := _make_comic_btn("RESUME", CRIMSON); b_res.pressed.connect(func(): _toggle_pause(false)); pv.add_child(b_res)
	var b_rst := _make_comic_btn("RESTART", NAVY); b_rst.pressed.connect(func():
		pause_panel.visible = false
		if is_sandbox: _start_sandbox()
		else: _start_chapter(current_chapter, false)
	); pv.add_child(b_rst)
	var b_mm := _make_comic_btn("MAIN MENU", Color("e2e8f0"), INK); b_mm.pressed.connect(func(): _go_menu()); pv.add_child(b_mm)

	# --- END MODAL ---
	end_panel = CenterContainer.new()
	end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_panel.visible = false
	ui_root.add_child(end_panel)
	var ec := PanelContainer.new(); ec.custom_minimum_size = Vector2(380, 0)
	ec.add_theme_stylebox_override("panel", _comic_style(PAPER, INK, 4, 8))
	end_panel.add_child(ec)
	var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 8); ec.add_child(ev)
	lbl_end_title = Label.new(); lbl_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_end_title.add_theme_font_size_override("font_size", 26); lbl_end_title.add_theme_color_override("font_color", CRIMSON); ev.add_child(lbl_end_title)
	lbl_end_sub = Label.new(); lbl_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_end_sub.add_theme_font_size_override("font_size", 14); lbl_end_sub.add_theme_color_override("font_color", NAVY); ev.add_child(lbl_end_sub)
	lbl_end_stats = Label.new(); lbl_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_end_stats.add_theme_font_size_override("font_size", 13); lbl_end_stats.add_theme_color_override("font_color", INK); ev.add_child(lbl_end_stats)
	btn_end_primary = _make_comic_btn("NEXT ▶", CRIMSON); ev.add_child(btn_end_primary)
	var b_emm := _make_comic_btn("MAIN MENU", NAVY); b_emm.pressed.connect(func(): _go_menu()); ev.add_child(b_emm)

func _add_slider(label_text: String, key: String, mn: float, mx: float, step: float) -> void:
	var lbl := Label.new()
	lbl.text = "%s: %.2f" % [label_text, tuning[key]]
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", GOLD)
	sandbox_sliders.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = mn; sl.max_value = mx; sl.step = step; sl.value = tuning[key]
	sl.value_changed.connect(func(v: float):
		tuning[key] = v
		lbl.text = "%s: %.2f" % [label_text, v]
	)
	sandbox_sliders.add_child(sl)

# --- INPUT EVENTS (MULTI-TOUCH + DIRECT SKY TAP!) ---
func _unhandled_input(event: InputEvent) -> void:
	if mode == "playing":
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_SPACE: _trigger_jump()
				KEY_E: _trigger_zip()
				KEY_F: _trigger_web_shot()
				KEY_P, KEY_ESCAPE: _toggle_pause(true)
		elif event is InputEventScreenTouch:
			var vp_sz := get_viewport_rect().size
			if event.pressed:
				var jrect := joy_base.get_global_rect().grow(24.0)
				if jrect.has_point(event.position) and not joy_active:
					joy_active = true
					joy_touch_idx = event.index
					joy_center = jrect.get_center()
					_update_joy(event.position)
				elif event.position.x < vp_sz.x * 0.72 and event.position.y > 70.0 and sky_touch_idx == -1:
					sky_touch_idx = event.index
					sky_touch_world = _screen_to_world(event.position)
			else:
				if event.index == joy_touch_idx:
					joy_active = false; joy_touch_idx = -1; joy_vec = Vector2.ZERO
					joy_knob.position = Vector2(36, 36)
				elif event.index == sky_touch_idx:
					sky_touch_idx = -1
		elif event is InputEventScreenDrag:
			if event.index == joy_touch_idx:
				_update_joy(event.position)
			elif event.index == sky_touch_idx:
				sky_touch_world = _screen_to_world(event.position)
		elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
			if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				var wp := _screen_to_world(event.position)
				_trigger_zip(wp)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					sky_touch_idx = 99
					sky_touch_world = _screen_to_world(event.position)
				elif sky_touch_idx == 99:
					sky_touch_idx = -1
	elif mode == "cutscene" and event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER]:
		_advance_cutscene()

func _update_joy(pos: Vector2) -> void:
	var d := pos - joy_center
	var max_r := 38.0
	if d.length() > max_r:
		d = d.normalized() * max_r
	joy_vec = d / max_r
	joy_knob.position = Vector2(36, 36) + d

func _screen_to_world(sp: Vector2) -> Vector2:
	var sz := get_viewport_rect().size
	return (sp - sz * 0.5) / float(cam.zoom) + Vector2(cam.x, cam.y)

# --- GAME STATE & CHAPTER FLOW ---
func _create_player(x: float, y: float) -> Dictionary:
	return {
		"x": x, "y": y, "w": 22.0, "h": 40.0, "vx": 0.0, "vy": 0.0,
		"hp": 100.0, "max_hp": 100.0, "web_ammo": 100.0, "facing": 1,
		"grounded": false, "wall_side": 0, "perching": false,
		"coyote_timer": 0.0, "wall_jump_lock": 0.0, "wall_run_timer": 0.0, "vault_timer": 0.0,
		"zip_timer": 0.0, "zip_tx": 0.0, "zip_ty": 0.0, "zip_cooldown": 0.0, "shot_cooldown": 0.0,
		"hurt_timer": 0.0, "sense_timer": 0.0, "climb_phase": 0.0, "run_phase": 0.0,
		"body_angle": 0.0, "flip_spin": 0.0, "speed_ms": 0.0, "g_force": 1.0,
		"altitude_m": 0.0, "kinetic_e": 0.0, "potential_e": 0.0,
		"web_attached": false, "web_ax": 0.0, "web_ay": 0.0, "web_length": 200.0,
		"web_taut": false, "web_was_taut": false, "web_tension_n": 0.0, "web_angle_deg": 0.0,
		"web_rope": PhysicsCore.VerletRope.new(14),
	}

func _reset_entities() -> void:
	player = _create_player(world.spawn.x, world.spawn.y)
	cam = {"x": player.x + 150.0, "y": player.y - 40.0, "zoom": 0.92}
	particles.clear(); floating_texts.clear(); web_bolts.clear(); enemy_shots.clear(); debris.clear(); trailing_ropes.clear()
	max_speed_ms = 0.0; max_tension_n = 0.0; flow_score = 0; apex_count = 0
	swing_held_prev = false; btn_swing = false; sky_touch_idx = -1
	screen_shake = 0.0; lightning_flash = 0.0; radio_box.visible = false

func _start_chapter(idx: int, play_intro: bool) -> void:
	is_sandbox = false
	current_chapter = idx
	world = LevelData.build_chapter(idx)
	tod = world.meta.tod
	tuning = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": world.meta.wind_ms, "web_elasticity": 0.14}
	_reset_entities()
	menu_panel.visible = false; end_panel.visible = false; pause_panel.visible = false
	sandbox_sliders.visible = false
	lbl_chapter.text = "%s • %s" % [world.meta.code, world.meta.short]
	boss_box.visible = not world.boss.is_empty()
	_update_objective()
	if play_intro and idx < LevelData.INTRO_CUTSCENES.size():
		_play_cutscene(LevelData.INTRO_CUTSCENES[idx], "%s • %s" % [world.meta.code, world.meta.location], func():
			mode = "playing"; hud_root.visible = true
		)
	else:
		mode = "playing"; hud_root.visible = true

func _start_sandbox() -> void:
	is_sandbox = true
	world = LevelData.create_sandbox_world()
	tod = "dusk"
	tuning = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": 0.0, "web_elasticity": 0.14}
	_reset_entities()
	menu_panel.visible = false; end_panel.visible = false; pause_panel.visible = false; boss_box.visible = false
	hud_root.visible = true
	lbl_chapter.text = "FREE SWING LAB"
	lbl_objective.text = world.meta.objective
	show_telemetry = true; tele_box.visible = true; sandbox_sliders.visible = true
	mode = "playing"

func _go_menu() -> void:
	mode = "menu"
	world = LevelData.build_chapter(0)
	tod = "dusk"
	tuning = {"gravity_scale": 1.0, "drag_scale": 1.0, "wind_ms": 0.0, "web_elasticity": 0.14}
	_reset_entities()
	hud_root.visible = false; pause_panel.visible = false; end_panel.visible = false; cs_panel.visible = false
	menu_panel.visible = true
	sound.update_continuous(0.0, 0.0, false, false)
	_refresh_menu()

func _toggle_pause(p: bool) -> void:
	if mode != "playing" and mode != "paused":
		return
	mode = "paused" if p else "playing"
	pause_panel.visible = p
	if p:
		sound.update_continuous(0.0, 0.0, false, false)

func _play_cutscene(panels: Array, header: String, on_done: Callable) -> void:
	mode = "cutscene"
	cs_queue = panels; cs_idx = 0; cs_callback = on_done
	hud_root.visible = false; cs_panel.visible = true
	lbl_cs_header.text = header
	_show_cs_panel(0)

func _show_cs_panel(idx: int) -> void:
	var p: Dictionary = cs_queue[idx]
	lbl_cs_speaker.text = p.speaker
	lbl_cs_sfx.text = p.sfx
	lbl_cs_text.text = p.text
	btn_cs_next.text = "PLAY ▶" if idx == cs_queue.size() - 1 else "NEXT ▶"
	sound.play("blip")

func _advance_cutscene() -> void:
	cs_idx += 1
	if cs_idx >= cs_queue.size():
		_finish_cutscene()
	else:
		_show_cs_panel(cs_idx)

func _finish_cutscene() -> void:
	cs_panel.visible = false
	if cs_callback.is_valid():
		cs_callback.call()

func _show_radio(speaker: String, text: String) -> void:
	lbl_radio_speaker.text = speaker
	lbl_radio_text.text = text
	radio_box.visible = true
	radio_timer = 4.6

# --- ACTIONS ---
func _trigger_jump() -> void:
	if mode != "playing": return
	if player.web_attached:
		_release_swing(true); return
	if player.wall_side != 0 and not player.grounded:
		player.vx = -float(player.wall_side) * 390.0
		player.vy = -530.0
		player.wall_side = 0; player.wall_jump_lock = 0.18; player.wall_run_timer = 0.0
		player.flip_spin = -float(player.facing) * 9.0
		sound.play("jump_wall")
		_spawn_text(player.x, player.y - 24, "VAULT!", CYAN, 16)
	elif player.grounded or player.coyote_timer > 0.0:
		player.vy = -540.0; player.grounded = false; player.coyote_timer = 0.0
		player.flip_spin = float(player.facing) * (7.5 if absf(player.vx) > 200.0 else 0.0)
		sound.play("jump")

func _attach_swing(wx: float, wy: float, explicit: bool) -> void:
	var a := PhysicsCore.find_best_swing_anchor(player, world.buildings, world.anchors, wx, wy, explicit)
	if a.is_empty(): return
	var d := Vector2(a.x - player.x, a.y - player.y).length()
	player.web_attached = true
	player.web_ax = a.x; player.web_ay = a.y
	player.web_length = clampf(d * 0.96, 85.0, 480.0)
	player.web_was_taut = false; player.wall_side = 0; player.wall_run_timer = 0.0; player.zip_timer = 0.0
	var hand := PhysicsCore.get_shooting_hand_offset(player)
	player.web_rope.init_straight(a.x, a.y, player.x + hand.x, player.y + hand.y, player.web_length)
	sound.play("thwip", randf_range(0.95, 1.09))
	_spawn_text(player.x + player.facing * 24, player.y - 22, "THWIP!", Color.WHITE, 16)

func _release_swing(with_boost: bool) -> void:
	if not player.web_attached: return
	trailing_ropes.append(player.web_rope.clone_detached())
	if trailing_ropes.size() > 4:
		trailing_ropes.pop_front()
	var spd := Vector2(player.vx, player.vy).length()
	var sweet: bool = player.web_taut and spd > 420.0 and player.web_angle_deg > -25.0 and player.web_angle_deg < 58.0 and player.vy < 140.0
	if sweet or with_boost:
		player.vx *= (1.15 if sweet else 1.06)
		player.vy = minf(player.vy - (145.0 if sweet else 95.0), -260.0)
		player.flip_spin = (1.0 if player.vx >= 0.0 else -1.0) * 11.5
		sound.play("boost_apex" if sweet else "boost_ok")
		if sweet:
			apex_count += 1; flow_score += 250; screen_shake = maxf(screen_shake, 5.0)
			_spawn_text(player.x, player.y - 34, "APEX RELEASE!", GOLD, 19)
			_spawn_ring(player.x, player.y, GOLD, 28.0)
	else:
		flow_score += int(spd * 0.08)
	player.web_attached = false; player.web_taut = false; player.web_tension_n = 0.0

func _trigger_zip(explicit_target: Variant = null) -> void:
	if mode != "playing" or player.zip_cooldown > 0.0 or player.web_ammo < 10.0: return
	var target := Vector2.ZERO
	if explicit_target != null:
		target = explicit_target
	elif not world.boss.is_empty() and world.boss.hp > 0 and world.boss.stun_timer > 0.0:
		target = Vector2(world.boss.x, world.boss.y)
	else:
		var found := false
		for d in world.drones:
			if d.alive and Vector2(d.x - player.x, d.y - player.y).length() < 420.0:
				target = Vector2(d.x, d.y); found = true; break
		if not found:
			var a := PhysicsCore.find_best_swing_anchor(player, world.buildings, world.anchors, 0.0, 0.0, false)
			target = Vector2(a.x, a.y) if not a.is_empty() else Vector2(player.x + player.facing * 260.0, player.y - 110.0)
	if player.web_attached: _release_swing(false)
	player.zip_tx = target.x; player.zip_ty = target.y
	player.zip_timer = 0.34; player.zip_cooldown = 0.48; player.web_ammo = maxf(0.0, player.web_ammo - 10.0)
	player.facing = 1 if target.x >= player.x else -1
	sound.play("zip")
	_spawn_text(player.x, player.y - 24, "ZIP!", CYAN, 17)

func _trigger_web_shot() -> void:
	if mode != "playing" or player.shot_cooldown > 0.0 or player.web_ammo < 8.0: return
	var tx: float = player.x + player.facing * 360.0
	var ty: float = player.y - 10.0
	var best := 540.0
	if not world.boss.is_empty() and world.boss.hp > 0:
		var bd := Vector2(world.boss.x - player.x, world.boss.y - player.y).length()
		if bd < best + 120.0: best = bd - 120.0; tx = world.boss.x; ty = world.boss.y
	for d in world.drones:
		if d.alive:
			var dd := Vector2(d.x - player.x, d.y - player.y).length()
			if dd - 80.0 < best and dd < 560.0: best = dd - 80.0; tx = d.x; ty = d.y
	for tf in world.transformers:
		if not tf.sealed:
			var td := Vector2(tf.x - player.x, tf.y - player.y).length()
			if td - 60.0 < best and td < 560.0: best = td - 60.0; tx = tf.x; ty = tf.y
	for db in debris:
		if not db.reflected:
			var dd := Vector2(db.x - player.x, db.y - player.y).length()
			if dd - 100.0 < best and dd < 560.0: best = dd - 100.0; tx = db.x; ty = db.y

	var dir := Vector2(tx - player.x, ty - player.y).normalized()
	web_bolts.append({"x": player.x + dir.x * 18.0, "y": player.y - 6.0 + dir.y * 18.0, "vx": dir.x * 1040.0, "vy": dir.y * 1040.0 - 40.0, "life": 0.9})
	player.facing = 1 if dir.x >= 0.0 else -1
	player.shot_cooldown = 0.2; player.web_ammo = maxf(0.0, player.web_ammo - 8.0)
	sound.play("thwip_high")

# --- FIXED 120Hz PHYSICS LOOP ---
func _physics_process(dt: float) -> void:
	if mode == "menu":
		sim_time += dt
		if not player.web_attached and player.y > 430.0 and player.vy > 0.0:
			_attach_swing(0.0, 0.0, false)
		elif player.web_attached and player.web_angle_deg > 34.0 and player.vy < 0.0:
			_release_swing(false)
		if player.x > 3600.0:
			player.x = 200.0; player.y = 320.0; player.vx = 280.0; player.vy = 0.0; player.web_attached = false
		PhysicsCore.step_player(player, Vector2(0.75, 0.0), world.buildings, tuning, world.bounds, dt)
		cam.x = lerpf(cam.x, player.x + 120.0, minf(1.0, dt * 4.0))
		cam.y = lerpf(cam.y, minf(480.0, player.y - 20.0), minf(1.0, dt * 4.0))
		cam.zoom = 0.85
		return

	if mode != "playing":
		return
	if hitstop > 0.0:
		hitstop -= dt; return

	sim_time += dt
	player.web_ammo = minf(100.0, player.web_ammo + 18.0 * dt)
	player.zip_cooldown = maxf(0.0, player.zip_cooldown - dt)
	player.shot_cooldown = maxf(0.0, player.shot_cooldown - dt)

	var inp := joy_vec
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): inp.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): inp.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): inp.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): inp.y += 1.0
	inp = Vector2(clampf(inp.x, -1.0, 1.0), clampf(inp.y, -1.0, 1.0))

	var swing_held := btn_swing or Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_J) or (sky_touch_idx != -1)
	if swing_held and not swing_held_prev:
		_attach_swing(sky_touch_world.x, sky_touch_world.y, sky_touch_idx != -1)
	elif not swing_held and swing_held_prev:
		_release_swing(false)
	swing_held_prev = swing_held

	var ev := PhysicsCore.step_player(player, inp, world.buildings, tuning, world.bounds, dt)
	if ev.web_snap_vr > 140.0:
		sound.play("snap")
		if ev.web_snap_vr > 280.0: screen_shake = maxf(screen_shake, 4.0)
	if ev.wall_stick:
		sound.play("impact", 1.2, -10.0)
		if ev.wall_run: _spawn_text(player.x, player.y - 22, "WALL-RUN!", CYAN, 15)
	if ev.land_strength > 0.0:
		sound.play("impact", 0.95, lerpf(-16.0, -3.0, ev.land_strength))
		if ev.land_strength > 0.72: screen_shake = maxf(screen_shake, 5.0)

	if player.speed_ms > max_speed_ms: max_speed_ms = player.speed_ms
	if player.web_tension_n > max_tension_n: max_tension_n = player.web_tension_n

	if is_sandbox:
		if player.x > world.last_gen_right - 1400.0: LevelData.extend_sandbox_right(world, world.last_gen_right + 2200.0)
		if player.x < world.last_gen_left + 1400.0: LevelData.extend_sandbox_left(world, world.last_gen_left - 2200.0)

	aim_anchor = PhysicsCore.find_best_swing_anchor(player, world.buildings, world.anchors, 0.0, 0.0, false)

	if tod == "storm":
		lightning_timer -= dt
		if lightning_timer <= 0.0:
			lightning_timer = randf_range(4.5, 9.0)
			lightning_flash = 1.0
			sound.play("thunder")
			tuning.wind_ms = -randf_range(4.0, 9.0)

	_step_combat_and_story(dt)

	# Smooth lookahead camera + velocity zoom
	var lx := clampf(player.vx * 0.34, -180.0, 240.0)
	var ly := clampf(player.vy * 0.16, -110.0, 90.0)
	cam.x = lerpf(cam.x, player.x + lx, minf(1.0, dt * 6.5))
	cam.y = lerpf(cam.y, player.y + ly - 24.0, minf(1.0, dt * 6.0))
	var target_z := 0.92 - clampf((player.speed_ms - 14.0) * 0.0085, 0.0, 0.24)
	cam.zoom = lerpf(cam.zoom, target_z, minf(1.0, dt * 3.5))

func _step_combat_and_story(dt: float) -> void:
	# Web bolts
	for i in range(web_bolts.size() - 1, -1, -1):
		var wb: Dictionary = web_bolts[i]
		wb.vy += PhysicsCore.BASE_GRAVITY_M * PhysicsCore.PX_PER_M * 0.25 * dt
		wb.x += wb.vx * dt; wb.y += wb.vy * dt; wb.life -= dt
		var hit := false
		for d in world.drones:
			if d.alive and Vector2(wb.x - d.x, wb.y - d.y).length() < 30.0:
				d.webbed = 3.2; d.hp -= 1; sound.play("hit")
				if d.hp <= 0:
					d.alive = false; _spawn_text(d.x, d.y - 18, "ZAPPED!", CYAN, 18); _update_objective()
				else:
					_spawn_text(d.x, d.y - 18, "WEBBED!", Color.WHITE, 15)
				hit = true; break
		if not hit:
			for tf in world.transformers:
				if not tf.sealed and Vector2(wb.x - tf.x, wb.y - tf.y).length() < 36.0:
					tf.hits += 1; sound.play("impact")
					if tf.hits >= tf.needed:
						tf.sealed = true; sound.play("chime"); _spawn_text(tf.x, tf.y - 36, "SEALED!", Color("10b981"), 19); _update_objective()
					hit = true; break
		if not hit:
			for db in debris:
				if not db.reflected and Vector2(wb.x - db.x, wb.y - db.y).length() < db.r + 18.0:
					db.reflected = true
					if not world.boss.is_empty():
						var dir := Vector2(world.boss.x - db.x, world.boss.y - db.y).normalized()
						db.vx = dir.x * 760.0; db.vy = dir.y * 760.0
					sound.play("thwip", 0.8)
					_spawn_text(db.x, db.y - 20, "RETURN!", CYAN, 17)
					hit = true; break
		if not hit and not world.boss.is_empty() and not world.boss.defeated and world.boss.hp > 0:
			if Vector2(wb.x - world.boss.x, wb.y - world.boss.y).length() < 44.0:
				world.boss.web_hits += 1; sound.play("impact")
				if world.boss.stun_timer <= 0.0 and world.boss.web_hits >= 3:
					world.boss.stun_timer = 3.8; world.boss.web_hits = 0
					sound.play("chime"); _spawn_text(world.boss.x, world.boss.y - 54, "ARMS JAMMED!", GOLD, 22)
				hit = true
		if hit or wb.life <= 0.0:
			web_bolts.remove_at(i)

	# Radio & Objectives
	for rt in world.radio:
		if not rt.fired and player.x >= rt.x:
			rt.fired = true; _show_radio(rt.speaker, rt.text)
	for bc in world.beacons:
		if not bc.collected and Vector2(player.x - bc.x, player.y - bc.y).length() < 48.0:
			bc.collected = true; sound.play("chime"); _spawn_ring(bc.x, bc.y, CYAN, 32.0); _spawn_text(bc.x, bc.y - 26, "SYNCED!", CYAN, 19); _update_objective()
	for r in world.rescues:
		if not r.saved:
			r.sway_phase += dt
			if Vector2(player.x - r.x, player.y - r.y).length() < 58.0:
				r.saved = true; sound.play("chime"); _spawn_ring(r.x, r.y, GOLD, 34.0); _spawn_text(r.x, r.y - 30, "SAVED!", GOLD, 20); _update_objective()
	for d in world.drones:
		if not d.alive: continue
		d.phase += dt
		if d.webbed > 0.0: d.webbed -= dt; d.y = d.base_y + sin(d.phase * 6.0) * 4.0
		else:
			d.x = d.base_x + sin(d.phase * 1.4) * 48.0; d.y = d.base_y + cos(d.phase * 2.1) * 18.0
			if Vector2(player.x - d.x, player.y - d.y).length() < 480.0:
				d.fire_timer -= dt
				if d.fire_timer <= 0.0:
					d.fire_timer = 2.2
					var dir := Vector2(player.x - d.x, player.y - d.y).normalized()
					enemy_shots.append({"x": d.x, "y": d.y, "vx": dir.x * 340.0, "vy": dir.y * 340.0, "r": 6.0, "life": 2.0})
					sound.play("zap")
		if Vector2(player.x - d.x, player.y - d.y).length() < 38.0:
			d.alive = false; hitstop = 0.04; screen_shake = 8.0; player.vy = -340.0
			sound.play("hit"); _spawn_ring(d.x, d.y, GOLD, 30.0); _spawn_text(d.x, d.y - 20, "WHAM!", GOLD, 22); _update_objective()

	if not is_sandbox and world.boss.is_empty():
		var b_ok: bool = world.beacons.all(func(x): return x.collected)
		var r_ok: bool = world.rescues.all(func(x): return x.saved)
		var d_ok: bool = world.drones.all(func(x): return not x.alive)
		var t_ok: bool = world.transformers.all(func(x): return x.sealed)
		if b_ok and r_ok and d_ok and t_ok and not world.goal_active:
			world.goal_active = true; sound.play("chime")
			_show_radio("SPIDER-MAN", "Area clear! Swing to the golden marker!")
			_update_objective()

	# Doc Ock 3-Phase Boss
	if not world.boss.is_empty() and not world.boss.defeated and world.boss.hp > 0:
		var boss: Dictionary = world.boss
		var np := 1 if boss.hp > 66 else (2 if boss.hp > 33 else 3)
		if np != boss.phase:
			boss.phase = np; lbl_boss_phase.text = "DOCTOR OCTOPUS • PHASE %d" % np
			sound.play("thunder"); screen_shake = 11.0
		if boss.stun_timer > 0.0:
			boss.stun_timer -= dt
			boss.y = lerpf(boss.y, 580.0, minf(1.0, dt * 4.0))
			for tt in boss.tentacles:
				tt.attack = false; tt.tx = lerpf(tt.tx, boss.x + tt.side * 96.0, minf(1.0, dt * 5.0)); tt.ty = lerpf(tt.ty, 640.0, minf(1.0, dt * 5.0))
		else:
			boss.x = 660.0 + sin(sim_time * 0.72 * (0.8 + boss.phase * 0.3)) * 310.0
			boss.y = 490.0 + cos(sim_time * 1.4) * 36.0
			boss.state_timer -= dt
			if boss.state_timer <= 0.0:
				boss.state_timer = maxf(1.25, 2.5 - boss.phase * 0.35)
				var dir := Vector2(player.x - boss.x, player.y - boss.y).normalized()
				if randf() < 0.55:
					debris.append({"x": boss.x, "y": boss.y - 10.0, "vx": dir.x * (390.0 + boss.phase * 40.0), "vy": dir.y * 260.0 - 210.0, "r": 18.0, "reflected": false, "life": 4.5})
					player.sense_timer = 0.7; sound.play("sense")
				else:
					enemy_shots.append({"x": boss.x, "y": boss.y - 10.0, "vx": dir.x * (350.0 + boss.phase * 45.0), "vy": dir.y * (350.0 + boss.phase * 45.0), "r": 9.0, "color": Color("10b981"), "life": 2.5})
					sound.play("zap")
			for i in boss.tentacles.size():
				var tt: Dictionary = boss.tentacles[i]
				tt.phase += dt * (2.2 + boss.phase * 0.4)
				var near: bool = Vector2(player.x - boss.x, player.y - boss.y).length() < 260.0 and i == 0
				tt.attack = near
				var dx: float = player.x if near else (boss.x + tt.side * (120.0 + sin(tt.phase) * 38.0))
				var dy: float = player.y if near else (640.0 if tt.idx % 2 == 0 else (boss.y - 55.0 + cos(tt.phase) * 42.0))
				tt.tx = lerpf(tt.tx, dx, minf(1.0, dt * 6.5)); tt.ty = lerpf(tt.ty, dy, minf(1.0, dt * 6.5))

		if Vector2(player.x - boss.x, player.y - boss.y).length() < 52.0 and player.hurt_timer <= 0.0:
			if boss.stun_timer > 0.0 or player.speed_ms > 21.0:
				var dmg := mini(26, int(14.0 + player.speed_ms * 0.45)) if boss.stun_timer > 0.0 else int(8.0 + player.speed_ms * 0.25)
				_hit_boss(dmg, "KRACK! -%d" % dmg)
				player.vx = (1.0 if player.x >= boss.x else -1.0) * 340.0; player.vy = -380.0
				boss.stun_timer = maxf(0.0, boss.stun_timer - 1.2)
				if player.web_attached: _release_swing(false)
			else:
				_damage_player(12.0, boss.x)

	# Enemy shots & Debris
	for i in range(enemy_shots.size() - 1, -1, -1):
		var es: Dictionary = enemy_shots[i]
		es.x += es.vx * dt; es.y += es.vy * dt; es.life -= dt
		var dp := Vector2(es.x - player.x, es.y - player.y).length()
		if dp < 120.0 and dp > 40.0 and player.sense_timer <= 0.0:
			player.sense_timer = 0.65; sound.play("sense")
		if dp < 24.0:
			_damage_player(10.0, es.x); enemy_shots.remove_at(i)
		elif es.life <= 0.0:
			enemy_shots.remove_at(i)

	for i in range(debris.size() - 1, -1, -1):
		var db: Dictionary = debris[i]
		db.x += db.vx * dt; db.y += db.vy * dt; db.life -= dt
		if not db.reflected: db.vy += 420.0 * dt
		if db.reflected and not world.boss.is_empty() and not world.boss.defeated and Vector2(db.x - world.boss.x, db.y - world.boss.y).length() < 46.0:
			_hit_boss(14, "SLAM!"); debris.remove_at(i)
		elif not db.reflected and Vector2(db.x - player.x, db.y - player.y).length() < db.r + 18.0:
			_damage_player(12.0, db.x); debris.remove_at(i)
		elif db.life <= 0.0:
			debris.remove_at(i)

	if not is_sandbox and world.goal_active and world.goal_x != 0.0:
		if Vector2(player.x - world.goal_x, player.y - world.goal_y).length() < 62.0:
			_complete_chapter()

func _hit_boss(dmg: int, label: String) -> void:
	var boss: Dictionary = world.boss
	if boss.defeated: return
	boss.hp = maxi(0, boss.hp - dmg)
	hitstop = 0.055; screen_shake = 12.0; sound.play("hit")
	_spawn_ring(boss.x, boss.y, GOLD, 42.0); _spawn_text(boss.x, boss.y - 48, label, GOLD, 22)
	if boss.hp <= 0:
		boss.defeated = true; enemy_shots.clear(); debris.clear(); sound.play("chime")
		get_tree().create_timer(0.65).timeout.connect(func():
			if mode == "playing": _complete_chapter()
		)

func _damage_player(amt: float, sx: float) -> void:
	if player.hurt_timer > 0.0 or is_sandbox: return
	player.hp = maxf(0.0, player.hp - amt); player.hurt_timer = 0.95
	player.vx = (1.0 if player.x >= sx else -1.0) * 280.0; player.vy = -240.0
	if player.web_attached: _release_swing(false)
	hitstop = 0.05; screen_shake = 11.0; sound.play("hit")
	damage_flash.color.a = 0.48
	_spawn_text(player.x, player.y - 30, "-%d" % int(amt), CRIMSON, 20)
	if player.hp <= 0.0:
		_show_end(false)

func _complete_chapter() -> void:
	if mode != "playing": return
	_save_progress(current_chapter + 1)
	if current_chapter < LevelData.OUTRO_CUTSCENES.size():
		_play_cutscene(LevelData.OUTRO_CUTSCENES[current_chapter], "%s • FINALE" % world.meta.code, func(): _show_end(true))
	else:
		_show_end(true)

func _show_end(victory: bool) -> void:
	mode = "end"; hud_root.visible = false; end_panel.visible = true
	sound.update_continuous(0.0, 0.0, false, false)
	for c in btn_end_primary.pressed.get_connections():
		btn_end_primary.pressed.disconnect(c.callable)
	if not victory:
		lbl_end_title.text = "TRY AGAIN!"; lbl_end_sub.text = "Spider-Man always gets back up."
		btn_end_primary.text = "RETRY CHAPTER ↺"
		btn_end_primary.pressed.connect(func(): _start_chapter(current_chapter, false))
	elif current_chapter >= 3:
		lbl_end_title.text = "NEW YORK SAVED!"; lbl_end_sub.text = "You defeated Doc Ock & mastered the skyline!"
		btn_end_primary.text = "FREE SWING LAB ✦"
		btn_end_primary.pressed.connect(func(): _start_sandbox())
	else:
		lbl_end_title.text = "%s CLEARED!" % world.meta.title; lbl_end_sub.text = "Ready for the next chapter?"
		btn_end_primary.text = "CHAPTER %d ▶" % (current_chapter + 2)
		btn_end_primary.pressed.connect(func(): _start_chapter(current_chapter + 1, true))
	lbl_end_stats.text = "TOP SPEED: %.1f m/s   •   MAX TENSION: %d N   •   APEX: %d" % [max_speed_ms, int(max_tension_n), apex_count]

func _spawn_ring(x: float, y: float, col: Color, sz: float) -> void:
	particles.append({"x": x, "y": y, "vx": 0.0, "vy": 0.0, "size": sz, "color": col, "shape": "ring", "life": 0.32, "max_life": 0.32})

func _spawn_text(x: float, y: float, txt: String, col: Color, sz: int = 18) -> void:
	floating_texts.append({"x": x, "y": y, "vy": -55.0, "text": txt, "color": col, "size": sz, "life": 0.78})

func _update_objective() -> void:
	if is_sandbox: return
	if not world.boss.is_empty(): lbl_objective.text = "Web Doc Ock 3× → ZIP / Slam his core!"; return
	if world.goal_active: lbl_objective.text = "Swing to the GOLDEN MARKER!"; return
	var parts: Array[String] = []
	var bl: int = world.beacons.filter(func(b): return not b.collected).size()
	if bl > 0: parts.append("Beacons: %d" % bl)
	var rl: int = world.rescues.filter(func(r): return not r.saved).size()
	if rl > 0: parts.append("Rescues: %d" % rl)
	var dl: int = world.drones.filter(func(d): return d.alive).size()
	if dl > 0: parts.append("Drones: %d" % dl)
	var tl: int = world.transformers.filter(func(t): return not t.sealed).size()
	if tl > 0: parts.append("Transformers: %d" % tl)
	lbl_objective.text = " • ".join(parts)

func _get_objective_target() -> Dictionary:
	if is_sandbox: return {}
	if world.goal_active: return {"x": world.goal_x, "y": world.goal_y}
	for r in world.rescues:
		if not r.saved: return {"x": r.x, "y": r.y}
	for b in world.beacons:
		if not b.collected: return {"x": b.x, "y": b.y}
	for t in world.transformers:
		if not t.sealed: return {"x": t.x, "y": t.y}
	return {}

func _process(dt: float) -> void:
	if screen_shake > 0.0: screen_shake = maxf(0.0, screen_shake - dt * 26.0)
	if lightning_flash > 0.0: lightning_flash = maxf(0.0, lightning_flash - dt * 2.8)
	if damage_flash.color.a > 0.0: damage_flash.color.a = maxf(0.0, damage_flash.color.a - dt * 2.2)
	if radio_timer > 0.0:
		radio_timer -= dt
		if radio_timer <= 0.0: radio_box.visible = false

	var g_px: float = PhysicsCore.BASE_GRAVITY_M * PhysicsCore.PX_PER_M * tuning.gravity_scale
	var w_px: float = tuning.wind_ms * PhysicsCore.PX_PER_M
	for i in range(trailing_ropes.size() - 1, -1, -1):
		trailing_ropes[i].fade -= dt * 1.45
		trailing_ropes[i].step(dt, 0, 0, 0, 0, g_px, w_px, 0.0, 10.0)
		if trailing_ropes[i].fade <= 0.0: trailing_ropes.remove_at(i)
	for i in range(particles.size() - 1, -1, -1):
		particles[i].life -= dt
		if particles[i].life <= 0.0: particles.remove_at(i)
	for i in range(floating_texts.size() - 1, -1, -1):
		floating_texts[i].y += floating_texts[i].vy * dt
		floating_texts[i].life -= dt
		if floating_texts[i].life <= 0.0: floating_texts.remove_at(i)

	if mode == "playing":
		bar_hp.value = player.hp
		lbl_hp.text = str(int(ceilf(player.hp)))
		bar_web.value = player.web_ammo
		if not world.boss.is_empty(): bar_boss.value = world.boss.hp
		sound.update_continuous(player.speed_ms, player.web_tension_n, player.web_attached and player.web_taut, true)
		if show_telemetry:
			var st := "AIR"
			if player.web_attached: st = "SWING (TAUT)" if player.web_taut else "WEB (SLACK)"
			elif player.wall_side != 0: st = "WALL-RUN" if player.wall_run_timer > 0.0 else "CLIMB"
			elif player.perching: st = "PERCH"
			elif player.grounded: st = "GROUND"
			lbl_tele_state.text = "PHYSICS • %s" % st
			lbl_tele_stats.text = "Speed: %.1f m/s\nTension: %d N\nG-Force: %.1f G\nWeb L: %s\nAngle: %d°\nAlt: %.1f m\nKE: %.0f J | PE: %.0f J" % [
				player.speed_ms, int(player.web_tension_n), player.g_force,
				("%.1f m" % (player.web_length / PhysicsCore.PX_PER_M)) if player.web_attached else "—",
				int(player.web_angle_deg), player.altitude_m, player.kinetic_e, player.potential_e
			]

	renderer.game_state = {
		"world": world, "player": player, "cam": cam, "time": sim_time,
		"tod": tod, "wind_ms": tuning.wind_ms, "lightning_flash": lightning_flash,
		"screen_shake": screen_shake, "aim_anchor": aim_anchor if mode == "playing" else {},
		"particles": particles, "floating_texts": floating_texts, "web_bolts": web_bolts,
		"enemy_shots": enemy_shots, "debris": debris, "trailing_ropes": trailing_ropes,
		"objective_target": _get_objective_target() if mode == "playing" else {},
	}
	renderer.queue_redraw()

func _load_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			var data: Variant = JSON.parse_string(f.get_as_text())
			if typeof(data) == TYPE_DICTIONARY:
				unlocked_chapter = clampi(int(data.get("unlocked", 0)), 0, 3)

func _save_progress(ch: int) -> void:
	unlocked_chapter = maxi(unlocked_chapter, mini(3, ch))
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"unlocked": unlocked_chapter}))

func _refresh_menu() -> void:
	btn_continue.visible = unlocked_chapter > 0
	btn_continue.text = "↺  CONTINUE CH. %d" % (unlocked_chapter + 1)
	for i in chap_buttons.size():
		chap_buttons[i].modulate.a = 1.0 if i <= unlocked_chapter else 0.45
