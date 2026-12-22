class_name Materials
extends RefCounted
## Caché estática de materiales: ningún modelo crea materiales por su cuenta ni por fotograma.

static var _cache := {}

## Texturas PBR (CC0, ver assets/CREDITOS.md). Orden = capas de `MeshUtil.L_*` y de `pbr_object.gdshader`.
const OBJ_LAYERS: Array = ["madera", "piedra", "ladrillo", "estuco", "tejas", "hormigon", "metal", "tela", "cuero", "corteza", "roca"]
const TERRAIN_LAYERS: Array = ["hierba", "tierra", "roca", "arena"]
const TEX_DIR := "res://assets/textures/"

## Resolución de las texturas de objetos y de terreno (la fija `GraphicsSettings`; si cambia, se rehacen los arrays).
static var obj_size := 512
static var terrain_size := 1024
static var _obj_tex := {}       # {"alb", "nrm", "rgh"} de los objetos
static var _terrain_tex := {}
static var tex_quality := 2     # 0: solo color por vértice, 1: una lectura de textura, 2: triplanar con normales


## Material estándar sombreado de un color (compartido). Se llama `mat` y no `get` porque `Object.get` no se puede sobrescribir.
static func mat(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var key := [color, roughness, metallic]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if color.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cache[key] = m
	return m


static func release_cache() -> void:
	_cache.clear()
	_obj_tex.clear()
	_terrain_tex.clear()


## Color del equipo (el mismo que usan la interfaz y el minimapa).
static func team_color(team: int) -> Color:
	return GameData.team_color(team)


## Material PBR de las mallas con color por vértice (edificios, unidades, recursos). Un único ShaderMaterial
## compartido: el material real de cada parte va en el UV de la malla (ver `MeshUtil.part`).
## `roughness` se conserva por compatibilidad: escala la rugosidad de las texturas (0,85 = sin cambio).
static func vertex(roughness: float = 0.85) -> ShaderMaterial:
	var key := ["vertex", roughness]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/pbr_object.gdshader")
	var t := obj_textures()
	m.set_shader_parameter("tex_alb", t["alb"])
	m.set_shader_parameter("tex_nrm", t["nrm"])
	m.set_shader_parameter("tex_rgh", t["rgh"])
	m.set_shader_parameter("rough_mul", roughness / 0.85)
	m.set_shader_parameter("quality", tex_quality)
	_cache[key] = m
	return m


## Arrays de texturas de los objetos (se crean una vez; ver `set_texture_quality`).
static func obj_textures() -> Dictionary:
	if _obj_tex.is_empty():
		_obj_tex = _build_arrays(OBJ_LAYERS, obj_size)
	return _obj_tex


static func terrain_textures() -> Dictionary:
	if _terrain_tex.is_empty():
		_terrain_tex = _build_arrays(TERRAIN_LAYERS, terrain_size)
	return _terrain_tex


## Cambia la resolución de las texturas y el modo de proyección, y actualiza los materiales ya creados.
## `quality`: 0 baja, 1 media, 2 alta.
static func set_texture_quality(quality: int) -> void:
	var o := 256 if quality == 0 else (512 if quality == 1 else 1024)
	var t := 512 if quality == 0 else 1024
	var changed := o != obj_size or t != terrain_size
	tex_quality = clampi(quality, 0, 2)   # 0 sin texturas, 1 una lectura, 2 triplanar completo
	obj_size = o
	terrain_size = t
	if changed and not _obj_tex.is_empty():
		_obj_tex = _build_arrays(OBJ_LAYERS, obj_size)
	if changed and not _terrain_tex.is_empty():
		_terrain_tex = _build_arrays(TERRAIN_LAYERS, terrain_size)
	for k in _cache:
		var m = _cache[k]
		if m is ShaderMaterial and k[0] == "vertex":
			var tx := obj_textures()
			m.set_shader_parameter("tex_alb", tx["alb"])
			m.set_shader_parameter("tex_nrm", tx["nrm"])
			m.set_shader_parameter("tex_rgh", tx["rgh"])
			m.set_shader_parameter("quality", tex_quality)


static func _load_img(name: String, kind: String, size: int, fmt: int) -> Image:
	var tex := load("%s%s/%s.jpg" % [TEX_DIR, name, kind]) as Texture2D
	if tex == null:
		push_warning("Textura no encontrada: %s/%s" % [name, kind])
		var empty := Image.create(size, size, true, fmt)
		empty.fill(Color(0.5, 0.5, 0.5) if kind != "normal" else Color(0.5, 0.5, 1.0))
		return empty
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(fmt)
	if img.get_width() != size or img.get_height() != size:
		img.resize(size, size, Image.INTERPOLATE_BILINEAR)
	return img


## Construye tres Texture2DArray (albedo sRGB, normal, rugosidad).
static func _build_arrays(names: Array, size: int) -> Dictionary:
	var alb: Array[Image] = []
	var nrm: Array[Image] = []
	var rgh: Array[Image] = []
	for n in names:
		var a := _load_img(n, "albedo", size, Image.FORMAT_RGB8)
		a.generate_mipmaps()
		alb.append(a)
		var nn := _load_img(n, "normal", size, Image.FORMAT_RGB8)
		nn.generate_mipmaps()
		nrm.append(nn)
		var r := _load_img(n, "rough", size, Image.FORMAT_L8)
		r.generate_mipmaps()
		rgh.append(r)
	var ta := Texture2DArray.new()
	ta.create_from_images(alb)
	var tn := Texture2DArray.new()
	tn.create_from_images(nrm)
	var tr := Texture2DArray.new()
	tr.create_from_images(rgh)
	return {"alb": ta, "nrm": tn, "rgh": tr}


## Material sin sombreado, opcionalmente translúcido y con brillo propio (anillos, destellos, balas).
static func unlit(color: Color) -> StandardMaterial3D:
	var key := ["unlit", color]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache[key] = m
	return m


## Vista previa translúcida de un edificio: verde si se puede construir, roja si no.
static func ghost(ok: bool) -> StandardMaterial3D:
	var key := ["ghost", ok]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 1.0, 0.35, 0.5) if ok else Color(1.0, 0.25, 0.2, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m


## Capa cálida translúcida que se superpone al modelo al recibir daño.
static func flash() -> StandardMaterial3D:
	var key := ["flash"]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	# Destello tenue: en una refriega hay muchos golpes a la vez y uno blanco o fuerte
	# convertía a los vehículos (que reciben daño sin parar) en siluetas blancas como de plomo.
	m.albedo_color = Color(1.0, 0.62, 0.35, 0.10)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m


## Material con brillo propio (fuego, ascuas, runas, cristales).
static func emissive(color: Color, energy: float = 1.5) -> StandardMaterial3D:
	var key := ["emissive", color, energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = Color(color.r, color.g, color.b)
	m.emission_energy_multiplier = energy
	m.roughness = 0.6
	if color.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cache[key] = m
	return m


## Material de las partículas (humo, fuego, chispas): disco suave que mira a la cámara con el color de la partícula.
## `additive` para fuego y destellos.
static func particle(additive: bool = false) -> ShaderMaterial:
	var key := ["particle", additive]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/particle_add_shader.gdshader" if additive else "res://scripts/view/particle_shader.gdshader")
	_cache[key] = m
	return m


## Disco del equipo que se pinta bajo las unidades militares (un material por equipo y estado de selección).
static func team_disc(team: int, selected: bool) -> ShaderMaterial:
	var key := ["disc", team, selected]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/team_disc.gdshader")
	m.set_shader_parameter("team_col", team_color(team).lightened(0.15))
	m.set_shader_parameter("sel", 1.0 if selected else 0.0)
	m.render_priority = -1
	_cache[key] = m
	return m


## Efectos sobre el agua (0 ondas al vadear, 1 estela de barco, 2 mancha de peces): un material compartido por modo.
static func water_fx(mode: int) -> ShaderMaterial:
	var key := ["waterfx", mode]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/water_fx_shader.gdshader")
	m.set_shader_parameter("mode", mode)
	_cache[key] = m
	return m


## Bandera ondeante del equipo (ShaderMaterial compartido por equipo).
static func flag(team: int) -> ShaderMaterial:
	var key := ["flagsh", team]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/flag_shader.gdshader")
	m.set_shader_parameter("flag_color", team_color(team))
	_cache[key] = m
	return m


## Oro y metal brillante (vetas de oro, estructuras de acero pulido).
static func metal(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var key := ["metal", color, glow]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.85
	m.roughness = 0.3
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	_cache[key] = m
	return m
