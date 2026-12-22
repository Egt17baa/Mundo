extends Node
## Efectos de los momentos de guion del capítulo 10 (solo presentación):
##   warm_light           → la luz del sol se vuelve más cálida y rojiza.
##   sirens_orange_petals → sirenas sintetizadas, cielo anaranjado y pétalos que caen del Árbol Madre.
## Trabaja sobre el sol y el entorno de View3D; no modifica la simulación.

var view
var world
var sfx
var _siren_on := false
var _siren_cd := 0.0
var _petals: CPUParticles3D
var _tween: Tween


func setup(v, w, s) -> void:
	view = v
	world = w
	sfx = s
	process_mode = Node.PROCESS_MODE_PAUSABLE


func apply(fx: String) -> void:
	match fx:
		"warm_light":
			_warm_light()
		"sirens_orange_petals":
			_sirens_orange_petals()


func _warm_light() -> void:
	if view == null:
		return
	var env: Environment = view.env_node.environment
	var t := create_tween().set_parallel(true)
	t.tween_property(view.sun, "light_color", Color(1.0, 0.66, 0.42), 6.0)
	t.tween_property(view.sun, "light_energy", 1.35, 6.0)
	t.tween_property(env, "ambient_light_color", Color(1.0, 0.8, 0.7), 6.0)
	var sky := _sky()
	if sky != null:
		t.tween_property(sky, "sky_horizon_color", Color(0.95, 0.62, 0.42), 6.0)


func _sirens_orange_petals() -> void:
	if view == null:
		return
	_siren_on = true
	var env: Environment = view.env_node.environment
	var t := create_tween().set_parallel(true)
	var sky := _sky()
	if sky != null:
		t.tween_property(sky, "sky_top_color", Color(0.55, 0.3, 0.3), 5.0)
		t.tween_property(sky, "sky_horizon_color", Color(1.0, 0.5, 0.22), 5.0)
		t.tween_property(sky, "ground_horizon_color", Color(1.0, 0.5, 0.25), 5.0)
	t.tween_property(env, "fog_light_color", Color(1.0, 0.55, 0.3), 5.0)
	t.tween_property(view.sun, "light_color", Color(1.0, 0.5, 0.3), 5.0)
	_make_petals()


func _sky() -> ProceduralSkyMaterial:
	var env: Environment = view.env_node.environment
	if env != null and env.sky != null:
		return env.sky.sky_material as ProceduralSkyMaterial
	return null


## Pétalos rosados que caen desde la copa del Árbol Madre.
func _make_petals() -> void:
	var tree = null
	for b in world.team_buildings(GameData.PLAYER, "arbol_madre"):
		tree = b
	if tree == null:
		return
	_petals = CPUParticles3D.new()
	_petals.name = "Petalos"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.76, 0.84)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	_petals.mesh = quad
	_petals.amount = 90
	_petals.lifetime = 8.0
	_petals.local_coords = false
	_petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_petals.emission_box_extents = Vector3(7.0, 0.6, 7.0)
	_petals.direction = Vector3(0, -1, 0)
	_petals.spread = 35.0
	_petals.gravity = Vector3(0.6, -0.9, 0.2)
	_petals.initial_velocity_min = 0.3
	_petals.initial_velocity_max = 1.2
	_petals.angular_velocity_min = -120.0
	_petals.angular_velocity_max = 120.0
	_petals.scale_amount_min = 0.7
	_petals.scale_amount_max = 1.4
	_petals.preprocess = 4.0
	var p: Vector2 = tree.position
	_petals.position = Coords.to3(p, Coords.ground_height(p) + 11.0)
	view.add_child(_petals)


func _process(delta: float) -> void:
	if _siren_on and sfx != null:
		_siren_cd -= delta
		if _siren_cd <= 0.0:
			_siren_cd = 1.7
			sfx.ensure_finale_audio()
			sfx.play_oneshot("siren", -6.0)


func stop_all() -> void:
	_siren_on = false
