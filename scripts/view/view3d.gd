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
var _res_views: Array = []
var _poll_t := 0.0


func _ready() -> void:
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


## Libera las cachés estáticas de mallas y materiales antes de cerrar el juego.
static func release_caches() -> void:
	MeshUtil.release_caches()
	Materials.release_cache()
	FxView.release()
	EntityView3D.release()


func setup(w) -> void:
	world = w
	world.entity_spawned.connect(_on_entity_spawned)


## Se llama cuando `World.start` ya ha creado el mapa y la niebla.
func on_game_started() -> void:
	if world.fog != null:
		_terrain_mat.set_shader_parameter("fog_tex", world.fog.tex)
		_terrain_mat.set_shader_parameter("fog_on", true)
		_water_mat.set_shader_parameter("fog_tex", world.fog.tex)
		_water_mat.set_shader_parameter("fog_on", true)


# ---------------------------------------------------------------- Entorno

func _make_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.9)
	sky_mat.ground_horizon_color = Color(0.68, 0.76, 0.84)
	sky_mat.ground_bottom_color = Color(0.3, 0.38, 0.42)
	sky_mat.sun_angle_max = 25.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.88, 1.0)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.78, 0.9)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.4
	env_node = WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	env_node.environment = env
	add_child(env_node)


func _make_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.86)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 170.0
	add_child(sun)


# ---------------------------------------------------------------- Terreno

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
	var col_noise := FastNoiseLite.new()
	col_noise.seed = 99
	col_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	col_noise.frequency = 0.05
	var col_noise2 := FastNoiseLite.new()
	col_noise2.seed = 5
	col_noise2.frequency = 0.17
	var bases := [Coords.to3(Vector2(520, World.MAP_SIZE.y - 520)), Coords.to3(Vector2(World.MAP_SIZE.x - 520, 520))]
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
	terrain = MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = mesh
	terrain.material_override = _terrain_mat
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain)


func _terrain_color(x: float, z: float, h: float, n1: FastNoiseLite, n2: FastNoiseLite, bases: Array) -> Color:
	var v := 0.5 + 0.5 * n1.get_noise_2d(x, z)
	var grass := Color(0.3, 0.47, 0.22).lerp(Color(0.43, 0.56, 0.26), v)
	grass = grass.lerp(Color(0.52, 0.5, 0.32), smoothstep(0.62, 0.8, 0.5 + 0.5 * n2.get_noise_2d(x, z)) * 0.7)
	# Tierra pisada alrededor de las bases.
	var dirt := Color(0.46, 0.36, 0.24).lerp(Color(0.36, 0.28, 0.19), 0.5 + 0.5 * n2.get_noise_2d(x + 40.0, z))
	var k := 0.0
	for b in bases:
		var d := Vector2(x - b.x, z - b.z).length()
		var edge := 0.5 + 0.5 * n2.get_noise_2d(x * 1.5, z * 1.5)
		k = maxf(k, 1.0 - smoothstep(7.0 + edge * 3.0, 12.0 + edge * 4.0, d))
	var c := grass.lerp(dirt, k)
	# Anillo exterior: colinas verdes oscuras, roca en lo alto y arena en la costa.
	if h > 0.7:
		c = c.lerp(Color(0.2, 0.36, 0.17), smoothstep(0.7, 3.0, h))
		c = c.lerp(Color(0.5, 0.48, 0.44), smoothstep(7.0, 12.0, h))
		c = c.lerp(Color(0.8, 0.82, 0.84), smoothstep(16.0, 19.0, h))
	var d_out := Coords.dist_outside_m(x, z)
	if d_out > 0.0:
		c = c.lerp(Color(0.76, 0.7, 0.5), smoothstep(0.8, -0.4, h) * smoothstep(25.0, 40.0, d_out))
		c = c.lerp(Color(0.28, 0.38, 0.38), smoothstep(Coords.WATER_Y + 0.2, Coords.WATER_Y - 1.0, h))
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
	water.material_override = _water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := Coords.map_m()
	water.position = Vector3(m.x * 0.5, Coords.WATER_Y, m.y * 0.5)
	add_child(water)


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
		ghost = BuildingModel.build_kind(kind, GameData.PLAYER, world.epoch(GameData.PLAYER))
		add_child(ghost)
		ghost_ok = not ok   # fuerza aplicar el material
	if ok != ghost_ok:
		ghost_ok = ok
		_apply_ghost(ghost, Materials.ghost(ok))
	ghost.position = Coords.to3(p, Coords.ground_height(p))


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
