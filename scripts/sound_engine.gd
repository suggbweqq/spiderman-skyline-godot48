class_name SoundEngine
extends Node

## Procedural AudioStreamWAV SFX Engine (Zero external audio files needed).
## Retro-punchy Return of the Sinister Six arcade SFX + continuous velocity-mapped wind & web tension hum.

const MIX_RATE := 22050

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _wind_player: AudioStreamPlayer
var _tension_player: AudioStreamPlayer
var _sfx_cache: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	for _i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build_sfx_cache()
	_setup_continuous()

func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var s := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		if s < 0:
			s += 65536
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

func _build_sfx_cache() -> void:
	_sfx_cache["thwip"] = _synth_thwip(1.0)
	_sfx_cache["thwip_high"] = _synth_thwip(1.38)
	_sfx_cache["snap"] = _synth_sweep(230.0, 88.0, 0.08, 0.45, false)
	_sfx_cache["boost_ok"] = _synth_sweep(240.0, 440.0, 0.14, 0.35, false)
	_sfx_cache["boost_apex"] = _synth_sweep(320.0, 790.0, 0.18, 0.48, true)
	_sfx_cache["zip"] = _synth_sweep(190.0, 680.0, 0.18, 0.4, true)
	_sfx_cache["jump"] = _synth_sweep(170.0, 390.0, 0.10, 0.32, false)
	_sfx_cache["jump_wall"] = _synth_sweep(220.0, 460.0, 0.10, 0.38, false)
	_sfx_cache["punch"] = _synth_punch(260.0, 95.0, 0.085)
	_sfx_cache["kick"] = _synth_punch(340.0, 72.0, 0.11)
	_sfx_cache["impact"] = _synth_sweep(135.0, 36.0, 0.16, 0.58, false)
	_sfx_cache["hit"] = _synth_hit()
	_sfx_cache["explode"] = _synth_explode()
	_sfx_cache["zap"] = _synth_sweep(880.0, 175.0, 0.14, 0.34, true)
	_sfx_cache["sense"] = _synth_sense()
	_sfx_cache["pickup"] = _synth_chime([659.25, 880.0, 1046.5], 0.055, 0.18)
	_sfx_cache["switch"] = _synth_chime([440.0, 660.0], 0.06, 0.18)
	_sfx_cache["door"] = _synth_sweep(120.0, 290.0, 0.28, 0.42, true)
	_sfx_cache["boss_ko"] = _synth_chime([261.63, 329.63, 392.0, 523.25, 659.25, 783.99], 0.08, 0.38)
	_sfx_cache["hurt"] = _synth_sweep(210.0, 68.0, 0.20, 0.48, true)
	_sfx_cache["thunder"] = _synth_thunder()
	_sfx_cache["blip"] = _synth_sweep(520.0, 480.0, 0.035, 0.16, false)

func _setup_continuous() -> void:
	var n := MIX_RATE * 2
	var wind := PackedFloat32Array()
	wind.resize(n)
	var b0 := 0.0
	var b1 := 0.0
	for i in n:
		var w := _rng.randf_range(-1.0, 1.0)
		b0 = 0.96 * b0 + w * 0.08
		b1 = 0.85 * b1 + b0 * 0.35
		wind[i] = clampf((b1 + w * 0.06) * 0.55, -1.0, 1.0)

	_wind_player = AudioStreamPlayer.new()
	_wind_player.stream = _make_wav(wind, true)
	_wind_player.volume_db = -80.0
	add_child(_wind_player)
	_wind_player.play()

	var tn := int(MIX_RATE * 0.5)
	var hum := PackedFloat32Array()
	hum.resize(tn)
	for i in tn:
		var t := float(i) / float(MIX_RATE)
		hum[i] = sin(TAU * 76.0 * t) * 0.5 + sin(TAU * 152.0 * t) * 0.18

	_tension_player = AudioStreamPlayer.new()
	_tension_player.stream = _make_wav(hum, true)
	_tension_player.volume_db = -80.0
	add_child(_tension_player)
	_tension_player.play()

func _synth_thwip(pitch: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * 0.14)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var u := float(i) / float(n)
		var env := minf(1.0, u * 18.0) * pow(1.0 - u, 1.8)
		var w := _rng.randf_range(-1.0, 1.0)
		lp = lp * 0.65 + w * 0.35
		var freq := (620.0 - 470.0 * u) * pitch
		ph += TAU * freq / float(MIX_RATE)
		buf[i] = ((w - lp) * 0.65 + sin(ph) * 0.35) * env * 0.85
	return _make_wav(buf)

func _synth_punch(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var u := float(i) / float(n)
		ph += TAU * lerpf(f0, f1, u) / float(MIX_RATE)
		var env := pow(1.0 - u, 2.2)
		buf[i] = (sin(ph) * 0.55 + _rng.randf_range(-1.0, 1.0) * 0.45) * env * 0.72
	return _make_wav(buf)

func _synth_explode() -> AudioStreamWAV:
	var n := int(MIX_RATE * 0.42)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var u := float(i) / float(n)
		var w := _rng.randf_range(-1.0, 1.0)
		lp = lp * 0.88 + w * 0.12
		var env := pow(1.0 - u, 1.45)
		buf[i] = (lp * 1.4 + w * 0.25) * env * 0.85
	return _make_wav(buf)

func _synth_sweep(f0: float, f1: float, dur: float, amp: float, gritty: bool) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var u := float(i) / float(n)
		ph += TAU * lerpf(f0, f1, u) / float(MIX_RATE)
		var env := (1.0 - u) * minf(1.0, u * 14.0)
		var s := sin(ph)
		if gritty:
			s = s * 0.65 + clampf(s * 2.4, -1.0, 1.0) * 0.35
		buf[i] = s * env * amp
	return _make_wav(buf)

func _synth_hit() -> AudioStreamWAV:
	var n := int(MIX_RATE * 0.15)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var u := float(i) / float(n)
		ph += TAU * lerpf(180.0, 42.0, u) / float(MIX_RATE)
		var env := pow(1.0 - u, 1.8)
		buf[i] = (sin(ph) * 0.6 + _rng.randf_range(-1.0, 1.0) * 0.45) * env * 0.8
	return _make_wav(buf)

func _synth_sense() -> AudioStreamWAV:
	var n := int(MIX_RATE * 0.22)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var u := float(i) / float(n)
		var freq := 1180.0 if u < 0.28 else (1480.0 if u < 0.6 else 1020.0)
		ph += TAU * freq / float(MIX_RATE)
		buf[i] = sin(ph) * (1.0 - u) * 0.26
	return _make_wav(buf)

func _synth_thunder() -> AudioStreamWAV:
	var n := int(MIX_RATE * 1.1)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var u := float(i) / float(n)
		var w := _rng.randf_range(-1.0, 1.0)
		lp = lp * 0.94 + w * 0.06
		buf[i] = lp * pow(1.0 - u, 1.35) * (0.7 + 0.3 * sin(u * 26.0)) * 2.1
	return _make_wav(buf)

func _synth_chime(notes: Array, spacing: float, note_dur: float) -> AudioStreamWAV:
	var dur: float = spacing * float(notes.size()) + note_dur
	var n := int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for idx in notes.size():
		var freq: float = float(notes[idx])
		var start_i := int(float(idx) * spacing * float(MIX_RATE))
		var len_i := int(note_dur * float(MIX_RATE))
		for j in len_i:
			var k := start_i + j
			if k >= n:
				break
			var u := float(j) / float(len_i)
			var env := minf(1.0, u * 16.0) * pow(1.0 - u, 1.6)
			buf[k] += sin(TAU * freq * (float(j) / float(MIX_RATE))) * env * 0.28
	return _make_wav(buf)

func play(key: String, pitch: float = 1.0, vol_db: float = -4.0) -> void:
	if muted or not _sfx_cache.has(key):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sfx_cache[key]
			p.pitch_scale = pitch
			p.volume_db = vol_db
			p.play()
			return
	_players[0].stream = _sfx_cache[key]
	_players[0].pitch_scale = pitch
	_players[0].volume_db = vol_db
	_players[0].play()

func update_continuous(speed_ms: float, tension_n: float, swinging: bool, active: bool) -> void:
	if muted or not active:
		_wind_player.volume_db = -80.0
		_tension_player.volume_db = -80.0
		return
	var wind_amt := clampf((speed_ms - 6.0) / 36.0, 0.0, 1.0)
	_wind_player.volume_db = lerpf(-80.0, -11.0, wind_amt) if wind_amt > 0.02 else -80.0
	_wind_player.pitch_scale = 0.78 + wind_amt * 0.85
	var tens_amt := clampf((tension_n - 750.0) / 3500.0, 0.0, 1.0) if swinging else 0.0
	_tension_player.volume_db = lerpf(-80.0, -17.0, tens_amt) if tens_amt > 0.02 else -80.0
	_tension_player.pitch_scale = 0.9 + tens_amt * 1.15

func set_muted(m: bool) -> void:
	muted = m
	if muted:
		_wind_player.volume_db = -80.0
		_tension_player.volume_db = -80.0
