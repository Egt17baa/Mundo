class_name NightLamp
extends Node3D
## Farola o antorcha de un edificio: poste con un cabezal que brilla de noche (shader con `g_night`).
## Se registra en el grupo "night_lamps"; `Atmosphere` enciende una `OmniLight3D` solo en las más cercanas a
## la cámara (máx. 12) y el resto brilla solo por emisión. Las mallas y materiales se comparten.

static var _post: ArrayMesh
static var _torch_head: ArrayMesh
static var _lantern_head: ArrayMesh
static var _mat_torch: ShaderMaterial
static var _mat_lantern: ShaderMaterial


static func release() -> void:
	_post = null
	_torch_head = null
	_lantern_head = null
	_mat_torch = null
	_mat_lantern = null


## `lantern`: false = antorcha (épocas antiguas), true = farol.
func setup(lantern: bool) -> void:
	add_to_group("night_lamps")
	if _post == null:
		_post = MeshUtil.cached("night:post", func(st: SurfaceTool):
			MeshUtil.box(st, Vector3(0, 0.85, 0), Vector3(0.12, 1.7, 0.12), Color(0.3, 0.2, 0.12))
			MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(0.34, 0.1, 0.34), Color(0.4, 0.38, 0.36)))
		_torch_head = MeshUtil.cached("night:torch", func(st: SurfaceTool):
			MeshUtil.shape(st, "cone6", Vector3(0, 1.95, 0), Vector3(0.3, 0.5, 0.3), Color(1.0, 0.6, 0.2)))
		_lantern_head = MeshUtil.cached("night:lantern", func(st: SurfaceTool):
			MeshUtil.box(st, Vector3(0, 1.88, 0), Vector3(0.26, 0.34, 0.26), Color(1.0, 0.85, 0.5))
			MeshUtil.box(st, Vector3(0, 2.1, 0), Vector3(0.34, 0.06, 0.34), Color(0.2, 0.2, 0.22)))
		_mat_torch = ShaderMaterial.new()
		_mat_torch.shader = load("res://scripts/view/lamp_shader.gdshader")
		_mat_torch.set_shader_parameter("glow", Color(1.0, 0.5, 0.15))
		_mat_lantern = ShaderMaterial.new()
		_mat_lantern.shader = load("res://scripts/view/lamp_shader.gdshader")
		_mat_lantern.set_shader_parameter("glow", Color(1.0, 0.78, 0.4))
	var post := MeshUtil.instance(_post, true)
	add_child(post)
	var head := MeshInstance3D.new()
	head.mesh = _lantern_head if lantern else _torch_head
	head.material_override = _mat_lantern if lantern else _mat_torch
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head)
