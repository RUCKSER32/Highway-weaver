class_name GameHUD
extends Control

var main: Node3D
var W := 480.0
var H := 820.0
var class_idx := 0

func is_landscape() -> bool:
	return W > H * 1.1

func filtered_bikes() -> Array:
	var cls: String = BikeCatalog.CLASSES[class_idx]
	var out := []
	for i in BikeCatalog.BIKES.size():
		if cls == "All" or BikeCatalog.BIKES[i].cls == cls:
			out.append(i)
	return out

func txt(s: String, x: float, y: float, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, max_w := 600.0) -> void:
	var f := ThemeDB.fallback_font
	var sz := maxi(10, size)
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		draw_string(f, Vector2(x - max_w * 0.5, y), s, HORIZONTAL_ALIGNMENT_CENTER, max_w, sz, col)
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		draw_string(f, Vector2(x - max_w, y), s, HORIZONTAL_ALIGNMENT_RIGHT, max_w, sz, col)
	else:
		draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sz, col)

func btn(r: Rect2, label: String, fill: Color, fg: Color, on := false, fsize := 16, border := Color("f4ede4")) -> void:
	draw_rect(r, fill)
	if on: draw_rect(r, border, false, 2.5)
	if label != "":
		txt(label, r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5 + fsize * 0.35, fsize, fg, HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 20.0)

func draw_stripe_swatch(r: Rect2, idx: int, on: bool) -> void:
	if BikeCatalog.STRIPES[idx] == "none":
		draw_rect(r, Color("221c40"))
		draw_line(r.position, r.position + r.size, Color("ffb347"), 2.0)
		if on: draw_rect(r, Color("f4ede4"), false, 2.5)
	else:
		btn(r, "", Color(BikeCatalog.STRIPES[idx]), Color("f4ede4"), on)

func top_rects() -> Dictionary:
	var x := W - 10.0
	var out := {}
	if main.state == "play":
		out["menu"] = Rect2(x - 68.0, 10.0, 68.0, 32.0)
		x -= 74.0
	out["mute"] = Rect2(x - 68.0, 10.0, 68.0, 32.0)
	x -= 74.0
	out["cam"] = Rect2(x - 74.0, 10.0, 74.0, 32.0)
	x -= 80.0
	if main.can_flip_window():
		out["flip"] = Rect2(x - 48.0, 10.0, 48.0, 32.0)
	return out

func menu_rects() -> Dictionary:
	var wide := (W >= 620.0 and is_landscape())
	if wide:
		# Left-docked compact panel in landscape so the 3D bike showcase sits completely unobstructed on the right!
		var pw := minf(W * 0.46, 420.0)
		var ph := minf(H - 58.0, 440.0)
		var sc := ph / 440.0
		var x0 := 14.0
		var y0 := maxf(46.0, (H - ph) * 0.52)
		var cw := pw - 20.0
		var lx := x0 + 10.0
		var modes := []
		var bw := (cw - 10.0) / 3.0
		for i in 3: modes.append(Rect2(lx + i * (bw + 5.0), y0 + 52.0 * sc, bw, 26.0 * sc))
		var biomes := []
		var bmw := (cw - 10.0) / 3.0
		for i in 6:
			biomes.append(Rect2(lx + (i % 3) * (bmw + 5.0), y0 + (110.0 + int(i / 3) * 24.0) * sc, bmw, 21.0 * sc))
		var cls_rects := []
		var clw := (cw - 15.0) / 4.0
		for i in 8:
			cls_rects.append(Rect2(lx + (i % 4) * (clw + 5.0), y0 + (170.0 + int(i / 4) * 22.0) * sc, clw, 19.0 * sc))
		var tanks := []
		var sw := cw / 8.0
		for i in 8: tanks.append(Rect2(lx + i * sw, y0 + 318.0 * sc, sw - 4.0, 20.0 * sc))
		var stripes := []
		var stw := cw / 4.0
		for i in 4: stripes.append(Rect2(lx + i * stw, y0 + 354.0 * sc, stw - 5.0, 20.0 * sc))
		return {
			"wide": true, "sc": sc, "x0": x0, "y0": y0, "pw": pw, "ph": ph, "lx": lx, "cw": cw,
			"modes": modes, "biomes": biomes, "classes": cls_rects, "tanks": tanks, "stripes": stripes,
			"prev_bike": Rect2(lx, y0 + 218.0 * sc, 36.0, 28.0 * sc),
			"next_bike": Rect2(lx + cw - 36.0, y0 + 218.0 * sc, 36.0, 28.0 * sc),
			"ride": Rect2(lx, y0 + 384.0 * sc, cw, 44.0 * sc),
			"tip_y": y0 + ph + 16.0
		}
	# Compact bottom panel in portrait (leaves top ~48% completely open for 3D bike + skyline!)
	var pw := minf(W - 18.0, 430.0)
	var sc := clampf((H * 0.56) / 428.0, 0.54, 1.0)
	var ph := 424.0 * sc
	var x0 := (W - pw) * 0.5
	var y0 := H - ph - 20.0 * sc
	var cw := pw - 18.0
	var lx := x0 + 9.0
	var modes := []
	var bw := (cw - 10.0) / 3.0
	for i in 3: modes.append(Rect2(lx + i * (bw + 5.0), y0 + 48.0 * sc, bw, 25.0 * sc))
	var biomes := []
	var bmw := (cw - 10.0) / 3.0
	for i in 6:
		biomes.append(Rect2(lx + (i % 3) * (bmw + 5.0), y0 + (104.0 + int(i / 3) * 23.0) * sc, bmw, 20.0 * sc))
	var cls_rects := []
	var clw := (cw - 15.0) / 4.0
	for i in 8:
		cls_rects.append(Rect2(lx + (i % 4) * (clw + 5.0), y0 + (162.0 + int(i / 4) * 21.0) * sc, clw, 18.0 * sc))
	var tanks := []
	var sw := cw / 8.0
	for i in 8: tanks.append(Rect2(lx + i * sw, y0 + 312.0 * sc, sw - 4.0, 19.0 * sc))
	var stripes := []
	var stw := cw / 4.0
	for i in 4: stripes.append(Rect2(lx + i * stw, y0 + 346.0 * sc, stw - 5.0, 19.0 * sc))
	return {
		"wide": false, "sc": sc, "x0": x0, "y0": y0, "pw": pw, "ph": ph, "lx": lx, "cw": cw,
		"modes": modes, "biomes": biomes, "classes": cls_rects, "tanks": tanks, "stripes": stripes,
		"prev_bike": Rect2(lx, y0 + 210.0 * sc, 36.0, 26.0 * sc),
		"next_bike": Rect2(lx + cw - 36.0, y0 + 210.0 * sc, 36.0, 26.0 * sc),
		"ride": Rect2(lx, y0 + 374.0 * sc, cw, 40.0 * sc),
		"tip_y": y0 + ph + 14.0 * sc
	}

func over_rect() -> Dictionary:
	var pw := minf(W - 24.0, 420.0)
	var ph := minf(H - 64.0, 310.0)
	var sc := ph / 310.0
	var x0 := (W - pw) * 0.5
	var y0 := maxf(48.0, (H - ph) * 0.46)
	return {
		"x0": x0, "y0": y0, "pw": pw, "ph": ph, "sc": sc,
		"again": Rect2(x0 + 10.0, y0 + 184.0 * sc, pw - 20.0, 52.0 * sc),
		"menu": Rect2(x0 + 10.0, y0 + 246.0 * sc, pw - 20.0, 44.0 * sc)
	}

func ctrl_layout() -> Dictionary:
	var r := clampf(minf(W, H) * 0.068, 22.0, 34.0)
	var pad := clampf(minf(W, H) * 0.035, 12.0, 24.0)
	var lc := Vector2(pad + r, H - pad - r)
	var rc := Vector2(pad + r * 3.25, H - pad - r)
	var gr := r * 1.12
	var br := r * 0.88
	var gc: Vector2
	var bc: Vector2
	if is_landscape():
		gc = Vector2(W - pad - gr, H - pad - gr)
		bc = Vector2(W - pad - gr * 2.2 - br * 1.2, H - pad - br)
	else:
		bc = Vector2(W - pad - gr, H - pad - br)
		gc = Vector2(W - pad - gr, H - pad - br * 2.35 - gr * 1.1)
	return {"r": r, "gr": gr, "br": br, "l": lc, "r_btn": rc, "gas": gc, "brk": bc}

func handle_click(p: Vector2) -> bool:
	var tr := top_rects()
	if tr.has("menu") and tr.menu.has_point(p):
		main.go_menu()
		return true
	if tr.mute.has_point(p):
		main.toggle_mute()
		return true
	if tr.cam.has_point(p):
		main.toggle_camera()
		return true
	if tr.has("flip") and tr.flip.has_point(p):
		main.flip_orientation()
		return true
	if main.state == "menu":
		var rc := menu_rects()
		for i in 3:
			if rc.modes[i].has_point(p):
				main.set_mode(i); return true
		for i in 6:
			if rc.biomes[i].has_point(p):
				main.set_biome_choice(i - 1); return true
		for i in 8:
			if rc.classes[i].has_point(p):
				class_idx = i
				var fb := filtered_bikes()
				if not fb.has(main.bike_idx) and not fb.is_empty():
					main.set_bike(fb[0])
				return true
		if rc.prev_bike.has_point(p):
			_step_bike(-1); return true
		if rc.next_bike.has_point(p):
			_step_bike(1); return true
		for i in 8:
			if rc.tanks[i].has_point(p):
				main.set_tank(i - 1); return true
		for i in 4:
			if rc.stripes[i].has_point(p):
				main.set_stripe(i); return true
		if rc.ride.has_point(p):
			main.start(); return true
	elif main.state == "over" and main.over_t <= 0.0:
		var oc := over_rect()
		if oc.again.has_point(p):
			main.start(); return true
		if oc.menu.has_point(p):
			main.go_menu(); return true
	return false

func _step_bike(delta: int) -> void:
	var fb := filtered_bikes()
	if fb.is_empty(): return
	var pos := fb.find(main.bike_idx)
	if pos == -1:
		main.set_bike(fb[0])
	else:
		main.set_bike(fb[(pos + delta + fb.size()) % fb.size()])

func _draw() -> void:
	if main == null: return
	var vs := get_viewport_rect().size
	W = vs.x; H = vs.y
	var amber := Color("ffb347"); var bone := Color("f4ede4"); var plum := Color("24203d"); var ink := Color("121024")
	var panel := Color(0.06, 0.06, 0.13, 0.84)

	# Speed lines when pushing fast in play mode
	var pc: float = main.sp / main.MAXSP
	if main.state == "play" and pc > 0.55:
		var sl_col := Color(1.0, 0.96, 0.9, clampf((pc - 0.55) * 0.45, 0.04, 0.20))
		var sc_u := minf(W, H) * 0.014
		for i in 12:
			var a := randf() * TAU
			var r1 := sc_u * (24.0 + randf() * 14.0)
			var r2 := r1 + sc_u * (8.0 + pc * 18.0)
			draw_line(
				Vector2(W * 0.5 + cos(a) * r1 * 1.35, H * 0.44 + sin(a) * r1 * 0.85),
				Vector2(W * 0.5 + cos(a) * r2 * 1.35, H * 0.44 + sin(a) * r2 * 0.85),
				sl_col, maxf(1.2, sc_u * 0.25)
			)

	# Top-right action buttons
	var tr := top_rects()
	if tr.has("flip"):
		btn(tr.flip, "H/V", Color(0.06, 0.06, 0.13, 0.72), bone, false, 13)
	btn(tr.cam, "Cam: 1st" if main.cam_mode == 1 else "Cam: 3rd", Color(0.06, 0.06, 0.13, 0.72), amber, false, 13)
	btn(tr.mute, "Snd Off" if main.audio.muted else "Snd On", Color(0.06, 0.06, 0.13, 0.72), bone, false, 13)
	if tr.has("menu"):
		btn(tr.menu, "Menu", Color(0.06, 0.06, 0.13, 0.72), bone, false, 13)

	if main.state == "menu":
		_draw_menu(amber, bone, plum, ink, panel)
	elif main.state == "play":
		_draw_play_hud(amber, bone, pc)
	elif main.state == "over" and main.over_t <= 0.0:
		var oc := over_rect()
		var x0: float = oc.x0; var y0: float = oc.y0; var pw: float = oc.pw; var ph: float = oc.ph; var sc: float = oc.sc
		draw_rect(Rect2(x0, y0, pw, ph), panel)
		draw_rect(Rect2(x0, y0, pw, ph), Color("ff4d6d"), false, 2.0)
		txt(main.why, W * 0.5, y0 + 48.0 * sc, int(30.0 * sc), amber)
		txt(str(main.score()), W * 0.5, y0 + 112.0 * sc, int(56.0 * sc), bone)
		var bspec: Dictionary = BikeCatalog.BIKES[main.bike_idx]
		txt("%s · Best %d pts" % [bspec.n, main.best], W * 0.5, y0 + 150.0 * sc, int(17.0 * sc), Color("d8cfe6"))
		btn(oc.again, "RIDE AGAIN", amber, ink, false, int(19.0 * sc))
		btn(oc.menu, "Garage", plum, bone, false, int(17.0 * sc))

func _draw_menu(amber: Color, bone: Color, plum: Color, ink: Color, panel: Color) -> void:
	var rc := menu_rects()
	var x0: float = rc.x0; var y0: float = rc.y0; var pw: float = rc.pw; var ph: float = rc.ph; var sc: float = rc.sc
	var lx: float = rc.lx; var cw: float = rc.cw
	var bspec: Dictionary = BikeCatalog.BIKES[main.bike_idx]
	draw_rect(Rect2(x0, y0, pw, ph), Color(panel.r, panel.g, panel.b, 0.78))
	draw_rect(Rect2(x0, y0, pw, ph), Color(1, 1, 1, 0.14), false, 1.5)

	var title_cx: float = lx + cw * 0.5
	txt("HIGHWAY WEAVER", title_cx, y0 + 25.0 * sc, int(22.0 * sc), amber)
	txt("Japan Edition · Best %d pts" % main.best, title_cx, y0 + 42.0 * sc, int(11.0 * sc), bone)

	for i in 3:
		btn(rc.modes[i], BikeCatalog.MODES[i], plum, bone, main.mode == i, int(12.0 * sc))
	txt(BikeCatalog.MODE_DESC[main.mode], title_cx, y0 + (88.0 if rc.wide else 84.0) * sc, int(10.0 * sc), Color("d8cfe6"))

	txt("Region / Biome", lx, y0 + (104.0 if rc.wide else 99.0) * sc, int(10.0 * sc), Color("b9acd3"), HORIZONTAL_ALIGNMENT_LEFT)
	var b_names := ["Auto Tour", "Tokyo Neon", "Sakura", "Sunset", "Autumn", "Snow Pass"]
	for i in 6:
		btn(rc.biomes[i], b_names[i], plum, bone, main.biome_choice == (i - 1), int(10.0 * sc), amber)

	txt("Bike Class (34 Bikes)", lx, y0 + (164.0 if rc.wide else 157.0) * sc, int(10.0 * sc), Color("b9acd3"), HORIZONTAL_ALIGNMENT_LEFT)
	for i in 8:
		btn(rc.classes[i], BikeCatalog.CLASSES[i], plum, bone, class_idx == i, int(10.0 * sc), amber)
	var fb := filtered_bikes()
	var pos_in_f := maxi(0, fb.find(main.bike_idx))
	btn(rc.prev_bike, "<", plum, bone, false, int(16.0 * sc))
	btn(rc.next_bike, ">", plum, bone, false, int(16.0 * sc))
	var bike_y: float = rc.prev_bike.position.y + rc.prev_bike.size.y * 0.45
	txt("%s (%d/%d) · %d km/h" % [bspec.n, pos_in_f + 1, maxi(1, fb.size()), int(bspec.kmh)], title_cx, bike_y, int(13.0 * sc), amber)
	txt("%s" % bspec.cls, title_cx, bike_y + 13.0 * sc, int(10.0 * sc), bone)

	var stats := [
		["Speed", clampf(bspec.top / 1.10, 0.0, 1.0)],
		["Accel", clampf(bspec.acc / 1.40, 0.0, 1.0)],
		["Handle", clampf(bspec.hnd / 1.25, 0.0, 1.0)],
		["Brake", clampf(bspec.brk / 1.24, 0.0, 1.0)]
	]
	var stat_y0 := y0 + (252.0 if rc.wide else 240.0) * sc
	var stat_step := (14.0 if rc.wide else 12.5) * sc
	for j in 4:
		var sy := stat_y0 + j * stat_step
		txt(stats[j][0], lx, sy + 9.0 * sc, int(10.0 * sc), Color("b9acd3"), HORIZONTAL_ALIGNMENT_LEFT)
		draw_rect(Rect2(lx + 54.0, sy + 2.0 * sc, cw - 58.0, 7.0 * sc), plum)
		draw_rect(Rect2(lx + 54.0, sy + 2.0 * sc, (cw - 58.0) * stats[j][1], 7.0 * sc), amber)

	txt("Paint", lx, y0 + (312.0 if rc.wide else 308.0) * sc, int(10.0 * sc), Color("b9acd3"), HORIZONTAL_ALIGNMENT_LEFT)
	btn(rc.tanks[0], "Stk", Color(bspec.col), bone, main.tank_choice == -1, int(10.0 * sc))
	for i in 7:
		btn(rc.tanks[i + 1], "", Color(BikeCatalog.TANKS[i]), bone, main.tank_choice == i, 11)

	txt("Stripe", lx, y0 + (348.0 if rc.wide else 342.0) * sc, int(10.0 * sc), Color("b9acd3"), HORIZONTAL_ALIGNMENT_LEFT)
	for i in 4:
		draw_stripe_swatch(rc.stripes[i], i, main.stripe == i)

	btn(rc.ride, "RIDE", amber, ink, false, int(18.0 * sc))
	if rc.tip_y < H - 4.0:
		txt("Arrows/WASD steer · Space brake · C camera · M mute · F2 H/V", W * 0.5, rc.tip_y, int(10.0 * sc), Color("d8cfe6"))

func _draw_play_hud(amber: Color, bone: Color, pc: float) -> void:
	var bspec: Dictionary = BikeCatalog.BIKES[main.bike_idx]
	var kmh: float = pc * float(bspec.kmh)
	# Top-left pill: Score / Distance + Biome + Timer/Best (never overlaps top-right buttons!)
	var pill_h := 94.0 if main.combo > 1 else 72.0
	draw_rect(Rect2(10.0, 10.0, 176.0, pill_h), Color(0.05, 0.06, 0.11, 0.65))
	txt("%.2f km" % (main.dist / 1000.0) if main.mode == 2 else str(main.score()), 18.0, 40.0, 30, bone, HORIZONTAL_ALIGNMENT_LEFT)
	var b_name: String = BikeCatalog.BIOMES[main.cur_biome].name
	var sub_txt := ("%ds" % ceili(maxf(0.0, main.tleft))) if main.mode == 1 else ("Best %d" % main.best)
	txt("%s · %s" % [b_name.to_upper(), sub_txt], 18.0, 62.0, 12, Color("ffcf8a"), HORIZONTAL_ALIGNMENT_LEFT)
	if main.combo > 1:
		txt("COMBO x%d" % main.combo, 18.0, 86.0, 20, amber, HORIZONTAL_ALIGNMENT_LEFT)

	if main.pop_t > 0.0:
		txt(main.pop, W * 0.5, H * 0.22, 28, Color(amber, minf(main.pop_t, 1.0)))

	# Touch controls (corners)
	var cl := ctrl_layout()
	var sr: float = cl.r
	for z in [[cl.l, "<"], [cl.r_btn, ">"]]:
		var pz: Vector2 = z[0]
		draw_circle(pz, sr, Color(0.06, 0.06, 0.13, 0.42))
		draw_arc(pz, sr, 0.0, TAU, 24, Color(1, 1, 1, 0.25), 1.5)
		txt(z[1], pz.x, pz.y + sr * 0.30, int(sr * 0.85), bone)
	var gc: Vector2 = cl.gas; var gr_sz: float = cl.gr
	draw_circle(gc, gr_sz, Color(amber, 0.28))
	draw_arc(gc, gr_sz, 0.0, TAU, 28, amber, 2.0)
	txt("GAS", gc.x, gc.y + gr_sz * 0.20, int(gr_sz * 0.48), bone)
	var bc: Vector2 = cl.brk; var br_sz: float = cl.br
	draw_circle(bc, br_sz, Color(1.0, 0.32, 0.38, 0.28))
	draw_arc(bc, br_sz, 0.0, TAU, 24, Color("ff5566"), 2.0)
	txt("BRK", bc.x, bc.y + br_sz * 0.22, int(br_sz * 0.50), bone)

	# Forza Horizon 6 style Circular Minimap (bottom-left above touch buttons)
	var mr := clampf(minf(W, H) * 0.088, 30.0, 56.0)
	var mm_c := Vector2(18.0 + mr, cl.l.y - sr - mr - 12.0)
	_draw_minimap(mm_c, mr)

	# Forza Horizon 6 style Circular Arc Tachometer & Speedometer (bottom-right above Gas/Brk)
	var tr_sz := clampf(minf(W, H) * 0.095, 34.0, 62.0)
	var top_right_y := minf(cl.gas.y - gr_sz, cl.brk.y - br_sz) - tr_sz - 12.0
	var tach_c := Vector2(W - 18.0 - tr_sz, top_right_y)
	_draw_forza_tach(tach_c, tr_sz, kmh, pc)

func _draw_minimap(c: Vector2, r: float) -> void:
	draw_circle(c, r, Color(0.05, 0.06, 0.10, 0.72))
	draw_arc(c, r, 0.0, TAU, 36, Color(1, 1, 1, 0.28), 2.0)
	var pts := PackedVector2Array()
	var bi: int = int(main.pos / main.SEG_L) % main.nseg
	var x := 0.0
	var dx := 0.0
	for k in 28:
		var idx: int = (bi + k) % main.nseg
		var p := Vector2(c.x + clampf(x * 0.45, -r * 0.72, r * 0.72), c.y + r * 0.56 - float(k) * (r * 1.24 / 28.0))
		if p.distance_to(c) <= r * 0.88:
			pts.append(p)
		dx += float(main.seg_c[idx]) * main.SEG_L
		x += dx * 0.22
	if pts.size() >= 2:
		draw_polyline(pts, Color("00d4ff"), 4.0, true)
	# Nearby traffic dots on minimap
	for car in main.cars:
		var dz: float = main.dd(car.z, main.pos)
		if dz > -15.0 and dz < 140.0:
			var t := dz / 140.0
			var mp := Vector2(c.x + car.lane_x * 2.2, c.y + r * 0.55 - t * r * 1.2)
			if mp.distance_to(c) <= r * 0.84:
				draw_circle(mp, 2.8, Color("ff4d6d"))
	# Player arrow
	var py := c.y + r * 0.55
	var px_m := c.x + clampf(main.px * 2.2, -r * 0.4, r * 0.4)
	draw_colored_polygon(PackedVector2Array([Vector2(px_m, py - 6.0), Vector2(px_m - 4.5, py + 4.0), Vector2(px_m + 4.5, py + 4.0)]), Color("ffffff"))
	txt("N", c.x, c.y - r + 13.0, 11, Color("d8cfe6"))

func _draw_forza_tach(c: Vector2, r: float, kmh: float, pc: float) -> void:
	draw_circle(c, r, Color(0.05, 0.06, 0.10, 0.72))
	var start_a := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	draw_arc(c, r * 0.84, start_a, start_a + sweep, 32, Color(1, 1, 1, 0.22), 3.0)
	var rpm_n := clampf((main.audio.rpm - 1250.0) / 6200.0, 0.0, 1.0)
	var red_a := start_a + sweep * 0.78
	draw_arc(c, r * 0.84, red_a, start_a + sweep, 10, Color("ff2e63"), 4.0)
	for i in 9:
		var a := start_a + sweep * (float(i) / 8.0)
		var tc := Color("ff2e63") if i >= 7 else Color("f4ede4")
		draw_line(c + Vector2(cos(a), sin(a)) * r * 0.70, c + Vector2(cos(a), sin(a)) * r * 0.84, tc, 2.0)
	var na := start_a + sweep * rpm_n
	draw_line(c, c + Vector2(cos(na), sin(na)) * r * 0.76, Color("ff4d6d"), 2.8)
	var gr: int = main.audio.gear_info(pc / maxf(0.1, BikeCatalog.BIKES[main.bike_idx].top))[0]
	var gr_txt := "N" if main.sp < 1.2 else str(gr + 1)
	draw_circle(c + Vector2(0, -r * 0.25), r * 0.22, Color(1, 1, 1, 0.16))
	txt(gr_txt, c.x, c.y - r * 0.17, int(r * 0.30), Color("ffffff"))
	txt(str(int(roundf(kmh))), c.x, c.y + r * 0.42, int(r * 0.56), Color("ffffff"))
	txt("KM/H", c.x, c.y + r * 0.66, int(r * 0.20), Color("d8cfe6"))
