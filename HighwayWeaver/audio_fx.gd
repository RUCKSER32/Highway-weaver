class_name AudioFX
extends Node

const GEARS := [0.14, 0.26, 0.4, 0.56, 0.76, 1.0]

var eng_player: AudioStreamPlayer
var wind_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var whoosh_wav: AudioStreamWAV
var pop_wav: AudioStreamWAV
var crash_wav: AudioStreamWAV
var eng_lpf: AudioEffectLowPassFilter
var wind_bpf: AudioEffectBandPassFilter
var prev_gear := 0
var shift_t := 0.0
var rpm := 1250.0
var muted := false

func gear_info(gp: float) -> Array:
	var gr := 0
	while gr < 5 and gp > GEARS[gr]: gr += 1
	var lo: float = GEARS[gr - 1] * 0.75 if gr > 0 else 0.0
	return [gr, clampf((gp - lo) / (GEARS[gr] - lo), 0.0, 1.0)]

func _load_engine_wav() -> AudioStreamWAV:
	var s: AudioStreamWAV = null
	if ResourceLoader.exists("res://engine.wav"):
		s = ResourceLoader.load("res://engine.wav") as AudioStreamWAV
	if s == null and FileAccess.file_exists("res://engine.wav"):
		var raw := FileAccess.get_file_as_bytes("res://engine.wav")
		if raw.size() > 44:
			var w := AudioStreamWAV.new()
			w.format = AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate = 32000
			w.stereo = false
			w.data = raw.slice(44)
			s = w
	if s != null:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.data.size() / 2)
	return s

func _make_noise_loop() -> AudioStreamWAV:
	var rate := 22050
	var count := rate * 2
	var buf := PackedByteArray()
	buf.resize(count * 2)
	for i in count:
		buf.encode_s16(i * 2, clampi(int(randf_range(-1.0, 1.0) * 32767.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = buf
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = count
	return w

func _bake_sfx(dur: float, amp: float, fa: float, fb: float, mode_type: String, q: float, add_thud := false) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * rate)
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	var phase := 0.0
	for i in count:
		var p := float(i) / float(maxi(1, count))
		var freq := fa * pow(maxf(0.01, fb / fa), p)
		var w0 := TAU * clampf(freq, 20.0, rate * 0.45) / float(rate)
		var cw := cos(w0)
		var alpha := sin(w0) / (2.0 * q)
		var b0 := 0.0; var b1 := 0.0; var b2 := 0.0
		if mode_type == "lowpass":
			b0 = (1.0 - cw) * 0.5; b1 = 1.0 - cw; b2 = b0
		elif mode_type == "highpass":
			b0 = (1.0 + cw) * 0.5; b1 = -(1.0 + cw); b2 = b0
		else:
			b0 = alpha; b1 = 0.0; b2 = -alpha
		var a0 := 1.0 + alpha; var a1 := -2.0 * cw; var a2 := 1.0 - alpha
		var x0 := randf_range(-1.0, 1.0)
		var y0 := (b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
		x2 = x1; x1 = x0; y2 = y1; y1 = y0
		var sample := y0 * amp * pow(0.001, p)
		if add_thud and p * dur < 0.65:
			var tp := clampf((p * dur) / 0.5, 0.0, 1.0)
			phase += TAU * (110.0 * pow(30.0 / 110.0, tp)) / float(rate)
			sample += sin(phase) * 0.9 * pow(0.001, clampf((p * dur) / 0.6, 0.0, 1.0))
		buf.encode_s16(i * 2, clampi(int(clampf(sample, -1.0, 1.0) * 32767.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = buf
	return w

func setup(is_muted: bool) -> void:
	muted = is_muted
	if AudioServer.get_bus_index("Engine") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Engine")
		AudioServer.set_bus_send(idx, "Master")
		eng_lpf = AudioEffectLowPassFilter.new()
		eng_lpf.cutoff_hz = 2200.0
		eng_lpf.resonance = 0.7
		AudioServer.add_bus_effect(idx, eng_lpf)
	else:
		eng_lpf = AudioServer.get_bus_effect(AudioServer.get_bus_index("Engine"), 0) as AudioEffectLowPassFilter
	if AudioServer.get_bus_index("Wind") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Wind")
		AudioServer.set_bus_send(idx, "Master")
		wind_bpf = AudioEffectBandPassFilter.new()
		wind_bpf.cutoff_hz = 400.0
		wind_bpf.resonance = 0.7
		AudioServer.add_bus_effect(idx, wind_bpf)
	else:
		wind_bpf = AudioServer.get_bus_effect(AudioServer.get_bus_index("Wind"), 0) as AudioEffectBandPassFilter
	eng_player = AudioStreamPlayer.new()
	eng_player.bus = &"Engine"
	var eng_wav := _load_engine_wav()
	add_child(eng_player)
	if eng_wav != null:
		eng_player.stream = eng_wav
		eng_player.volume_db = -12.0
		eng_player.play()
	wind_player = AudioStreamPlayer.new()
	wind_player.bus = &"Wind"
	wind_player.stream = _make_noise_loop()
	wind_player.volume_db = -80.0
	add_child(wind_player)
	wind_player.play()
	whoosh_wav = _bake_sfx(0.5, 0.45, 2200.0, 500.0, "bandpass", 1.5)
	pop_wav = _bake_sfx(0.07, 0.3, 1500.0, 300.0, "bandpass", 3.0)
	crash_wav = _bake_sfx(1.1, 0.9, 2400.0, 120.0, "lowpass", 1.0, true)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	AudioServer.set_bus_mute(0, muted)

func set_muted(val: bool) -> void:
	muted = val
	AudioServer.set_bus_mute(0, muted)

func play_whoosh() -> void: _play_sfx(whoosh_wav, -4.0)
func play_crash() -> void: _play_sfx(crash_wav, 0.0)

func _play_sfx(wav: AudioStreamWAV, vol_db := 0.0) -> void:
	if wav == null or sfx_players.is_empty(): return
	for p in sfx_players:
		if not p.playing:
			p.stream = wav
			p.volume_db = vol_db
			p.play()
			return
	sfx_players[0].stream = wav
	sfx_players[0].volume_db = vol_db
	sfx_players[0].play()

func update_sound(state: String, thr: bool, pc: float, sp_val: float, bike_style: String) -> void:
	if eng_player == null or eng_lpf == null or wind_bpf == null: return
	var now := Time.get_ticks_msec() / 1000.0
	var g := gear_info(pc)
	var gr: int = g[0]
	var fr: float = g[1]
	if gr != prev_gear:
		if gr > prev_gear: shift_t = now + 0.16
		prev_gear = gr
	rpm = 1250.0 + fr * 6200.0
	if now < shift_t: rpm *= 0.8
	if not thr and pc > 0.05: rpm *= 0.94
	var base_pitch := 0.7
	if bike_style == "cruiser": base_pitch = 0.56
	elif bike_style == "scooter": base_pitch = 0.90
	elif bike_style == "concept": base_pitch = 0.80
	var alive := state != "over" or sp_val > 1.5
	eng_player.pitch_scale = clampf(base_pitch + (rpm - 1250.0) / 6200.0 * 1.25, 0.4, 2.6)
	eng_lpf.cutoff_hz = lerpf(eng_lpf.cutoff_hz, 9000.0 if thr else 2200.0 + fr * 2500.0, 0.25)
	var v := (0.95 if thr else 0.6) * (0.6 + fr * 0.4) * (0.55 if state == "menu" else 1.0)
	if now < shift_t: v *= 0.5
	if not alive: v = 0.0
	eng_player.volume_db = linear_to_db(maxf(0.0001, v * 0.65))
	wind_bpf.cutoff_hz = 400.0 + pc * 2200.0
	wind_player.volume_db = linear_to_db(maxf(0.0001, pc * pc * 0.42))
	if not thr and state == "play" and pc > 0.45 and randf() < 0.05:
		_play_sfx(pop_wav, -8.0)

func cleanup() -> void:
	for p in [eng_player, wind_player]:
		if p != null and is_instance_valid(p):
			p.stop(); p.stream = null
			if p.get_parent() == self: remove_child(p)
			p.free()
	eng_player = null; wind_player = null
	for p in sfx_players:
		if is_instance_valid(p):
			p.stop(); p.stream = null
			if p.get_parent() == self: remove_child(p)
			p.free()
	sfx_players.clear()
	whoosh_wav = null; pop_wav = null; crash_wav = null
	eng_lpf = null; wind_bpf = null
