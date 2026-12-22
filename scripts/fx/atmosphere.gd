class_name Atmosphere
extends Node
## Ciclo de día y noche, clima y luces nocturnas. Presentación pura: solo toca el sol, el entorno, la cúpula de
## cielo, las variables globales de shader y partículas de lluvia; nunca la simulación.
##
## API (la reexporta `View3D`):
##   set_time_of_day(h)      fija la hora (0-24) y la aplica al instante.
##   freeze_cycle(on)        detiene (true) o reanuda el reloj del ciclo; congelado, el clima aleatorio también para.
##   set_weather(kind, instant := false)   "clear", "cloudy", "rain", "mist" o "auto" (clima aleatorio).
## El ciclo dura `DAY_SECONDS` (10 min) por día. Si otro código (la campaña, la cinemática) cambia el color o la
## energía del sol por su cuenta, el ciclo se rinde y deja de escribir en el sol y el entorno (sigue girando
## la cúpula y la lluvia), para no pelearse con sus tweens.

const DAY_SECONDS := 600.0
const REF_HORIZON := Color(0.78, 0.84, 0.9)
const MAX_LAMPS := 12
const LAMPS_BY_QUALITY: Array = [2, 4, 12]
const RAIN_BY_QUALITY: Array = [150, 350, 700]

const WEATHER := {
	"clear": {"cloud": 0.15, "rain": 0.0, "mist": 0.0, "wind": Vector2(0.7, 0.3)},
	"cloudy": {"cloud": 0.7, "rain": 0.0, "mist": 0.08, "wind": Vector2(1.0, 0.4)},
	"rain": {"cloud": 1.0, "rain": 1.0, "mist": 0.3, "wind": Vector2(1.7, 0.7)},
	"mist": {"cloud": 0.4, "rain": 0.0, "mist": 1.0, "wind": Vector2(0.3, 0.1)},
}

# Fotogramas clave por hora: [hora, cima del cielo, horizonte, ambiente, energía ambiente, niebla, exposición].
const KEYS: Array = [
	[0.0, Color(0.04, 0.07, 0.18), Color(0.1, 0.15, 0.3), Color(0.55, 0.65, 1.0), 1.35, Color(0.1, 0.14, 0.26), 1.4],
	[4.6, Color(0.04, 0.07, 0.18), Color(0.1, 0.15, 0.3), Color(0.55, 0.65, 1.0), 1.35, Color(0.1, 0.14, 0.26), 1.4],
	[5.8, Color(0.3, 0.38, 0.62), Color(1.0, 0.6, 0.38), Color(0.95, 0.75, 0.7), 0.6, Color(0.95, 0.68, 0.5), 1.05],
	[7.3, Color(0.3, 0.5, 0.84), Color(0.95, 0.82, 0.68), Color(0.85, 0.88, 1.0), 0.7, Color(0.88, 0.82, 0.74), 1.0],
	[10.0, Color(0.27, 0.5, 0.86), Color(0.78, 0.84, 0.9), Color(0.8, 0.86, 1.0), 0.66, Color(0.82, 0.84, 0.84), 1.0],
	[15.5, Color(0.27, 0.5, 0.86), Color(0.8, 0.82, 0.86), Color(0.82, 0.85, 1.0), 0.66, Color(0.84, 0.83, 0.8), 1.0],
	[17.6, Color(0.3, 0.42, 0.74), Color(1.0, 0.76, 0.52), Color(1.0, 0.82, 0.72), 0.65, Color(0.95, 0.75, 0.55), 1.02],
	[18.7, Color(0.26, 0.28, 0.52), Color(1.0, 0.45, 0.25), Color(0.85, 0.6, 0.65), 0.58, Color(0.9, 0.5, 0.35), 1.08],
	[20.0, Color(0.04, 0.07, 0.18), Color(0.1, 0.15, 0.3), Color(0.55, 0.65, 1.0), 1.35, Color(0.1, 0.14, 0.26), 1.4],
	[24.0, Color(0.04, 0.07, 0.18), Color(0.1, 0.15, 0.3), Color(0.55, 0.65, 1.0), 1.35, Color(0.1, 0.14, 0.26), 1.4],
]

var hour := 9.0
var frozen := false
var externally_controlled := false
var auto_weather := true
var kind := "clear"

var cloud := 0.15
var rain := 0.0
var mist := 0.0
var wet := 0.0
var wind := Vector2(0.7, 0.3)
var night := 0.0

var view
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var dome: MeshInstance3D
var dome_mat: ShaderMaterial
var rain_fx: CPUParticles3D
var rain_mat: StandardMaterial3D
var quality := 2

var _tgt: Dictionary = WEATHER["clear"]
var _weather_t := 60.0
var _env_t := 0.0
var _wrote_sun_color := Color(-1, -1, -1)
var _wrote_sun_energy := -1.0
var _lamps: Array[OmniLight3D] = []
var _lamp_t := 0.0
var _rng := RandomNumberGenerator.new()
var _sun_dir := Vector3.UP
var _last_g := {}
var _last_cam_pos := Vector3(1e9, 0, 0)


func setup(v) -> void:
	view = v
	sun = v.sun
	env = v.env_node.environment
	sky_mat = env.sky.sky_material as ProceduralSkyMaterial
	name = "Atmosphere"
	process_mode = Node.PROCESS_MODE_PAUSABLE   # con la partida en pausa, el reloj no avanza
	_rng.randomize()
	# El cálculo del ciclo no corre en las pruebas automáticas (hora y clima fijos, para que sean reproducibles).
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--autotest") or a == "--finale":
			frozen = true
			auto_weather = false
	# Modo captura: "--hour=19.5" fija la hora y "--weather=rain" el clima (ambos congelan el ciclo).
	var forced_weather := ""
	for a in args:
		if a.begins_with("--hour="):
			hour = fposmod(a.substr(7).to_float(), 24.0)
			frozen = true
			auto_weather = false
		elif a.begins_with("--weather="):
			forced_weather = a.substr(10)
			frozen = true
			auto_weather = false
	_make_dome()
	_make_rain()
	_make_lamps()
	if forced_weather != "":
		set_weather(forced_weather, true)
	apply_time(true)


# ---------------------------------------------------------------- API

func set_time_of_day(h: float) -> void:
	hour = fposmod(h, 24.0)
	externally_controlled = false
	apply_time(true)


func freeze_cycle(on: bool) -> void:
	frozen = on
	if on:
		auto_weather = false
	if not on:
		externally_controlled = false


func set_weather(k: String, instant: bool = false) -> void:
	if k == "auto":
		auto_weather = true
		_weather_t = 5.0
		return
	if not WEATHER.has(k):
		return
	auto_weather = false
	kind = k
	_tgt = WEATHER[k]
	if instant:
		cloud = _tgt["cloud"]
		rain = _tgt["rain"]
		mist = _tgt["mist"]
		wind = _tgt["wind"]
		wet = 1.0 if rain > 0.5 else 0.0
		apply_time(true)


func set_quality(q: int) -> void:
	quality = q
	_make_lamps()
	if rain_fx != null:
		rain_fx.amount = RAIN_BY_QUALITY[q]


# ---------------------------------------------------------------- Construcción

func _make_dome() -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 40
	sm.rings = 20
	dome_mat = ShaderMaterial.new()
	dome_mat.shader = load("res://scripts/view/sky_dome.gdshader")
	dome_mat.render_priority = -100
	dome_mat.set_shader_parameter("hdri", load("res://assets/sky/cielo_nubes_1k.hdr"))
	dome = MeshInstance3D.new()
	dome.name = "SkyDome"
	dome.mesh = sm
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.scale = Vector3.ONE * 680.0
	dome.extra_cull_margin = 16384.0
	view.add_child(dome)


func _make_rain() -> void:
	rain_mat = StandardMaterial3D.new()
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.vertex_color_use_as_albedo = true
	rain_mat.albedo_color = Color(0.78, 0.84, 0.95, 0.3)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.9, 0.02)   # gotas finas
	bm.material = rain_mat
	rain_fx = CPUParticles3D.new()
	rain_fx.name = "Lluvia"
	rain_fx.mesh = bm
	rain_fx.amount = RAIN_BY_QUALITY[quality]
	rain_fx.lifetime = 0.9
	rain_fx.local_coords = false
	rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_fx.emission_box_extents = Vector3(40.0, 0.5, 40.0)
	rain_fx.fixed_fps = 30
	rain_fx.direction = Vector3(0.12, -1.0, 0.05)
	rain_fx.spread = 2.0
	rain_fx.initial_velocity_min = 34.0
	rain_fx.initial_velocity_max = 40.0
	rain_fx.gravity = Vector3.ZERO
	rain_fx.particle_flag_align_y = true
	rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_fx.preprocess = 0.9
	rain_fx.emitting = false
	rain_fx.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	view.add_child(rain_fx)


func _make_lamps() -> void:
	var n: int = LAMPS_BY_QUALITY[quality]
	while _lamps.size() > n:
		_lamps.pop_back().queue_free()
	while _lamps.size() < n:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.68, 0.34)
		l.omni_range = 11.0
		l.omni_attenuation = 1.4
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		view.add_child(l)
		_lamps.append(l)


# ---------------------------------------------------------------- Bucle

func _process(delta: float) -> void:
	if view == null:
		return
	if not frozen:
		hour = fposmod(hour + delta * 24.0 / DAY_SECONDS, 24.0)
		if auto_weather:
			_weather_t -= delta
			if _weather_t <= 0.0:
				_pick_weather()
	# Transición suave del clima.
	var k := delta * 0.05
	cloud = move_toward(cloud, _tgt["cloud"], k)
	rain = move_toward(rain, _tgt["rain"], k * 1.4)
	mist = move_toward(mist, _tgt["mist"], k * 0.7)
	wind = wind.move_toward(_tgt["wind"], k * 2.0)
	wet = move_toward(wet, 1.0 if rain > 0.3 else 0.0, delta * (0.08 if rain > 0.3 else 0.012))
	_env_t -= delta
	if _env_t <= 0.0:
		_env_t = (0.25 if quality < 2 else 0.2) if not frozen or rain > 0.0 or cloud > 0.0 else 0.5   # <= 5 Hz
		apply_time(false)
	_follow_camera()
	_update_lamps(delta)


func _pick_weather() -> void:
	_weather_t = _rng.randf_range(70.0, 160.0)
	var morning := hour > 4.0 and hour < 10.5
	var w := {"clear": 40.0, "cloudy": 26.0, "rain": 20.0, "mist": 30.0 if morning else 4.0}
	var total := 0.0
	for key in w:
		if key != kind:
			total += w[key]
	var r := _rng.randf() * total
	for key in w:
		if key == kind:
			continue
		r -= w[key]
		if r <= 0.0:
			kind = key
			_tgt = WEATHER[key]
			return


# ---------------------------------------------------------------- Aplicación del estado

func _kf(idx: int, h: float) -> Variant:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= a[0] and h <= b[0]:
			var t := smoothstep(0.0, 1.0, (h - a[0]) / (b[0] - a[0]))
			var x: Variant = a[idx]
			var y: Variant = b[idx]
			return x.lerp(y, t) if x is Color else lerpf(x, y, t)
	return KEYS[0][idx]


## Elevación del sol en grados (negativa de noche).
static func sun_elevation(h: float) -> float:
	return 70.0 * sin(TAU * (h - 6.0) / 24.0) + 8.0


func apply_time(force: bool) -> void:
	if view == null:
		return
	var e := sun_elevation(hour)
	var az := deg_to_rad(-100.0 + (hour - 6.0) * 15.0)
	var s := Vector3(cos(deg_to_rad(clampf(e, -62.0, 78.0))) * sin(az), sin(deg_to_rad(e)), cos(deg_to_rad(clampf(e, -62.0, 78.0))) * cos(az)).normalized()
	_sun_dir = s
	night = 1.0 - smoothstep(-6.0, 4.0, e)
	var top: Color = _kf(1, hour)
	var hor: Color = _kf(2, hour)
	var amb: Color = _kf(3, hour)
	var amb_e: float = _kf(4, hour)
	var fogc: Color = _kf(5, hour)
	var expo: float = _kf(6, hour)
	var overcast := clampf(cloud * 0.9 + rain * 0.3, 0.0, 1.0)
	# --- Sol / luna (una sola luz direccional).
	var sun_lit := e > -2.0
	var light_dir := s
	var col: Color
	var energy: float
	if sun_lit:
		col = _sun_color(e)
		energy = smoothstep(-2.0, 18.0, e) * (0.75 if GraphicsSettings.is_compat() else 1.2)
		light_dir = s
	else:
		var me := clampf(-e, 22.0, 55.0)
		light_dir = Vector3(-s.x, sin(deg_to_rad(me)), -s.z).normalized()
		col = Color(0.5, 0.62, 1.0)
		energy = smoothstep(-2.0, -12.0, e) * 0.95   # luna generosa: la noche se juega, no solo se mira
	# Las nubes apagan el sol, pero de noche menos: con lluvia nocturna el campo quedaba a oscuras.
	energy *= 1.0 - lerpf(0.55, 0.25, night) * overcast
	# Dirección: la luz apunta hacia el origen desde la posición del astro.
	var d := Vector3(light_dir.x, light_dir.y, light_dir.z)
	var write_env := not externally_controlled
	if write_env and sun != null:
		# ¿Alguien más tocó el sol? Entonces el ciclo se rinde.
		if _wrote_sun_energy >= 0.0 and (not sun.light_color.is_equal_approx(_wrote_sun_color) or absf(sun.light_energy - _wrote_sun_energy) > 0.001):
			externally_controlled = true
			write_env = false
		else:
			sun.transform = Transform3D(Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT), sun.transform.origin)
			sun.light_color = col
			sun.light_energy = energy
			_wrote_sun_color = sun.light_color
			_wrote_sun_energy = sun.light_energy
			sun.shadow_enabled = energy > 0.02
	if write_env:
		sky_mat.sky_top_color = top.lerp(Color(0.5, 0.52, 0.56) * top.get_luminance() * 2.5, overcast * 0.55)
		sky_mat.sky_horizon_color = hor.lerp(Color(0.62, 0.64, 0.67) * maxf(hor.get_luminance(), 0.04) * 1.3, overcast * 0.6)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sky_mat.ground_bottom_color = sky_mat.sky_horizon_color.darkened(0.45)
		env.ambient_light_color = amb
		env.ambient_light_energy = amb_e * (1.0 + 0.25 * overcast) * (1.5 if GraphicsSettings.is_compat() else 1.0)
		env.tonemap_exposure = expo * (0.62 if GraphicsSettings.is_compat() else 1.0)
		env.fog_light_color = fogc.lerp(Color(0.72, 0.74, 0.76) * maxf(fogc.get_luminance() * 1.4, 0.05), clampf(mist * 0.7 + rain * 0.5, 0.0, 1.0))
		env.fog_density = 0.0   # la neblina la pintan los shaders (g_fog); el entorno no aplica niebla propia
		if env.volumetric_fog_enabled:
			env.volumetric_fog_density = 0.0010 + mist * 0.0012 + rain * 0.0005
			env.volumetric_fog_albedo = env.fog_light_color
	# La cinemática final cambia el fondo a un color liso (estrellas propias): entonces la cúpula se oculta.
	dome.visible = env.background_mode == Environment.BG_SKY
	# --- Cúpula de cielo: sigue los colores del cielo actuales (aunque los cambie otro código).
	var hcol := sky_mat.sky_horizon_color
	var ratio := Vector3(hcol.r / REF_HORIZON.r, hcol.g / REF_HORIZON.g, hcol.b / REF_HORIZON.b)
	var en := clampf(hcol.get_luminance() / REF_HORIZON.get_luminance(), 0.0, 1.5)
	var tint := ratio / maxf(maxf(ratio.x, ratio.y), maxf(ratio.z, 0.001)) if en > 0.0 else Vector3.ONE
	tint = tint.lerp(Vector3.ONE, 0.25)
	dome_mat.set_shader_parameter("tint", tint)
	dome_mat.set_shader_parameter("energy", clampf(sqrt(en) * (1.0 - 0.0 * overcast), 0.02, 1.4))
	dome_mat.set_shader_parameter("night", clampf(night, 0.0, 1.0) * (1.0 - smoothstep(0.35, 0.8, en)))
	dome_mat.set_shader_parameter("overcast", overcast)
	dome_mat.set_shader_parameter("sun_dir", s)
	dome_mat.set_shader_parameter("sun_col", _sun_color(maxf(e, 0.0)))
	dome_mat.set_shader_parameter("moon_dir", Vector3(-s.x, clampf(-s.y, 0.35, 0.8), -s.z).normalized())
	dome_mat.set_shader_parameter("haze_col", hcol.lerp(Color(0.6, 0.62, 0.66) * maxf(hcol.get_luminance(), 0.05), overcast * 0.5))
	# --- Variables globales de shader.
	_set_global("g_wet", wet)
	_set_global("g_cloud", cloud)
	_set_global("g_wind", wind)
	_set_global("g_night", clampf(night, 0.0, 1.0))
	var fl := env.fog_light_color.srgb_to_linear()
	# Neblina: solo más allá de la zona jugable. Empieza 110 m por detrás del punto que mira la cámara, así que el
	# mapa se ve nítido con cualquier clima; la bruma, la lluvia y la niebla matinal solo espesan el anillo exterior
	# y el horizonte (más cuanto peor el tiempo).
	var fog_max := clampf(0.3 + cloud * 0.1 + rain * 0.15 + mist * 0.35, 0.0, 0.85)
	var fog_start := _camera_focus_dist() + 110.0
	_set_global("g_fog", Vector4(fl.r, fl.g, fl.b, fog_max))
	_set_global("g_fog_range", Vector2(fog_start, fog_start + 420.0))
	if view.has_method("on_atmosphere"):
		view.on_atmosphere(top, hor, e, overcast)
	# Lluvia visible o no.
	if rain_fx != null:
		var on := rain > 0.06
		if rain_fx.emitting != on:
			rain_fx.emitting = on
		rain_mat.albedo_color = Color(0.78, 0.84, 0.95, 0.3 * clampf(rain * 1.4, 0.0, 1.0))


func _sun_color(e: float) -> Color:
	if e < 6.0:
		return Color(1.0, 0.5, 0.25).lerp(Color(1.0, 0.7, 0.45), clampf(e / 6.0, 0.0, 1.0))
	if e < 25.0:
		return Color(1.0, 0.7, 0.45).lerp(Color(1.0, 0.93, 0.8), (e - 6.0) / 19.0)
	return Color(1.0, 0.93, 0.8).lerp(Color(1.0, 0.95, 0.88), clampf((e - 25.0) / 40.0, 0.0, 1.0))


func _set_global(n: String, v: Variant) -> void:
	if _last_g.has(n) and _last_g[n] == v:
		return
	_last_g[n] = v
	RenderingServer.global_shader_parameter_set(n, v)


## Distancia (m) de la cámara al punto del suelo que mira.
func _camera_focus_dist() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 105.0
	var f := -cam.global_transform.basis.z
	return clampf(cam.global_position.y / maxf(-f.y, 0.25), 20.0, 260.0)


func _follow_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	if p.is_equal_approx(_last_cam_pos):
		return   # cámara quieta: nada que mover
	_last_cam_pos = p
	dome.global_position = p
	if rain_fx != null and rain_fx.emitting:
		var f := -cam.global_transform.basis.z
		var t := p.y / maxf(-f.y, 0.25)
		var c := p + f * minf(t, 120.0) * 0.85
		rain_fx.global_position = Vector3(c.x, maxf(c.y, 0.0) + 16.0, c.z)


# ---------------------------------------------------------------- Luces nocturnas

func _update_lamps(delta: float) -> void:
	_lamp_t -= delta
	if _lamp_t > 0.0:
		return
	_lamp_t = 0.5
	if night < 0.12 or _lamps.is_empty():
		for l in _lamps:
			l.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var forward := -cam.global_transform.basis.z
	var centre := cp + forward * clampf(cp.y / maxf(-forward.y, 0.25) * 0.8, 10.0, 160.0)
	var cands: Array = []
	for n in get_tree().get_nodes_in_group("night_lamps"):
		var n3 := n as Node3D
		if n3 != null and n3.is_visible_in_tree():
			cands.append([n3.global_position.distance_squared_to(centre), n3.global_position])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in _lamps.size():
		var l := _lamps[i]
		if i < cands.size():
			l.global_position = cands[i][1] + Vector3(0, 2.0, 0)
			l.light_energy = 1.7 * night
			l.visible = true
		else:
			l.visible = false
