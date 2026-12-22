class_name GraphicsSettings
extends RefCounted
## Ajustes gráficos persistentes (`user://ajustes.cfg`) y su aplicación a la escena 3D. Todo es estático.
##
## Uso desde el HUD / menú de ajustes (aún sin botones; los conecta el director):
##   GraphicsSettings.set_quality(q, view3d)    q = 0 Baja, 1 Media, 2 Alta; guarda y aplica al instante.
##   GraphicsSettings.set_vibration(on)         activa o desactiva la vibración (se guarda).
##   GraphicsSettings.get_quality() / GraphicsSettings.is_vibration()   valores actuales.
##   GraphicsSettings.quality_name(q)           "Baja" / "Media" / "Alta".
##   GraphicsSettings.apply(view3d)             (re)aplica la calidad guardada; `View3D` ya lo hace en `_ready`.
##   GraphicsSettings.vibrate(ms)               vibra el móvil (si `vibration` está activa; no hace nada en PC).
##   GraphicsSettings.set_fps(30|60) / get_fps()   tope de fotogramas (30 = ahorro de batería; 30 por defecto en móvil, 60 en PC).
## Por defecto: Alta en PC y Media en Android/iOS. Media está pensada para el móvil: barata (una división de sombras,
## sin SSAO/SSIL/SDFGI/niebla volumétrica/glow, textura de una sola lectura, MSAA 2x) pero nítida (escala 3D 1,0). Según el renderizador activo se omiten los efectos que no
## soporta (SSAO, SSIL, SDFGI y niebla volumétrica solo en Forward+; con OpenGL/compatibilidad solo hay sombras,
## niebla, glow y texturas), así que cualquier calidad funciona con `--rendering-driver opengl3`.

const PATH := "user://ajustes.cfg"
const NAMES: Array = ["Baja", "Media", "Alta"]

static var quality := 2
static var vibration := true
static var fps := 60
static var _loaded := false
static var _last_vibe_ms := 0


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	quality = default_quality()
	fps = 30 if is_mobile() else 60
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		quality = clampi(int(cf.get_value("graficos", "calidad", quality)), 0, 2)
		vibration = bool(cf.get_value("graficos", "vibracion", vibration))
		fps = 60 if int(cf.get_value("graficos", "fps", fps)) >= 60 else 30


static func is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")


static func default_quality() -> int:
	return 1 if is_mobile() else 2


static func get_quality() -> int:
	_ensure()
	return quality


static func get_fps() -> int:
	_ensure()
	return fps


static func is_vibration() -> bool:
	_ensure()
	return vibration


static func quality_name(q: int) -> String:
	return NAMES[clampi(q, 0, 2)]


static func _save() -> void:
	var cf := ConfigFile.new()
	cf.load(PATH)
	cf.set_value("graficos", "calidad", quality)
	cf.set_value("graficos", "vibracion", vibration)
	cf.set_value("graficos", "fps", fps)
	cf.save(PATH)


static func set_quality(q: int, view: Node = null) -> void:
	_ensure()
	quality = clampi(q, 0, 2)
	_save()
	if view != null:
		apply(view)


## Tope de fotogramas: 30 (ahorro de batería y calor) o 60. Se guarda y se aplica al instante.
static func set_fps(v: int) -> void:
	_ensure()
	fps = 60 if v >= 60 else 30
	_save()
	apply_fps()


## Aplica el tope de FPS. En headless y en las pruebas automáticas no hay tope (irían más lentas sin motivo).
static func apply_fps() -> void:
	_ensure()
	var free := DisplayServer.get_name() == "headless"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest") or a.begins_with("--screenshot") or a.begins_with("--campaign-shot") or a == "--finale":
			free = true
	Engine.max_fps = 0 if free else fps


static func set_vibration(on: bool) -> void:
	_ensure()
	vibration = on
	_save()


static func vibrate(ms: int) -> void:
	_ensure()
	if not vibration or ms <= 0:
		return
	var now := Time.get_ticks_msec()
	if now - _last_vibe_ms < 90:
		return
	_last_vibe_ms = now
	Input.vibrate_handheld(ms)


## Renderizador activo: "forward_plus", "mobile", "gl_compatibility" (u otro, p. ej. "dummy" en headless).
static func method() -> String:
	if DisplayServer.get_name() == "headless":
		return "dummy"
	if RenderingServer.get_rendering_device() == null:
		return "gl_compatibility"   # OpenGL: sin RenderingDevice
	if OS.has_feature("mobile"):
		return str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", "mobile"))
	return str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus"))


static func is_forward_plus() -> bool:
	return method() == "forward_plus"


static func is_compat() -> bool:
	return method() == "gl_compatibility"


## ¿Rinde bien SDFGI? Solo en Forward+ con una GPU de verdad (no en software ni en móvil).
static func can_sdfgi() -> bool:
	if not is_forward_plus() or OS.has_feature("android") or OS.has_feature("ios"):
		return false
	var t := RenderingServer.get_video_adapter_type()
	return t == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU or t == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU


## Aplica la calidad a la escena: sombras, SSAO/SSIL/SDFGI, niebla volumétrica, glow, hierba, escala 3D,
## partículas y texturas. Se puede llamar las veces que haga falta (también al cambiar de calidad en juego).
static func apply(view: Node) -> void:
	_ensure()
	var q := quality
	var fwd := is_forward_plus()
	var compat := is_compat()
	apply_fps()
	Materials.set_texture_quality(q)
	FxView.particle_mult = [0.35, 0.5, 1.0][q]
	if view == null or not is_instance_valid(view):
		return
	var vp: Viewport = view.get_viewport()
	# Sombras del sol: Baja y Media, una sola división en ortogonal; Alta, 4 cascadas. La distancia la ajusta
	# `View3D` según la cámara (solo cubre lo que se ve), así que aquí solo va la resolución y el filtro.
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	var sun: DirectionalLight3D = view.sun
	if sun != null:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][q]
		sun.light_volumetric_fog_energy = 1.0 if (fwd and q == 2) else 0.0
	# Entorno.
	var env: Environment = view.env_node.environment
	if env != null:
		env.ssao_enabled = fwd and q >= 2
		if env.ssao_enabled:
			env.ssao_radius = 1.6
			env.ssao_intensity = 2.2
			env.ssao_power = 1.6
			env.ssao_detail = 0.6
		env.ssil_enabled = fwd and q >= 2 and not is_mobile()
		if env.ssil_enabled:
			env.ssil_intensity = 0.8
			env.ssil_radius = 4.0
		env.sdfgi_enabled = q >= 2 and can_sdfgi()
		if env.sdfgi_enabled:
			env.sdfgi_cascades = 4
			env.sdfgi_min_cell_size = 0.6
			env.sdfgi_use_occlusion = true
		env.volumetric_fog_enabled = fwd and q >= 2 and not is_mobile()
		if env.volumetric_fog_enabled:
			env.volumetric_fog_density = 0.0012
			env.volumetric_fog_length = 120.0
			env.volumetric_fog_albedo = Color(0.9, 0.92, 0.96)
			env.volumetric_fog_ambient_inject = 0.3
			env.volumetric_fog_gi_inject = 0.0
		env.glow_enabled = q >= 2 and not is_mobile()   # el glow cuesta ancho de banda en la GPU del móvil
		env.glow_intensity = 0.5
		env.adjustment_enabled = true
		if compat:
			# En OpenGL la gradación y el contraste salen mucho más fuertes: sin ellos la imagen se parece a la de Vulkan.
			env.adjustment_color_correction = null
			env.adjustment_contrast = 1.0
			env.adjustment_saturation = 0.85
	# Nitidez: resolución 3D nativa (sin FSR salvo en Baja) y MSAA (barato en las GPU de móvil por mosaicos).
	# Sin MSAA (Baja, o compatibilidad) se usa FXAA.
	var scale: float = [0.75, 1.0, 1.0][q]
	vp.scaling_3d_scale = scale
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if (scale < 1.0 and not compat) else Viewport.SCALING_3D_MODE_BILINEAR
	var msaa: int = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	if compat:
		msaa = Viewport.MSAA_DISABLED
	vp.msaa_3d = msaa
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if (msaa == Viewport.MSAA_DISABLED and not compat) else Viewport.SCREEN_SPACE_AA_DISABLED
	# Hierba, texturas, clima y luces nocturnas.
	if view.has_method("set_quality"):
		view.set_quality(q)
