class_name Materials
extends RefCounted
## Caché estática de materiales: ningún modelo crea materiales por su cuenta ni por fotograma.

static var _cache := {}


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


## Color del equipo (el mismo que usan la interfaz y el minimapa).
static func team_color(team: int) -> Color:
	return GameData.TEAM_COLORS[clampi(team, 0, GameData.TEAM_COLORS.size() - 1)]


## Material que usa el color de cada vértice como albedo (mallas fusionadas).
static func vertex(roughness: float = 0.85) -> StandardMaterial3D:
	var key := ["vertex", roughness]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	_cache[key] = m
	return m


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


## Capa blanca translúcida que se superpone al modelo al recibir daño.
static func flash() -> StandardMaterial3D:
	var key := ["flash"]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m
