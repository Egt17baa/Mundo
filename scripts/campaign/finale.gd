extends Node
## Cinemática final «La semilla» (solo presentación, sin control del jugador). Dura unos 70 s:
##  1 alerta · 2 lanzamiento del Arca · 3 desde lo alto: misiles · 4 impacto: destello, onda y cenizas ·
##  5 silencio: el Árbol Madre arde y se apaga · 6 narración final · 7 cielo estrellado con dos estelas ·
##  8 «FIN DE LA PRIMERA CRÓNICA» y «Raíces de Aldar II» · créditos.
## Se maneja con una línea de tiempo `t` (segundos). Usa su propia cámara y el sol/entorno de View3D.
## Mientras corre, el árbol de escena está en pausa (esta cinemática y Sfx siguen activos).

signal finished
signal reached_v2

# Línea de tiempo (segundos)
const T_SILOS := 4.4
const T_PAD := 8.0
const T_IGNITE := 8.6
const T_LIFT := 11.2
const T_HIGH := 15.6
const T_IMPACT := 23.0
const T_ASH := 36.5
const T_TEXT := 39.0
const LINE_T := 4.6
const T_STARS := 53.5
const T_FLICKER := 58.0
const T_BLACK := 66.5
const T_FIN := 67.8
const T_V2 := 72.2
const T_CREDITS := 79.0
const CREDIT_T := 2.4
const N_SILOS := 6
const N_MISSILES := 14

var view
var world
var sfx
var hide_nodes: Array = []
var chapters_script
var shot_base := ""
var running := false
var done := false
var t := 0.0
var v2_emitted := false
var shots_pending := 0
## Depuración: instante de arranque y capturas extra ("--finale-start=" y "--finale-shot-at=").
var start_t := 0.0
var extra_shots: Array = []

var root3: Node3D
var fcam: Camera3D
var layer: CanvasLayer
var white: ColorRect
var black: ColorRect
var text_label: Label
var title_label: Label
var tag_label: Label
var skip_btn: Button
var env: Environment
var sky: ProceduralSkyMaterial
var base_env := {}

var tree_view
var arca_view
var tree_pos := Vector3.ZERO
var arca_pos := Vector3.ZERO
var enemy_pos := Vector3.ZERO
var tree_h := 14.0
var arca_h := 26.0
var cam_pos := Vector3.ZERO
var cam_tgt := Vector3.ZERO
var cam_init := false
var cur_shot := -1
var shake := 0.0

var bviews: Array = []
var rviews: Array = []
var uviews: Array = []
var silos: Array = []
var missiles: Array = []
var ring_wall: MeshInstance3D
var ring_disc: MeshInstance3D
var ring_edge: MeshInstance3D
var ring_edge_mat: StandardMaterial3D
var ring_wall_mat: StandardMaterial3D
var ring_disc_mat: StandardMaterial3D
var pad_smoke: CPUParticles3D
var exhaust: CPUParticles3D
var jet_outer: MeshInstance3D
var jet_inner: MeshInstance3D
var jet_light: OmniLight3D
var tree_fire: CPUParticles3D
var tree_smoke: CPUParticles3D
var tree_light: OmniLight3D
var ash_fall: CPUParticles3D
var stars: MultiMeshInstance3D
var streak_blue := {}
var streak_red := {}
var char_mat: StandardMaterial3D
var flame_mesh: QuadMesh
var smoke_mesh: QuadMesh
var epicenter := Vector3(100, 0, 100)
var ignited := false
var lifted := false
var impacted := false
var ash_set := false
var stars_set := false
var siren_cd := 0.0
var _rng := RandomNumberGenerator.new()
var _marks := {}
var _lines: Array = []
var _credits: Array = []
var _bm_script
var narrator: Narrator
var _spoken_line := -1
var _spoken_v2 := false


func setup(v, w, s, hide: Array, cs, base: String = "") -> void:
	view = v
	world = w
	sfx = s
	hide_nodes = hide
	chapters_script = cs
	shot_base = base
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20240607
	_bm_script = load("res://scripts/view/building_model.gd")
	_lines = chapters_script.FINALE_LINES
	_credits = chapters_script.CREDITS
	narrator = Narrator.new()
	narrator.name = "Narrator"
	add_child(narrator)


## Arranca la cinemática. Hay que llamarla con la partida ya en marcha (hay un árbol, edificios, etc.).
func start() -> void:
	for n in hide_nodes:
		if is_instance_valid(n):
			n.visible = false
	for b in world.buildings:
		b.visible = true
	for u in world.units:
		u.visible = true
	# Dos fotogramas para que las vistas se pongan visibles antes de congelar el mundo.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().paused = true
	_build_scene()
	sfx.ensure_finale_audio()
	sfx.music_fade_out(1.2)
	sfx.loop_start("f_pad_major", -17.0, 2.5)
	if shot_base != "":
		_marks = {"alerta": 2.5, "silos": 7.4, "despegue": T_LIFT + 1.8, "misiles": T_IMPACT - 2.0, "destello": T_IMPACT + 0.4,
			"onda": T_IMPACT + 2.1, "arde": 31.0, "ceniza": T_ASH + 1.5, "texto": T_TEXT + 2.6, "estelas": 63.0, "v2": T_V2 + 3.6}
		if not extra_shots.is_empty():
			_marks = {}
			for x in extra_shots:
				_marks["t%d" % int(float(x) * 10.0)] = float(x)
		shots_pending = _marks.size()
	t = start_t
	running = true
	_update(0.0)


# ---------------------------------------------------------------- Utilidades

func _sm(x: float) -> float:
	var k := clampf(x, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _seg(a: float, b: float) -> float:
	return clampf((t - a) / (b - a), 0.0, 1.0)


func _bm_call(fn: String, node, arg = null) -> void:
	if _bm_script == null or node == null:
		return
	if arg == null:
		_bm_script.call(fn, node)
	else:
		_bm_script.call(fn, node, arg)


func _mat_unlit(c: Color, additive := false, double := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0 or additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if double:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


var _soft_tex: GradientTexture2D


## Textura circular suave para que las partículas no se vean como cuadrados.
func _soft() -> GradientTexture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(1.0, 0.5)
		_soft_tex.width = 64
		_soft_tex.height = 64
	return _soft_tex


func _particle_mat(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _soft()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 1
	m.particles_anim_v_frames = 1
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


func _ramp(colors: Array, offsets: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


func _flame_particles(parent: Node3D, pos: Vector3, amount: int, size: float, height: float, spread_xz: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.3
	p.local_coords = false
	p.mesh = flame_mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(spread_xz, 0.3, spread_xz)
	p.direction = Vector3(0, 1, 0)
	p.spread = 18.0
	p.gravity = Vector3(0.4, 1.5, 0.2)
	p.initial_velocity_min = height * 0.6
	p.initial_velocity_max = height * 1.2
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.3
	p.color_ramp = _ramp([Color(1, 0.95, 0.6, 0.0), Color(1, 0.75, 0.25, 0.9), Color(0.95, 0.3, 0.08, 0.7), Color(0.2, 0.05, 0.02, 0.0)],
		[0.0, 0.18, 0.6, 1.0])
	p.position = pos
	parent.add_child(p)
	return p


func _smoke_particles(parent: Node3D, pos: Vector3, amount: int, size: float, rise: float, spread_xz: float, dark := 0.12) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 5.0
	p.local_coords = false
	p.mesh = smoke_mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(spread_xz, 0.3, spread_xz)
	p.direction = Vector3(0, 1, 0)
	p.spread = 25.0
	p.gravity = Vector3(1.2, 0.3, 0.5)
	p.initial_velocity_min = rise * 0.6
	p.initial_velocity_max = rise
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.5
	p.color_ramp = _ramp([Color(dark, dark, dark, 0.0), Color(dark, dark, dark, 0.7), Color(dark * 1.5, dark * 1.5, dark * 1.6, 0.0)],
		[0.0, 0.2, 1.0])
	p.position = pos
	parent.add_child(p)
	return p


# ---------------------------------------------------------------- Montaje de la escena

func _build_scene() -> void:
	env = view.env_node.environment
	sky = env.sky.sky_material as ProceduralSkyMaterial
	base_env = {
		"top": sky.sky_top_color, "hor": sky.sky_horizon_color, "gh": sky.ground_horizon_color, "gb": sky.ground_bottom_color,
		"amb": env.ambient_light_color, "ambe": env.ambient_light_energy, "fogc": env.fog_light_color, "fogd": env.fog_density,
		"sunc": view.sun.light_color, "sune": view.sun.light_energy, "exp": env.tonemap_exposure,
	}
	# Sin niebla de guerra en la cinemática.
	if view.get("_terrain_mat") != null:
		view._terrain_mat.set_shader_parameter("fog_on", false)
		view._water_mat.set_shader_parameter("fog_on", false)
	root3 = Node3D.new()
	root3.name = "Finale3D"
	view.add_child(root3)
	flame_mesh = QuadMesh.new()
	flame_mesh.size = Vector2(1.0, 1.0)
	flame_mesh.material = _particle_mat(true)
	smoke_mesh = QuadMesh.new()
	smoke_mesh.size = Vector2(1.0, 1.0)
	smoke_mesh.material = _particle_mat(false)
	char_mat = _mat_unlit(Color(0.05, 0.045, 0.04, 0.82), false, false)
	# Cámara propia
	fcam = Camera3D.new()
	fcam.name = "FinaleCam"
	fcam.fov = 55.0
	fcam.near = 0.3
	fcam.far = 2500.0
	root3.add_child(fcam)
	fcam.make_current()
	_collect_views()
	_build_silos()
	_build_ring()
	_build_pad_fx()
	_build_tree_fx()
	_build_ash()
	_build_stars()
	_build_ui()
	_bm_call("set_tree_state", tree_view, "bloom")


func _collect_views() -> void:
	var tc = world.get_tc(GameData.ENEMY)
	enemy_pos = Coords.to3(tc.position, 0.0) if tc != null else Vector3(167, 0, 32)
	for v in view.entities.get_children():
		if not (v is EntityView3D) or v.entity == null or not is_instance_valid(v.entity):
			continue
		var e = v.entity
		v.set_process(false)
		v.visible = true if not v.is_resource else v.visible
		if v.is_building:
			var d := Vector2(v.position.x - epicenter.x, v.position.z - epicenter.z).length()
			bviews.append({"v": v, "kind": e.kind, "dist": d, "t0": -1.0, "base": v.position.y, "tilt": _rng.randf_range(-0.14, 0.14),
				"fire": null, "smoke": null})
			if e.kind == "arbol_madre":
				tree_view = v
			elif e.kind == "arca":
				arca_view = v
		elif v.is_unit:
			uviews.append(v)
		elif v.is_resource:
			var d2 := Vector2(v.position.x - epicenter.x, v.position.z - epicenter.z).length()
			rviews.append({"v": v, "dist": d2, "burnt": false})
	if tree_view != null:
		tree_pos = tree_view.position
	else:
		var ptc = world.get_tc(GameData.PLAYER)
		tree_pos = Coords.to3(ptc.position, 0.0) + Vector3(4, 0, -6) if ptc != null else Vector3(52, 0, 187)
	if arca_view != null:
		arca_pos = arca_view.position
	else:
		arca_pos = tree_pos + Vector3(14, 0, -8)
	tree_h = float(_bm_script.call("height_of", "arbol_madre"))
	arca_h = float(_bm_script.call("height_of", "arca"))


func _build_silos() -> void:
	# Silos kharos en el borde rojo (este) del mapa, junto a su base.
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.25, 0.25, 0.27)
	concrete.roughness = 0.9
	for i in N_SILOS:
		var pos := Vector3(206.0, 0.0, 50.0 + float(i) * 9.0)
		pos.y = Coords.ground_height_m(pos.x, pos.z)
		var n := Node3D.new()
		n.position = pos
		root3.add_child(n)
		var ring := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 3.3
		cm.bottom_radius = 3.8
		cm.height = 1.0
		cm.material = concrete
		ring.mesh = cm
		ring.position.y = 0.2
		n.add_child(ring)
		var core := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 2.6
		cc.bottom_radius = 2.6
		cc.height = 0.1
		var gm := _mat_unlit(Color(1.0, 0.4, 0.08), false, true)
		cc.material = gm
		core.mesh = cc
		core.position.y = 0.72
		n.add_child(core)
		var plates: Array = []
		for sgn in [-1.0, 1.0]:
			var pl := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(5.2, 0.35, 2.7)
			bm.material = concrete
			pl.mesh = bm
			pl.position = Vector3(0, 0.95, sgn * 1.35)
			n.add_child(pl)
			plates.append(pl)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.15)
		light.light_energy = 0.0
		light.omni_range = 26.0
		light.position = Vector3(0, 3.0, 0)
		n.add_child(light)
		var sparks := _flame_particles(n, Vector3(0, 1.0, 0), 22, 1.3, 7.0, 1.6)
		sparks.emitting = false
		silos.append({"n": n, "plates": plates, "light": light, "core": core, "open": 0.0, "sparks": sparks, "snd": false,
			"t_open": T_SILOS + 0.6 + float(i) * 0.35, "pos": pos, "gm": gm})


func _build_ring() -> void:
	ring_wall = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 96
	cm.rings = 1
	ring_wall_mat = _mat_unlit(Color(1.0, 0.4, 0.06, 0.4), true, true)
	cm.material = ring_wall_mat
	ring_wall.mesh = cm
	ring_wall.visible = false
	ring_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(ring_wall)
	ring_disc = MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.0
	dm.bottom_radius = 1.0
	dm.height = 0.1
	dm.radial_segments = 96
	ring_disc_mat = _mat_unlit(Color(0.025, 0.014, 0.01, 0.0), false, true)
	dm.material = ring_disc_mat
	ring_disc.mesh = dm
	ring_disc.visible = false
	ring_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(ring_disc)
	# Anillo plano brillante en el borde de la onda (radio unidad, se escala).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 129:
		var a := float(i) / 128.0 * TAU
		st.set_color(Color(1, 0.3, 0.04, 0.0))
		st.add_vertex(Vector3(cos(a) * 0.72, 0.0, sin(a) * 0.72))
		st.set_color(Color(1, 0.55, 0.14, 1.0))
		st.add_vertex(Vector3(cos(a) * 0.965, 0.0, sin(a) * 0.965))
		st.set_color(Color(1, 0.3, 0.06, 0.0))
		st.add_vertex(Vector3(cos(a) * 1.0, 0.0, sin(a) * 1.0))
	ring_edge = MeshInstance3D.new()
	ring_edge.mesh = _ring_mesh(st)
	ring_edge_mat = StandardMaterial3D.new()
	ring_edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_edge_mat.vertex_color_use_as_albedo = true
	ring_edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_edge_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_edge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_edge_mat.albedo_color = Color(2.0, 1.5, 1.2, 1.0)
	ring_edge.material_override = ring_edge_mat
	ring_edge.visible = false
	ring_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(ring_edge)


## Malla del anillo: tres vértices por paso (interior, centro brillante, exterior) en tiras de triángulos.
func _ring_mesh(st: SurfaceTool) -> ArrayMesh:
	# La tira de SurfaceTool no sirve para 3 vértices por paso: se reconstruye como lista de triángulos.
	var arr := st.commit_to_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var tv := PackedVector3Array()
	var tc := PackedColorArray()
	var n := verts.size() / 3
	for i in n - 1:
		var a := i * 3
		var b := (i + 1) * 3
		for quad in [[a, a + 1, b, b + 1], [a + 1, a + 2, b + 1, b + 2]]:
			var q: Array = quad
			for idx in [q[0], q[1], q[2], q[1], q[3], q[2]]:
				tv.append(verts[idx])
				tc.append(cols[idx])
	var out_arr := []
	out_arr.resize(Mesh.ARRAY_MAX)
	out_arr[Mesh.ARRAY_VERTEX] = tv
	out_arr[Mesh.ARRAY_COLOR] = tc
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr)
	return mesh


func _build_pad_fx() -> void:
	pad_smoke = _smoke_particles(root3, arca_pos + Vector3(0, 1.0, 0), 90, 5.5, 9.0, 5.0, 0.55)
	pad_smoke.lifetime = 6.0
	pad_smoke.spread = 80.0
	pad_smoke.direction = Vector3(0, 0.25, 0)
	pad_smoke.gravity = Vector3(0.0, 0.4, 0.0)
	pad_smoke.damping_min = 1.5
	pad_smoke.damping_max = 2.5
	pad_smoke.emitting = false


## Chorro de fuego de los motores: dos conos aditivos bajo el Arca que parpadean y crecen con el empuje.
func _make_flame_jet() -> void:
	jet_outer = _jet_cone(Color(1.0, 0.45, 0.1, 0.45), 4.2)
	jet_inner = _jet_cone(Color(1.0, 0.9, 0.6, 0.6), 2.0)
	jet_light = OmniLight3D.new()
	jet_light.light_color = Color(1.0, 0.55, 0.2)
	jet_light.light_energy = 6.0
	jet_light.omni_range = 70.0
	jet_light.position = Vector3(0, -2.0, 0)
	arca_view.add_child(jet_light)


func _jet_cone(col: Color, radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = 0.0
	cm.height = 1.0
	cm.radial_segments = 12
	cm.rings = 1
	cm.material = _mat_unlit(col, true, true)
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arca_view.add_child(mi)
	return mi


func _update_jet() -> void:
	if jet_outer == null or not is_instance_valid(arca_view):
		return
	var thrust := _sm((t - T_IGNITE) / 2.5) * 0.45 + 0.55 * _sm((t - T_LIFT) / 1.5)
	var flick := 1.0 + sin(t * 41.0) * 0.08 + sin(t * 23.0) * 0.06
	var len := (3.0 + 18.0 * thrust) * flick
	jet_outer.scale = Vector3(1.0, len, 1.0)
	jet_outer.position = Vector3(0, 0.6 - len * 0.5, 0)
	jet_inner.scale = Vector3(1.0, len * 0.7, 1.0)
	jet_inner.position = Vector3(0, 0.6 - len * 0.35, 0)
	jet_light.light_energy = 3.0 + 6.0 * thrust


func _build_tree_fx() -> void:
	var top := tree_pos + Vector3(0, tree_h * 0.45, 0)
	tree_fire = _flame_particles(root3, top, 140, 4.2, 9.0, 3.4)
	tree_fire.emitting = false
	tree_smoke = _smoke_particles(root3, tree_pos + Vector3(0, tree_h * 0.7, 0), 70, 7.0, 7.0, 3.0, 0.1)
	tree_smoke.emitting = false
	tree_light = OmniLight3D.new()
	tree_light.light_color = Color(1.0, 0.55, 0.2)
	tree_light.light_energy = 0.0
	tree_light.omni_range = 60.0
	tree_light.position = tree_pos + Vector3(0, tree_h * 0.6, 0)
	root3.add_child(tree_light)


func _build_ash() -> void:
	ash_fall = CPUParticles3D.new()
	ash_fall.amount = 420
	ash_fall.lifetime = 14.0
	ash_fall.local_coords = false
	var qm := QuadMesh.new()
	qm.size = Vector2(0.22, 0.22)
	var m := _particle_mat(false)
	qm.material = m
	ash_fall.mesh = qm
	ash_fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash_fall.emission_box_extents = Vector3(34, 1, 34)
	ash_fall.direction = Vector3(0.2, -1, 0.1)
	ash_fall.spread = 20.0
	ash_fall.gravity = Vector3(0.8, -1.3, 0.3)
	ash_fall.initial_velocity_min = 0.4
	ash_fall.initial_velocity_max = 1.4
	ash_fall.angular_velocity_min = -90.0
	ash_fall.angular_velocity_max = 90.0
	ash_fall.scale_amount_min = 0.6
	ash_fall.scale_amount_max = 1.8
	ash_fall.color_ramp = _ramp([Color(0.75, 0.75, 0.76, 0.0), Color(0.7, 0.7, 0.72, 0.85), Color(0.5, 0.5, 0.52, 0.7)], [0.0, 0.15, 1.0])
	ash_fall.emitting = false
	root3.add_child(ash_fall)


func _build_stars() -> void:
	stars = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.billboard_keep_scale = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.albedo_texture = _soft()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = sm
	mm.mesh = q
	mm.instance_count = 2600
	for i in 2600:
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.12, 1.0), _rng.randf_range(-1, 1)).normalized()
		var sz := _rng.randf_range(2.2, 5.0) * (2.4 if _rng.randf() < 0.06 else 1.0)
		var xf := Transform3D(Basis().scaled(Vector3(sz, sz, sz)), dir * 900.0)
		mm.set_instance_transform(i, xf)
		var tint := _rng.randf_range(0.6, 1.0)
		mm.set_instance_color(i, Color(tint, tint, minf(1.0, tint + 0.12), 1.0) * 1.2)
	stars.multimesh = mm
	stars.visible = false
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(stars)


func _build_ui() -> void:
	layer = CanvasLayer.new()
	layer.layer = 60
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var rootc := Control.new()
	rootc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rootc)
	rootc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 1)
	black.modulate.a = 0.0
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rootc.add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	white = ColorRect.new()
	white.color = Color(1, 1, 1, 1)
	white.modulate.a = 0.0
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rootc.add_child(white)
	white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_label = _make_label(rootc, 36, Color(0.92, 0.92, 0.9), 300, 520)
	title_label = _make_label(rootc, 54, Color(1, 0.9, 0.6), 200, 420)
	tag_label = _make_label(rootc, 28, Color(0.8, 0.9, 1.0), 420, 560)
	skip_btn = Button.new()
	skip_btn.text = "Saltar  ▸▸"
	skip_btn.flat = true
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.modulate = Color(1, 1, 1, 0.45)
	skip_btn.add_theme_font_size_override("font_size", 18)
	rootc.add_child(skip_btn)
	skip_btn.anchor_left = 1.0
	skip_btn.anchor_right = 1.0
	skip_btn.offset_left = -150
	skip_btn.offset_right = -14
	skip_btn.offset_top = 12
	skip_btn.offset_bottom = 52
	skip_btn.pressed.connect(skip)


func _make_label(parent: Control, size: int, col: Color, top: float, bottom: float) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	parent.add_child(l)
	l.anchor_right = 1.0
	l.offset_left = 90
	l.offset_right = -90
	l.offset_top = top
	l.offset_bottom = bottom
	l.text = ""
	return l


func skip() -> void:
	if done:
		return
	_finish()


# ---------------------------------------------------------------- Bucle

func _process(delta: float) -> void:
	if not running or done:
		return
	var dt := minf(delta, 0.1)
	t += dt
	_update(dt)


func _update(dt: float) -> void:
	_events(dt)
	_update_env()
	_update_camera(dt)
	_update_silos(dt)
	_update_arca()
	_update_jet()
	_update_missiles()
	_update_ring()
	_update_buildings()
	_update_overlay()
	_update_stars_and_streaks()
	_update_marks()
	if t >= T_V2 + 2.0 and not v2_emitted:
		v2_emitted = true
		reached_v2.emit()
	var end_t := T_CREDITS + float(_credits.size()) * CREDIT_T + 1.0
	if t >= end_t:
		_finish()


func _finish() -> void:
	if done:
		return
	done = true
	running = false
	if narrator != null:
		narrator.stop()
	sfx.loop_stop("f_pad_major", 0.3)
	sfx.loop_stop("f_pad_minor", 0.3)
	sfx.loop_stop("f_note", 0.8)
	finished.emit()


func _events(dt: float) -> void:
	# Sirenas lejanas durante la alerta
	if t < T_IMPACT:
		siren_cd -= dt
		if siren_cd <= 0.0:
			siren_cd = 1.75
			sfx.play_oneshot("siren", lerpf(-22.0, -9.0, clampf(t / 18.0, 0.0, 1.0)))
	if not ignited and t >= T_IGNITE:
		ignited = true
		_bm_call("arca_ignite", arca_view)
		pad_smoke.emitting = true
		if arca_view != null:
			exhaust = _flame_particles(arca_view, Vector3(0, 0.8, 0), 220, 8.0, 18.0, 1.6)
			exhaust.direction = Vector3(0, -1, 0)
			exhaust.gravity = Vector3(0, -2.0, 0)
			exhaust.spread = 12.0
			exhaust.lifetime = 1.0
			_make_flame_jet()
		sfx.play_oneshot("f_roar", -3.0)
	if not lifted and t >= T_LIFT:
		lifted = true
		sfx.loop_volume("f_pad_major", -24.0, 4.0)
	if not impacted and t >= T_IMPACT:
		impacted = true
		_on_impact()
	if impacted and not ash_set and t >= T_ASH:
		ash_set = true
		tree_fire.emitting = false
		_bm_call("set_tree_state", tree_view, "ash")
		sfx.loop_stop("f_pad_minor", 5.0)
		sfx.loop_start("f_note", -12.0, 4.0)
	if t >= T_STARS and not stars_set:
		stars_set = true
		_enter_night()
	if t >= T_BLACK:
		sfx.loop_stop("f_note", 3.0)


func _on_impact() -> void:
	sfx.loop_stop("f_pad_major", 0.1)
	sfx.play_oneshot("f_boom", 2.0)
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_callback(func(): sfx.play_oneshot("f_fall", -4.0))
	tw.tween_interval(2.4)
	tw.tween_callback(func(): sfx.loop_start("f_pad_minor", -15.0, 3.0))
	ring_wall.visible = true
	ring_disc.visible = true
	ring_edge.visible = true
	ash_fall.emitting = true
	for uv in uviews:
		if is_instance_valid(uv):
			uv.visible = false
	tree_fire.emitting = false


# ---------------------------------------------------------------- Entorno

func _lerp_env(a: Dictionary, b: Dictionary, k: float) -> void:
	sky.sky_top_color = a["top"].lerp(b["top"], k)
	sky.sky_horizon_color = a["hor"].lerp(b["hor"], k)
	sky.ground_horizon_color = a["hor"].lerp(b["hor"], k)
	sky.ground_bottom_color = a["gb"].lerp(b["gb"], k)
	env.ambient_light_color = a["amb"].lerp(b["amb"], k)
	env.ambient_light_energy = lerpf(a["ambe"], b["ambe"], k)
	env.fog_light_color = a["fogc"].lerp(b["fogc"], k)
	env.fog_density = lerpf(a["fogd"], b["fogd"], k)
	view.sun.light_color = a["sunc"].lerp(b["sunc"], k)
	view.sun.light_energy = lerpf(a["sune"], b["sune"], k)


func _env_set(top: Color, hor: Color, amb: Color, ambe: float, fogc: Color, fogd: float, sunc: Color, sune: float) -> Dictionary:
	return {"top": top, "hor": hor, "gb": hor.darkened(0.4), "amb": amb, "ambe": ambe, "fogc": fogc, "fogd": fogd, "sunc": sunc, "sune": sune}


func _update_env() -> void:
	var base := _env_set(base_env["top"], base_env["hor"], base_env["amb"], base_env["ambe"], base_env["fogc"], base_env["fogd"],
		base_env["sunc"], base_env["sune"])
	base["gb"] = base_env["gb"]
	var tense := _env_set(Color(0.3, 0.38, 0.62), Color(0.88, 0.62, 0.5), Color(0.95, 0.78, 0.7), 0.7, Color(0.9, 0.6, 0.45), 0.0016,
		Color(1.0, 0.72, 0.5), 1.4)
	var orange := _env_set(Color(0.42, 0.16, 0.08), Color(1.0, 0.42, 0.12), Color(1.0, 0.55, 0.3), 0.8, Color(1.0, 0.45, 0.15), 0.0035,
		Color(1.0, 0.5, 0.22), 1.1)
	var gray := _env_set(Color(0.34, 0.34, 0.36), Color(0.52, 0.52, 0.54), Color(0.55, 0.55, 0.58), 0.65, Color(0.5, 0.5, 0.52), 0.006,
		Color(0.72, 0.72, 0.74), 0.5)
	var ash := _env_set(Color(0.17, 0.17, 0.18), Color(0.26, 0.26, 0.27), Color(0.35, 0.35, 0.37), 0.55, Color(0.27, 0.27, 0.28), 0.0075,
		Color(0.5, 0.5, 0.52), 0.32)
	if t < T_IMPACT:
		_lerp_env(base, tense, _sm(t / T_IMPACT))
		env.tonemap_exposure = 1.0
	elif t < T_IMPACT + 3.0:
		_lerp_env(tense, orange, _sm((t - T_IMPACT) / 1.5))
	elif t < T_IMPACT + 13.0:
		_lerp_env(orange, gray, _sm((t - T_IMPACT - 3.0) / 10.0))
	elif t < T_STARS:
		_lerp_env(gray, ash, _sm((t - T_IMPACT - 13.0) / 12.0))
	# El mundo se queda sin color: gris y ceniza (si el renderizador admite ajustes de color).
	if t >= T_IMPACT + 3.0 and t < T_STARS:
		env.adjustment_enabled = true
		env.adjustment_saturation = lerpf(1.0, 0.18, _sm((t - T_IMPACT - 3.0) / 10.0))
	# Resplandor del fuego sobre el árbol
	if tree_light != null and impacted:
		var burn := _sm((t - T_IMPACT - 1.5) / 2.0) * (1.0 - _sm((t - (T_ASH - 3.0)) / 3.0))
		tree_light.light_energy = burn * (6.5 + sin(t * 17.0) * 0.8 + sin(t * 9.0) * 0.6)
	# Durante la onda, algo menos de exposición para que el naranja no se lave.
	if t >= T_IMPACT and t < T_STARS:
		env.tonemap_exposure = lerpf(0.78, 0.95, _sm((t - T_IMPACT - 3.0) / 8.0))
	if t >= T_STARS:
		var k := _sm((t - T_STARS) / 1.2)
		env.tonemap_exposure = lerpf(0.9, 1.3, k)
	elif GraphicsSettings.is_compat():
		env.tonemap_exposure *= 0.62   # OpenGL sale más claro (igual que en `Atmosphere`); el valor base se fija cada fotograma
	_drive_dome()


## La atmósfera está en pausa durante la cinemática: la cúpula de cielo sigue aquí los colores del cielo
## (de naranja a gris) y a la cámara.
func _drive_dome() -> void:
	var atm = view.atmos
	if atm == null or atm.dome_mat == null or stars_set:
		return
	var dm: ShaderMaterial = atm.dome_mat
	var ref: Color = Atmosphere.REF_HORIZON
	var h := sky.sky_horizon_color
	var ratio := Vector3(h.r / ref.r, h.g / ref.g, h.b / ref.b)
	var en := clampf(h.get_luminance() / ref.get_luminance(), 0.0, 1.5)
	var tint := ratio / maxf(maxf(ratio.x, ratio.y), maxf(ratio.z, 0.001))
	tint = tint.lerp(Vector3.ONE, 0.1)
	var over := 0.0
	if t >= T_IMPACT:
		over = _sm((t - T_IMPACT - 1.0) / 8.0) * 0.95
	dm.set_shader_parameter("tint", tint)
	dm.set_shader_parameter("energy", clampf(sqrt(en), 0.05, 1.3))
	dm.set_shader_parameter("overcast", over)
	dm.set_shader_parameter("night", 0.0)
	dm.set_shader_parameter("haze_col", h)
	if fcam != null:
		atm.dome.global_position = fcam.global_position


func _enter_night() -> void:
	# Noche despejada con el ciclo congelado; la cúpula HDRI (cielo de día con nubes) se oculta del todo.
	view.freeze_cycle(true)
	view.set_weather("clear", true)
	view.set_time_of_day(0.0)
	if view.atmos != null and view.atmos.dome != null:
		view.atmos.dome.visible = false
	env.adjustment_saturation = 1.0   # vuelve el color: las estelas deben verse azul y roja
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.08, 0.1, 0.2)
	env.ambient_light_energy = 0.55
	env.fog_enabled = false
	view.sun.light_color = Color(0.45, 0.55, 0.95)
	view.sun.light_energy = 0.22
	view.sun.rotation_degrees = Vector3(-24.0, 40.0, 0.0)
	stars.visible = true
	ash_fall.emitting = false
	tree_fire.emitting = false
	tree_smoke.emitting = false
	tree_light.light_energy = 0.0
	ring_wall.visible = false
	ring_disc.visible = false
	ring_edge.visible = false
	ash_fall.visible = false
	for bv in bviews:
		for key in ["fire", "smoke"]:
			if bv.get(key) != null and is_instance_valid(bv[key]):
				bv[key].emitting = false
				bv[key].visible = false
	tree_fire.visible = false
	tree_smoke.visible = false
	for ps in [pad_smoke, exhaust]:
		if ps != null and is_instance_valid(ps):
			ps.emitting = false
			ps.visible = false
	for sv in silos:
		sv["n"].visible = false
	_snap_cam = true


var _snap_cam := false


# ---------------------------------------------------------------- Cámara

func _update_camera(dt: float) -> void:
	var want_pos := cam_pos
	var want_tgt := cam_tgt
	var rate := 3.0
	var shot := 0
	var rocket := _rocket_pos()
	if t < T_SILOS:
		shot = 0
		var a := -0.55 + t * 0.15
		var r := lerpf(15.0, 30.0, _sm(t / T_SILOS))
		var hgt := lerpf(3.5, 15.0, _sm(t / T_SILOS))
		want_pos = tree_pos + Vector3(sin(a) * r, hgt, cos(a) * r)
		want_tgt = tree_pos + Vector3(0, tree_h * lerpf(0.6, 0.5, _sm(t / T_SILOS)), 0)
		rate = 30.0
	elif t < T_PAD:
		shot = 1
		var k := (t - T_SILOS) / (T_PAD - T_SILOS)
		var s0 := Vector3(206.0, 0.0, 72.5)
		want_pos = Vector3(lerpf(180.0, 188.0, k), 8.5 - 2.0 * k, lerpf(84.0, 78.0, k))
		want_tgt = s0 + Vector3(0, 4.0 + 2.0 * k, 0)
		rate = 30.0
	elif t < T_HIGH:
		shot = 2
		var follow := _sm((t - T_LIFT) / 3.0)
		var look_y := lerpf(arca_h * 0.45, 0.0, follow)
		want_tgt = Vector3(arca_pos.x, 0.0, arca_pos.z) + Vector3(0, look_y, 0) + (rocket - arca_pos) * follow
		var off := Vector3(-arca_h * 1.25, 4.0 + arca_h * 0.1, arca_h * 1.1)
		want_pos = want_tgt + off
		rate = 30.0 if t < T_PAD + 0.1 else 3.0
	elif t < T_IMPACT + 2.2:
		shot = 3
		want_pos = Vector3(120.0 + sin(t * 0.25) * 6.0, 165.0, 235.0)
		want_tgt = Vector3(120.0, 2.0, 114.0)
		rate = 1.1
	elif t < T_STARS:
		shot = 4
		var a2 := 0.7 + (t - T_IMPACT) * 0.045
		var k2 := _sm((t - T_IMPACT - 2.2) / 11.0)
		var r2 := lerpf(80.0, 27.0, k2)
		var h2 := lerpf(70.0, 6.5, k2)
		want_pos = tree_pos + Vector3(sin(a2) * r2, h2, cos(a2) * r2)
		want_tgt = tree_pos + Vector3(0, tree_h * 0.55, 0)
		rate = 1.3
	else:
		shot = 5
		var fwd := (enemy_pos - tree_pos)
		fwd.y = 0.0
		fwd = fwd.normalized()
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		var kk := clampf((t - T_STARS) / 25.0, 0.0, 1.0)
		var base_p := tree_pos - fwd * 26.0 - side * 9.0
		base_p.y = Coords.ground_height_m(base_p.x, base_p.z) + 1.9
		want_pos = base_p + fwd * (kk * 4.0)
		want_tgt = want_pos + fwd * 70.0 + side * 2.0 + Vector3(0, 70.0 * tan(deg_to_rad(23.0 + kk * 2.0)), 0)
		rate = 30.0
	if shot != cur_shot or not cam_init or _snap_cam:
		var hard_cut := (shot == 0 or shot == 1 or shot == 5 or not cam_init or _snap_cam) or (shot == 2 and cur_shot == 1)
		cur_shot = shot
		if hard_cut:
			cam_pos = want_pos
			cam_tgt = want_tgt
		cam_init = true
		_snap_cam = false
	var k3 := 1.0 - exp(-rate * dt)
	cam_pos = cam_pos.lerp(want_pos, k3)
	cam_tgt = cam_tgt.lerp(want_tgt, k3)
	# Temblor
	var amp := _shake_amp()
	var sh := Vector3(sin(t * 53.0) + sin(t * 31.7 + 1.3), sin(t * 47.0 + 2.1) + sin(t * 29.0), sin(t * 41.0 + 0.7)) * 0.5 * amp
	fcam.global_position = cam_pos + sh
	var look := cam_tgt + sh * 0.5
	if (look - fcam.global_position).length() > 0.05:
		fcam.look_at(look, Vector3.UP)
	if shot == 5:
		fcam.fov = 55.0
	if stars != null and stars.visible:
		stars.global_position = fcam.global_position


func _shake_amp() -> float:
	var a := 0.0
	if t >= T_IGNITE and t < T_LIFT + 5.0:
		a = lerpf(0.04, 0.26, _sm((t - T_IGNITE) / (T_LIFT - T_IGNITE)))
		if t > T_LIFT:
			a *= 1.0 - _sm((t - T_LIFT) / 5.0) * 0.8
	if t >= T_SILOS and t < T_PAD:
		a = maxf(a, 0.05)
	if t >= T_IMPACT:
		a = maxf(a, 2.6 * exp(-(t - T_IMPACT) * 0.65))
	return a


# ---------------------------------------------------------------- Arca y silos

func _rocket_pos() -> Vector3:
	if t < T_LIFT:
		return arca_pos
	var dl := t - T_LIFT
	return arca_pos + Vector3(0, 0.5 * 3.4 * dl * dl * (1.0 + dl * 0.16), 0)


func _update_arca() -> void:
	if arca_view == null or not is_instance_valid(arca_view):
		return
	var p := _rocket_pos()
	arca_view.position = p
	# Ligero balanceo al despegar y el humo del lanzamiento sigue en el suelo.
	if t > T_LIFT:
		arca_view.rotation.z = sin(t * 3.0) * 0.012 * minf(t - T_LIFT, 3.0)
	if t > T_IMPACT - 0.5:
		arca_view.visible = false


func _update_silos(dt: float) -> void:
	for s in silos:
		var k := _sm((t - float(s["t_open"])) / 2.0)
		if k > 0.0 and not s["snd"]:
			s["snd"] = true
			sfx.play_oneshot("f_silo", -9.0)
			s["sparks"].emitting = true
		s["open"] = k
		var pl: Array = s["plates"]
		(pl[0] as Node3D).position.z = -1.35 - k * 2.9
		(pl[1] as Node3D).position.z = 1.35 + k * 2.9
		s["light"].light_energy = k * (3.0 + sin(t * 9.0 + s["pos"].z) * 0.5)
		if t > T_IMPACT:
			s["sparks"].emitting = false
	if t >= T_HIGH and missiles.is_empty() and t < T_IMPACT:
		_spawn_missiles()


func _spawn_missiles() -> void:
	var targets: Array = []
	for bv in bviews:
		if bv["kind"] != "arca" and is_instance_valid(bv["v"]):
			targets.append(bv["v"].position)
	targets.append(tree_pos + Vector3(6, 0, 4))
	for i in N_MISSILES:
		var s: Dictionary = silos[i % N_SILOS]
		var from: Vector3 = s["pos"] + Vector3(0, 1.0, 0)
		var to: Vector3
		if i % 2 == 0 and not targets.is_empty():
			to = targets[_rng.randi() % targets.size()]
		else:
			var side := 1.0 if i % 4 < 2 else -1.0
			to = Vector3(120.0 + side * _rng.randf_range(10.0, 75.0), 0.0, 120.0 + _rng.randf_range(-70.0, 70.0))
		var launch := T_HIGH + 0.4 + float(i) * 0.4
		var arrive := T_IMPACT - 0.25 + _rng.randf_range(0.0, 0.5)
		var node := Node3D.new()
		root3.add_child(node)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.42
		cm.height = 5.0
		cm.material = _mat_unlit(Color(0.88, 0.88, 0.9), false, false)
		mi.mesh = cm
		mi.rotation_degrees = Vector3(-90, 0, 0)
		node.add_child(mi)
		var tip := MeshInstance3D.new()
		var tm := SphereMesh.new()
		tm.radius = 0.55
		tm.height = 1.1
		tm.material = _mat_unlit(Color(1.0, 0.6, 0.2), true, false)
		tip.mesh = tm
		tip.position = Vector3(0, 0, 2.5)
		node.add_child(tip)
		var trail := _smoke_particles(root3, from, 60, 1.7, 1.2, 0.2, 0.7)
		trail.lifetime = 4.0
		trail.spread = 25.0
		trail.gravity = Vector3(0, 0.2, 0)
		trail.emitting = false
		var boom := _flame_particles(root3, to, 36, 6.5, 14.0, 1.0)
		boom.one_shot = true
		boom.explosiveness = 1.0
		boom.spread = 180.0
		boom.direction = Vector3(0, 1, 0)
		boom.emitting = false
		boom.lifetime = 2.2
		missiles.append({"n": node, "trail": trail, "boom": boom, "from": from, "to": to, "launch": launch, "arrive": arrive,
			"apex": 55.0 + from.distance_to(to) * 0.28, "snd": false, "hit": false})
		node.visible = false


func _update_missiles() -> void:
	for m in missiles:
		var node: Node3D = m["n"]
		if t < float(m["launch"]) or m["hit"]:
			continue
		if not m["snd"]:
			m["snd"] = true
			sfx.play_oneshot("f_missile", -11.0)
			m["trail"].emitting = true
		var u := clampf((t - float(m["launch"])) / (float(m["arrive"]) - float(m["launch"])), 0.0, 1.0)
		var p := _arc(m, u)
		node.visible = true
		node.position = p
		var ahead := _arc(m, minf(u + 0.02, 1.0))
		if ahead.distance_to(p) > 0.01:
			node.look_at(ahead, Vector3.UP)
		m["trail"].position = p
		if u >= 1.0:
			m["hit"] = true
			node.visible = false
			m["trail"].emitting = false
			m["boom"].emitting = true


func _arc(m: Dictionary, u: float) -> Vector3:
	var a: Vector3 = m["from"]
	var b: Vector3 = m["to"]
	var p := a.lerp(b, u)
	p.y += float(m["apex"]) * 4.0 * u * (1.0 - u)
	return p


# ---------------------------------------------------------------- Onda expansiva y edificios

func _update_ring() -> void:
	if not impacted or ring_wall == null or stars_set:
		return
	var e := t - T_IMPACT
	var r := maxf(0.5, minf(e * 50.0, 330.0))
	ring_wall.position = epicenter + Vector3(0, -1.5, 0)
	var wall_h := 14.0 * (1.0 - _sm(e / 5.0)) + 2.0
	ring_wall.scale = Vector3(r, wall_h, r)
	ring_wall_mat.albedo_color = Color(1.0, lerpf(0.4, 0.22, _sm(e / 4.0)), 0.05, 0.4 * (1.0 - _sm((e - 1.5) / 3.5)))
	ring_edge.position = epicenter + Vector3(0, 1.8, 0)
	ring_edge.scale = Vector3(r, 1.0, r)
	ring_edge_mat.albedo_color = Color(2.0, 1.5, 1.2, 1.0 - _sm((e - 4.5) / 2.0))
	ring_disc.position = epicenter + Vector3(0, 1.4, 0)
	ring_disc.scale = Vector3(r * 0.985, 1.0, r * 0.985)
	# El suelo dentro del anillo queda oscuro y quemado, y se queda así.
	ring_disc_mat.albedo_color = Color(0.025, 0.014, 0.01, 0.66 * _sm(e / 1.5))
	if e > 7.0:
		ring_wall.visible = false
		ring_edge.visible = false


func _update_buildings() -> void:
	if not impacted:
		return
	var radius := (t - T_IMPACT) * 50.0
	for bv in bviews:
		var v = bv["v"]
		if not is_instance_valid(v):
			continue
		if bv["t0"] < 0.0:
			if radius >= float(bv["dist"]):
				bv["t0"] = t
				_char_view(v)
				if bv["kind"] != "arbol_madre":
					var tall := float(_bm_script.call("height_of", bv["kind"]))
					bv["fire"] = _flame_particles(root3, v.position + Vector3(0, tall * 0.3, 0), 22, 2.4, 5.0, 1.8)
					bv["smoke"] = _smoke_particles(root3, v.position + Vector3(0, tall * 0.6, 0), 12, 4.0, 4.0, 1.5)
				else:
					tree_fire.emitting = true
					tree_smoke.emitting = true
					_bm_call("set_tree_state", v, "burning")
			continue
		if bv["kind"] == "arbol_madre":
			continue
		var k := clampf((t - float(bv["t0"])) / 4.0, 0.0, 1.0)
		v.position.y = float(bv["base"]) - 6.0 * k * k
		v.rotation.z = float(bv["tilt"]) * k
		v.rotation.x = float(bv["tilt"]) * 0.6 * k
		if bv["fire"] != null and t - float(bv["t0"]) > 14.0:
			bv["fire"].emitting = false
	for rv in rviews:
		if rv["burnt"]:
			continue
		if radius >= float(rv["dist"]):
			rv["burnt"] = true
			var v2 = rv["v"]
			if is_instance_valid(v2):
				v2.scale = Vector3(0.6, 0.2, 0.6)
				_char_view(v2)


func _char_view(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_overlay = char_mat
	for c in n.get_children():
		_char_view(c)


# ---------------------------------------------------------------- Pantalla: fundidos y textos

func _update_overlay() -> void:
	# Destello blanco
	var w := 0.0
	if t >= T_IMPACT:
		var e := t - T_IMPACT
		if e < 0.06:
			w = e / 0.06
		elif e < 0.22:
			w = 1.0
		else:
			w = 1.0 - _sm((e - 0.22) / 0.5)
	white.modulate.a = w
	# Negro: parpadeo antes de la estela roja, fundido a negro al final
	var b := 0.0
	if t >= T_FLICKER - 0.35 and t < T_FLICKER + 0.35:
		b = 1.0 - absf((t - T_FLICKER) / 0.35)
		b *= 0.9
	if t >= T_BLACK:
		b = maxf(b, _sm((t - T_BLACK) / 1.0))
	# Fundido a negro y de vuelta al empezar la noche (esconde el corte de cámara)
	if t >= T_STARS - 1.4 and t < T_STARS + 1.5:
		if t < T_STARS:
			b = maxf(b, _sm((t - (T_STARS - 1.4)) / 1.3))
		else:
			b = maxf(b, 1.0 - _sm((t - T_STARS) / 1.5))
	if t < 1.2:
		b = maxf(b, 1.0 - _sm(t / 1.2))
	black.modulate.a = b
	# Narración final
	var txt := ""
	var alpha := 0.0
	if t >= T_TEXT and t < T_TEXT + LINE_T * float(_lines.size()):
		var idx := int((t - T_TEXT) / LINE_T)
		var lt := (t - T_TEXT) - float(idx) * LINE_T
		var line: String = _lines[idx]
		if idx != _spoken_line:
			_spoken_line = idx
			narrator.speak("final_%d" % idx, line, 1.15)
		var chars := int(lt * 26.0)
		txt = line.substr(0, mini(chars, line.length()))
		alpha = 1.0 - _sm((lt - (LINE_T - 0.6)) / 0.6)
	text_label.text = txt
	text_label.modulate.a = alpha
	# Título y V2
	title_label.text = "FIN DE LA PRIMERA CRÓNICA" if t >= T_FIN and t < T_V2 else ""
	var ta := 0.0
	if t >= T_FIN and t < T_V2:
		ta = _sm((t - T_FIN) / 1.0) * (1.0 - _sm((t - (T_V2 - 1.0)) / 0.9))
	title_label.modulate.a = ta
	if t >= T_V2 and t < T_CREDITS:
		title_label.text = chapters_script.V2_TITLE
		title_label.modulate.a = _sm((t - T_V2) / 1.1) * (1.0 - _sm((t - (T_CREDITS - 1.0)) / 0.9))
		tag_label.text = chapters_script.V2_TAGLINE
		if not _spoken_v2 and t >= T_V2 + 1.6:
			_spoken_v2 = true
			narrator.speak("v2_tagline", String(chapters_script.V2_TAGLINE), 1.0)
		tag_label.modulate.a = _sm((t - T_V2 - 1.6) / 1.2) * (1.0 - _sm((t - (T_CREDITS - 1.0)) / 0.9))
	else:
		tag_label.text = ""
	# Créditos
	if t >= T_CREDITS:
		var ci := int((t - T_CREDITS) / CREDIT_T)
		if ci < _credits.size():
			var ct := (t - T_CREDITS) - float(ci) * CREDIT_T
			text_label.text = _credits[ci]
			text_label.modulate.a = _sm(ct / 0.5) * (1.0 - _sm((ct - (CREDIT_T - 0.6)) / 0.6))
	skip_btn.modulate.a = 0.45 if t < T_CREDITS else 0.0


# ---------------------------------------------------------------- Cielo estrellado y estelas

func _update_stars_and_streaks() -> void:
	if ash_fall != null:
		ash_fall.position = Vector3(cam_pos.x, cam_pos.y + 20.0, cam_pos.z)
	if not stars_set:
		return
	if streak_blue.is_empty():
		var basis := fcam.global_transform.basis
		var org := fcam.global_position
		streak_blue = _make_streak(Color(0.2, 0.5, 1.0), org, basis,
			[Vector3(-60.0, 5.0, 60.0), Vector3(-45.0, 22.0, 120.0), Vector3(-5.0, 120.0, 420.0)])
		# La roja nace en el horizonte opuesto, lejos (el horizonte está unos 23 grados bajo el eje de la cámara).
		streak_red = _make_streak(Color(1.0, 0.18, 0.1), org, basis,
			[Vector3(-170.0, -178.0, 420.0), Vector3(-140.0, -100.0, 400.0), Vector3(-85.0, 60.0, 340.0)])
	_move_streak(streak_blue, T_STARS + 1.2, T_BLACK - 0.4, 1.0)
	_move_streak(streak_red, T_FLICKER + 0.6, T_BLACK - 0.3, 1.0)


func _make_streak(col: Color, org: Vector3, basis: Basis, path_local: Array) -> Dictionary:
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.material = _mat_unlit(col.lerp(Color.WHITE, 0.12), false, false)
	head.mesh = sm
	head.visible = false
	root3.add_child(head)
	var halo := MeshInstance3D.new()
	var hm := QuadMesh.new()
	hm.size = Vector2(10.0, 10.0)
	var halo_mat := _mat_unlit(Color(col.r, col.g, col.b, 0.9), true, true)
	halo_mat.albedo_texture = _soft()
	halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.material = halo_mat
	halo.mesh = hm
	head.add_child(halo)
	var trail := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	trail.mesh = im
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.vertex_color_use_as_albedo = true
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.albedo_color = Color(0.9, 0.9, 0.9, 1.0)
	trail.material_override = tm
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(trail)
	var path: Array = []
	for pl in path_local:
		path.append(org + basis * Vector3(pl.x, pl.y, -pl.z))
	return {"head": head, "im": im, "trail": trail, "path": path, "hist": [], "times": [], "col": col}


func _path_at(path: Array, u: float) -> Vector3:
	# Curva de Bézier cuadrática con los tres puntos del camino.
	var a: Vector3 = path[0]
	var b: Vector3 = path[1]
	var c: Vector3 = path[2]
	var ab := a.lerp(b, u)
	var bc := b.lerp(c, u)
	return ab.lerp(bc, u)


func _move_streak(s: Dictionary, t0: float, t1: float, _w: float) -> void:
	if t < t0:
		return
	var u := clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	var uu := u * u * 0.55 + u * 0.45   # acelera suavemente al alejarse
	var p := _path_at(s["path"], uu)
	var head: MeshInstance3D = s["head"]
	head.visible = true
	var dist := p.distance_to(fcam.global_position)
	head.position = p
	head.scale = Vector3.ONE * dist * 0.011
	var hist: Array = s["hist"]
	var times: Array = s["times"]
	if times.is_empty() or t - float(times[times.size() - 1]) >= 0.05:
		hist.append(p)
		times.append(t)
	else:
		hist[hist.size() - 1] = p
	while times.size() > 2 and t - float(times[0]) > 3.2:
		hist.pop_front()
		times.pop_front()
	var im: ImmediateMesh = s["im"]
	im.clear_surfaces()
	if hist.size() < 2:
		return
	var col: Color = s["col"]
	var n := hist.size()
	var cam_p := fcam.global_position
	# Dos pasadas: estela ancha de color y núcleo fino casi blanco.
	for pass_i in 2:
		var wmul := 0.019 if pass_i == 0 else 0.007
		var cc: Color = col if pass_i == 0 else col.lerp(Color.WHITE, 0.08)
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in n:
			var q: Vector3 = hist[i]
			var prev: Vector3 = hist[maxi(i - 1, 0)]
			var nxt: Vector3 = hist[mini(i + 1, n - 1)]
			var dir := (nxt - prev).normalized()
			var view_dir := (q - cam_p).normalized()
			var side := dir.cross(view_dir).normalized()
			var f := float(i) / float(n - 1)
			var wdt := q.distance_to(cam_p) * wmul * (0.15 + 0.85 * f)
			var c := Color(cc.r, cc.g, cc.b, clampf(f * 1.2, 0.0, 1.0) * (0.7 if pass_i == 0 else 1.0))
			im.surface_set_color(c)
			im.surface_add_vertex(q + side * wdt)
			im.surface_set_color(c)
			im.surface_add_vertex(q - side * wdt)
		im.surface_end()


# ---------------------------------------------------------------- Capturas

func _update_marks() -> void:
	for name in _marks.keys():
		if t >= float(_marks[name]):
			var nm: String = name
			_marks.erase(nm)
			_capture(nm)


func _capture(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := shot_base.replace(".png", "_%s.png" % shot_name)
	get_viewport().get_texture().get_image().save_png(path)
	print("CAPTURA guardada: ", path)
	shots_pending -= 1

