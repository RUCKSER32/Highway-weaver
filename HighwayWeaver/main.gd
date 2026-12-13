extends Node3D
# Highway Weaver - 3D Japanese Highway Motorcycle Racer (Godot 4.8)

const SEG_L := 5.0
const ROAD_HW := 5.4
const DD := 64
const MAXSP := 88.0
const LANES := [-3.5, 0.0, 3.5]
const CAR_COLS := ["d94f4f", "4f8fd9", "e8c547", "8e6bd6", "5fbf9a", "e9e3d8", "d97a3e", "c8d0dc", "262936"]

var seg_c := PackedFloat32Array()
var seg_y1 := PackedFloat32Array()
var seg_y2 := PackedFloat32Array()
var seg_prop_l := PackedInt32Array()
var seg_prop_r := PackedInt32Array()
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
var over_t := 0.0
var why := ""
var pop := ""
var pop_t := 0.0

var mode := 0
var bike_idx := 19 # CBN 1000R
var tank_choice := -1
var stripe := 0
var biome_choice := -1 # -1 = Auto Tour
var cur_biome := 0
var cam_mode := 0 # 0 = 3rd-person Forza chase, 1 = 1st-person cockpit
var best := 0

var touches := {}
var cars := []

var builder: MeshBuilder
var audio: AudioFX
var hud: GameHUD

var cam: Camera3D
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var headlight: SpotLight3D
var show_light: OmniLight3D
var fuji_mesh: MeshInstance3D
var ocean_mesh: MeshInstance3D
var particles: CPUParticles3D
var particle_mat: StandardMaterial3D

var road_mi: MeshInstance3D
var road_mesh: ImmediateMesh
var mat_asphalt: StandardMaterial3D
var mat_shoulder: StandardMaterial3D
var mat_curb_a: StandardMaterial3D
var mat_curb_b: StandardMaterial3D
var mat_stripe: StandardMaterial3D
var mat_center: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_rail: StandardMaterial3D
var mat_petal_carpet: StandardMaterial3D

var player_bike := {}
var wheel_rot := 0.0
var biome_props := {} # biome_idx -> Array[Node3D]

# ---------------- track ----------------
func _ei(a: float, b: float, p: float) -> float: return a + (b - a) * p * p
func _eio(a: float, b: float, p: float) -> float: return a + (b - a) * (-cos(p * PI) / 2.0 + 0.5)

func _add_seg(c: float, y: float) -> void:
	var idx := seg_c.size()
	seg_c.append(c)
	seg_y1.append(last_y)
	seg_y2.append(y)
	# Place props densely every 2 segments on left & right!
	seg_prop_l.append((idx / 2) % 16 if (idx % 2 == 0) else -1)
	seg_prop_r.append((idx / 2 + 3) % 16 if (idx % 2 == 1) else -1)
	last_y = y

func _road(e: int, h: int, l: int, c: float, y: float) -> void:
	var sy := last_y
	var ey := sy + y * SEG_L
	var t := float(e + h + l)
	for n in e: _add_seg(_ei(0.0, c, n / float(e)), _eio(sy, ey, n / t))
	for n in h: _add_seg(c, _eio(sy, ey, (e + n) / t))
	for n in l: _add_seg(_eio(c, 0.0, n / float(l)), _eio(sy, ey, (e + h + n) / t))

func dd(a: float, b: float) -> float:
	var d := fposmod(a - b, tl)
	return d - tl if d > tl * 0.5 else d

func can_flip_window() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web")

func flip_orientation() -> void:
	if not can_flip_window(): return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var sz := DisplayServer.window_get_size()
	if sz.x > 0 and sz.y > 0:
		DisplayServer.window_set_size(Vector2i(sz.y, sz.x))

# ---------------- save ----------------
func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://save.cfg") == OK:
		mode = clampi(int(cfg.get_value("game", "mode", 0)), 0, BikeCatalog.MODES.size() - 1)
		bike_idx = clampi(int(cfg.get_value("game", "bike", 19)), 0, BikeCatalog.BIKES.size() - 1)
		tank_choice = clampi(int(cfg.get_value("game", "tank_choice", -1)), -1, BikeCatalog.TANKS.size() - 1)
		stripe = clampi(int(cfg.get_value("game", "stripe", 0)), 0, BikeCatalog.STRIPES.size() - 1)
		biome_choice = clampi(int(cfg.get_value("game", "biome_choice", -1)), -1, BikeCatalog.BIOMES.size() - 1)
		cam_mode = clampi(int(cfg.get_value("game", "cam_mode", 0)), 0, 1)
		best = maxi(0, int(cfg.get_value("game", "best", 0)))
		audio.muted = bool(cfg.get_value("game", "muted", false))

func _write_save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "mode", mode)
	cfg.set_value("game", "bike", bike_idx)
	cfg.set_value("game", "tank_choice", tank_choice)
	cfg.set_value("game", "stripe", stripe)
	cfg.set_value("game", "biome_choice", biome_choice)
	cfg.set_value("game", "cam_mode", cam_mode)
	cfg.set_value("game", "best", best)
	cfg.set_value("game", "muted", audio.muted)
	cfg.save("user://save.cfg")

# ---------------- setters for HUD ----------------
func set_mode(v: int) -> void: mode = v; _write_save()
func set_bike(v: int) -> void: bike_idx = v; _rebuild_player_bike(); _write_save()
func set_tank(v: int) -> void: tank_choice = v; _rebuild_player_bike(); _write_save()
func set_stripe(v: int) -> void: stripe = v; _rebuild_player_bike(); _write_save()
func set_biome_choice(v: int) -> void:
	biome_choice = v
	cur_biome = maxi(0, biome_choice) if biome_choice >= 0 else 0
	for arg in OS.get_cmdline_user_args():
		if arg == "--play": state = "play"; sp = MAXSP * 0.45
		elif arg.begins_with("--biome="):
			biome_choice = int(arg.substr(8))
			cur_biome = clampi(biome_choice, 0, BikeCatalog.BIOMES.size() - 1)
		elif arg == "--wide":
			DisplayServer.window_set_size(Vector2i(1024, 576))
	_apply_biome(cur_biome)
	if player_bike.has("rider") and player_bike.rider != null:
		player_bike.rider.visible = (state == "play" and cam_mode == 0)
	_write_save()

func toggle_camera() -> void:
	cam_mode = 1 - cam_mode
	if player_bike.has("rider") and player_bike.rider != null:
		player_bike.rider.visible = (cam_mode == 0 or state == "menu")
	_write_save()

func toggle_mute() -> void:
	audio.set_muted(not audio.muted)
	_write_save()

func go_menu() -> void:
	state = "menu"
	if player_bike.has("rider") and player_bike.rider != null:
		player_bike.rider.visible = true

# ---------------- setup ----------------
func _ready() -> void:
	randomize()
	builder = MeshBuilder.new()
	audio = AudioFX.new()
	add_child(audio)
	_load_save()
	audio.setup(audio.muted)

	_build_track()
	_setup_world()
	_setup_road()
	_setup_scenery_pools()
	_setup_traffic()
	_rebuild_player_bike()

	cur_biome = maxi(0, biome_choice) if biome_choice >= 0 else 0
	for arg in OS.get_cmdline_user_args():
		if arg == "--play": state = "play"; sp = MAXSP * 0.45
		elif arg.begins_with("--biome="):
			biome_choice = int(arg.substr(8))
			cur_biome = clampi(biome_choice, 0, BikeCatalog.BIOMES.size() - 1)
		elif arg == "--wide":
			DisplayServer.window_set_size(Vector2i(1024, 576))
	_apply_biome(cur_biome)
	if player_bike.has("rider") and player_bike.rider != null:
		player_bike.rider.visible = (state == "play" and cam_mode == 0)

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = GameHUD.new()
	hud.main = self
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)

func _build_track() -> void:
	_road(24, 24, 24, 0.0, 0.0)
	for k in 42:
		var y := randf_range(-1.0, 1.0) * 14.0
		if last_y + y * SEG_L < 0.0 or last_y + y * SEG_L > 26.0 * SEG_L: y = -y
		var c := 0.0 if randf() < 0.25 else (1.0 if randf() < 0.5 else -1.0) * randf_range(0.02, 0.075)
		_road(14 + randi() % 18, 18 + randi() % 36, 14 + randi() % 18, c, y)
	_road(30, 30, 30, 0.0, -last_y / SEG_L)
	nseg = seg_c.size()
	tl = nseg * SEG_L

func _setup_world() -> void:
	cam = Camera3D.new()
	cam.fov = 64.0
	cam.near = 0.12
	cam.far = 560.0
	add_child(cam)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = false
	add_child(sun)

	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.glow_enabled = true
	env.glow_intensity = 0.95
	env.glow_bloom = 0.30
	env.glow_hdr_threshold = 0.90
	env.fog_enabled = true
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Distant Mt. Fuji landmark peak + snow cap
	var fuji_m := CylinderMesh.new()
	fuji_m.top_radius = 12.0
	fuji_m.bottom_radius = 110.0
	fuji_m.height = 66.0
	fuji_m.radial_segments = 24
	fuji_mesh = MeshInstance3D.new()
	fuji_mesh.mesh = fuji_m
	fuji_mesh.material_override = builder.mat("fuji_mat", Color("7a8ba8"), 0.85, 0.0)
	fuji_mesh.position = Vector3(24.0, 14.0, -350.0)
	add_child(fuji_mesh)
	var cap_m := CylinderMesh.new()
	cap_m.top_radius = 12.1
	cap_m.bottom_radius = 44.0
	cap_m.height = 22.0
	cap_m.radial_segments = 24
	var cap_mi := MeshInstance3D.new()
	cap_mi.mesh = cap_m
	cap_mi.material_override = builder.mat("fuji_cap", Color("eef5fc"), 0.65, 0.0)
	cap_mi.position = Vector3(0, 22.1, 0)
	fuji_mesh.add_child(cap_mi)

	# Coastal Sunset ocean plane (left side)
	var om := PlaneMesh.new()
	om.size = Vector2(260.0, 420.0)
	ocean_mesh = MeshInstance3D.new()
	ocean_mesh.mesh = om
	ocean_mesh.material_override = builder.mat("ocean_mat", Color("1c3a5e"), 0.14, 0.65, Color("f4a261"), 0.12)
	ocean_mesh.position = Vector3(-145.0, -2.2, -160.0)
	ocean_mesh.visible = false
	add_child(ocean_mesh)

	# Falling Sakura Petals / Snowflakes
	particles = CPUParticles3D.new()
	particles.amount = 180
	particles.lifetime = 3.2
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(14.0, 2.5, 24.0)
	particles.direction = Vector3(-0.2, -1.0, 0.6)
	particles.spread = 28.0
	particles.gravity = Vector3(0, -1.6, 0)
	particles.initial_velocity_min = 2.0
	particles.initial_velocity_max = 4.5
	var qm := QuadMesh.new()
	qm.size = Vector2(0.14, 0.14)
	particle_mat = StandardMaterial3D.new()
	particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	particle_mat.albedo_color = Color("f9b4d0")
	qm.material = particle_mat
	particles.mesh = qm
	particles.emitting = false
	add_child(particles)

func _setup_road() -> void:
	road_mesh = ImmediateMesh.new()
	road_mi = MeshInstance3D.new()
	road_mi.mesh = road_mesh
	add_child(road_mi)
	mat_asphalt = StandardMaterial3D.new()
	mat_asphalt.albedo_texture = builder.make_asphalt_tex()
	mat_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED

	mat_shoulder = StandardMaterial3D.new()
	mat_curb_a = StandardMaterial3D.new()
	mat_curb_b = StandardMaterial3D.new()
	mat_stripe = StandardMaterial3D.new()
	mat_center = StandardMaterial3D.new()
	mat_wall = StandardMaterial3D.new()
	mat_wall.albedo_texture = builder.make_snow_tex()
	mat_rail = StandardMaterial3D.new()
	mat_rail.albedo_color = Color("8e97a6")
	mat_rail.metallic = 0.6
	mat_rail.roughness = 0.4
	mat_petal_carpet = StandardMaterial3D.new()
	mat_petal_carpet.albedo_color = Color("f6a6c7")
	mat_petal_carpet.roughness = 0.75

	for m in [mat_shoulder, mat_curb_a, mat_curb_b, mat_stripe, mat_center, mat_wall, mat_rail, mat_petal_carpet]:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if m != mat_rail:
			m.roughness = 0.78

func _setup_scenery_pools() -> void:
	for b_idx in BikeCatalog.BIOMES.size():
		var arr := []
		for i in 54:
			var p := builder.build_scenery_prop(b_idx, i)
			p.visible = false
			add_child(p)
			arr.append(p)
		biome_props[b_idx] = arr

func _setup_traffic() -> void:
	for i in 24:
		var kind := 0
		var r := randf()
		if r < 0.24: kind = 3 # AI traffic motorcycle
		elif r < 0.40: kind = 2 # box truck
		elif r < 0.68: kind = 1 # sedan
		else: kind = 0 # GT-R / Z sports coupe
		var col := Color(CAR_COLS[randi() % CAR_COLS.size()])
		var obj: Dictionary
		if kind == 3:
			var bspec: Dictionary = BikeCatalog.BIKES[randi() % BikeCatalog.BIKES.size()]
			var built := builder.build_bike_3d(bspec, Color(bspec.col), "none", true)
			add_child(built.root)
			obj = {"root": built.root, "w": 0.9, "len": 2.0, "bike": built, "wheels": []}
		else:
			obj = builder.build_traffic_car_3d(col, kind)
			add_child(obj.root)
		cars.append({
			"node": obj.root, "w": obj.w, "len": obj.len,
			"kind": kind, "z": 0.0, "lane_x": 0.0, "sp": 0.0, "bs": 0.0, "pd": 1e9,
			"bike": obj.get("bike", {}), "wheels": obj.get("wheels", [])
		})
		_place_car(i, 45.0 + i * 13.0)

func _place_car(i: int, ahead: float) -> void:
	var z := fposmod(pos + ahead, tl)
	var lx: float = LANES[randi() % 3]
	for t in 5:
		lx = LANES[randi() % 3]
		var clash := false
		for j in cars.size():
			if j != i and absf(cars[j].lane_x - lx) < 1.0 and absf(dd(cars[j].z, z)) < 26.0:
				clash = true; break
		if not clash: break
	var c: Dictionary = cars[i]
	var spd := MAXSP * randf_range(0.18, 0.42)
	if c.kind == 3: spd *= 1.15
	c.lane_x = lx; c.z = z; c.sp = spd; c.bs = spd; c.pd = 1e9

func _rebuild_player_bike() -> void:
	if player_bike.has("root") and is_instance_valid(player_bike.root):
		player_bike.root.queue_free()
	var bspec: Dictionary = BikeCatalog.BIKES[bike_idx]
	var t_col := Color(bspec.col) if tank_choice == -1 else Color(BikeCatalog.TANKS[tank_choice])
	var st_col: String = BikeCatalog.STRIPES[stripe]
	player_bike = builder.build_bike_3d(bspec, t_col, st_col, true)
	add_child(player_bike.root)
	if player_bike.has("rider") and player_bike.rider != null:
		player_bike.rider.visible = (cam_mode == 0 or state == "menu")
	if headlight == null:
		headlight = SpotLight3D.new()
		headlight.spot_range = 48.0
		headlight.spot_angle = 36.0
		headlight.light_energy = 3.0
		headlight.light_color = Color("fff2d6")
		headlight.position = Vector3(0, 0.85, -0.8)
		add_child(headlight)
	if show_light == null:
		show_light = OmniLight3D.new()
		show_light.omni_range = 10.0
		show_light.light_energy = 2.4
		show_light.light_color = Color("fff4e6")
		show_light.position = Vector3(1.8, 2.2, 1.5)
		add_child(show_light)

func _apply_biome(idx: int) -> void:
	var b: Dictionary = BikeCatalog.BIOMES[idx]
	sky_mat.sky_top_color = Color(b.sky_top)
	sky_mat.sky_horizon_color = Color(b.sky_mid)
	sky_mat.ground_bottom_color = Color(b.ground)
	sky_mat.ground_horizon_color = Color(b.sky_bot)
	sun.light_color = Color(b.light_col)
	sun.light_energy = b.light_energy
	sun.rotation_degrees = Vector3(-b.sun_elev, 28.0, 0.0)
	var env := world_env.environment
	env.ambient_light_color = Color(b.ambient_col)
	env.ambient_light_energy = b.ambient_energy
	env.fog_light_color = Color(b.fog_col)
	env.fog_density = b.fog_density

	mat_asphalt.albedo_color = Color(b.asphalt)
	mat_asphalt.roughness = b.asphalt_rough
	mat_asphalt.metallic = 0.48 if b.neon else 0.12
	mat_shoulder.albedo_color = Color(b.shoulder)
	mat_curb_a.albedo_color = Color(b.curb_a)
	mat_curb_b.albedo_color = Color(b.curb_b)
	mat_stripe.albedo_color = Color(b.stripe)
	mat_center.albedo_color = Color(b.center_stripe)
	mat_wall.albedo_color = Color("f0f6fc")
	mat_wall.roughness = 0.65

	if headlight != null:
		headlight.visible = (idx == 0 or idx == 2)
		headlight.light_energy = 3.8 if idx == 0 else 1.6
	fuji_mesh.visible = (idx == 1 or idx == 4 or idx == 2)
	ocean_mesh.visible = (idx == 2)
	if b.petals:
		particle_mat.albedo_color = Color("f9b4d0")
		particles.emitting = true
	elif b.snow:
		particle_mat.albedo_color = Color("ffffff")
		particles.emitting = true
	else:
		particles.emitting = false

	for bi in biome_props.keys():
		if bi != idx:
			for p in biome_props[bi]:
				p.visible = false

# ---------------- game flow ----------------
func score() -> int: return int(dist / 0.25 + bonus)

func start() -> void:
	state = "play"
	pos = fposmod(pos, tl)
	px = 0.0
	sp = MAXSP * 0.22
	dist = 0.0; bonus = 0.0; combo = 0; tleft = 60.0; shake = 0.0
	if player_bike.has("rider") and player_bike.rider != null:
		player_bike.rider.visible = (cam_mode == 0)
	for i in cars.size():
		_place_car(i, 45.0 + i * 13.0)

func crash(t: String) -> void:
	if state != "play": return
	state = "over"; shake = 1.0; over_t = 0.9; why = t
	audio.play_crash()
	if score() > best:
		best = score()
		_write_save()

# ---------------- input ----------------
func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			touches[ev.index] = ev.position
			if hud != null: hud.handle_click(ev.position)
		else:
			touches.erase(ev.index)
	elif ev is InputEventScreenDrag:
		touches[ev.index] = ev.position
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if hud != null: hud.handle_click(ev.position)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ENTER and state != "play": start()
		elif ev.keycode == KEY_ESCAPE and state == "play": go_menu()
		elif ev.keycode == KEY_C: toggle_camera()
		elif ev.keycode == KEY_M: toggle_mute()
		elif ev.keycode == KEY_F2: flip_orientation()

# ---------------- frame update ----------------
func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_update_sim(dt)
	_update_3d_world(dt)
	if hud != null: hud.queue_redraw()

func _update_sim(dt: float) -> void:
	var bspec: Dictionary = BikeCatalog.BIKES[bike_idx]
	var play := state == "play"
	var l := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var r := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	var gas := Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)
	var brk := Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_SPACE)

	if play and hud != null:
		var cl := hud.ctrl_layout()
		var pts := []
		for tp in touches.values(): pts.append(tp)
		if pts.is_empty() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			pts.append(get_viewport().get_mouse_position())
		for m in pts:
			var p: Vector2 = m
			if p.distance_to(cl.l) <= cl.r * 1.45: l = true
			elif p.distance_to(cl.r_btn) <= cl.r * 1.45: r = true
			elif p.distance_to(cl.gas) <= cl.gr * 1.4: gas = true
			elif p.distance_to(cl.brk) <= cl.br * 1.45: brk = true

	steer += (float(r) - float(l) - steer) * minf(1.0, dt * 9.5)
	if play:
		if brk: sp -= MAXSP * 0.46 * float(bspec.brk) * dt
		elif gas: sp += MAXSP * 0.10 * float(bspec.acc) * dt
		else: sp -= MAXSP * 0.035 * dt
	elif state == "menu":
		sp += (MAXSP * 0.22 - sp) * dt
	else:
		sp -= MAXSP * 0.9 * dt

	if play and absf(px) > ROAD_HW * 0.88 and sp > MAXSP * 0.25:
		sp -= MAXSP * 0.45 * dt
	sp = clampf(sp, 0.0, MAXSP * float(bspec.top))

	var pc := sp / MAXSP
	var sc := seg_c[int(pos / SEG_L) % nseg]
	var lat_speed: float = 10.5 * maxf(0.25, pc) * float(bspec.hnd)
	px += steer * lat_speed * dt - sc * sp * dt * 0.42
	if state == "menu": px *= 1.0 - dt * 2.0
	if play and mode != 2 and absf(px) > ROAD_HW + 0.35: crash("Hit the barrier")
	if mode == 2: px = clampf(px, -ROAD_HW - 0.1, ROAD_HW + 0.1)

	pos = fposmod(pos + sp * dt, tl)
	if play:
		dist += sp * dt
		if mode == 1:
			tleft -= dt
			if tleft <= 0.0: crash("Time's up")
	if combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0: combo = 0
	shake = maxf(0.0, shake - dt * 1.5)
	pop_t = maxf(0.0, pop_t - dt)
	if state == "over" and over_t > 0.0: over_t -= dt

	if biome_choice == -1:
		var target_b := int(pos / 750.0) % BikeCatalog.BIOMES.size()
		if target_b != cur_biome:
			cur_biome = target_b
			_apply_biome(cur_biome)
			if play:
				pop = BikeCatalog.BIOMES[cur_biome].name
				pop_t = 1.6

	audio.update_sound(state, play and gas and not brk, pc, sp, bspec.style)

	# Traffic AI & collisions
	var show_traffic := (state != "menu" and mode != 2)
	for i in cars.size():
		var c: Dictionary = cars[i]
		c.node.visible = show_traffic
		if not show_traffic: continue
		var ms: float = c.bs
		for j in cars.size():
			if j != i and absf(cars[j].lane_x - c.lane_x) < 1.0:
				var gp := dd(cars[j].z, c.z)
				if gp > 0.0 and gp < 24.0: ms = minf(ms, cars[j].sp)
		c.sp += (ms - c.sp) * minf(1.0, dt * 5.0)
		c.z = fposmod(c.z + c.sp * dt, tl)
		for j in cars.size():
			if j != i and absf(cars[j].lane_x - c.lane_x) < 1.0:
				var gp := dd(cars[j].z, c.z)
				if gp > 0.0 and gp < 7.5:
					c.z = fposmod(cars[j].z - 7.5 + tl, tl)
					c.sp = minf(c.sp, cars[j].sp)
		var dz := dd(c.z, pos)
		if play:
			var lat := absf(c.lane_x - px)
			var hit_w: float = c.w * 0.5 + 0.36
			var hit_l: float = c.len * 0.5 + 0.62
			if absf(dz) < hit_l and lat < hit_w:
				crash("Wiped out")
			elif c.pd > 0.0 and dz <= 0.0 and c.pd < 45.0 and lat < hit_w + 1.5 and sp > MAXSP * 0.25:
				combo += 1; combo_t = 3.5
				var bn := 50 * combo
				bonus += bn
				if mode == 1: tleft += 1.5
				pop = "Close pass +%d" % bn; pop_t = 1.0
				audio.play_whoosh()
		c.pd = dz
		if dz < -18.0 or dz > DD * SEG_L * 1.15:
			_place_car(i, DD * SEG_L * randf_range(0.85, 1.0))

func _update_3d_world(dt: float) -> void:
	var bi := int(pos / SEG_L) % nseg
	var bp := fmod(pos, SEG_L) / SEG_L
	var cam_y := lerpf(seg_y1[bi], seg_y2[bi], bp)

	var pts := PackedVector3Array()
	var dirs := PackedVector3Array()
	pts.resize(DD + 1)
	dirs.resize(DD + 1)
	var x := 0.0
	var dx := -seg_c[bi] * bp * SEG_L
	for k in DD + 1:
		var idx := (bi + k) % nseg
		var t_y := seg_y1[idx] - cam_y
		if k == 0: t_y = 0.0
		var z := -(float(k) - bp) * SEG_L
		pts[k] = Vector3(x, t_y, z)
		var ang := atan2(dx, SEG_L)
		dirs[k] = Vector3(cos(ang), 0.0, -sin(ang))
		x += dx
		dx += seg_c[idx] * SEG_L

	var b: Dictionary = BikeCatalog.BIOMES[cur_biome]
	road_mesh.clear_surfaces()

	# Surface 0: Textured Asphalt (with moving world UV)
	road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_asphalt)
	for k in DD:
		var idx := (bi + k) % nseg
		var v0 := float(idx) * 0.5
		var v1 := float(idx + 1) * 0.5
		_emit_quad_uv(pts[k] - dirs[k] * ROAD_HW, pts[k] + dirs[k] * ROAD_HW, pts[k + 1] + dirs[k + 1] * ROAD_HW, pts[k + 1] - dirs[k + 1] * ROAD_HW, 0.0, v0, v1)
	road_mesh.surface_end()

	# Surface 1: Ground / Shoulders
	road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_shoulder)
	var sh_w := 14.0 if cur_biome == 2 else 85.0
	for k in DD:
		_emit_quad(pts[k] - dirs[k] * sh_w, pts[k] - dirs[k] * (ROAD_HW + 0.55), pts[k + 1] - dirs[k + 1] * (ROAD_HW + 0.55), pts[k + 1] - dirs[k + 1] * sh_w)
		_emit_quad(pts[k] + dirs[k] * (ROAD_HW + 0.55), pts[k] + dirs[k] * 85.0, pts[k + 1] + dirs[k + 1] * 85.0, pts[k + 1] + dirs[k + 1] * (ROAD_HW + 0.55))
	road_mesh.surface_end()

	# Surface 2 & 3: Alternating Curbs
	for parity in 2:
		road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_curb_a if parity == 0 else mat_curb_b)
		for k in DD:
			var idx := (bi + k) % nseg
			if ((idx >> 1) & 1) != parity: continue
			_emit_quad(pts[k] - dirs[k] * (ROAD_HW + 0.55), pts[k] - dirs[k] * ROAD_HW, pts[k + 1] - dirs[k + 1] * ROAD_HW, pts[k + 1] - dirs[k + 1] * (ROAD_HW + 0.55), 0.05)
			_emit_quad(pts[k] + dirs[k] * ROAD_HW, pts[k] + dirs[k] * (ROAD_HW + 0.55), pts[k + 1] + dirs[k + 1] * (ROAD_HW + 0.55), pts[k + 1] + dirs[k + 1] * ROAD_HW, 0.05)
		road_mesh.surface_end()

	# Surface 4: Lane stripes (dashed)
	road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_stripe)
	for k in DD:
		var idx := (bi + k) % nseg
		if (idx & 1) == 1: continue
		for lx in [-1.75, 1.75]:
			_emit_quad(pts[k] + dirs[k] * (lx - 0.07), pts[k] + dirs[k] * (lx + 0.07), pts[k + 1] + dirs[k + 1] * (lx + 0.07), pts[k + 1] + dirs[k + 1] * (lx - 0.07), 0.02)
	road_mesh.surface_end()

	# Surface 5: Forza-style gold edge accent lines
	road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_center)
	for k in DD:
		for lx in [-ROAD_HW + 0.22, ROAD_HW - 0.22]:
			_emit_quad(pts[k] + dirs[k] * (lx - 0.07), pts[k] + dirs[k] * (lx + 0.07), pts[k + 1] + dirs[k + 1] * (lx + 0.07), pts[k + 1] + dirs[k + 1] * (lx - 0.07), 0.025)
	road_mesh.surface_end()

	# Surface 6: Guardrails (Sakura Pass, Coastal Sunset, Autumn Forest)
	if not b.wall and cur_biome != 0:
		road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_rail)
		for k in DD:
			var l0 := pts[k] - dirs[k] * (ROAD_HW + 0.50)
			var l1 := pts[k + 1] - dirs[k + 1] * (ROAD_HW + 0.50)
			_emit_rail(l0, l1, 0.45, 0.80)
			var r0 := pts[k] + dirs[k] * (ROAD_HW + 0.50)
			var r1 := pts[k + 1] + dirs[k + 1] * (ROAD_HW + 0.50)
			_emit_rail(r0, r1, 0.45, 0.80)
		road_mesh.surface_end()

	# Surface 7: Sakura petal shoulder carpets
	if b.petals:
		road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_petal_carpet)
		for k in DD:
			_emit_quad(pts[k] - dirs[k] * ROAD_HW, pts[k] - dirs[k] * (ROAD_HW - 0.95), pts[k + 1] - dirs[k + 1] * (ROAD_HW - 0.95), pts[k + 1] - dirs[k + 1] * ROAD_HW, 0.03)
			_emit_quad(pts[k] + dirs[k] * (ROAD_HW - 0.95), pts[k] + dirs[k] * ROAD_HW, pts[k + 1] + dirs[k + 1] * ROAD_HW, pts[k + 1] + dirs[k + 1] * (ROAD_HW - 0.95), 0.03)
		road_mesh.surface_end()

	# Surface 8: Towering Snow Canyon walls (wider canyon bevel!)
	if b.wall:
		road_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat_wall)
		for k in DD:
			var idx := (bi + k) % nseg
			var w0 := pts[k] - dirs[k] * (ROAD_HW + 0.65)
			var w1 := pts[k + 1] - dirs[k + 1] * (ROAD_HW + 0.65)
			_emit_wall(w0, w1, dirs[k], dirs[k + 1], 13.0, float(idx) * 0.4, float(idx + 1) * 0.4)
			var e0 := pts[k] + dirs[k] * (ROAD_HW + 0.65)
			var e1 := pts[k + 1] + dirs[k + 1] * (ROAD_HW + 0.65)
			_emit_wall(e1, e0, -dirs[k + 1], -dirs[k], 13.0, float(idx + 1) * 0.4, float(idx) * 0.4)
		road_mesh.surface_end()

	# Dense scenery props lining BOTH sides of the highway
	var pool: Array = biome_props[cur_biome]
	var used := 0
	for k in range(1, DD - 2):
		var idx := (bi + k) % nseg
		var fwd_s := (pts[k + 1] - pts[k]).normalized()
		var road_yaw := atan2(-fwd_s.x, -fwd_s.z)
		if seg_prop_l[idx] >= 0 and used < pool.size():
			var pl: Node3D = pool[used]
			var out_l := ROAD_HW + (4.5 if cur_biome == 0 else (3.5 if not b.wall else 4.5))
			var base_l := pts[k] - dirs[k] * out_l
			if b.wall: base_l.y += 12.2
			pl.position = base_l
			# Left side building faces right (+X -> rotate PI so -bw*0.58 faces road!)
			pl.rotation.y = road_yaw + PI
			pl.visible = true
			used += 1
		if seg_prop_r[idx] >= 0 and used < pool.size() and cur_biome != 2:
			var pr_n: Node3D = pool[used]
			var out_r := ROAD_HW + (4.5 if cur_biome == 0 else (3.5 if not b.wall else 4.5))
			var base_r := pts[k] + dirs[k] * out_r
			if b.wall: base_r.y += 12.2
			pr_n.position = base_r
			pr_n.rotation.y = road_yaw
			pr_n.visible = true
			used += 1
	for i in range(used, pool.size()):
		pool[i].visible = false

	# Position traffic vehicles (extrapolate cleanly when dz < 0 so cars never snap at z=0!)
	var fwd0 := (pts[1] - pts[0]).normalized()
	for c in cars:
		if not c.node.visible: continue
		var dz := dd(c.z, pos)
		if dz < -12.0 or dz > float(DD - 2) * SEG_L:
			c.node.visible = false
			continue
		if dz < 0.0:
			c.node.position = pts[0] + fwd0 * dz + dirs[0] * float(c.lane_x)
			c.node.rotation.y = atan2(-fwd0.x, -fwd0.z)
		else:
			var fk := dz / SEG_L + bp
			var k0 := clampi(int(floorf(fk)), 0, DD - 1)
			var tf := clampf(fk - float(k0), 0.0, 1.0)
			var rp := pts[k0].lerp(pts[k0 + 1], tf)
			var rd := dirs[k0].lerp(dirs[k0 + 1], tf).normalized()
			c.node.position = rp + rd * float(c.lane_x)
			var fwd := (pts[k0 + 1] - pts[k0]).normalized()
			c.node.rotation.y = atan2(-fwd.x, -fwd.z)
		if c.kind == 3 and not c.bike.is_empty():
			var bk: Dictionary = c.bike
			bk.wf.rotation.x -= c.sp * dt * 3.0
			bk.wr.rotation.x -= c.sp * dt * 3.0
		elif not c.wheels.is_empty():
			for w in c.wheels:
				w.rotation.x -= c.sp * dt * 2.8

	# Update player bike & cameras
	wheel_rot -= sp * dt * 3.2
	if not player_bike.is_empty():
		var pb: Node3D = player_bike.root
		pb.position = Vector3(px, 0.0, 0.0)
		var lean := -steer * 0.44 * clampf(sp / 24.0, 0.2, 1.0)
		player_bike.body.rotation.z = lean
		player_bike.steer.rotation.y = -steer * 0.25
		player_bike.wf.rotation.x = wheel_rot
		player_bike.wr.rotation.x = wheel_rot

	if headlight != null:
		headlight.position = Vector3(px, 0.85, -0.7)
		headlight.rotation.y = -steer * 0.15

	var sh_v := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * shake * 0.12
	var pc := sp / MAXSP
	if state == "menu":
		# 3/4 rear-side showroom angle framing the full bike centered in the open upper area
		var t_ang := Time.get_ticks_msec() * 0.0005
		cam.fov = 52.0
		var wide_menu := hud != null and hud.is_landscape()
		cam.position = Vector3(px + (2.5 if wide_menu else 2.4) + sin(t_ang) * 0.25, 1.15, 2.35)
		cam.look_at(Vector3(px + (-0.75 if wide_menu else -0.22), 0.02 if not wide_menu else 0.48, -0.35), Vector3.UP)
		if show_light != null:
			show_light.visible = true
			show_light.light_energy = 2.8
			show_light.position = Vector3(px + 2.0, 2.2, 1.8)
	else:
		if show_light != null:
			show_light.visible = (cur_biome == 0)
			show_light.light_energy = 1.6
			show_light.position = Vector3(px, 2.2, 2.2)
		if cam_mode == 1:
			# 1st-person cockpit view
			cam.fov = lerpf(cam.fov, 68.0 + pc * 18.0, 0.15)
			cam.position = Vector3(px, 1.14, -0.05) + sh_v * 0.35
			cam.look_at(Vector3(px + steer * 0.55, 0.96, -24.0), Vector3(-steer * 0.26, 1.0, 0.0).normalized())
		else:
			# 3rd-person Forza chase cam (pulled slightly back/higher for clear traffic visibility!)
			cam.fov = lerpf(cam.fov, 62.0 + pc * 22.0, 0.12)
			var tgt_pos := Vector3(px * 0.90 + steer * 0.22, 1.92 - pc * 0.10, 4.35 + pc * 0.30) + sh_v
			cam.position = cam.position.lerp(tgt_pos, 0.35)
			cam.look_at(Vector3(px * 0.85 + steer * 0.45, 0.96, -20.0), Vector3(-steer * 0.06, 1.0, 0.0).normalized())

	particles.position = Vector3(px, 5.5, -14.0)
	fuji_mesh.position = Vector3(24.0 - px * 0.2, 14.0, -350.0)
	if ocean_mesh.visible:
		ocean_mesh.position = Vector3(-145.0, -2.2, -160.0)

func _emit_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, y_off := 0.0) -> void:
	var n := Vector3.UP
	var yo := Vector3(0, y_off, 0)
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(a + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(b + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(c + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(a + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(c + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(d + yo)

func _emit_quad_uv(a: Vector3, b: Vector3, c: Vector3, d: Vector3, y_off: float, v0: float, v1: float) -> void:
	var n := Vector3.UP
	var yo := Vector3(0, y_off, 0)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(0.0, v0)); road_mesh.surface_add_vertex(a + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(1.0, v0)); road_mesh.surface_add_vertex(b + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(1.0, v1)); road_mesh.surface_add_vertex(c + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(0.0, v0)); road_mesh.surface_add_vertex(a + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(1.0, v1)); road_mesh.surface_add_vertex(c + yo)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(0.0, v1)); road_mesh.surface_add_vertex(d + yo)

func _emit_rail(p0: Vector3, p1: Vector3, y0: float, y1: float) -> void:
	var n := Vector3.UP
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(p0 + Vector3(0, y0, 0))
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(p0 + Vector3(0, y1, 0))
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(p1 + Vector3(0, y1, 0))
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(p0 + Vector3(0, y0, 0))
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(p1 + Vector3(0, y1, 0))
	road_mesh.surface_set_normal(n); road_mesh.surface_add_vertex(p1 + Vector3(0, y0, 0))

func _emit_wall(p0: Vector3, p1: Vector3, d0: Vector3, d1: Vector3, h: float, v0: float, v1: float) -> void:
	var t0 := p0 + Vector3(0, h, 0) - d0 * 2.8
	var t1 := p1 + Vector3(0, h, 0) - d1 * 2.8
	var n := (d0 + d1).normalized()
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(0.0, v0)); road_mesh.surface_add_vertex(p0)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(1.0, v0)); road_mesh.surface_add_vertex(t0)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(1.0, v1)); road_mesh.surface_add_vertex(t1)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(0.0, v0)); road_mesh.surface_add_vertex(p0)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(1.0, v1)); road_mesh.surface_add_vertex(t1)
	road_mesh.surface_set_normal(n); road_mesh.surface_set_uv(Vector2(0.0, v1)); road_mesh.surface_add_vertex(p1)

func _exit_tree() -> void:
	if audio != null:
		audio.cleanup()
