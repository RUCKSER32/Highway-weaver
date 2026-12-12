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
var best := 0
var over_t := 0.0
var why := ""
var pop := ""
var pop_t := 0.0
var cars := []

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
	best = maxi(best, score())

# ---------------- input ----------------
func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		click(get_global_mouse_position())
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ENTER and state != "play": start()
		elif ev.keycode == KEY_ESCAPE and state == "play": state = "menu"

func menu_rects() -> Dictionary:
	var pw := minf(W - 24.0, 420.0)
	var x0 := (W - pw) / 2.0
	var bw := (pw - 32.0) / 3.0
	var modes := []
	for i in 3: modes.append(Rect2(x0 + 8.0 + i * (bw + 8.0), 120.0, bw, 40.0))
	var bikes := []
	var kw := (pw - 40.0) / 4.0
	for i in 4: bikes.append(Rect2(x0 + 8.0 + i * (kw + 8.0), 210.0, kw, 40.0))
	var tanks := []
	var sw := (pw - 28.0) / 7.0
	for i in 7: tanks.append(Rect2(x0 + 14.0 + i * sw, 392.0, sw - 6.0, 28.0))
	return {"x0": x0, "pw": pw, "modes": modes, "bikes": bikes, "tanks": tanks, "ride": Rect2(x0 + 8.0, 436.0, pw - 16.0, 56.0)}

func click(p: Vector2) -> void:
	if state == "menu":
		var rc := menu_rects()
		for i in 3:
			if rc.modes[i].has_point(p):
				mode = i
		for i in 4:
			if rc.bikes[i].has_point(p):
				bike = i
		for i in 7:
			if rc.tanks[i].has_point(p):
				tank = i
		if rc.ride.has_point(p): start()
	elif state == "play":
		if Rect2(W - 84.0, 10.0, 74.0, 34.0).has_point(p): state = "menu"
	elif state == "over" and over_t <= 0.0:
		var pw := minf(W - 24.0, 420.0)
		var x0 := (W - pw) / 2.0
		var y := H * 0.18
		if Rect2(x0 + 8.0, y + 176.0, pw - 16.0, 54.0).has_point(p): start()
		elif Rect2(x0 + 8.0, y + 240.0, pw - 16.0, 44.0).has_point(p): state = "menu"

func gear(gp: float) -> Array:
	var g := [0.14, 0.26, 0.4, 0.56, 0.76, 1.0]
	var gr := 0
	while gr < 5 and gp > g[gr]: gr += 1
	var lo: float = g[gr - 1] * 0.75 if gr > 0 else 0.0
	return [gr, clampf((gp - lo) / (g[gr] - lo), 0.0, 1.0)]

# ---------------- update ----------------
func _process(delta: float) -> void:
	update_game(minf(delta, 0.05))
	queue_redraw()

func update_game(dt: float) -> void:
	var b = BIKES[bike]
	var play := state == "play"
	var l := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var r := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	var gas := Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)
	var brk := Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_SPACE)
	if play and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):   # touch is emulated as mouse
		var m := get_global_mouse_position()
		if m.y > H * 0.45:
			if m.x < W * 0.25: l = true
			elif m.x < W * 0.5: r = true
			elif m.y < H * 0.78: gas = true
			else: brk = true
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

func button(r: Rect2, label: String, fill: Color, fg: Color, on := false) -> void:
	draw_rect(r, fill)
	if on: draw_rect(r, Color("f4ede4"), false, 3.0)
	if label != "": txt(label, r.position.x + r.size.x / 2.0, r.position.y + r.size.y / 2.0 + 7.0, 20, fg)

func project(y: float, z: float, cx: float, cy: float, cz: float) -> Array:
	var zr := z - cz
	var s := CD / zr
	return [zr, s, roundf(W / 2.0 - s * cx * W / 2.0), roundf(H / 2.0 - s * (y - cy) * H / 2.0), roundf(s * RW * W / 2.0)]

func mountain(col: Color, par: float, hm: float, hy: float) -> void:
	var stp := W / 4.0
	var raw := bgx * par * W
	var i0 := floori(raw / stp)
	var off := raw - i0 * stp
	for i in range(-2, 6):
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
	var vs := get_viewport_rect().size
	W = vs.x; H = vs.y
	var hy := H * 0.5
	var c0 := Color("1b1e44"); var c1 := Color("6b3f7a"); var c2 := Color("f08a5d")
	for i in 48:
		var t := (i + 0.5) / 48.0
		var c := c0.lerp(c1, t / 0.55) if t < 0.55 else c1.lerp(c2, (t - 0.55) / 0.45)
		draw_rect(Rect2(0.0, hy * i / 48.0, W, hy / 48.0 + 1.0), c)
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
			var bw: float = a[1] * W / 2.0 * 700.0 * tree_s[idx]
			if bw > 2.0: pine(a[2] + a[1] * tree_o[idx] * RW * W / 2.0, a[3], bw)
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
			var sx: float = lerpf(p1[2], p2[2], t) + s * c.o * RW * W / 2.0
			var sy := lerpf(p1[3], p2[3], t)
			var cw := s * W / 2.0 * (700.0 if c.k else 600.0)
			var ch := s * W / 2.0 * (700.0 if c.k else 480.0)
			car_sprite(sx, sy, cw, ch, c.k, c.col, maxf(0.0, 1.0 - fog(e[2])) * c.a, pr[e[2]][2])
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
	var vib := sin(Time.get_ticks_msec() / 55.0) * pc * k * 0.2
	var tk := Color(TANKS[tank])
	var sh := Color(0, 0, 0, 0.2)
	# tank (scaled per bike)
	draw_set_transform(Vector2(W / 2.0, H + vib), 0.0, Vector2(b.tw, b.th))
	quad(-hu * 40, 0, -hu * 25, -k * 5, 0, -k * 12, 0, 0, tk)
	quad(0, 0, 0, -k * 12, hu * 25, -k * 5, hu * 40, 0, tk)
	quad(0, -k * 12, hu * 25, -k * 5, hu * 40, 0, 0, 0, sh)
	quad(-k * 1.6, -k * 12, k * 1.6, -k * 12, k * 2.8, 0, -k * 2.8, 0, Color("f4ede4"))
	# handlebars + dials (rotate with steering)
	draw_set_transform(Vector2(W / 2.0 + steer * k * 1.2, H + vib - k * 8.0), steer * 0.1, Vector2.ONE)
	quad(-k * 13, k * 7, -k * 9, -k, k * 9, -k, k * 13, k * 7, Color("15132a"))
	for d in [-1.0, 1.0]:
		draw_line(Vector2(d * k * 10, k * 2), Vector2(d * hu * 33, -k * 1.5), Color("0e0d1a"), k * 2.0)
		draw_line(Vector2(d * hu * 33, -k * 1.5), Vector2(d * hu * 42, -k * 3), Color("2a2740"), k * 3.4)
		var mx: float = d * hu * 38.5
		quad(mx - k * 5, -k * 9, mx + k * 5, -k * 9, mx + k * 4.6, -k * 15, mx - k * 4.6, -k * 15, Color("0e0d1a"))
		quad(mx - k * 4, -k * 9.8, mx + k * 4, -k * 9.8, mx + k * 3.7, -k * 14.2, mx - k * 3.7, -k * 14.2, Color("8a76b4"))
	gauge(-k * 6.6, -k * 6.0, r, pc, str(int(pc * 180.0)), "km/h")
	gauge(k * 6.6, -k * 6.0, r, (rpm - 1000.0) / 7500.0, "N" if sp < 5.0 else str(gr + 1), "%.1fk" % (rpm / 1000.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func draw_ui() -> void:
	var amber := Color("ffb347"); var bone := Color("f4ede4"); var plum := Color("2a2545"); var ink := Color("14122b")
	var panel := Color(0.08, 0.07, 0.17, 0.88)
	if state == "menu":
		var rc := menu_rects()
		var x0: float = rc.x0
		var pw: float = rc.pw
		draw_rect(Rect2(x0, 14.0, pw, 490.0), panel)
		txt("HIGHWAY WEAVER", W / 2, 62.0, 38, amber)
		txt("One-way traffic. Dusk light. Don't blink.", W / 2, 88.0, 16, bone)
		txt("Best %d pts" % best, W / 2, 108.0, 18, amber)
		for i in 3: button(rc.modes[i], MODES[i], plum, bone, mode == i)
		txt(MODE_DESC[mode], W / 2, 184.0, 15, Color("d8cfe6"))
		for i in 4: button(rc.bikes[i], BIKES[i].n, plum, bone, bike == i)
		var b = BIKES[bike]
		var stats := [["Top speed", b.top], ["Accel", b.acc / 1.3], ["Handling", b.hnd / 1.2], ["Braking", b.brk / 1.2]]
		for j in 4:
			var y := 276.0 + j * 24.0
			txt(stats[j][0], x0 + 14.0, y + 12.0, 15, Color("b9acd3"), false)
			draw_rect(Rect2(x0 + 110.0, y + 2.0, pw - 130.0, 10.0), plum)
			draw_rect(Rect2(x0 + 110.0, y + 2.0, (pw - 130.0) * stats[j][1], 10.0), amber)
		txt("Tank colour", x0 + 14.0, 384.0, 15, Color("b9acd3"), false)
		for i in 7: button(rc.tanks[i], "", Color(TANKS[i]), bone, tank == i)
		button(rc.ride, "RIDE", amber, ink)
		txt("Keys: arrows/WASD, Space brakes. Touch: left side steers, right side gas/brake.", W / 2, 524.0, 13, Color("b9acd3"))
	elif state == "play":
		txt("%.2f km" % (dist / 1000.0) if mode == 2 else str(score()), 14.0, 44.0, 38, bone, false)
		if combo > 1: txt("Combo x%d" % combo, 14.0, 70.0, 24, amber, false)
		txt("%ds" % ceili(maxf(0.0, tleft)) if mode == 1 else "Best %d" % best, W / 2, 36.0, 24, bone)
		if pop_t > 0.0: txt(pop, W / 2, H * 0.24, 30, Color(amber, minf(pop_t, 1.0)))
		button(Rect2(W - 84.0, 10.0, 74.0, 34.0), "Menu", Color(0.08, 0.07, 0.17, 0.6), bone)
		for z in [[W * 0.125, "<"], [W * 0.375, ">"]]:
			draw_circle(Vector2(z[0], H - 70.0), 32.0, Color(0.08, 0.07, 0.17, 0.35))
			txt(z[1], z[0], H - 60.0, 30, bone)
		draw_circle(Vector2(W * 0.75, H * 0.66), 40.0, Color(amber, 0.3))
		txt("GAS", W * 0.75, H * 0.66 + 7.0, 22, bone)
		draw_circle(Vector2(W * 0.75, H - 50.0), 30.0, Color(1.0, 0.42, 0.37, 0.3))
		txt("BRK", W * 0.75, H - 44.0, 18, bone)
	elif state == "over" and over_t <= 0.0:
		var pw := minf(W - 24.0, 420.0)
		var x0 := (W - pw) / 2.0
		var y := H * 0.18
		draw_rect(Rect2(x0, y, pw, 300.0), panel)
		txt(why, W / 2, y + 50.0, 32, amber)
		txt(str(score()), W / 2, y + 120.0, 62, amber)
		txt("Best %d pts" % best, W / 2, y + 156.0, 20, bone)
		button(Rect2(x0 + 8.0, y + 176.0, pw - 16.0, 54.0), "RIDE AGAIN", amber, ink)
		button(Rect2(x0 + 8.0, y + 240.0, pw - 16.0, 44.0), "Menu", plum, bone)
