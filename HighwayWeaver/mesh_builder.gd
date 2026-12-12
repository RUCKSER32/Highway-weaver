class_name MeshBuilder
extends RefCounted

var mats := {}
var box_mesh_cache := {}
var cyl_mesh_cache := {}
var sph_mesh_cache := {}
var cap_mesh_cache := {}
var tex_cache := {}

func mat(key: String, col: Color, rough := 0.45, metal := 0.1, emit := Color.BLACK, emit_e := 0.0, alpha := 1.0, unshaded := false) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	mats[key] = m
	return m

func make_asphalt_tex() -> ImageTexture:
	if tex_cache.has("asphalt"): return tex_cache["asphalt"]
	var w := 256; var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for y in h:
		for x in w:
			var u := float(x) / float(w)
			# Subtle tire-track grooves in each of the 3 lanes
			var lane_wave := 0.0
			for lc in [0.18, 0.5, 0.82]:
				var d := absf(u - lc)
				if d < 0.09: lane_wave -= 0.08 * (1.0 - d / 0.09)
			var grain := rng.randf_range(-0.07, 0.07)
			var v := clampf(0.54 + lane_wave + grain, 0.25, 0.85)
			img.set_pixel(x, y, Color(v, v, v * 1.04, 1.0))
	var tex := ImageTexture.create_from_image(img)
	tex_cache["asphalt"] = tex
	return tex

func make_snow_tex() -> ImageTexture:
	if tex_cache.has("snow"): return tex_cache["snow"]
	var w := 128; var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for y in h:
		var strata := sin(float(y) * 0.25) * 0.05 + sin(float(y) * 0.7) * 0.03
		for x in w:
			var g := rng.randf_range(-0.04, 0.04)
			var v := clampf(0.90 + strata + g, 0.72, 1.0)
			img.set_pixel(x, y, Color(v * 0.96, v * 0.98, v, 1.0))
	var tex := ImageTexture.create_from_image(img)
	tex_cache["snow"] = tex
	return tex

func make_building_tex(variant: int) -> Dictionary:
	var k := "bldg_tex_%d" % variant
	if tex_cache.has(k): return tex_cache[k]
	var w := 128; var h := 256
	var alb := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var em := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + variant * 31
	var win_cols := [Color("ffe4a8"), Color("8be9fd"), Color("ff79c6"), Color("ffb86c"), Color("f1fa8c")]
	for y in h:
		for x in w:
			alb.set_pixel(x, y, Color("111424"))
			em.set_pixel(x, y, Color.BLACK)
	# Draw window grid
	var cols := 8
	var rows := 24
	for ry in rows:
		for cx in cols:
			var lit := rng.randf() < 0.58
			var wc: Color = win_cols[rng.randi() % win_cols.size()] if lit else Color("171b30")
			var wx0 := cx * 16 + 3
			var wy0 := ry * 10 + 3
			for py in range(wy0, mini(h, wy0 + 6)):
				for px in range(wx0, mini(w, wx0 + 10)):
					alb.set_pixel(px, py, wc if lit else Color("181c30"))
					if lit:
						em.set_pixel(px, py, wc * 0.85)
	var out := {"albedo": ImageTexture.create_from_image(alb), "emit": ImageTexture.create_from_image(em)}
	tex_cache[k] = out
	return out

func make_neon_sign_tex(col: Color, seed_v: int) -> ImageTexture:
	var k := "neon_tex_%s_%d" % [col.to_html(false), seed_v]
	if tex_cache.has(k): return tex_cache[k]
	var w := 64; var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + seed_v
	for y in h:
		for x in w:
			var border := (x < 4 or x >= w - 4 or y < 4 or y >= h - 4)
			img.set_pixel(x, y, col if border else Color(col.r * 0.25, col.g * 0.25, col.b * 0.25))
	# Stylized glowing kanji-like glyph blocks inside sign
	for block in 5:
		var by := 12 + block * 22
		for s in 3:
			var bx0 := rng.randi_range(10, 22)
			var bx1 := rng.randi_range(36, 54)
			var bh := rng.randi_range(3, 6)
			for py in range(by + s * 6, mini(h - 6, by + s * 6 + bh)):
				for px in range(bx0, bx1):
					img.set_pixel(px, py, Color(minf(1.0, col.r + 0.35), minf(1.0, col.g + 0.35), minf(1.0, col.b + 0.35)))
	var tex := ImageTexture.create_from_image(img)
	tex_cache[k] = tex
	return tex

func box_m(sz: Vector3) -> BoxMesh:
	var k := "%.3f_%.3f_%.3f" % [sz.x, sz.y, sz.z]
	if box_mesh_cache.has(k): return box_mesh_cache[k]
	var m := BoxMesh.new()
	m.size = sz
	box_mesh_cache[k] = m
	return m

func cyl_m(r1: float, r2: float, h: float, segs := 14) -> CylinderMesh:
	var k := "%.3f_%.3f_%.3f_%d" % [r1, r2, h, segs]
	if cyl_mesh_cache.has(k): return cyl_mesh_cache[k]
	var m := CylinderMesh.new()
	m.top_radius = r1
	m.bottom_radius = r2
	m.height = h
	m.radial_segments = segs
	cyl_mesh_cache[k] = m
	return m

func sph_m(r: float, h: float, segs := 12) -> SphereMesh:
	var k := "%.3f_%.3f_%d" % [r, h, segs]
	if sph_mesh_cache.has(k): return sph_mesh_cache[k]
	var m := SphereMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = segs
	m.rings = 6
	sph_mesh_cache[k] = m
	return m

func cap_m(r: float, h: float, segs := 12) -> CapsuleMesh:
	var k := "%.3f_%.3f_%d" % [r, h, segs]
	if cap_mesh_cache.has(k): return cap_mesh_cache[k]
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = segs
	m.rings = 6
	cap_mesh_cache[k] = m
	return m

func make_foliage_tex(base_col: Color, hi_col: Color, sh_col: Color, seed_v: int) -> ImageTexture:
	var k := "fol_%s_%d" % [base_col.to_html(false), seed_v]
	if tex_cache.has(k): return tex_cache[k]
	var sz := 96
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + seed_v
	for y in sz:
		for x in sz:
			var r := rng.randf()
			var c := base_col
			if r < 0.28: c = hi_col
			elif r > 0.72: c = sh_col
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	tex_cache[k] = tex
	return tex

func tapered_prism(w_front: float, h_front: float, w_back: float, h_back: float, length: float, y_back_off := 0.0) -> ArrayMesh:
	var k := "tp_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f" % [w_front, h_front, w_back, h_back, length, y_back_off]
	if box_mesh_cache.has(k): return box_mesh_cache[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hf := h_front * 0.5; var hb := h_back * 0.5
	var wf := w_front * 0.5; var wb := w_back * 0.5
	var zf := -length * 0.5; var zb := length * 0.5
	var flt := Vector3(-wf, hf, zf); var frt := Vector3(wf, hf, zf)
	var flb := Vector3(-wf, -hf, zf); var frb := Vector3(wf, -hf, zf)
	var blt := Vector3(-wb, hb + y_back_off, zb); var brt := Vector3(wb, hb + y_back_off, zb)
	var blb := Vector3(-wb, -hb + y_back_off, zb); var brb := Vector3(wb, -hb + y_back_off, zb)
	var add_q := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
	add_q.call(flt, frt, brt, blt) # top
	add_q.call(blb, brb, frb, flb) # bottom
	add_q.call(flb, flt, blt, blb) # left
	add_q.call(brb, brt, frt, frb) # right
	add_q.call(flb, frb, frt, flt) # front
	add_q.call(brb, blb, blt, brt) # back
	st.generate_normals()
	var mesh := st.commit()
	box_mesh_cache[k] = mesh
	return mesh

func add_part(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scale_v := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scale_v
	parent.add_child(mi)
	return mi

func add_wheel(parent: Node3D, radius: float, width: float, pos: Vector3, rim_col: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var tire_mat := mat("tire_dark", Color("12131a"), 0.82, 0.05)
	var rim_mat := mat("rim_" + rim_col.to_html(false), rim_col, 0.22, 0.8)
	var disc_mat := mat("brake_disc", Color("a8b2c4"), 0.2, 0.92)
	add_part(pivot, cyl_m(radius, radius, width, 18), tire_mat, Vector3.ZERO, Vector3(0, 0, 90))
	add_part(pivot, cyl_m(radius * 0.66, radius * 0.66, width + 0.01, 14), rim_mat, Vector3.ZERO, Vector3(0, 0, 90))
	add_part(pivot, cyl_m(radius * 0.45, radius * 0.45, width + 0.025, 12), disc_mat, Vector3.ZERO, Vector3(0, 0, 90))
	# Spokes for visible wheel spin!
	for s in 3:
		add_part(pivot, box_m(Vector3(width + 0.018, radius * 1.18, 0.032)), rim_mat, Vector3.ZERO, Vector3(float(s) * 60.0, 0, 0))
	return pivot

func build_bike_3d(spec: Dictionary, tank_col: Color, stripe_col_str: String, with_rider := true) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var style: String = spec.style
	var exh: String = spec.exh
	var acc_col := Color(spec.acc_col)
	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = tank_col
	paint_mat.roughness = 0.16
	paint_mat.metallic = 0.65
	var acc_mat := mat("acc_" + spec.acc_col, acc_col, 0.25, 0.5)
	var frame_mat := mat("frame_dark", Color("1c1f29"), 0.48, 0.65)
	var seat_mat := mat("seat_mat", Color("15141b"), 0.85, 0.05)
	var chrome_mat := mat("chrome", Color("d2dae6"), 0.12, 0.95)
	var glass_mat := mat("windshield", Color("72a4dc"), 0.08, 0.15, Color.BLACK, 0.0, 0.40)
	var tail_mat := mat("tail_glow", Color("ff2838"), 0.2, 0.1, Color("ff1e2d"), 4.6)
	var head_mat := mat("head_glow", Color("fff8e8"), 0.1, 0.1, Color("fff2cc"), 4.0)

	var wb := 1.48
	var wr := 0.32
	var ww := 0.17
	if style == "scooter":
		wb = 1.26; wr = 0.23; ww = 0.12
	elif style == "cruiser":
		wb = 1.66; wr = 0.31; ww = 0.21
	elif style == "dirt":
		wb = 1.50; wr = 0.35; ww = 0.12
	elif style == "concept":
		wb = 1.72; wr = 0.32; ww = 0.25

	var w_rear := add_wheel(body, wr, ww, Vector3(0, wr, wb * 0.46), acc_col)
	var w_front := add_wheel(body, wr * (1.06 if style == "dirt" else 0.98), ww * 0.8, Vector3(0, wr, -wb * 0.46), acc_col)
	if style == "concept" and spec.n == "LAZ 400":
		add_wheel(body, wr * 0.98, ww * 0.65, Vector3(-0.18, wr, -wb * 0.46), acc_col)
		add_wheel(body, wr * 0.98, ww * 0.65, Vector3(0.18, wr, -wb * 0.46), acc_col)

	# Engine, belly pan & swingarm
	add_part(body, tapered_prism(0.28, 0.30, 0.32, 0.34, 0.56), frame_mat, Vector3(0, wr + 0.16, 0.04))
	for sx in [-0.11, 0.11]:
		add_part(body, box_m(Vector3(0.05, 0.07, wb * 0.54)), chrome_mat, Vector3(sx, wr, wb * 0.22))
		add_part(body, cyl_m(0.024, 0.028, 0.74, 8), chrome_mat, Vector3(sx, wr + 0.34, -wb * 0.35), Vector3(30.0 if style == "cruiser" else 22.0, 0, 0))
	# Front mudguard
	add_part(body, tapered_prism(ww * 0.9, 0.05, ww * 1.05, 0.06, 0.34, 0.03), paint_mat, Vector3(0, wr * 1.92, -wb * 0.46), Vector3(-16, 0, 0))

	# Sculpted bodywork per style
	if style == "scooter":
		add_part(body, tapered_prism(0.30, 0.20, 0.38, 0.24, 0.82), paint_mat, Vector3(0, 0.48, 0.12))
		add_part(body, tapered_prism(0.24, 0.42, 0.36, 0.48, 0.32), paint_mat, Vector3(0, 0.68, -0.34), Vector3(-12, 0, 0))
		add_part(body, tapered_prism(0.26, 0.09, 0.28, 0.10, 0.54), seat_mat, Vector3(0, 0.64, 0.14))
	elif style == "cruiser":
		add_part(body, tapered_prism(0.26, 0.18, 0.40, 0.24, 0.52, -0.02), paint_mat, Vector3(0, 0.72, -0.14))
		add_part(body, tapered_prism(0.30, 0.09, 0.26, 0.10, 0.48), seat_mat, Vector3(0, 0.57, 0.28), Vector3(8, 0, 0))
		add_part(body, tapered_prism(0.28, 0.12, 0.24, 0.10, 0.44), paint_mat, Vector3(0, 0.56, 0.64), Vector3(16, 0, 0))
	elif style == "dirt":
		add_part(body, tapered_prism(0.20, 0.16, 0.26, 0.14, 0.94, 0.04), paint_mat, Vector3(0, 0.80, 0.08))
		add_part(body, tapered_prism(0.18, 0.08, 0.18, 0.08, 0.68), seat_mat, Vector3(0, 0.89, 0.16))
		add_part(body, tapered_prism(0.14, 0.05, 0.20, 0.06, 0.34), paint_mat, Vector3(0, 0.72, -0.60), Vector3(-8, 0, 0))
	elif style == "naked":
		add_part(body, tapered_prism(0.26, 0.20, 0.36, 0.24, 0.48, -0.02), paint_mat, Vector3(0, 0.80, -0.14))
		add_part(body, tapered_prism(0.26, 0.09, 0.22, 0.08, 0.42), seat_mat, Vector3(0, 0.73, 0.22))
		add_part(body, tapered_prism(0.24, 0.14, 0.12, 0.08, 0.46, 0.06), paint_mat, Vector3(0, 0.80, 0.54))
	elif style == "concept":
		add_part(body, tapered_prism(0.36, 0.28, 0.44, 0.34, 1.15), paint_mat, Vector3(0, 0.72, 0.02))
		add_part(body, tapered_prism(0.24, 0.20, 0.42, 0.26, 0.46, 0.06), acc_mat, Vector3(0, 0.84, -0.45))
		add_part(body, tapered_prism(0.26, 0.09, 0.22, 0.09, 0.48), seat_mat, Vector3(0, 0.87, 0.24))
		add_part(body, tapered_prism(0.22, 0.03, 0.30, 0.03, 0.34, 0.10), glass_mat, Vector3(0, 0.98, -0.48))
	else:
		# Sport / Superbike: sculpted nose cone, side fairings, tank, swept tail & windscreen (Traffic Rider style!)
		add_part(body, tapered_prism(0.22, 0.24, 0.42, 0.34, 0.56, 0.04), paint_mat, Vector3(0, 0.68, -0.32))
		add_part(body, tapered_prism(0.26, 0.18, 0.38, 0.24, 0.46, -0.02), paint_mat, Vector3(0, 0.82, -0.12))
		add_part(body, tapered_prism(0.24, 0.18, 0.34, 0.22, 0.38), acc_mat, Vector3(0, 0.44, -0.12))
		add_part(body, tapered_prism(0.26, 0.08, 0.20, 0.08, 0.38), seat_mat, Vector3(0, 0.76, 0.20))
		add_part(body, tapered_prism(0.24, 0.14, 0.10, 0.08, 0.50, 0.09), paint_mat, Vector3(0, 0.84, 0.56))
		add_part(body, tapered_prism(0.18, 0.03, 0.30, 0.03, 0.36, 0.12), glass_mat, Vector3(0, 0.95, -0.44))

	# Tank Stripe (customizable!)
	if stripe_col_str != "none":
		var st_mat := mat("stripe_" + stripe_col_str, Color(stripe_col_str), 0.25, 0.2)
		add_part(body, box_m(Vector3(0.075, 0.02, 0.44)), st_mat, Vector3(0, 0.94 if style != "scooter" else 0.60, -0.14), Vector3(-6, 0, 0))

	# Handlebars + levers + mirrors + cockpit dash
	var steer_node := Node3D.new()
	steer_node.position = Vector3(0, 0.90 if style != "cruiser" else 0.86, -wb * 0.30)
	body.add_child(steer_node)
	var bar_w := 0.72 if (style == "dirt" or style == "cruiser") else 0.58
	add_part(steer_node, cyl_m(0.018, 0.018, bar_w, 8), frame_mat, Vector3.ZERO, Vector3(0, 0, 90))
	add_part(steer_node, box_m(Vector3(0.16, 0.06, 0.04)), mat("dash_bg", Color("10121e"), 0.3, 0.2, Color("38bdf8"), 0.5), Vector3(0, 0.04, -0.06), Vector3(-35, 0, 0))
	for sx in [-1.0, 1.0]:
		add_part(steer_node, cyl_m(0.024, 0.024, 0.14, 8), seat_mat, Vector3(sx * bar_w * 0.44, 0.0, 0.02), Vector3(0, 0, 90))
		add_part(steer_node, box_m(Vector3(0.09, 0.012, 0.02)), chrome_mat, Vector3(sx * bar_w * 0.36, -0.01, -0.05))
		add_part(steer_node, cyl_m(0.008, 0.008, 0.12, 6), frame_mat, Vector3(sx * bar_w * 0.40, 0.06, -0.03), Vector3(0, 0, -sx * 18.0))
		add_part(steer_node, box_m(Vector3(0.09, 0.055, 0.02)), frame_mat, Vector3(sx * bar_w * 0.44, 0.12, -0.03))
		add_part(steer_node, box_m(Vector3(0.075, 0.04, 0.01)), mat("mir_ref", Color("8a76b4"), 0.1, 0.8, Color("ffb347"), 0.4), Vector3(sx * bar_w * 0.44, 0.12, -0.018))

	# Exhaust(s) with centered dark bore tip
	var bore_mat := mat("exh_bore", Color("090a0e"), 0.9, 0.1)
	var ez := wb * 0.42
	if exh == "single":
		var ep := add_part(body, cyl_m(0.038, 0.052, 0.52, 10), chrome_mat, Vector3(0.20, 0.38, ez * 0.78), Vector3(80, 0, 0))
		add_part(ep, cyl_m(0.030, 0.030, 0.02, 10), bore_mat, Vector3(0, 0.255, 0))
	elif exh == "dual":
		for sx in [-0.20, 0.20]:
			var ep := add_part(body, cyl_m(0.036, 0.048, 0.54, 10), chrome_mat, Vector3(sx, 0.38, ez * 0.78), Vector3(82, 0, 0))
			add_part(ep, cyl_m(0.028, 0.028, 0.02, 10), bore_mat, Vector3(0, 0.265, 0))
	elif exh == "twin_high":
		for sx in [-0.10, 0.10]:
			var ep := add_part(body, cyl_m(0.032, 0.040, 0.42, 10), chrome_mat, Vector3(sx, 0.78, ez * 0.96), Vector3(72, 0, 0))
			add_part(ep, cyl_m(0.024, 0.024, 0.02, 10), bore_mat, Vector3(0, 0.205, 0))
	elif exh == "turbo":
		add_part(body, cyl_m(0.075, 0.095, 0.50, 12), chrome_mat, Vector3(0, 0.44, ez * 0.85), Vector3(88, 0, 0))
		add_part(body, cyl_m(0.052, 0.052, 0.08, 10), mat("jet_core", Color("ff6b35"), 0.2, 0.2, Color("ff6b35"), 3.8), Vector3(0, 0.44, ez * 1.1), Vector3(90, 0, 0))
	else:
		add_part(body, box_m(Vector3(0.20, 0.09, 0.32)), chrome_mat, Vector3(0.10, 0.26, 0.12))

	# Dual angled headlights + split twin LED taillights (sleek sportbike rear!)
	if style == "sport" or style == "super" or style == "concept":
		for sx in [-0.09, 0.09]:
			add_part(body, box_m(Vector3(0.11, 0.055, 0.05)), head_mat, Vector3(sx, 0.74, -wb * 0.43), Vector3(0, -sx * 60.0, 0))
	else:
		add_part(body, cyl_m(0.085, 0.085, 0.08, 12), head_mat, Vector3(0, 0.78, -wb * 0.42), Vector3(90, 0, 0))
	var ty := 0.89 if style != "cruiser" else 0.58
	for sx in [-0.065, 0.065]:
		add_part(body, box_m(Vector3(0.075, 0.026, 0.04)), tail_mat, Vector3(sx, ty, wb * 0.53), Vector3(0, 0, sx * 180.0))

	# Smooth organic rider (CapsuleMesh torso, arms, legs & aero helmet)
	var rider: Node3D = null
	if with_rider:
		rider = Node3D.new()
		body.add_child(rider)
		var jkt := mat("rider_jacket", Color("1c1f2b"), 0.52, 0.15)
		var jkt_acc := mat("rider_stripe", acc_col, 0.38, 0.2)
		var hel := mat("rider_helmet", Color("f2eee6"), 0.14, 0.45)
		var vis := mat("rider_visor", Color("111420"), 0.06, 0.92)
		var lean_fwd := 16.0 if (style == "cruiser" or style == "scooter") else 42.0
		var ry := 1.02 if style != "scooter" else 0.95
		add_part(rider, cap_m(0.155, 0.52, 12), jkt, Vector3(0, ry, 0.12), Vector3(-lean_fwd, 0, 0))
		var hz := -0.10 if lean_fwd > 20.0 else 0.05
		add_part(rider, sph_m(0.132, 0.25, 14), hel, Vector3(0, ry + 0.29, hz))
		add_part(rider, tapered_prism(0.14, 0.06, 0.20, 0.07, 0.14), hel, Vector3(0, ry + 0.27, hz + 0.10), Vector3(12, 0, 0))
		add_part(rider, sph_m(0.135, 0.10, 12), vis, Vector3(0, ry + 0.28, hz - 0.03))
		for sx in [-0.16, 0.16]:
			add_part(rider, cap_m(0.048, 0.42, 8), jkt, Vector3(sx, ry + 0.04, -0.11), Vector3(72, 0, 0))
			add_part(rider, cap_m(0.058, 0.44, 8), frame_mat, Vector3(sx * 0.94, 0.62, 0.14), Vector3(24, 0, 0))

	return {"root": root, "body": body, "rider": rider, "steer": steer_node, "wf": w_front, "wr": w_rear, "paint": paint_mat}

func build_traffic_car_3d(col: Color, kind: int) -> Dictionary:
	# kind: 0 = GT-R / Z Sports Coupe (tapered body, carbon wing, quad exhaust, twin ring taillights), 1 = Porsche-style Sedan, 2 = Kei Truck
	var root := Node3D.new()
	var paint := mat("car_" + col.to_html(false), col, 0.18, 0.6)
	var dark := mat("car_dark", Color("151720"), 0.55, 0.35)
	var glass := mat("car_glass", Color("161d30"), 0.06, 0.9)
	var tail := mat("car_tail", Color("ff2834"), 0.2, 0.1, Color("ff1826"), 4.6)
	var head := mat("car_head", Color("fff4d6"), 0.1, 0.1, Color("ffe8b8"), 3.5)
	var plate := mat("car_plate", Color("f4f1ea"), 0.4, 0.0, Color("d8d5cc"), 0.45)
	var wheels := []

	if kind == 2:
		add_part(root, tapered_prism(2.12, 2.0, 2.12, 2.0, 4.9), paint, Vector3(0, 1.38, 0.35))
		add_part(root, tapered_prism(1.92, 1.40, 2.06, 1.45, 1.35), paint, Vector3(0, 1.05, -2.55))
		add_part(root, box_m(Vector3(1.86, 0.68, 0.12)), glass, Vector3(0, 1.35, -3.18), Vector3(8, 0, 0))
		add_part(root, box_m(Vector3(2.16, 0.26, 6.2)), dark, Vector3(0, 0.36, -0.1))
		for sx in [-0.88, 0.88]:
			add_part(root, box_m(Vector3(0.28, 0.20, 0.06)), tail, Vector3(sx, 0.68, 2.82))
			add_part(root, box_m(Vector3(0.26, 0.18, 0.06)), head, Vector3(sx, 0.65, -3.22))
		for sx in [-1.02, 1.02]:
			for sz in [-2.1, 1.7]:
				wheels.append(add_wheel(root, 0.38, 0.24, Vector3(sx, 0.38, sz), Color("8892a4")))
		return {"root": root, "w": 2.2, "len": 6.2, "wheels": wheels}

	var is_sport := (kind == 0)
	var bw := 1.98 if is_sport else 1.88
	var bl := 4.48 if is_sport else 4.55
	# Tapered lower body + sleek sloped cabin
	add_part(root, tapered_prism(bw * 0.92, 0.50, bw, 0.60, bl, 0.03), paint, Vector3(0, 0.56, 0))
	add_part(root, tapered_prism(bw * 0.72, 0.38, bw * 0.84, 0.44, bl * 0.50, -0.02), paint, Vector3(0, 1.03, 0.14))
	add_part(root, tapered_prism(bw * 0.68, 0.30, bw * 0.78, 0.36, bl * 0.44, -0.02), glass, Vector3(0, 1.03, 0.12))
	add_part(root, box_m(Vector3(bw * 0.98, 0.22, 0.30)), dark, Vector3(0, 0.33, bl * 0.46))
	add_part(root, box_m(Vector3(0.46, 0.20, 0.04)), plate, Vector3(0, 0.46, bl * 0.50 + 0.01))
	if is_sport:
		add_part(root, box_m(Vector3(bw * 0.94, 0.05, 0.28)), dark, Vector3(0, 1.22, bl * 0.42))
		for sx in [-0.46, 0.46]:
			add_part(root, box_m(Vector3(0.06, 0.32, 0.12)), dark, Vector3(sx, 1.03, bl * 0.42))
			add_part(root, cyl_m(0.095, 0.095, 0.06, 14), tail, Vector3(sx * 1.45, 0.70, bl * 0.50), Vector3(90, 0, 0))
			add_part(root, cyl_m(0.068, 0.068, 0.06, 14), tail, Vector3(sx * 1.85, 0.70, bl * 0.50), Vector3(90, 0, 0))
			add_part(root, cyl_m(0.055, 0.055, 0.12, 10), mat("chrome_exh", Color("b0bac9"), 0.18, 0.92), Vector3(sx * 1.4, 0.26, bl * 0.50), Vector3(90, 0, 0))
	else:
		add_part(root, box_m(Vector3(bw * 0.88, 0.08, 0.06)), tail, Vector3(0, 0.72, bl * 0.50))
	for sx in [-bw * 0.36, bw * 0.36]:
		add_part(root, box_m(Vector3(0.32, 0.14, 0.06)), head, Vector3(sx, 0.56, -bl * 0.50))
	for sx in [-bw * 0.48, bw * 0.48]:
		for sz in [-bl * 0.31, bl * 0.31]:
			wheels.append(add_wheel(root, 0.34, 0.22, Vector3(sx, 0.34, sz), Color("c4cddb")))
	return {"root": root, "w": bw, "len": bl, "wheels": wheels}

func build_scenery_prop(biome_idx: int, variant: int) -> Node3D:
	var n := Node3D.new()
	if biome_idx == 0:
		# Tokyo Neon: skyscraper with textured glowing windows + projecting vertical neon signs + warm streetlamp
		var h := 16.0 + float(variant % 4) * 5.0
		var bw := 6.0 + float(variant % 3) * 1.8
		var btex := make_building_tex(variant % 3)
		var bmat_k := "bldg_mat_%d" % (variant % 3)
		var bmat: StandardMaterial3D
		if mats.has(bmat_k):
			bmat = mats[bmat_k]
		else:
			bmat = StandardMaterial3D.new()
			bmat.albedo_texture = btex.albedo
			bmat.emission_enabled = true
			bmat.emission_texture = btex.emit
			bmat.emission_energy_multiplier = 1.6
			bmat.uv1_scale = Vector3(1.0, 2.0, 1.0)
			mats[bmat_k] = bmat
		add_part(n, box_m(Vector3(bw, h, bw)), bmat, Vector3(0, h * 0.5, 0))
		var neon_cols := [Color("ff2e7a"), Color("00e5ff"), Color("ffb347"), Color("b45cff"), Color("38f29a")]
		var nc: Color = neon_cols[variant % neon_cols.size()]
		var nkey := "neon_sign_m_%d" % (variant % neon_cols.size())
		var nmat: StandardMaterial3D
		if mats.has(nkey):
			nmat = mats[nkey]
		else:
			var ntex := make_neon_sign_tex(nc, variant)
			nmat = StandardMaterial3D.new()
			nmat.albedo_texture = ntex
			nmat.emission_enabled = true
			nmat.emission_texture = ntex
			nmat.emission_energy_multiplier = 3.2
			mats[nkey] = nmat
		# Jutting neon sign facing BOTH front & back along the road (-Z / +Z)!
		add_part(n, box_m(Vector3(1.5, h * 0.55, 0.36)), nmat, Vector3(-bw * 0.58, h * 0.55, 0))
		add_part(n, box_m(Vector3(0.32, 1.8, bw * 0.72)), nmat, Vector3(-bw * 0.52, 4.2, 0))
		# Streetlamp overhang
		var pole_m := mat("pole_tokyo", Color("222638"), 0.5, 0.6)
		add_part(n, cyl_m(0.08, 0.11, 6.2, 8), pole_m, Vector3(-bw * 0.62, 3.1, 1.8))
		add_part(n, box_m(Vector3(1.6, 0.1, 0.12)), pole_m, Vector3(-bw * 0.62 - 0.7, 6.1, 1.8))
		add_part(n, box_m(Vector3(0.45, 0.08, 0.22)), mat("lamp_glow", Color("ffe8b8"), 0.2, 0.0, Color("ffd896"), 4.0), Vector3(-bw * 0.62 - 1.3, 6.02, 1.8))
	elif biome_idx == 1:
		# Sakura Pass: gnarled trunk + dappled pink blossom clusters arching over the highway
		var th := 3.4 + float(variant % 3) * 0.6
		add_part(n, cyl_m(0.18, 0.32, th, 8), mat("sakura_bark", Color("3b2733"), 0.85, 0.0), Vector3(0, th * 0.5, 0))
		add_part(n, cyl_m(0.10, 0.16, 2.8, 7), mat("sakura_bark", Color("3b2733"), 0.85, 0.0), Vector3(-1.1, th + 0.6, 0.2), Vector3(0, 0, 48))
		var sk := "sakura_leaf_%d" % (variant % 2)
		var pm: StandardMaterial3D
		if mats.has(sk):
			pm = mats[sk]
		else:
			var base_p := Color("f28eb8") if variant % 2 == 0 else Color("f6a6c8")
			pm = StandardMaterial3D.new()
			pm.albedo_texture = make_foliage_tex(base_p, Color("ffdce9"), Color("c95a88"), variant % 2)
			pm.roughness = 0.72
			pm.emission_enabled = true
			pm.emission = base_p
			pm.emission_energy_multiplier = 0.16
			mats[sk] = pm
		for c_off in [Vector3(-1.0, th + 1.2, 0), Vector3(-2.6, th + 1.5, 0.8), Vector3(-2.0, th + 1.9, -0.9), Vector3(0.8, th + 0.9, -0.6), Vector3(-0.2, th + 2.2, 0.5)]:
			add_part(n, sph_m(1.65, 1.55, 9), pm, c_off)
	elif biome_idx == 2:
		# Coastal Sunset: utility poles & coastal silhouettes
		if variant % 2 == 0:
			add_part(n, cyl_m(0.11, 0.16, 7.6, 8), mat("pole_wood", Color("33292a"), 0.85, 0.0), Vector3(0, 3.8, 0))
			add_part(n, box_m(Vector3(2.0, 0.12, 0.12)), mat("pole_wood", Color("33292a"), 0.85, 0.0), Vector3(0, 7.0, 0))
		else:
			var th := 2.8 + float(variant % 2) * 0.9
			add_part(n, cyl_m(0.16, 0.26, th, 8), mat("coast_bark", Color("2b211f"), 0.9, 0.0), Vector3(0, th * 0.5, 0))
			add_part(n, sph_m(2.5, 2.0, 10), mat("coast_leaf", Color("254024"), 0.8, 0.0), Vector3(-0.5, th + 0.8, 0))
	elif biome_idx == 3:
		# Autumn Forest: tall trunks + dense textured gold/crimson canopy
		var th := 4.8 + float(variant % 3) * 1.4
		add_part(n, cyl_m(0.20, 0.30, th, 8), mat("aut_bark", Color("3a2618"), 0.9, 0.0), Vector3(0, th * 0.5, 0))
		var acols := [Color("e28228"), Color("cb3b28"), Color("f0ba3a")]
		var ac: Color = acols[variant % 3]
		var ak := "aut_leaf_%d" % (variant % 3)
		var am: StandardMaterial3D
		if mats.has(ak):
			am = mats[ak]
		else:
			am = StandardMaterial3D.new()
			am.albedo_texture = make_foliage_tex(ac, ac.lightened(0.35), ac.darkened(0.35), 10 + variant % 3)
			am.roughness = 0.75
			mats[ak] = am
		for c_off in [Vector3(-0.6, th + 1.3, 0), Vector3(0.9, th + 0.9, 0.7), Vector3(-1.4, th + 1.6, -0.6)]:
			add_part(n, sph_m(1.9, 2.2, 9), am, c_off)
	else:
		# Snow Canyon: frosted pines perched on top of the 9.5m snow ridge
		var th := 3.2 + float(variant % 3) * 0.8
		add_part(n, cyl_m(0.14, 0.22, th, 8), mat("snow_bark", Color("2b2430"), 0.9, 0.0), Vector3(0, th * 0.5, 0))
		add_part(n, cyl_m(0.05, 1.6, 3.0, 8), mat("snow_pine", Color("dceaf6"), 0.55, 0.0), Vector3(0, th + 1.1, 0))
		add_part(n, cyl_m(0.05, 1.2, 2.3, 8), mat("snow_pine_g", Color("274a4d"), 0.8, 0.0), Vector3(0, th + 2.2, 0))
	return n
