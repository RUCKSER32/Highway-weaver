extends Node2D
# Highway Weaver - 2D pseudo-3D motorcycle traffic racer (Godot 4.2+).
# Everything is drawn in _draw(); no extra scenes or assets needed.

const SL := 200.0
const RW := 2000.0
const CH := 480.0
const DD := 110
const MAXSP := SL * 42.0
const CD := 0.8390996
const PZ := CH * CD
const CAR_COLS := ["d94f4f", "4f8fd9", "e8c547", "8e6bd6", "5fbf9a", "e9e3d8", "d97a3e"]
const TANKS := ["e4572e", "ffb347", "3fa7d6", "59c48a", "c9b6ff", "f4ede4", "2b2840"]
const STRIPES := ["f4ede4", "ffb347", "14122b", "none"]
const GEARS := [0.14, 0.26, 0.4, 0.56, 0.76, 1.0]
const MODES := ["Endless", "Time attack", "Free ride"]
const MODE_DESC := ["Ride until you crash. Chain close passes.", "60 seconds. Close passes add time.", "No traffic, soft barriers. Just ride."]
const BIKES := [
	{"n": "Commuter", "top": 0.7, "acc": 0.9, "hnd": 1.15, "brk": 0.9, "tw": 0.85, "th": 0.8},
	{"n": "Sport", "top": 0.85, "acc": 1.1, "hnd": 1.1, "brk": 1.0, "tw": 1.0, "th": 1.0},
	{"n": "Superbike", "top": 1.0, "acc": 1.3, "hnd": 1.0, "brk": 1.1, "tw": 1.1, "th": 1.3},
	{"n": "Cruiser", "top": 0.8, "acc": 0.85, "hnd": 0.8, "brk": 1.2, "tw": 1.25, "th": 1.2},
]

var W := 480.0
var H := 820.0
var seg_c := PackedFloat32Array()
var seg_y1 := PackedFloat32Array()
var seg_y2 := PackedFloat32Array()
var tree_o := PackedFloat32Array()
var tree_s := PackedFloat32Array()
var nseg := 0
var tl := 0.0
var last_y := 0.0
var state := "menu"
var pos := 0.0
var px := 0.0
var sp := 0.0
var steer := 0.0
var dist := 0.0
var bonus := 0.0
var combo := 0
var combo_t := 0.0
var tleft := 60.0
var shake := 0.0
var bgx := 0.0
var rpm := 1250.0
var mode := 0
var bike := 1
var tank := 0
var stripe := 0
var best := 0
var muted := false
var over_t := 0.0
var why := ""
var pop := ""
var pop_t := 0.0
var cars := []
var touches := {}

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
var audio_rpm := 1250.0

func sync_viewport() -> void:
	var vs := get_viewport_rect().size
	if vs.x > 0.0 and vs.y > 0.0:
		W = vs.x
		H = vs.y

func is_landscape() -> bool:
	return W > H * 1.1

func world_sx() -> float:
	return minf(W, H) * 0.5

func can_flip_window() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web")

func flip_orientation() -> void:
	if not can_flip_window(): return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var sz := DisplayServer.window_get_size()
	if sz.x > 0 and sz.y > 0:
		DisplayServer.window_set_size(Vector2i(sz.y, sz.x))

func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") == OK:
		mode = clampi(int(cfg.get_value("game", "mode", 0)), 0, MODES.size() - 1)
		bike = clampi(int(cfg.get_value("game", "bike", 1)), 0, BIKES.size() - 1)
		tank = clampi(int(cfg.get_value("game", "tank", 0)), 0, TANKS.size() - 1)
		stripe = clampi(int(cfg.get_value("game", "stripe", 0)), 0, STRIPES.size() - 1)
		best = maxi(0, int(cfg.get_value("game", "best", 0)))
		muted = bool(cfg.get_value("game", "muted", false))

func write_save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "mode", mode)
	cfg.set_value("game", "bike", bike)
	cfg.set_value("game", "tank", tank)
	cfg.set_value("game", "stripe", stripe)
	cfg.set_value("game", "best", best)
	cfg.set_value("game", "muted", muted)
	cfg.save("user://save.cfg")

func toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	write_save()

func load_engine_wav() -> AudioStreamWAV:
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

func make_noise_loop() -> AudioStreamWAV:
	var rate := 22050
	var count := rate * 2
	var buf := PackedByteArray()
	buf.resize(count * 2)
	for i in count:
		var v := clampi(int(randf_range(-1.0, 1.0) * 32767.0), -32768, 32767)
		buf.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = buf
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = count
	return w

func bake_sfx(dur: float, amp: float, fa: float, fb: float, mode_type: String, q: float, add_thud := false) -> AudioStreamWAV:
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
		var env := pow(0.001, p)
		var sample := y0 * amp * env
		if add_thud and p * dur < 0.65:
			var tp := clampf((p * dur) / 0.5, 0.0, 1.0)
			var thud_f := 110.0 * pow(30.0 / 110.0, tp)
			phase += TAU * thud_f / float(rate)
			sample += sin(phase) * 0.9 * pow(0.001, clampf((p * dur) / 0.6, 0.0, 1.0))
		buf.encode_s16(i * 2, clampi(int(clampf(sample, -1.0, 1.0) * 32767.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = buf
	return w

func setup_audio() -> void:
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
	var eng_wav := load_engine_wav()
	if eng_wav != null:
		eng_player.stream = eng_wav
		eng_player.volume_db = -12.0
		add_child(eng_player)
		eng_player.play()
	else:
		add_child(eng_player)
	wind_player = AudioStreamPlayer.new()
	wind_player.bus = &"Wind"
	wind_player.stream = make_noise_loop()
	wind_player.volume_db = -80.0
	add_child(wind_player)
	wind_player.play()
	whoosh_wav = bake_sfx(0.5, 0.45, 2200.0, 500.0, "bandpass", 1.5)
	pop_wav = bake_sfx(0.07, 0.3, 1500.0, 300.0, "bandpass", 3.0)
	crash_wav = bake_sfx(1.1, 0.9, 2400.0, 120.0, "lowpass", 1.0, true)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	AudioServer.set_bus_mute(0, muted)

func play_sfx(wav: AudioStreamWAV, vol_db := 0.0) -> void:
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

func _exit_tree() -> void:
	for p in [eng_player, wind_player]:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
			if p.get_parent() == self:
				remove_child(p)
			p.free()
	eng_player = null
	wind_player = null
	for p in sfx_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
			if p.get_parent() == self:
				remove_child(p)
			p.free()
	sfx_players.clear()
	whoosh_wav = null
	pop_wav = null
	crash_wav = null
	eng_lpf = null
	wind_bpf = null

func update_audio(thr: bool, pc: float) -> void:
	if eng_player == null or eng_lpf == null or wind_bpf == null: return
	var now := Time.get_ticks_msec() / 1000.0
	var g_info := gear(pc)
	var gr: int = g_info[0]
	var fr: float = g_info[1]
	if gr != prev_gear:
		if gr > prev_gear: shift_t = now + 0.16
		prev_gear = gr
	audio_rpm = 1250.0 + fr * 6200.0
	if now < shift_t: audio_rpm *= 0.8
	if not thr and pc > 0.05: audio_rpm *= 0.94
	var alive := state != "over" or sp > 5.0
	eng_player.pitch_scale = clampf(0.7 + (audio_rpm - 1250.0) / 6200.0 * 1.25, 0.4, 2.5)
	var target_cut := 9000.0 if thr else 2200.0 + fr * 2500.0
	eng_lpf.cutoff_hz = lerpf(eng_lpf.cutoff_hz, target_cut, 0.25)
	var v := (0.95 if thr else 0.6) * (0.6 + fr * 0.4) * (0.6 if state == "menu" else 1.0)
	if now < shift_t: v *= 0.5
	if not alive: v = 0.0
	eng_player.volume_db = linear_to_db(maxf(0.0001, v * 0.65))
	wind_bpf.cutoff_hz = 400.0 + pc * 2200.0
	wind_player.volume_db = linear_to_db(maxf(0.0001, pc * pc * 0.4))
	if not thr and state == "play" and pc > 0.5 and randf() < 0.05:
		play_sfx(pop_wav, -8.0)

# ---------------- track ----------------
func ei(a: float, b: float, p: float) -> float: return a + (b - a) * p * p
func eio(a: float, b: float, p: float) -> float: return a + (b - a) * (-cos(p * PI) / 2.0 + 0.5)

func add_seg(c: float, y: float) -> void:
	seg_c.append(c); seg_y1.append(last_y); seg_y2.append(y)
	if randf() < 0.2:
		tree_o.append((1.0 if randf() < 0.5 else -1.0) * (1.5 + randf() * 2.5)); tree_s.append(0.7 + randf())
	else:
		tree_o.append(0.0); tree_s.append(0.0)
	last_y = y

func road(e: int, h: int, l: int, c: float, y: float) -> void:
	var sy := last_y
	var ey := sy + y * SL
	var t := float(e + h + l)
	for n in e: add_seg(ei(0.0, c, n / float(e)), eio(sy, ey, n / t))
	for n in h: add_seg(c, eio(sy, ey, (e + n) / t))
	for n in l: add_seg(eio(c, 0.0, n / float(l)), eio(sy, ey, (e + h + n) / t))

func _ready() -> void:
	sync_viewport()
	load_save()
	setup_audio()
	randomize()
	road(30, 30, 30, 0.0, 0.0)
	for k in 45:
		var y := randf_range(-1.0, 1.0) * 45.0
		if last_y + y * SL < 0.0 or last_y + y * SL > 60.0 * SL: y = -y
		var c := 0.0 if randf() < 0.22 else (1.0 if randf() < 0.5 else -1.0) * (1.5 + randf() * 4.5)
		road(15 + randi() % 25, 20 + randi() % 50, 15 + randi() % 25, c, y)
	road(40, 40, 40, 0.0, -last_y / SL)
	nseg = seg_c.size()
	tl = nseg * SL
	for i in 16:
		cars.append({"z": 0.0, "o": 0.0, "sp": 0.0, "bs": 0.0, "k": false, "col": Color.WHITE, "pd": 1e9, "a": 0.0})
		place(i, 25.0 + i * 5.3)

func dd(a: float, b: float) -> float:
	var d := fposmod(a - b, tl)
	return d - tl if d > tl / 2.0 else d

func place(i: int, ahead: float) -> void:
	var lanes := [-0.62, 0.0, 0.62]
	var z := fmod(pos + PZ + ahead * SL, tl)
	var o: float = lanes[randi() % 3]
	for t in 4:
		o = lanes[randi() % 3]
		var clash := false
		for j in cars.size():
			if j != i and cars[j].o == o and absf(dd(cars[j].z, z)) < SL * 22.0: clash = true
		if not clash: break
	var s := MAXSP * (0.16 + randf() * 0.32)
	var c = cars[i]
	c.o = o; c.z = z; c.sp = s; c.bs = s; c.k = randf() < 0.2
	c.col = Color(CAR_COLS[randi() % 7]); c.pd = 1e9; c.a = 0.0

func score() -> int: return int(dist / 6.0 + bonus)

func start() -> void:
	state = "play"; pos = fmod(pos, tl); px = 0.0; sp = MAXSP * 0.2; dist = 0.0; bonus = 0.0
	combo = 0; tleft = 60.0; shake = 0.0
	for i in cars.size():
		place(i, 25.0 + i * 5.3); cars[i].a = 1.0

func crash(t: String) -> void:
	if state != "play": return
	state = "over"; shake = 1.0; over_t = 0.9; why = t
	play_sfx(crash_wav, 0.0)
	if score() > best:
		best = score()
		write_save()

# ---------------- input ----------------
func _input(ev: InputEvent) -> void:
	sync_viewport()
	if ev is InputEventScreenTouch:
		if ev.pressed:
			touches[ev.index] = ev.position
			click(ev.position)
		else:
			touches.erase(ev.index)
	elif ev is InputEventScreenDrag:
		touches[ev.index] = ev.position
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		click(get_global_mouse_position())
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ENTER and state != "play": start()
		elif ev.keycode == KEY_ESCAPE and state == "play": state = "menu"
		elif ev.keycode == KEY_F2: flip_orientation()
		elif ev.keycode == KEY_M: toggle_mute()

func mute_rect() -> Rect2:
	if state == "play":
		return Rect2(W - 164.0, 10.0, 72.0, 34.0)
	return Rect2(W - 82.0, 10.0, 72.0, 34.0)

func flip_rect() -> Rect2:
	if state == "play": return Rect2(W - 222.0, 10.0, 50.0, 34.0)
	return Rect2(W - 140.0, 10.0, 50.0, 34.0)

func menu_rects() -> Dictionary:
	if W >= 620.0 and is_landscape():
		var pw := minf(W - 32.0, 760.0)
		var ph := minf(H - 52.0, 360.0)
		var x0 := (W - pw) * 0.5
		var y0 := maxf(10.0, (H - ph - 26.0) * 0.5)
		var sc := ph / 360.0
		var gap := 16.0
		var cw := (pw - gap * 3.0) * 0.5
		var lx := x0 + gap
		var rx := lx + cw + gap
		var modes := []
		var bw := (cw - 12.0) / 3.0
		for i in 3: modes.append(Rect2(lx + i * (bw + 6.0), y0 + 104.0 * sc, bw, 34.0 * sc))
		var tanks := []
		var sw := cw / 7.0
		for i in 7: tanks.append(Rect2(lx + i * sw, y0 + 230.0 * sc, sw - 5.0, 26.0 * sc))
		var stripes := []
		var stw := cw / 4.0
		for i in 4: stripes.append(Rect2(lx + i * stw, y0 + 296.0 * sc, stw - 6.0, 26.0 * sc))
		var bikes := []
		var kw := (cw - 18.0) / 4.0
		for i in 4: bikes.append(Rect2(rx + i * (kw + 6.0), y0 + 28.0 * sc, kw, 36.0 * sc))
		return {
			"wide": true, "sc": sc, "x0": x0, "y0": y0, "pw": pw, "ph": ph,
			"lx": lx, "rx": rx, "cw": cw,
			"modes": modes, "bikes": bikes, "tanks": tanks, "stripes": stripes,
			"ride": Rect2(rx, y0 + 268.0 * sc, cw, 54.0 * sc),
			"tip_y": y0 + ph + 20.0
		}
	var pw := minf(W - 24.0, 420.0)
	var sc := clampf((H - 46.0) / 550.0, 0.58, 1.0)
	var ph := 540.0 * sc
	var x0 := (W - pw) * 0.5
	var y0 := maxf(10.0, (H - ph - 26.0 * sc) * 0.5)
	var bw := (pw - 32.0) / 3.0
	var modes := []
	for i in 3: modes.append(Rect2(x0 + 8.0 + i * (bw + 8.0), y0 + 104.0 * sc, bw, 38.0 * sc))
	var bikes := []
	var kw := (pw - 40.0) / 4.0
	for i in 4: bikes.append(Rect2(x0 + 8.0 + i * (kw + 8.0), y0 + 192.0 * sc, kw, 38.0 * sc))
	var tanks := []
	var sw := (pw - 28.0) / 7.0
	for i in 7: tanks.append(Rect2(x0 + 14.0 + i * sw, y0 + 366.0 * sc, sw - 6.0, 26.0 * sc))
	var stripes := []
	var stw := (pw - 28.0) / 4.0
	for i in 4: stripes.append(Rect2(x0 + 14.0 + i * stw, y0 + 426.0 * sc, stw - 8.0, 26.0 * sc))
	return {
		"wide": false, "sc": sc, "x0": x0, "y0": y0, "pw": pw, "ph": ph,
		"modes": modes, "bikes": bikes, "tanks": tanks, "stripes": stripes,
		"ride": Rect2(x0 + 8.0, y0 + 470.0 * sc, pw - 16.0, 54.0 * sc),
		"tip_y": y0 + ph + 20.0 * sc
	}

func over_rect() -> Dictionary:
	var pw := minf(W - 24.0, 420.0)
	var ph := minf(H - 32.0, 300.0)
	var sc := ph / 300.0
	var x0 := (W - pw) * 0.5
	var y0 := maxf(16.0, (H - ph) * 0.42)
	return {
		"x0": x0, "y0": y0, "pw": pw, "ph": ph, "sc": sc,
		"again": Rect2(x0 + 8.0, y0 + 176.0 * sc, pw - 16.0, 54.0 * sc),
		"menu": Rect2(x0 + 8.0, y0 + 240.0 * sc, pw - 16.0, 44.0 * sc)
	}

func ctrl_layout() -> Dictionary:
	var r := clampf(minf(W, H) * 0.072, 24.0, 36.0)
	var pad := clampf(minf(W, H) * 0.04, 14.0, 28.0)
	var lc := Vector2(pad + r, H - pad - r)
	var rc := Vector2(pad + r * 3.35, H - pad - r)
	var gr := r * 1.18
	var br := r * 0.92
	var gc: Vector2
	var bc: Vector2
	if is_landscape():
		gc = Vector2(W - pad - gr, H - pad - gr)
		bc = Vector2(W - pad - gr * 2.2 - br * 1.25, H - pad - br)
	else:
		bc = Vector2(W - pad - gr, H - pad - br)
		gc = Vector2(W - pad - gr, H - pad - br * 2.35 - gr * 1.15)
	return {"r": r, "gr": gr, "br": br, "l": lc, "r_btn": rc, "gas": gc, "brk": bc}

func click(p: Vector2) -> void:
	if mute_rect().has_point(p):
		toggle_mute()
		return
	if can_flip_window() and flip_rect().has_point(p):
		flip_orientation()
		return
	if state == "menu":
		var rc := menu_rects()
		for i in 3:
			if rc.modes[i].has_point(p):
				mode = i
				write_save()
		for i in 4:
			if rc.bikes[i].has_point(p):
				bike = i
				write_save()
		for i in 7:
			if rc.tanks[i].has_point(p):
				tank = i
				write_save()
		for i in 4:
			if rc.stripes[i].has_point(p):
				stripe = i
				write_save()
		if rc.ride.has_point(p): start()
	elif state == "play":
		if Rect2(W - 84.0, 10.0, 74.0, 34.0).has_point(p): state = "menu"
	elif state == "over" and over_t <= 0.0:
		var oc := over_rect()
		if oc.again.has_point(p): start()
		elif oc.menu.has_point(p): state = "menu"

func gear(gp: float) -> Array:
	var gr := 0
	while gr < 5 and gp > GEARS[gr]: gr += 1
	var lo: float = GEARS[gr - 1] * 0.75 if gr > 0 else 0.0
	return [gr, clampf((gp - lo) / (GEARS[gr] - lo), 0.0, 1.0)]

# ---------------- update ----------------
func _process(delta: float) -> void:
	update_game(minf(delta, 0.05))
	queue_redraw()

func update_game(dt: float) -> void:
	sync_viewport()
	var b = BIKES[bike]
	var play := state == "play"
	var l := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var r := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	var gas := Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)
	var brk := Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_SPACE)
	if play:
		var cl := ctrl_layout()
		var pts := []
		for tp in touches.values(): pts.append(tp)
		if pts.is_empty() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			pts.append(get_global_mouse_position())
		for m in pts:
			var p: Vector2 = m
			if p.distance_to(cl.l) <= cl.r * 1.45: l = true
			elif p.distance_to(cl.r_btn) <= cl.r * 1.45: r = true
			elif p.distance_to(cl.gas) <= cl.gr * 1.4: gas = true
			elif p.distance_to(cl.brk) <= cl.br * 1.45: brk = true
	steer += (float(r) - float(l) - steer) * minf(1.0, dt * 9.0)
	if play:
		if brk: sp -= MAXSP * 0.4 * b.brk * dt
		elif gas: sp += MAXSP * 0.085 * b.acc * dt
		else: sp -= MAXSP * 0.04 * dt
	elif state == "menu": sp += (MAXSP * 0.28 - sp) * dt
	else: sp -= MAXSP * 0.9 * dt
	if play and absf(px) > 1.02 and sp > MAXSP * 0.25: sp -= MAXSP * 0.6 * dt
	sp = clampf(sp, 0.0, MAXSP * b.top)
	var pc := sp / MAXSP
	var sc := seg_c[int((pos + PZ) / SL) % nseg]
	var dx := dt * 2.0 * pc
	px += steer * dx * 1.1 * b.hnd - dx * pc * sc * 0.22
	if state == "menu": px *= 1.0 - dt * 2.0
	if play and mode != 2 and absf(px) > 1.8: crash("Hit the barrier")
	if mode == 2: px = clampf(px, -1.9, 1.9)
	pos = fmod(pos + sp * dt, tl)
	bgx += sc * pc * dt * 0.05
	if play:
		dist += pc * 180.0 / 3.6 * dt
		if mode == 1:
			tleft -= dt
			if tleft <= 0.0: crash("Time's up")
	if combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0: combo = 0
	shake = maxf(0.0, shake - dt * 1.5)
	pop_t = maxf(0.0, pop_t - dt)
	if state == "over" and over_t > 0.0: over_t -= dt
	rpm += ((1250.0 + gear(pc / b.top)[1] * 6200.0) - rpm) * 0.2
	update_audio(play and gas and not brk, pc)
	if state != "menu" and mode != 2:
		var nc := cars.size()
		for i in nc:
			var c = cars[i]
			var ms: float = c.bs
			for j in nc:
				if j != i and cars[j].o == c.o:
					var gp := dd(cars[j].z, c.z)
					if gp > 0.0 and gp < SL * 18.0: ms = minf(ms, cars[j].sp)
			c.a = minf(1.0, c.a + dt * 1.5)
			c.sp += (ms - c.sp) * minf(1.0, dt * 5.0)
			c.z = fmod(c.z + c.sp * dt, tl)
			for j in nc:
				if j != i and cars[j].o == c.o:
					var gp := dd(cars[j].z, c.z)
					if gp > 0.0 and gp < SL * 2.5:
						c.z = fmod(cars[j].z - SL * 2.5 + tl, tl); c.sp = minf(c.sp, cars[j].sp)
			var dz := dd(c.z, pos + PZ)
			if state == "play":
				var near := absf(c.o - px)
				if dz < SL * 0.5 and dz > -SL * 1.1 and near < 0.22 * (1.2 if c.k else 1.0):
					crash("Wiped out")
				elif c.pd > 0.0 and dz <= 0.0 and c.pd < SL * 30.0 and near < 0.5 and sp > MAXSP * 0.3:
					combo += 1; combo_t = 3.5
					var bn := 50 * combo
					bonus += bn
					if mode == 1: tleft += 1.5
					pop = "Close pass +%d" % bn; pop_t = 1.0
					play_sfx(whoosh_wav, -4.0)
			c.pd = dz
			if dz < -SL * 30.0 or dz > DD * SL * 1.6: place(i, DD * (0.8 + randf() * 0.08))

# ---------------- drawing helpers ----------------
func quad(x1: float, y1: float, x2: float, y2: float, x3: float, y3: float, x4: float, y4: float, c: Color) -> void:
	draw_primitive(PackedVector2Array([Vector2(x1, y1), Vector2(x2, y2), Vector2(x3, y3), Vector2(x4, y4)]),
		PackedColorArray([c, c, c, c]), PackedVector2Array())

func tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([col, col, col]), PackedVector2Array())

func txt(s: String, x: float, y: float, size: int, col: Color, center := true) -> void:
	var f := ThemeDB.fallback_font
	if center: draw_string(f, Vector2(x - 300.0, y), s, HORIZONTAL_ALIGNMENT_CENTER, 600.0, size, col)
	else: draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, col)

func button(r: Rect2, label: String, fill: Color, fg: Color, on := false, fsize := 20) -> void:
	draw_rect(r, fill)
	if on: draw_rect(r, Color("f4ede4"), false, 3.0)
	if label != "": txt(label, r.position.x + r.size.x / 2.0, r.position.y + r.size.y / 2.0 + fsize * 0.35, maxi(10, fsize), fg)

func project(y: float, z: float, cx: float, cy: float, cz: float) -> Array:
	var zr := z - cz
	var s := CD / zr
	var xs := world_sx()
	return [zr, s, roundf(W / 2.0 - s * cx * xs), roundf(H / 2.0 - s * (y - cy) * H / 2.0), roundf(s * RW * xs)]

func mountain(col: Color, par: float, hm: float, hy: float) -> void:
	var stp := clampf(minf(W, H) * 0.35, 110.0, 240.0)
	var raw := bgx * par * W
	var i0 := floori(raw / stp)
	var off := raw - i0 * stp
	var count := int(ceilf(W / stp)) + 3
	for i in range(-2, count):
		var k1 := i0 + i
		var k2 := k1 + 1
		var y1 := hy - (hm * 0.25 if (k1 & 1) != 0 else hm * (0.6 + 0.4 * absf(sin(k1 * 2.3))))
		var y2 := hy - (hm * 0.25 if (k2 & 1) != 0 else hm * (0.6 + 0.4 * absf(sin(k2 * 2.3))))
		var x1 := i * stp - off
		quad(x1, hy + 2.0, x1, y1, x1 + stp, y2, x1 + stp, hy + 2.0, col)

func pine(x: float, y: float, bw: float) -> void:
	var h := bw * 2.3
	draw_rect(Rect2(x - bw * 0.06, y - bw * 0.25, bw * 0.12, bw * 0.25), Color("2b1d3a"))
	for t in 2:
		var by := y - bw * 0.2 - t * h * 0.3
		var tw := bw * (1.0 - t * 0.3)
		var th := h * 0.55
		tri(Vector2(x - tw / 2.0, by), Vector2(x, by), Vector2(x, by - th), Color("1d5552"))
		tri(Vector2(x, by), Vector2(x + tw / 2.0, by), Vector2(x, by - th), Color("2a7068"))

func car_sprite(x: float, y: float, w: float, h: float, truck: bool, col: Color, a: float, cl: float) -> void:
	col.a = a
	var dk := Color(0, 0, 0, 0.2 * a)
	var wh := Color(0.106, 0.094, 0.188, a)
	var red := Color(1.0, 0.23, 0.23, a)
	var q := func(x1, y1, x2, y2, x3, y3, x4, y4, c): quad(x1, minf(y1, cl), x2, minf(y2, cl), x3, minf(y3, cl), x4, minf(y4, cl), c)
	if truck:
		q.call(x - w / 2, y - h * 1.25, x + w / 2, y - h * 1.25, x + w / 2, y - h * 0.15, x - w / 2, y - h * 0.15, col)
		q.call(x, y - h * 1.25, x + w / 2, y - h * 1.25, x + w / 2, y - h * 0.15, x, y - h * 0.15, dk)
		q.call(x - w / 2, y - h * 0.2, x + w / 2, y - h * 0.2, x + w / 2, y, x - w / 2, y, wh)
		for rx in [x - w * 0.46, x + w * 0.32]:
			q.call(rx, y - h * 0.45, rx + w * 0.14, y - h * 0.45, rx + w * 0.14, y - h * 0.33, rx, y - h * 0.33, red)
		return
	q.call(x - w / 2, y - h * 0.6, x + w / 2, y - h * 0.6, x + w * 0.46, y - h * 0.1, x - w * 0.46, y - h * 0.1, col)
	q.call(x, y - h * 0.6, x + w / 2, y - h * 0.6, x + w * 0.46, y - h * 0.1, x, y - h * 0.1, dk)
	q.call(x - w * 0.38, y - h * 0.6, x - w * 0.28, y - h, x + w * 0.28, y - h, x + w * 0.38, y - h * 0.6, col)
	q.call(x - w * 0.32, y - h * 0.62, x - w * 0.24, y - h * 0.92, x + w * 0.24, y - h * 0.92, x + w * 0.32, y - h * 0.62, Color(0.137, 0.114, 0.259, a))
	q.call(x - w * 0.46, y - h * 0.15, x + w * 0.46, y - h * 0.15, x + w * 0.46, y, x - w * 0.46, y, wh)
	for rx in [x - w * 0.46, x + w * 0.26]:
		q.call(rx, y - h * 0.5, rx + w * 0.2, y - h * 0.5, rx + w * 0.2, y - h * 0.38, rx, y - h * 0.38, red)

# ---------------- main draw ----------------
func _draw() -> void:
	sync_viewport()
	var xs := world_sx()
	var hy := H * 0.5
	var lean := -steer * 0.045 * minf(1.0, sp / MAXSP * 1.6)
	var shx := (randf() - 0.5) * shake * 14.0
	var shy := (randf() - 0.5) * shake * 14.0
	var world_xf := Transform2D(0.0, Vector2(W * 0.5 + shx, H * 0.5 + shy)) * Transform2D(lean, Vector2.ZERO).scaled(Vector2(1.12, 1.12)) * Transform2D(0.0, Vector2(-W * 0.5, -H * 0.5))
	draw_set_transform_matrix(world_xf)
	var c0 := Color("1b1e44"); var c1 := Color("6b3f7a"); var c2 := Color("f08a5d")
	for i in 48:
		var t := (i + 0.5) / 48.0
		var c := c0.lerp(c1, t / 0.55) if t < 0.55 else c1.lerp(c2, (t - 0.55) / 0.45)
		draw_rect(Rect2(-W * 0.15, hy * i / 48.0 - H * 0.1, W * 1.3, hy / 48.0 + 1.0 + (H * 0.1 if i == 0 else 0.0)), c)
	draw_circle(Vector2(W * 0.62, hy - H * 0.03), H * 0.09, Color("ffcf8a"))
	mountain(Color("4a3470"), 0.5, H * 0.16, hy)
	mountain(Color("2f2358"), 1.0, H * 0.1, hy)
	draw_rect(Rect2(-W * 0.1, hy, W * 1.2, H), Color("2a615f"))
	var bi := int(pos / SL) % nseg
	var bp := fmod(pos, SL) / SL
	var pidx := int((pos + PZ) / SL) % nseg
	var cy := CH + lerpf(seg_y1[pidx], seg_y2[pidx], fmod(pos + PZ, SL) / SL)
	var x := 0.0
	var dx := -seg_c[bi] * bp
	var maxy := H
	var pr := []
	for k in DD:
		var idx := (bi + k) % nseg
		var cz := pos - (tl if idx < bi else 0.0)
		var cx := px * RW - x
		var p1 := project(seg_y1[idx], idx * SL, cx, cy, cz)
		var p2 := project(seg_y2[idx], idx * SL + SL, cx - dx, cy, cz)
		x += dx; dx += seg_c[idx]
		var ok: bool = not (p1[0] <= CD or p2[3] >= p1[3] or p2[3] >= maxy)
		pr.append([p1, p2, maxy, ok])
		if ok: maxy = p1[3]
	for k in range(DD - 1, -1, -1):
		if not pr[k][3]: continue
		var a: Array = pr[k][0]
		var b: Array = pr[k][1]
		var idx := (bi + k) % nseg
		var alt := ((idx >> 1) & 1) == 1
		draw_rect(Rect2(-W * 0.1, b[3], W * 1.2, a[3] - b[3] + 1.0), Color("2f6b6a") if alt else Color("2a615f"))
		var r1: float = a[4] / 6.0
		var r2: float = b[4] / 6.0
		var rc := Color("d4513f") if alt else Color("e9e1d4")
		quad(a[2] - a[4] - r1, a[3], a[2] - a[4], a[3], b[2] - b[4], b[3], b[2] - b[4] - r2, b[3], rc)
		quad(a[2] + a[4] + r1, a[3], a[2] + a[4], a[3], b[2] + b[4], b[3], b[2] + b[4] + r2, b[3], rc)
		quad(a[2] - a[4], a[3], a[2] + a[4], a[3], b[2] + b[4], b[3], b[2] - b[4], b[3], Color("3b3f58") if alt else Color("363a52"))
		if not alt:
			for l in range(1, 3):
				var f := l / 3.0 * 2.0 - 1.0
				var w1: float = a[4] / 40.0
				var w2: float = b[4] / 40.0
				quad(a[2] + a[4] * f - w1, a[3], a[2] + a[4] * f + w1, a[3], b[2] + b[4] * f + w2, b[3], b[2] + b[4] * f - w2, b[3], Color(0.96, 0.93, 0.89, 0.8))
		draw_rect(Rect2(-W * 0.1, b[3], W * 1.2, a[3] - b[3] + 1.0), Color(0.604, 0.373, 0.494, fog(k)))
		if tree_s[idx] > 0.0:
			var bw: float = a[1] * xs * 700.0 * tree_s[idx]
			if bw > 2.0: pine(a[2] + a[1] * tree_o[idx] * RW * xs, a[3], bw)
	if state != "menu" and mode != 2:
		var vc := []
		for i in cars.size():
			var kk := (int(cars[i].z / SL) % nseg + nseg - bi) % nseg
			if kk < DD and pr[kk][0][0] > CD: vc.append([dd(cars[i].z, pos), i, kk])
		vc.sort_custom(func(u, v): return u[0] > v[0])
		for e in vc:
			var c = cars[e[1]]
			var p1: Array = pr[e[2]][0]
			var p2: Array = pr[e[2]][1]
			var t := fmod(c.z, SL) / SL
			var s := lerpf(p1[1], p2[1], t)
			var sx: float = lerpf(p1[2], p2[2], t) + s * c.o * RW * xs
			var sy := lerpf(p1[3], p2[3], t)
			var cw := s * xs * (700.0 if c.k else 600.0)
			var ch := s * xs * (700.0 if c.k else 480.0)
			car_sprite(sx, sy, cw, ch, c.k, c.col, maxf(0.0, 1.0 - fog(e[2])) * c.a, pr[e[2]][2])
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_bike()
	if shake > 0.0: draw_rect(Rect2(0, 0, W, H), Color(1.0, 0.2, 0.15, shake * 0.35))
	draw_ui()

func fog(k: int) -> float: return 1.0 - exp(-pow(k / float(DD), 2.0) * 5.0)

func gauge(x: float, y: float, r: float, v: float, big: String, sm: String) -> void:
	draw_circle(Vector2(x, y), r, Color("0e0d1a"))
	draw_circle(Vector2(x, y), r * 0.88, Color("1c1836"))
	for i in 9:
		var a := deg_to_rad(135.0 + i * 33.75)
		draw_line(Vector2(x + cos(a) * r * 0.72, y + sin(a) * r * 0.72), Vector2(x + cos(a) * r * 0.84, y + sin(a) * r * 0.84), Color("8a76b4"), r * 0.05)
	var an := deg_to_rad(135.0 + clampf(v, 0.0, 1.0) * 270.0)
	draw_line(Vector2(x, y), Vector2(x + cos(an) * r * 0.76, y + sin(an) * r * 0.76), Color("ff6b5e"), r * 0.08)
	draw_circle(Vector2(x, y), r * 0.1, Color("0e0d1a"))
	txt(big, x, y + r * 0.62, int(r * 0.42), Color("f4ede4"))
	txt(sm, x, y - r * 0.3, int(r * 0.2), Color("b9acd3"))

func draw_bike() -> void:
	var b = BIKES[bike]
	var r := minf(W * 0.11, H * 0.09)
	var k := r / 5.6
	var hu := minf(k, W / 100.0)
	var pc := sp / MAXSP
	var gr: int = gear(pc / b.top)[0]
	if pc > 0.6:
		var sl_col := Color(0.957, 0.929, 0.894, 0.12)
		for i in 10:
			var a := randf() * TAU
			var r1 := k * (30.0 + randf() * 10.0)
			var r2 := r1 + k * (8.0 + pc * 14.0)
			draw_line(
				Vector2(W * 0.5 + cos(a) * r1 * 1.3, H * 0.45 + sin(a) * r1 * 0.8),
				Vector2(W * 0.5 + cos(a) * r2 * 1.3, H * 0.45 + sin(a) * r2 * 0.8),
				sl_col, maxf(1.0, k * 0.25)
			)
	var vib := sin(Time.get_ticks_msec() / 55.0) * pc * k * 0.2
	var tk := Color(TANKS[tank])
	var sh := Color(0, 0, 0, 0.2)
	var hi := Color(1, 1, 1, 0.12)
	# tank (scaled per bike)
	draw_set_transform(Vector2(W / 2.0, H + vib), 0.0, Vector2(b.tw, b.th))
	quad(-hu * 40, 0, -hu * 25, -k * 5, 0, -k * 12, 0, 0, tk)
	quad(0, 0, 0, -k * 12, hu * 25, -k * 5, hu * 40, 0, tk)
	quad(0, -k * 12, hu * 25, -k * 5, hu * 40, 0, 0, 0, sh)
	quad(-hu * 25, -k * 5, -hu * 12, -k * 10.6, -hu * 12, -k * 7.6, -hu * 26, -k * 2.5, hi)
	if STRIPES[stripe] != "none":
		quad(-k * 1.6, -k * 12, k * 1.6, -k * 12, k * 2.8, 0, -k * 2.8, 0, Color(STRIPES[stripe]))
	# handlebars, levers, mirror stalks, mirrors + dials (rotate with steering)
	draw_set_transform(Vector2(W / 2.0 + steer * k * 1.2, H + vib - k * 8.0), steer * 0.1, Vector2.ONE)
	quad(-k * 13, k * 7, -k * 9, -k, k * 9, -k, k * 13, k * 7, Color("15132a"))
	for d in [-1.0, 1.0]:
		draw_line(Vector2(d * k * 10, k * 2), Vector2(d * hu * 33, -k * 1.5), Color("0e0d1a"), k * 2.0)
		draw_line(Vector2(d * hu * 33, -k * 1.5), Vector2(d * hu * 42, -k * 3), Color("2a2740"), k * 3.4)
		draw_line(Vector2(d * hu * 30, -k * 2.2), Vector2(d * hu * 25, -k * 6.5), Color("5a4f7a"), k * 0.7)
		draw_line(Vector2(d * hu * 37, -k * 3), Vector2(d * hu * 38.5, -k * 9), Color("0e0d1a"), k * 0.9)
		var mx: float = d * hu * 38.5
		quad(mx - k * 5, -k * 9, mx + k * 5, -k * 9, mx + k * 4.6, -k * 15, mx - k * 4.6, -k * 15, Color("0e0d1a"))
		quad(mx - k * 4, -k * 9.8, mx + k * 4, -k * 9.8, mx + k * 3.7, -k * 14.2, mx - k * 3.7, -k * 14.2, Color("8a76b4"))
		quad(mx - k * 4, -k * 12, mx + k * 4, -k * 12, mx + k * 3.9, -k * 13, mx - k * 3.9, -k * 13, Color(1.0, 0.702, 0.278, 0.6))
	gauge(-k * 6.6, -k * 6.0, r, pc, str(int(pc * 180.0)), "km/h")
	gauge(k * 6.6, -k * 6.0, r, (rpm - 1000.0) / 7500.0, "N" if sp < 5.0 else str(gr + 1), "%.1fk" % (rpm / 1000.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func draw_stripe_swatch(r: Rect2, idx: int, on: bool) -> void:
	if STRIPES[idx] == "none":
		draw_rect(r, Color("221c40"))
		draw_line(r.position, r.position + r.size, Color("ffb347"), 2.0)
		if on: draw_rect(r, Color("f4ede4"), false, 3.0)
	else:
		button(r, "", Color(STRIPES[idx]), Color("f4ede4"), on)

func draw_ui() -> void:
	var amber := Color("ffb347"); var bone := Color("f4ede4"); var plum := Color("2a2545"); var ink := Color("14122b")
	var panel := Color(0.08, 0.07, 0.17, 0.88)
	button(mute_rect(), "Snd Off" if muted else "Snd On", Color(0.08, 0.07, 0.17, 0.65), bone, false, 14)
	if can_flip_window():
		button(flip_rect(), "H/V", Color(0.08, 0.07, 0.17, 0.65), bone, false, 14)
	if state == "menu":
		var rc := menu_rects()
		var x0: float = rc.x0
		var y0: float = rc.y0
		var pw: float = rc.pw
		var ph: float = rc.ph
		var sc: float = rc.sc
		var b = BIKES[bike]
		var stats := [["Top speed", b.top], ["Accel", b.acc / 1.3], ["Handling", b.hnd / 1.2], ["Braking", b.brk / 1.2]]
		draw_rect(Rect2(x0, y0, pw, ph), panel)
		if rc.wide:
			var lx: float = rc.lx
			var rx: float = rc.rx
			var cw: float = rc.cw
			var lcx := lx + cw * 0.5
			txt("HIGHWAY WEAVER", lcx, y0 + 40.0 * sc, maxi(18, int(28.0 * sc)), amber)
			txt("One-way traffic. Dusk light. Don't blink.", lcx, y0 + 64.0 * sc, maxi(11, int(13.0 * sc)), bone)
			txt("Best %d pts" % best, lcx, y0 + 88.0 * sc, maxi(12, int(15.0 * sc)), amber)
			for i in 3: button(rc.modes[i], MODES[i], plum, bone, mode == i, int(15.0 * sc))
			txt(MODE_DESC[mode], lcx, y0 + 166.0 * sc, maxi(10, int(13.0 * sc)), Color("d8cfe6"))
			txt("Tank colour", lx, y0 + 220.0 * sc, maxi(11, int(14.0 * sc)), Color("b9acd3"), false)
			for i in 7: button(rc.tanks[i], "", Color(TANKS[i]), bone, tank == i)
			txt("Stripe", lx, y0 + 286.0 * sc, maxi(11, int(14.0 * sc)), Color("b9acd3"), false)
			for i in 4: draw_stripe_swatch(rc.stripes[i], i, stripe == i)
			for i in 4: button(rc.bikes[i], BIKES[i].n, plum, bone, bike == i, int(14.0 * sc))
			for j in 4:
				var sy := y0 + (90.0 + j * 34.0) * sc
				txt(stats[j][0], rx, sy + 12.0 * sc, maxi(11, int(14.0 * sc)), Color("b9acd3"), false)
				draw_rect(Rect2(rx + 88.0, sy + 3.0 * sc, cw - 92.0, 10.0 * sc), plum)
				draw_rect(Rect2(rx + 88.0, sy + 3.0 * sc, (cw - 92.0) * stats[j][1], 10.0 * sc), amber)
			button(rc.ride, "RIDE", amber, ink, false, int(22.0 * sc))
		else:
			txt("HIGHWAY WEAVER", W / 2.0, y0 + 46.0 * sc, maxi(20, int(36.0 * sc)), amber)
			txt("One-way traffic. Dusk light. Don't blink.", W / 2.0, y0 + 72.0 * sc, maxi(11, int(15.0 * sc)), bone)
			txt("Best %d pts" % best, W / 2.0, y0 + 92.0 * sc, maxi(12, int(17.0 * sc)), amber)
			for i in 3: button(rc.modes[i], MODES[i], plum, bone, mode == i, int(17.0 * sc))
			txt(MODE_DESC[mode], W / 2.0, y0 + 166.0 * sc, maxi(11, int(14.0 * sc)), Color("d8cfe6"))
			for i in 4: button(rc.bikes[i], BIKES[i].n, plum, bone, bike == i, int(15.0 * sc))
			for j in 4:
				var sy := y0 + (254.0 + j * 23.0) * sc
				txt(stats[j][0], x0 + 14.0, sy + 12.0 * sc, maxi(11, int(14.0 * sc)), Color("b9acd3"), false)
				draw_rect(Rect2(x0 + 110.0, sy + 2.0 * sc, pw - 130.0, 10.0 * sc), plum)
				draw_rect(Rect2(x0 + 110.0, sy + 2.0 * sc, (pw - 130.0) * stats[j][1], 10.0 * sc), amber)
			txt("Tank colour", x0 + 14.0, y0 + 358.0 * sc, maxi(11, int(14.0 * sc)), Color("b9acd3"), false)
			for i in 7: button(rc.tanks[i], "", Color(TANKS[i]), bone, tank == i)
			txt("Stripe", x0 + 14.0, y0 + 418.0 * sc, maxi(11, int(14.0 * sc)), Color("b9acd3"), false)
			for i in 4: draw_stripe_swatch(rc.stripes[i], i, stripe == i)
			button(rc.ride, "RIDE", amber, ink, false, int(22.0 * sc))
		if rc.tip_y < H - 4.0:
			txt("Keys: arrows/WASD, Space brakes, M mute, F2 flips H/V.", W / 2.0, rc.tip_y, maxi(10, int(13.0 * sc)), Color("b9acd3"))
	elif state == "play":
		txt("%.2f km" % (dist / 1000.0) if mode == 2 else str(score()), 14.0, 44.0, 38, bone, false)
		if combo > 1: txt("Combo x%d" % combo, 14.0, 70.0, 24, amber, false)
		txt("%ds" % ceili(maxf(0.0, tleft)) if mode == 1 else "Best %d" % best, W / 2.0, 36.0, 24, bone)
		if pop_t > 0.0: txt(pop, W / 2.0, H * 0.24, 30, Color(amber, minf(pop_t, 1.0)))
		button(Rect2(W - 84.0, 10.0, 74.0, 34.0), "Menu", Color(0.08, 0.07, 0.17, 0.6), bone, false, 16)
		var cl := ctrl_layout()
		var sr: float = cl.r
		for z in [[cl.l, "<"], [cl.r_btn, ">"]]:
			var pos_z: Vector2 = z[0]
			draw_circle(pos_z, sr, Color(0.08, 0.07, 0.17, 0.35))
			txt(z[1], pos_z.x, pos_z.y + sr * 0.32, maxi(16, int(sr * 0.9)), bone)
		var gc: Vector2 = cl.gas
		var gr_sz: float = cl.gr
		draw_circle(gc, gr_sz, Color(amber, 0.3))
		txt("GAS", gc.x, gc.y + gr_sz * 0.2, maxi(13, int(gr_sz * 0.5)), bone)
		var bc: Vector2 = cl.brk
		var br_sz: float = cl.br
		draw_circle(bc, br_sz, Color(1.0, 0.42, 0.37, 0.3))
		txt("BRK", bc.x, bc.y + br_sz * 0.22, maxi(12, int(br_sz * 0.55)), bone)
	elif state == "over" and over_t <= 0.0:
		var oc := over_rect()
		var x0: float = oc.x0
		var y0: float = oc.y0
		var pw: float = oc.pw
		var ph: float = oc.ph
		var sc: float = oc.sc
		draw_rect(Rect2(x0, y0, pw, ph), panel)
		txt(why, W / 2.0, y0 + 50.0 * sc, maxi(18, int(32.0 * sc)), amber)
		txt(str(score()), W / 2.0, y0 + 120.0 * sc, maxi(30, int(62.0 * sc)), amber)
		txt("Best %d pts" % best, W / 2.0, y0 + 156.0 * sc, maxi(13, int(20.0 * sc)), bone)
		button(oc.again, "RIDE AGAIN", amber, ink, false, int(20.0 * sc))
		button(oc.menu, "Menu", plum, bone, false, int(18.0 * sc))
