class_name View3D
extends Node3D
## Presentación 3D del juego: cielo, sol con sombras, terreno con niebla de guerra, agua,
## vistas de las entidades y cámara RTS. Lee el estado de `World`; nunca lo modifica.

const STEP := 2.0   # tamaño de celda de la malla del terreno, en metros

var world
var cam: RtsCamera
var entities: Node3D
var terrain: MeshInstance3D
var water: MeshInstance3D
var sun: DirectionalLight3D
var env_node: WorldEnvironment
var ghost: Node3D
var ghost_kind := ""
var ghost_ok := true
var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _decor_mat: ShaderMaterial
var _shore_tex: ImageTexture
var _shore_origin := Vector2.ZERO
var _shore_size := Vector2.ONE
var atmos: Atmosphere
var _decor_mis: Array = []     # [MultiMeshInstance3D, instancias totales]
var _wave_tex: ImageTexture
var _res_views: Array = []
var _poll_t := 0.0
var _quality := 2
var _grass_k := 1.0              # factor extra de hierba visible según la distancia de la cámara
var _shadow_d := -1.0
const SHADOW_SPAN: Array = [40.0, 55.0, 90.0]            # metros de sombra por detrás del punto de enfoque, por calidad
const GRASS_DENSITY: Array = [0.2, 0.4, 1.0]
const GRASS_MAX_CAM: Array = [70.0, 95.0, 1000.0]       # más lejos que esto la hierba no se dibuja


func _ready() -> void:
	Materials.set_texture_quality(GraphicsSettings.get_quality())   # antes de crear ningún material PBR
	_make_environment()
	_make_sun()
	entities = Node3D.new()
	entities.name = "Entities"
	entities.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(entities)
	cam = RtsCamera.new()
	cam.name = "RtsCamera"
	add_child(cam)
	_make_terrain()
	_make_water()
	_make_decor()
	atmos = Atmosphere.new()
	add_child(atmos)
	atmos.setup(self)
	GraphicsSettings.apply(self)


# ---------------------------------------------------------------- API de ambiente (día, noche y clima)

## Fija la hora del día (0-24; 6 amanecer, 12 mediodía, 18 atardecer, 0 medianoche).
func set_time_of_day(h: float) -> void:
	atmos.set_time_of_day(h)


## Clima: "clear", "cloudy", "rain", "mist" o "auto" (aleatorio con transiciones suaves).
func set_weather(kind: String, instant: bool = false) -> void:
	atmos.set_weather(kind, instant)


## Detiene (true) o reanuda (false) el reloj del ciclo de día y noche y el clima aleatorio.
func freeze_cycle(on: bool) -> void:
	atmos.freeze_cycle(on)


## Calidad gráfica 0-2 (la llama `GraphicsSettings.apply`): hierba, agua, luces y lluvia.
func set_quality(q: int) -> void:
	_quality = q
	_apply_grass()
	_shadow_d = -1.0
	if _terrain_mat != null:
		_terrain_mat.set_shader_parameter("quality", q)
		var t := Materials.terrain_textures()
		_terrain_mat.set_shader_parameter("t_alb", t["alb"])
		_terrain_mat.set_shader_parameter("t_nrm", t["nrm"])
		_terrain_mat.set_shader_parameter("t_rgh", t["rgh"])
	if _water_mat != null:
		_water_mat.set_shader_parameter("quality", 2 if q >= 2 else 0)
	if atmos != null:
		atmos.set_quality(q)
	_update_camera_dependent(true)


## Hierba visible: densidad de la calidad por un factor de distancia; si la cámara está lejos, ni se dibuja.
func _apply_grass() -> void:
	var d: float = GRASS_DENSITY[_quality] * _grass_k
	for e in _decor_mis:
		var mi: MultiMeshInstance3D = e[0]
		mi.multimesh.visible_instance_count = int(float(e[1]) * d)
		mi.visible = d > 0.001


## Lo que depende de la distancia de la cámara (unas 4 veces por segundo): el alcance de las sombras (solo lo
## que se ve: más nítidas y baratas) y la hierba.
func _update_camera_dependent(force: bool = false) -> void:
	if cam == null or cam.camera == null:
		return
	var dist := cam.camera.global_position.distance_to(Coords.to3(cam.focus, Coords.surface_height(cam.focus)))
	if sun != null and (force or absf(dist - _shadow_d) > 3.0):
		_shadow_d = dist
		sun.directional_shadow_max_distance = dist + float(SHADOW_SPAN[_quality])
	var k := 0.0 if dist > float(GRASS_MAX_CAM[_quality]) else (1.0 if (dist < 110.0 or _quality >= 2) else 0.6)
	if not is_equal_approx(k, _grass_k):
		_grass_k = k
		_apply_grass()


## La llama `Atmosphere` en cada actualización: el agua refleja los colores del cielo actual.
func on_atmosphere(top: Color, hor: Color, elev: float, overcast: float) -> void:
	if _water_mat != null:
		_water_mat.set_shader_parameter("sky_top", top)
		_water_mat.set_shader_parameter("sky_horizon", hor)
		_water_mat.set_shader_parameter("sun_k", clampf(smoothstep(-2.0, 12.0, elev) * (1.0 - overcast * 0.8), 0.0, 1.0))


## Libera las cachés estáticas de mallas y materiales antes de cerrar el juego.
static func release_caches() -> void:
	MeshUtil.release_caches()
	Materials.release_cache()
	FxView.release()
	BuildingModel.release()
	EntityView3D.release()
	ShipModel.release()
	ResourceModel.release()
	NightLamp.release()


func setup(w) -> void:
	world = w
	world.entity_spawned.connect(_on_entity_spawned)


## Se llama cuando `World.start` ya ha creado el mapa y la niebla.
func on_game_started() -> void:
	# El relieve depende del río (`Coords.set_water`, que llama `World.start`): se reconstruyen terreno y matas de hierba.
	_rebuild_terrain()
	if world.fog != null:
		_terrain_mat.set_shader_parameter("fog_tex", world.fog.tex)
		_terrain_mat.set_shader_parameter("fog_on", true)
		_water_mat.set_shader_parameter("fog_tex", world.fog.tex)
		_water_mat.set_shader_parameter("fog_on", true)
		_decor_mat.set_shader_parameter("fog_tex", world.fog.tex)
		_decor_mat.set_shader_parameter("fog_on", true)
		FxView.fog = world.fog


# ---------------------------------------------------------------- Entorno

func _make_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.27, 0.5, 0.86)
	sky_mat.sky_horizon_color = Color(0.86, 0.84, 0.78)
	sky_mat.sky_curve = 0.18
	sky_mat.ground_horizon_color = Color(0.82, 0.8, 0.74)
	sky_mat.ground_bottom_color = Color(0.36, 0.4, 0.38)
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 28.0   # el cielo visible es la cúpula HDRI de `Atmosphere`; este sirve de luz ambiente y reflejos
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Luz ambiente tomada del cielo: sombras azuladas y suaves.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_color = Color(0.8, 0.86, 1.0)
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.08
	# Gradación de color "de cine": sombras algo frías y luces cálidas, como los juegos actuales. Una textura 1D de 256 px:
	# coste casi nulo, también en el móvil.
	var grade := Gradient.new()
	grade.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	grade.colors = PackedColorArray([Color(0.0, 0.015, 0.03), Color(0.22, 0.25, 0.28), Color(0.62, 0.61, 0.58), Color(1.0, 0.98, 0.93)])
	var grade_tex := GradientTexture1D.new()
	grade_tex.gradient = grade
	grade_tex.width = 256
	env.adjustment_color_correction = grade_tex
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	# Fijados a mano: Godot 4.6 cambió los valores por defecto (mezcla y niveles) y el brillo saldría distinto.
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7:
		env.set_glow_level(i, 1.0 if i == 2 or i == 4 else 0.0)
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.82, 0.8)
	env.fog_density = 0.0   # la neblina de distancia la pintan los shaders (`g_fog`, ver `weather_common.gdshaderinc`)
	env.fog_sky_affect = 0.4
	env_node = WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	env_node.environment = env
	add_child(env_node)


func _make_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-46.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.92, 0.78)   # sol cálido
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.8   # sombras suaves
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 170.0
	add_child(sun)


# ---------------------------------------------------------------- Terreno

## Vuelve a crear el terreno, la hierba y los parámetros de agua con el relieve actual (tras generar el río).
func _rebuild_terrain() -> void:
	if terrain != null:
		terrain.queue_free()
		terrain = null
	for e in _decor_mis:
		if is_instance_valid(e[0]):
			e[0].queue_free()
	_decor_mis.clear()
	_make_terrain()
	_make_decor()
	if _water_mat != null:
		_water_mat.set_shader_parameter("shore_tex", _shore_tex)
		_water_mat.set_shader_parameter("shore_origin", _shore_origin)
		_water_mat.set_shader_parameter("shore_size", _shore_size)
	set_quality(_quality)


func _make_terrain() -> void:
	var m := Coords.map_m()
	var x0 := -Coords.RING_M
	var z0 := -Coords.RING_M
	var nx := int(round((m.x + 2.0 * Coords.RING_M) / STEP))
	var nz := int(round((m.y + 2.0 * Coords.RING_M) / STEP))
	var stride := nx + 1
	var heights := PackedFloat32Array()
	heights.resize(stride * (nz + 1))
	for j in nz + 1:
		for i in nx + 1:
			heights[j * stride + i] = Coords.ground_height_m(x0 + i * STEP, z0 + j * STEP)
	# Mapa de alturas cerca de la costa para la espuma y la profundidad del agua.
	var shore := PackedByteArray()
	shore.resize(heights.size())
	for i in heights.size():
		shore[i] = int(clampf((heights[i] + 8.0) / 10.0, 0.0, 1.0) * 255.0)
	_shore_tex = ImageTexture.create_from_image(Image.create_from_data(stride, nz + 1, false, Image.FORMAT_R8, shore))
	_shore_origin = Vector2(x0 - 0.5 * STEP, z0 - 0.5 * STEP)
	_shore_size = Vector2(float(stride) * STEP, float(nz + 1) * STEP)
	var col_noise := FastNoiseLite.new()
	col_noise.seed = 99
	col_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	col_noise.frequency = 0.05
	var col_noise2 := FastNoiseLite.new()
	col_noise2.seed = 5
	col_noise2.frequency = 0.17
	var bases := [Coords.to3(World.base_pos(0)), Coords.to3(World.base_pos(1))]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			var x := x0 + i * STEP
			var z := z0 + j * STEP
			var h := heights[j * stride + i]
			var hl := heights[j * stride + maxi(i - 1, 0)]
			var hr := heights[j * stride + mini(i + 1, nx)]
			var hu := heights[maxi(j - 1, 0) * stride + i]
			var hd := heights[mini(j + 1, nz) * stride + i]
			var n := Vector3(hl - hr, 2.0 * STEP, hu - hd).normalized()
			st.set_normal(n)
			st.set_color(_terrain_color(x, z, h, col_noise, col_noise2, bases))
			st.set_uv(Vector2(x, z))
			st.set_uv2(Vector2(0.0, smoothstep(0.1, -0.7, h)))   # UV2.y: arena de las orillas del río y de la costa
			st.add_vertex(Vector3(x, h, z))
	for j in nz:
		for i in nx:
			var a := j * stride + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + stride)
			st.add_index(a + 1)
			st.add_index(a + stride + 1)
			st.add_index(a + stride)
	var mesh := st.commit()
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load("res://scripts/view/terrain_shader.gdshader")
	_terrain_mat.set_shader_parameter("map_size_m", m)
	_terrain_mat.set_shader_parameter("fog_on", false)
	_terrain_mat.set_shader_parameter("water_y", Coords.WATER_Y)
	var tt := Materials.terrain_textures()
	_terrain_mat.set_shader_parameter("t_alb", tt["alb"])
	_terrain_mat.set_shader_parameter("t_nrm", tt["nrm"])
	_terrain_mat.set_shader_parameter("t_rgh", tt["rgh"])
	terrain = MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = mesh
	terrain.material_override = _terrain_mat
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain)


## Máscaras para el shader del terreno: x = tierra pisada cerca de las bases, y = arena de orilla.
func _terrain_masks(x: float, z: float, h: float, n2: FastNoiseLite, bases: Array) -> Vector2:
	var k := 0.0
	for b in bases:
		var d := Vector2(x - b.x, z - b.z).length()
		var edge := 0.5 + 0.5 * n2.get_noise_2d(x * 1.5, z * 1.5)
		k = maxf(k, 1.0 - smoothstep(6.0 + edge * 3.0, 11.0 + edge * 4.0, d))
	var sand := smoothstep(0.9, -0.1, h)
	return Vector2(k, sand)


func _terrain_color(x: float, z: float, h: float, n1: FastNoiseLite, n2: FastNoiseLite, bases: Array) -> Color:
	# Paleta natural: verdes oliva y salvia con manchas secas, tierra cálida y roca.
	var v := 0.5 + 0.5 * n1.get_noise_2d(x, z)
	var olive := Color(0.5, 0.5, 0.3)
	var sage := Color(0.58, 0.6, 0.42)
	var grass := olive.lerp(sage, v)
	var dry := smoothstep(0.58, 0.82, 0.5 + 0.5 * n2.get_noise_2d(x, z))
	grass = grass.lerp(Color(0.6, 0.56, 0.36), dry * 0.3)
	# Tierra pisada alrededor de las bases.
	var dirt := Color(0.55, 0.44, 0.31).lerp(Color(0.46, 0.37, 0.26), 0.5 + 0.5 * n2.get_noise_2d(x + 40.0, z))
	var k := 0.0
	for b in bases:
		var d := Vector2(x - b.x, z - b.z).length()
		var edge := 0.5 + 0.5 * n2.get_noise_2d(x * 1.5, z * 1.5)
		k = maxf(k, 1.0 - smoothstep(7.0 + edge * 3.0, 12.0 + edge * 4.0, d))
	var c := grass.lerp(dirt, k)
	# Anillo exterior: colinas verdes oscuras, roca en lo alto y arena en la costa.
	if h > 0.7:
		c = c.lerp(Color(0.3, 0.42, 0.24), smoothstep(0.7, 3.0, h))
		c = c.lerp(Color(0.5, 0.47, 0.42), smoothstep(7.0, 12.0, h))
		c = c.lerp(Color(0.84, 0.85, 0.86), smoothstep(16.0, 19.0, h))
	var d_out := Coords.dist_outside_m(x, z)
	if d_out > 0.0:
		c = c.lerp(Color(0.8, 0.74, 0.55), smoothstep(0.8, -0.4, h) * smoothstep(25.0, 40.0, d_out))
	elif h < 0.1:
		c = c.lerp(Color(0.74, 0.68, 0.5), smoothstep(0.1, -0.7, h) * 0.85)   # orilla arenosa del río
	if h < Coords.WATER_Y + 0.2:
		c = c.lerp(Color(0.3, 0.4, 0.38), smoothstep(Coords.WATER_Y + 0.2, Coords.WATER_Y - 1.0, h))   # fondo
	return c


func _make_water() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(1600, 1600)
	pm.subdivide_width = 1
	pm.subdivide_depth = 1
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = pm
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://scripts/view/water_shader.gdshader")
	_water_mat.set_shader_parameter("map_size_m", Coords.map_m())
	_water_mat.set_shader_parameter("shore_tex", _shore_tex)
	_water_mat.set_shader_parameter("shore_origin", _shore_origin)
	_water_mat.set_shader_parameter("shore_size", _shore_size)
	_water_mat.set_shader_parameter("water_y", Coords.WATER_Y)
	_water_mat.set_shader_parameter("wave_nrm", _wave_normal_map())
	_water_mat.render_priority = -10   # el agua se pinta antes que estelas, ondas y discos translúcidos
	water.material_override = _water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := Coords.map_m()
	water.position = Vector3(m.x * 0.5, Coords.WATER_Y, m.y * 0.5)
	add_child(water)


## Mapa de normales procedural y sin costuras para las olas (se genera una sola vez).
func _wave_normal_map() -> ImageTexture:
	if _wave_tex != null:
		return _wave_tex
	var n := FastNoiseLite.new()
	n.seed = 7
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.035
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	var img := n.get_seamless_image(256, 256, false, false, 0.15)
	img.convert(Image.FORMAT_RGBA8)
	img.bump_map_to_normal_map(5.0)
	img.generate_mipmaps()
	_wave_tex = ImageTexture.create_from_image(img)
	return _wave_tex


# ---------------------------------------------------------------- Hierba y flores decorativas

## Matas de hierba y flores sueltas por la zona jugable: un MultiMesh por variante (barato y sin colisiones).
func _make_decor() -> void:
	_decor_mat = ShaderMaterial.new()
	_decor_mat.shader = load("res://scripts/view/decor_shader.gdshader")
	_decor_mat.set_shader_parameter("map_size_m", Coords.map_m())
	_decor_mat.set_shader_parameter("fog_on", false)
	var m := Coords.map_m()
	var bases := [World.base_pos(0) / Coords.PX_PER_M, World.base_pos(1) / Coords.PX_PER_M]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var tuft_cols := [Color(0.36, 0.5, 0.22), Color(0.5, 0.6, 0.3), Color(0.58, 0.56, 0.3)]
	var flower_cols := [Color(0.97, 0.96, 0.9), Color(0.98, 0.84, 0.25), Color(0.85, 0.6, 0.85), Color(0.95, 0.55, 0.3)]
	var variants: Array = []
	for i in tuft_cols.size():
		variants.append({"mesh": _tuft_mesh(i, tuft_cols[i]), "count": 900, "scale": Vector2(1.3, 2.4)})
	for i in flower_cols.size():
		variants.append({"mesh": _flower_mesh(i, flower_cols[i]), "count": 120, "scale": Vector2(1.5, 2.2)})
	for v in variants:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = v["mesh"]
		var n: int = v["count"]
		var xfs: Array = []
		var tries := 0
		while xfs.size() < n and tries < n * 4:
			tries += 1
			var x := rng.randf_range(2.0, m.x - 2.0)
			var z := rng.randf_range(2.0, m.y - 2.0)
			var near_base := false
			for b in bases:
				if Vector2(x, z).distance_to(b) < 11.0:
					near_base = true
			if near_base:
				continue
			if Coords.ground_height_m(x, z) < Coords.WATER_Y + 0.15:
				continue   # nada de hierba bajo el agua ni en la orilla mojada
			var sc: float = rng.randf_range(v["scale"].x, v["scale"].y)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			xfs.append(Transform3D(basis, Vector3(x, Coords.ground_height_m(x, z) - 0.03, z)))
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _decor_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_decor_mis.append([mi, xfs.size()])


func _tuft_mesh(idx: int, col: Color) -> ArrayMesh:
	return MeshUtil.cached("decor:tuft:%d" % idx, func(st: SurfaceTool):
		for i in 5:
			var a := float(i) * 1.26
			var hh := 0.45 + 0.12 * float(i % 3)
			MeshUtil.shape(st, "pyr", Vector3(cos(a) * 0.1, hh * 0.5, sin(a) * 0.1), Vector3(0.1, hh, 0.1),
				col.lightened(0.06 * float(i % 3)), a, Vector3(cos(a) * 0.35, 0, sin(a) * 0.35)))


func _flower_mesh(idx: int, col: Color) -> ArrayMesh:
	return MeshUtil.cached("decor:flower:%d" % idx, func(st: SurfaceTool):
		MeshUtil.shape(st, "pyr", Vector3(0, 0.22, 0), Vector3(0.05, 0.44, 0.05), Color(0.35, 0.5, 0.22))
		MeshUtil.shape(st, "pyr", Vector3(0.1, 0.1, 0), Vector3(0.1, 0.2, 0.1), Color(0.4, 0.55, 0.25), 0.0, Vector3(0, 0, -0.5))
		MeshUtil.shape(st, "lowsph", Vector3(0, 0.48, 0), Vector3(0.2, 0.1, 0.2), col)
		MeshUtil.shape(st, "lowsph", Vector3(0, 0.52, 0), Vector3(0.08, 0.06, 0.08), Color(0.95, 0.8, 0.2)))


# ---------------------------------------------------------------- Entidades

func _on_entity_spawned(e) -> void:
	if e is Projectile:
		var pv := ProjectileView.new()
		entities.add_child(pv)
		pv.bind(e)
	elif e is FxMarker:
		var fv := FxView.new()
		entities.add_child(fv)
		fv.bind(e)
	else:
		var v := EntityView3D.new()
		entities.add_child(v)
		v.bind(e)
		if e is ResourceNode:
			_res_views.append(v)


func _process(delta: float) -> void:
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = 0.25
		_update_camera_dependent()
		var keep: Array = []
		for v in _res_views:
			if is_instance_valid(v):
				v.poll()
				keep.append(v)
		_res_views = keep


# ---------------------------------------------------------------- Vista previa de construcción

## Muestra (o actualiza) el edificio translúcido que se va a colocar en el punto lógico `p`.
func set_ghost(kind: String, p: Vector2, ok: bool) -> void:
	if ghost == null or kind != ghost_kind:
		clear_ghost()
		ghost_kind = kind
		ghost = BuildingModel.build_kind(kind, world.local_team, world.epoch(world.local_team))
		add_child(ghost)
		ghost_ok = not ok   # fuerza aplicar el material
	if ok != ghost_ok:
		ghost_ok = ok
		_apply_ghost(ghost, Materials.ghost(ok))
	ghost.position = Coords.to3(p, Coords.ground_height(p))
	if kind == "puerto":
		ghost.rotation.y = BuildingModel.port_yaw(world, p)


func clear_ghost() -> void:
	if ghost != null:
		ghost.queue_free()
		ghost = null
	ghost_kind = ""


func _apply_ghost(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		n.material_override = mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_apply_ghost(c, mat)
