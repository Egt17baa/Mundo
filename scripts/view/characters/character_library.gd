class_name CharacterLibrary
extends RefCounted
## Biblioteca de personajes de las personas: modelos humanos realistas de MakeHuman/MPFB (CC0, ver assets/CREDITOS.md y
## tools/characters/) con esqueleto "game_engine" sin dedos. Cada GLB se carga una sola vez; por cada (unidad, equipo) se
## hornea una única malla con piel (cuerpo + capa del equipo + casco + arma procedurales), cacheada y compartida entre
## todas las instancias. Las animaciones (retargeteadas del Quaternius UAL) viven en una librería común (anims.glb).
## Los materiales son compartidos por modelo, variante de piel y época. No toca la simulación: solo lee los datos.

const DIR := "res://assets/characters/mh/"
const BODY_HEIGHT := 1.7           ## altura de una persona (m) antes de la escala de vista
const WEAPON_SCALE := 0.95         ## tamaño final de las armas procedurales (pensadas para una persona de 1,7 m)
const FLAT := 0.0                  ## COLOR.a: color plano mate
const METAL := 0.33                ## COLOR.a: color plano metálico
const GLOW := 0.6                  ## COLOR.a: color plano luminoso

## Modelos: variantes de piel (atlas `<modelo>_<variante>.png`).
const MODELS := {
	"civil_m": {"variants": ["a", "b"]},
	"civil_f": {"variants": ["a", "b"]},
	"guerrero_antiguo": {"variants": ["a"]},
	"soldado_medieval": {"variants": ["a"]},
	"soldado_moderno": {"variants": ["a"]},
	"religioso": {"variants": ["a"]},
}

## Huesos del esqueleto "game_engine" (los mismos en todos los modelos). Aquí se centraliza para no repetir nombres.
const BONE := {
	"hips": "pelvis", "torso": "spine_02", "chest": "spine_03", "head": "head",
	"hand_r": "hand_r", "hand_l": "hand_l", "elbow_r": "lowerarm_r", "elbow_l": "lowerarm_l",
	"arm_r": "upperarm_r", "arm_l": "upperarm_l",
	"thigh_l": "thigh_l", "thigh_r": "thigh_r", "calf_l": "calf_l", "calf_r": "calf_r",
}
## Familias de agarre -> animación de referencia (de la librería común).
const FAMILY_ANIM := {"arm": "idle_arm", "gun": "idle_gun", "work": "punch"}
const PALM := 0.075      ## de la muñeca al centro de la palma (m, modelo sin normalizar)

## Tinte y saturación del atlas por época (multiplican el color del atlas).
const ERA_TINT := [
	[Vector3(1.12, 0.98, 0.82), 0.95],   # 0 prehistoria: cuero y lana cálidos
	[Vector3(1.08, 1.0, 0.88), 1.0],     # 1 antigüedad
	[Vector3(1.0, 1.0, 1.0), 1.0],       # 2 medieval
	[Vector3(1.0, 0.98, 1.02), 1.0],     # 3 alto medievo
	[Vector3(0.95, 0.92, 0.88), 0.9],    # 4 renacimiento
	[Vector3(0.9, 0.95, 1.08), 0.9],     # 5 napoleónica
	[Vector3(0.92, 0.97, 0.84), 0.82],   # 6 mundial
	[Vector3(0.9, 0.94, 0.86), 0.78],    # 7 moderna
	[Vector3(0.96, 0.98, 1.03), 0.85],   # 8 digital
	[Vector3(1.0, 1.02, 0.98), 0.85],    # 9 inteligencia artificial
]

static var _scenes := {}     # nombre -> PackedScene
static var _info := {}       # nombre -> datos medidos del modelo
static var _baked := {}      # clave -> {mesh, skin}
static var _mats := {}       # clave -> material
static var _lib: AnimationLibrary   # animaciones compartidas por todos los modelos
static var _prims := {}      # primitivas unitarias normalizadas
static var _hooked := false
## Si es false se usan las figuras procedurales antiguas (solo para comparar el rendimiento en las pruebas).
static var enabled := true


static func release() -> void:
	_scenes.clear()
	_info.clear()
	_baked.clear()
	_lib = null
	HorseActor.release()
	CharacterActor.release()
	_mats.clear()
	_prims.clear()
	_hooked = false


static func _hook() -> void:
	if _hooked:
		return
	_hooked = true
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		(ml as SceneTree).root.tree_exiting.connect(release, CONNECT_ONE_SHOT)


# ---------------------------------------------------------------- Especificación por unidad

## Modelo de soldado según la época: antigüedad, edad media o moderna.
static func soldier_model(tier: int) -> String:
	if tier <= 1:
		return "guerrero_antiguo"
	if tier <= 4:
		return "soldado_medieval"
	return "soldado_moderno"


## Qué modelo, arma, casco y adornos lleva una unidad humana.
static func spec_of(u) -> Dictionary:
	var t: int = u.epoch_tier
	var h := UnitParts.look_hash(u)
	var sp := {"model": soldier_model(t), "variant": "a", "weapon": "proc", "hat": "none", "mantle": "full", "drop": [], "tool": false, "left": false}
	match String(u.kind):
		"aldeano":
			sp.model = "civil_f" if h % 2 == 1 else "civil_m"
			var vs: Array = MODELS[sp.model]["variants"]
			sp.variant = vs[(h / 2) % vs.size()]
			sp.weapon = "none"
			sp.mantle = "yoke"
			sp.tool = true
			if t >= 5:
				sp.hat = "cap"
		"lancero": sp.hat = "bronze"
		"arquero":
			sp.hat = "cap"
			sp.left = true       # el arco va en la mano izquierda
		"espadachin": sp.hat = "helm"
		"jinete": sp.hat = "helm"
		"caballero": sp.hat = "helm"
		"ballestero": sp.hat = "cap"
		"rodelero": sp.hat = "morion"
		"piquero": sp.hat = "morion"
		"arcabucero": sp.hat = "morion"
		"coracero": sp.hat = "morion"
		"granadero": sp.hat = "shako"
		"fusilero": sp.hat = "shako"
		"husar": sp.hat = "shako"
		"soldado": sp.hat = "helmet"
		"ametrallador": sp.hat = "helmet"
		"antitanque": sp.hat = "helmet"
		"comando": sp.hat = "helmet2"
		"bazuca": sp.hat = "helmet2"
		"operador": sp.hat = "visor"
		"dron": sp.hat = "headset"
		"androide":
			sp.model = "civil_m"
			sp.hat = "android"
		"mediador":
			sp.model = "civil_f"
			sp.weapon = "none"
			sp.hat = "comm"
			sp.left = true       # la tableta
		"oraculo":
			sp.model = "religioso"
			sp.mantle = "cape"
			sp.hat = "oracle"
		"profeta":
			sp.model = "religioso"
			sp.mantle = "cape"
		"predicador":
			sp.model = "religioso"
			sp.weapon = "none"
			sp.mantle = "cape"
			sp.left = true       # el libro
		"misionero":
			sp.model = "religioso"
			sp.mantle = "cape"
			sp.left = true
		"chaman", "monje", "sacerdote", "capellan", "guia":
			sp.model = "religioso"
			sp.mantle = "cape"
		"garrotero", "hondero": pass
		_:
			sp.weapon = "none"
	return sp


## Familia de agarre de la unidad: armas de fuego, arcos y hondas se sujetan como una pistola; el resto, como una espada.
static func family_of(u) -> String:
	return "gun" if family_of_style(UnitModel.style_of(u)) else "arm"


static func family_of_style(style: String) -> bool:
	return style in ["gun", "bow", "sling", "control"]


## Todos los modelos necesarios están cargados (si falta alguno, se usa la figura procedural).
static func available(u) -> bool:
	var sp := spec_of(u)
	return scene(sp.model) != null


static func is_supported(u) -> bool:
	return enabled and u.cls != "siege" and u.kind != "enjambre" and not (u.cls == "cavalry" and u.epoch_tier >= 6)


# ---------------------------------------------------------------- Carga y medidas

static func scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load("%s%s.glb" % [DIR, name]) as PackedScene
	return _scenes[name]


static func tex(model: String, variant: String) -> Texture2D:
	return load("%s%s_%s.png" % [DIR, model, variant]) as Texture2D


## Librería de animaciones común (el mismo esqueleto en todos los modelos). Nombres lógicos: idle, walk, melee...
static func anim_lib() -> AnimationLibrary:
	if _lib == null:
		var n := (load(DIR + "anims.glb") as PackedScene).instantiate()
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_lib = ap.get_animation_library(ap.get_animation_library_list()[0])
		n.free()
	return _lib


## Crea un AnimationPlayer en modo manual con la librería común, colgado de `root` (el nodo raíz del GLB del modelo).
static func make_player(root: Node) -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	root.add_child(ap)
	ap.add_animation_library("", anim_lib())
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return ap


## Transformación del esqueleto a la escena importada.
static func _skel_to_scene(sk: Skeleton3D) -> Transform3D:
	var t := sk.transform
	var p := sk.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _find_skel(n: Node) -> Skeleton3D:
	return n.find_child("Skeleton3D", true, false) as Skeleton3D


## Malla del cuerpo (LOD0) y malla ligera (LOD1) del GLB del modelo.
static func _body_of(sk: Skeleton3D, model: String, lod: bool = false) -> MeshInstance3D:
	return sk.get_node_or_null(model + ("_lod1" if lod else "")) as MeshInstance3D


## Pose global de un hueso calculada a partir de las poses locales (get_bone_global_pose puede ir con retraso mientras el
## AnimationPlayer está en modo manual).
static func global_pose(sk: Skeleton3D, i: int) -> Transform3D:
	var t := sk.get_bone_pose(i)
	var p := sk.get_bone_parent(i)
	return t if p < 0 else global_pose(sk, p) * t


## Giro mundial de una mano en la animación `anim` (instante 0,01 s) respecto a su pose de reposo. Se calcula leyendo
## las pistas de la animación directamente (sin AnimationPlayer ni árbol de escena, que al arrancar está ocupado).
static func _hand_turn(sk: Skeleton3D, ab: Basis, bone: String, anim: String) -> Basis:
	var hb := sk.find_bone(bone)
	var an := anim_lib().get_animation(anim)
	var pose := _anim_global(sk, an, hb, 0.01).basis.orthonormalized()
	var rst := sk.get_bone_global_rest(hb).basis.orthonormalized()
	return ab.orthonormalized() * (pose * rst.inverse()) * ab.orthonormalized().inverse()


## Pose global del hueso `i` en el instante `t` de la animación `an` (los huesos sin pista usan su pose de reposo).
static func _anim_global(sk: Skeleton3D, an: Animation, i: int, t: float) -> Transform3D:
	var rest := sk.get_bone_rest(i)
	var pos := rest.origin
	var rot := rest.basis.get_rotation_quaternion()
	var scl := rest.basis.get_scale()
	if an != null:
		var bname := sk.get_bone_name(i)
		for k in an.get_track_count():
			var path := String(an.track_get_path(k))
			if path.get_slice(":", 1) != bname:
				continue
			match an.track_get_type(k):
				Animation.TYPE_POSITION_3D:
					pos = an.position_track_interpolate(k, t)
				Animation.TYPE_ROTATION_3D:
					rot = an.rotation_track_interpolate(k, t)
				Animation.TYPE_SCALE_3D:
					scl = an.scale_track_interpolate(k, t)
	var local := Transform3D(Basis(rot).scaled(scl), pos)
	var p := sk.get_bone_parent(i)
	return local if p < 0 else _anim_global(sk, an, p, t) * local


## Datos medidos una vez por modelo: factor de escala, cabeza, hombros, caderas, marco de las manos.
static func info(model: String) -> Dictionary:
	if _info.has(model):
		return _info[model]
	_hook()
	var n := scene(model).instantiate()
	var sk := _find_skel(n)
	var a := _skel_to_scene(sk)
	var ab := a.basis
	var body := _body_of(sk, model)
	var arr := body.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var top := -1e9
	for v in vs:
		top = maxf(top, (a * v).y)
	var d := {}
	d["top"] = top
	d["norm"] = BODY_HEIGHT / top
	var rest := func(bone: String) -> Transform3D:
		return a * sk.get_bone_global_rest(sk.find_bone(bone))
	d["head_y"] = rest.call(BONE.head).origin.y
	d["hips_y"] = rest.call(BONE.hips).origin.y
	d["torso_y"] = rest.call(BONE.torso).origin.y
	d["shoulder_l"] = rest.call(BONE.arm_l).origin
	d["shoulder_r"] = rest.call(BONE.arm_r).origin
	d["a"] = a
	d["hips_rest"] = rest.call(BONE.hips)
	# Manos: el origen del marco es el centro de la palma (la muñeca más PALM hacia fuera del antebrazo)
	for side in ["r", "l"]:
		var w: Transform3D = rest.call(BONE["hand_" + side])
		var e: Transform3D = rest.call(BONE["elbow_" + side])
		d["hand_rest_" + side] = w
		d["hand_" + side] = w.origin + (w.origin - e.origin).normalized() * PALM
	d["hand"] = d["hand_r"]
	d["hand_rest"] = d["hand_rest_r"]
	# Cabeza: vértices por encima del hueso de la cabeza
	var hy: float = d["head_y"]
	var minz := 1e9
	var maxz := -1e9
	var maxx := 0.0
	for v in vs:
		var g := a * v
		if g.y > hy:
			minz = minf(minz, g.z)
			maxz = maxf(maxz, g.z)
			maxx = maxf(maxx, absf(g.x))
	d["head_cz"] = (minz + maxz) * 0.5
	d["head_rx"] = maxx
	d["head_rz"] = (maxz - minz) * 0.5
	# Torso: profundidad y anchura a la altura del pecho (sin los brazos)
	var cy: float = (float(d["torso_y"]) + float(d["shoulder_l"].y)) * 0.5
	var tz0 := 1e9
	var tz1 := -1e9
	var tx := 0.0
	var xmax: float = absf(float(d["shoulder_l"].x)) * 0.95
	for v in vs:
		var g2 := a * v
		if absf(g2.y - cy) < 0.12 and absf(g2.x) < xmax:
			tz0 = minf(tz0, g2.z)
			tz1 = maxf(tz1, g2.z)
			tx = maxf(tx, absf(g2.x))
	d["chest_z0"] = tz0
	d["chest_z1"] = tz1
	d["chest_rx"] = tx
	# Las armas se definen en coordenadas "de la pose de reposo con arma": el marco de cada mano es la inversa del giro de
	# esa mano entre la pose de reposo del esqueleto y una animación de referencia. Hay una familia por tipo de agarre
	# (espada/lanza/bastón, arma de fuego/arco y herramienta de trabajo), porque la mano gira mucho entre ellas.
	var fr := {}
	var frl := {}
	for fam in FAMILY_ANIM:
		fr[fam] = _hand_turn(sk, ab, BONE.hand_r, FAMILY_ANIM[fam]).inverse()
		frl[fam] = _hand_turn(sk, ab, BONE.hand_l, FAMILY_ANIM[fam]).inverse()
	d["fb_r"] = fr
	d["fb_l"] = frl
	n.free()
	_info[model] = d
	return d


# ---------------------------------------------------------------- Primitivas

## Primitiva normalizada a una caja de lado 1 centrada en el origen.
static func _unit_prim(shape: String) -> Array:
	if _prims.has(shape):
		return _prims[shape]
	var m: PrimitiveMesh
	match shape:
		"box":
			m = BoxMesh.new()
		"cyl":
			var c := CylinderMesh.new()
			c.radial_segments = 14
			c.rings = 1
			m = c
		"cone":
			var c2 := CylinderMesh.new()
			c2.top_radius = 0.0
			c2.radial_segments = 12
			c2.rings = 1
			m = c2
		"hemi":
			var s := SphereMesh.new()
			s.radius = 1.0
			s.height = 1.0
			s.is_hemisphere = true
			s.radial_segments = 16
			s.rings = 6
			m = s
		_:
			var s2 := SphereMesh.new()
			s2.radial_segments = 14
			s2.rings = 8
			m = s2
	var arr := m.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	for v in vs:
		lo = lo.min(v)
		hi = hi.max(v)
	var sz := (hi - lo).max(Vector3(1e-4, 1e-4, 1e-4))
	var ctr := (hi + lo) * 0.5
	var out_v := PackedVector3Array()
	for v in vs:
		out_v.append((v - ctr) / sz)
	var res := [out_v, arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX], sz]
	_prims[shape] = res
	return res


## Acumulador de geometría en el espacio del esqueleto (el de la malla con piel).
class Acc:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	var width := 4
	var skin: Skin
	var sk: Skeleton3D
	var a_inv: Transform3D     # escena -> esqueleto

	func bind_index(bone: String) -> int:
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) == bone:
				return i
		var bi := sk.find_bone(bone)
		skin.add_named_bind(bone, sk.get_bone_global_rest(bi).affine_inverse())
		return skin.get_bind_count() - 1

	## Añade vértices ya en el espacio del esqueleto, unidos rígidamente a un hueso.
	func add(vs: PackedVector3Array, ns: PackedVector3Array, ix: PackedInt32Array, uvs: PackedVector2Array,
			cols: PackedColorArray, bone: String, double_sided: bool = false) -> void:
		var base := v.size()
		var bi := bind_index(bone)
		v.append_array(vs)
		n.append_array(ns)
		uv.append_array(uvs)
		col.append_array(cols)
		for i in vs.size():
			for k in width:
				bones.append(bi if k == 0 else 0)
				weights.append(1.0 if k == 0 else 0.0)
		for i in ix:
			idx.append(base + i)
		if double_sided:
			var j := 0
			while j + 2 < ix.size():
				idx.append(base + ix[j])
				idx.append(base + ix[j + 2])
				idx.append(base + ix[j + 1])
				j += 3

	## Primitiva con transformación en el espacio de la escena (sin normalizar) y color sRGB.
	func add_prim(shape: String, xf: Transform3D, size: Vector3, color: Color, a: float, bone: String,
			double_sided: bool = false) -> void:
		var pr := CharacterLibrary._unit_prim(shape)
		var pv: PackedVector3Array = pr[0]
		var pn: PackedVector3Array = pr[1]
		var pi: PackedInt32Array = pr[2]
		var full := Transform3D(xf.basis * Basis.from_scale(size), xf.origin)
		var to_skel := a_inv * full
		var nb := to_skel.basis.inverse().transposed()
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		var c := Color(color.srgb_to_linear(), a)
		for i in pv.size():
			vs.append(to_skel * pv[i])
			ns.append((nb * pn[i]).normalized())
			uvs.append(Vector2.ZERO)
			cols.append(c)
		add(vs, ns, pi, uvs, cols, bone, double_sided)

	## Malla ya construida (arma procedural, color lineal por vértice) con transformación escena -> escena.
	func add_mesh(mesh: ArrayMesh, xf: Transform3D, bone: String, metal_pred: bool = true) -> void:
		if mesh.get_surface_count() == 0:
			return
		var arr := mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var pc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var uv2 := PackedVector2Array()
		if arr[Mesh.ARRAY_TEX_UV2] != null:
			uv2 = arr[Mesh.ARRAY_TEX_UV2]
		var pi := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			pi = arr[Mesh.ARRAY_INDEX]
		if pi.is_empty():
			pi = PackedInt32Array(range(pv.size()))
		var to_skel := a_inv * xf
		var nb := to_skel.basis.inverse().transposed()
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		for i in pv.size():
			vs.append(to_skel * pv[i])
			ns.append((nb * pn[i]).normalized())
			uvs.append(Vector2.ZERO)
			var cc := pc[i] if i < pc.size() else Color(0.5, 0.5, 0.5)
			var metal := metal_pred and cc.s < 0.3 and cc.v > 0.3
			var alpha := CharacterLibrary.METAL if metal else CharacterLibrary.FLAT
			if i < uv2.size() and uv2[i].x < -0.5:
				alpha = CharacterLibrary.GLOW
			cols.append(Color(cc.r, cc.g, cc.b, alpha))
		add(vs, ns, pi, uvs, cols, bone)


# ---------------------------------------------------------------- Horneado de la malla

## Escala de las armas procedurales (pensadas para 1,7 m) al modelo sin normalizar (el actor lo escala por `norm`).
static func weapon_k(model: String) -> float:
	return WEAPON_SCALE / float(info(model)["norm"])


## Marco de la mano (espacio de la escena): lleva las coordenadas de herramientas del esquema antiguo (origen en la mano).
static func hand_frame(model: String, left: bool = false, fam: String = "arm") -> Transform3D:
	var d := info(model)
	var k := weapon_k(model)
	var fb: Basis = d["fb_l" if left else "fb_r"][fam]
	return Transform3D(fb * Basis.from_scale(Vector3(k, k, k)), d["hand_l" if left else "hand_r"])


## Armas largas: eje de la asta en coordenadas antiguas y inclinación hacia delante (grados) en reposo.
const POLE := {
	"lancero": [Vector3(0, 1.8, 1.25), 8.0], "piquero": [Vector3(0, 2.8, 2.2), 10.0],
	"jinete": [Vector3(0, 0.35, 2.6), 62.0], "caballero": [Vector3(0, 0.45, 2.95), 62.0],
	"garrotero": [Vector3(0, 0.69, 0.36), 22.0],
	"chaman": [Vector3(0, 1.9, 0.18), 4.0], "monje": [Vector3(0, 2.05, 0.18), 4.0],
	"misionero": [Vector3(0, 2.0, 0.18), 4.0], "guia": [Vector3(0, 2.0, 0.18), 4.0],
}


## Igual para las armas procedurales, cuyo origen era el hombro del brazo antiguo.
static func weapon_xf(model: String, kind: String = "", left: bool = false, fam: String = "arm") -> Transform3D:
	var xf := hand_frame(model, left, fam)
	if POLE.has(kind) and not left:
		var d := info(model)
		var fb: Basis = d["fb_r"][fam]
		var axis_old: Vector3 = POLE[kind][0]
		var cur := (fb * axis_old).normalized()
		var want := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(float(POLE[kind][1])))
		var target := (fb * want).normalized()   # el eje deseado en reposo (fb = inversa del giro de la mano)
		var q := Quaternion(cur, target)
		xf.basis = Basis(q) * xf.basis
	return xf * Transform3D(Basis.IDENTITY, -UnitParts.HAND)


static func baked(u) -> Dictionary:
	var sp := spec_of(u)
	var model: String = sp.model
	var key := "%s:%d:%s" % [u.kind, u.team, model]   # la piel (variante) solo cambia el atlas
	if _baked.has(key):
		return _baked[key]
	var res := _bake(u, sp)
	_baked[key] = res
	return res


## Malla completa y malla ligera (LOD1 del GLB) que comparten el mismo Skin.
static func _bake(u, sp: Dictionary) -> Dictionary:
	var model: String = sp.model
	var d := info(model)
	var n := scene(model).instantiate()
	var sk := _find_skel(n)
	var a := _skel_to_scene(sk)
	var body := _body_of(sk, model)
	var skin: Skin = body.skin.duplicate()
	var full := _build_mesh(u, sp, d, sk, a, body, skin, false)
	var lite := _build_mesh(u, sp, d, sk, a, _body_of(sk, model, true), skin, true)
	n.free()
	return {"mesh": full, "lod": lite, "skin": skin}


static func _build_mesh(u, sp: Dictionary, d: Dictionary, sk: Skeleton3D, a: Transform3D, src: MeshInstance3D,
		skin: Skin, _lite: bool) -> ArrayMesh:
	var arr := src.mesh.surface_get_arrays(0)
	var acc := Acc.new()
	acc.sk = sk
	acc.skin = skin
	acc.a_inv = a.affine_inverse()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	acc.width = int(float((arr[Mesh.ARRAY_BONES] as PackedInt32Array).size()) / float(vs.size()))
	acc.v = vs.duplicate()
	acc.n = (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	acc.uv = (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate()
	acc.bones = (arr[Mesh.ARRAY_BONES] as PackedInt32Array).duplicate()
	acc.weights = (arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).duplicate()
	acc.idx = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	if src.skin != null and src.skin != skin:
		# La malla ligera tiene su propio Skin: se reasignan los índices de hueso por nombre.
		var remap := {}
		for i in src.skin.get_bind_count():
			remap[i] = acc.bind_index(String(src.skin.get_bind_name(i)))
		for i in acc.bones.size():
			acc.bones[i] = remap.get(acc.bones[i], 0)
	for i in vs.size():
		acc.col.append(Color(1, 1, 1, 1))
	_add_gear(acc, u, sp, d, a)
	# Malla final
	var out_arr := []
	out_arr.resize(Mesh.ARRAY_MAX)
	out_arr[Mesh.ARRAY_VERTEX] = acc.v
	out_arr[Mesh.ARRAY_NORMAL] = acc.n
	out_arr[Mesh.ARRAY_TEX_UV] = acc.uv
	out_arr[Mesh.ARRAY_COLOR] = acc.col
	out_arr[Mesh.ARRAY_BONES] = acc.bones
	out_arr[Mesh.ARRAY_WEIGHTS] = acc.weights
	out_arr[Mesh.ARRAY_INDEX] = acc.idx
	var mesh := ArrayMesh.new()
	var flags := 0
	if acc.width == 8:
		flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr, [], {}, flags)
	return mesh


# ---------------------------------------------------------------- Equipo: casco, capa del equipo y arma

static func _add_gear(acc: Acc, u, sp: Dictionary, d: Dictionary, a: Transform3D) -> void:
	# El color del equipo va en la ropa (máscara del atlas, ver character.gdshader); aquí solo casco y arma.
	var team: Color = Materials.team_color(u.team)
	# Casco o sombrero
	_add_hat(acc, String(sp.hat), d, team)
	match String(u.kind):
		"androide": _add_android(acc, d, a, team)
		"oraculo": _add_circuits(acc, d, a, team)
		"operador", "dron": _add_tech_vest(acc, d, team)
	# Arma procedural
	if sp.weapon == "proc":
		var wm := UnitParts.weapon_mesh(u)
		if wm != null:
			acc.add_mesh(wm, weapon_xf(sp.model, String(u.kind), false, family_of(u)), BONE.hand_r)
	if sp.left:
		var lm := UnitParts.item_left_mesh(u)
		if lm != null:
			acc.add_mesh(lm, weapon_xf(sp.model, String(u.kind), true, family_of(u)), BONE.hand_l)


static func _add_hat(acc: Acc, hat: String, d: Dictionary, team: Color) -> void:
	if hat == "none":
		return
	var top: float = d["top"]
	var hy: float = d["head_y"]
	var rx: float = d["head_rx"]
	var rz: float = d["head_rz"]
	var cz: float = d["head_cz"]
	var hh := top - hy                    # altura de la cabeza
	var base_y := top - hh * 0.5
	var steel := Color(0.62, 0.64, 0.68)
	var dome := func(col: Color, a: float, grow: float, frac: float, off_z: float = 0.0) -> void:
		var by := top - hh * frac
		acc.add_prim("hemi", Transform3D(Basis.IDENTITY, Vector3(0, (by + top + 0.03 * grow) * 0.5, cz + off_z)),
			Vector3(rx * 2.0 * grow, top + 0.03 * grow - by, rz * 2.0 * grow), col, a, BONE.head)
	match hat:
		"cap":
			dome.call(Color(0.42, 0.3, 0.18), FLAT, 1.03, 0.42)
		"bronze":
			dome.call(Color(0.72, 0.5, 0.2), METAL, 1.04, 0.55)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, base_y + hh * 0.05, cz + rz * 1.02)),
				Vector3(0.05, hh * 0.35, 0.03), Color(0.72, 0.5, 0.2), METAL, BONE.head)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.05, cz)),
				Vector3(0.05, 0.14, rz * 1.6), team, FLAT, BONE.head)
		"helm":
			dome.call(steel, METAL, 1.04, 0.62)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, base_y - hh * 0.05, cz + rz * 1.08)),
				Vector3(0.05, hh * 0.45, 0.03), steel, METAL, BONE.head)
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.62, cz)),
				Vector3(rx * 2.1, 0.03, rz * 2.0), steel.darkened(0.15), METAL, BONE.head)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.06, cz - 0.02)),
				Vector3(0.06, 0.12, rz * 1.3), team, FLAT, BONE.head)
		"morion":
			dome.call(Color(0.5, 0.5, 0.54), METAL, 1.04, 0.58)
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.58, cz)),
				Vector3(rx * 2.4, 0.025, rz * 2.3), Color(0.48, 0.48, 0.52), METAL, BONE.head)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.05, cz)),
				Vector3(0.035, 0.11, rz * 1.9), Color(0.55, 0.55, 0.58), METAL, BONE.head)
		"shako":
			var sh := hh * 0.78
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.42 + sh * 0.5, cz)),
				Vector3(rx * 1.6, sh, rz * 1.5), Color(0.12, 0.12, 0.2), FLAT, BONE.head)
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.42 + sh + 0.01, cz)),
				Vector3(rx * 1.75, 0.03, rz * 1.65), Color(0.7, 0.55, 0.2), METAL, BONE.head)
			acc.add_prim("sph", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.42 + sh + 0.09, cz)),
				Vector3(0.12, 0.14, 0.12), team, FLAT, BONE.head)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.4 + sh * 0.35, cz + rz * 0.95)),
				Vector3(0.1, 0.1, 0.03), Color(0.85, 0.7, 0.25), METAL, BONE.head)
		"helmet":
			dome.call(Color(0.3, 0.36, 0.21), FLAT, 1.06, 0.6)
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.6, cz)),
				Vector3(rx * 2.25, 0.025, rz * 2.15), Color(0.27, 0.32, 0.19), FLAT, BONE.head)
		"visor":
			dome.call(Color(0.2, 0.23, 0.28), FLAT, 1.08, 0.6)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.55, cz + rz * 1.04)),
				Vector3(rx * 2.05, hh * 0.17, 0.05), CYAN, GLOW, BONE.head)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.035, cz)),
				Vector3(0.07, 0.05, rz * 1.7), team, FLAT, BONE.head)
			for sx in [-1.0, 1.0]:
				_bx(acc, Vector3(sx * rx * 1.08, top - hh * 0.55, cz), Vector3(0.045, hh * 0.3, rz), team, FLAT, BONE.head)
		"headset":
			dome.call(team, FLAT, 1.05, 0.4)
			for sx in [-1.0, 1.0]:
				_bx(acc, Vector3(sx * rx * 1.08, top - hh * 0.55, cz), Vector3(0.05, hh * 0.34, rz * 0.8), GRAPHITE, FLAT, BONE.head)
			_bx(acc, Vector3(0, top - hh * 0.5, cz + rz * 1.02), Vector3(rx * 1.7, hh * 0.14, 0.035), CYAN, GLOW, BONE.head)
		"comm":
			_bx(acc, Vector3(rx * 1.04, top - hh * 0.55, cz), Vector3(0.04, 0.09, 0.07), CERAMIC, FLAT, BONE.head)
			_ball(acc, Vector3(rx * 1.1, top - hh * 0.55, cz), Vector3(0.035, 0.035, 0.035), CYAN, GLOW, BONE.head)
		"android":
			acc.add_prim("sph", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.47, cz)),
				Vector3(rx * 2.3, hh * 1.14, rz * 2.3), CERAMIC, FLAT, BONE.head)
			_bx(acc, Vector3(0, top - hh * 0.5, cz + rz * 1.08), Vector3(rx * 1.7, hh * 0.2, 0.07), GRAPHITE, METAL, BONE.head)
			_bx(acc, Vector3(0, top - hh * 0.5, cz + rz * 1.13), Vector3(rx * 1.5, hh * 0.09, 0.05), CYAN, GLOW, BONE.head)
			_bx(acc, Vector3(0, top + 0.02, cz), Vector3(0.05, 0.06, rz * 1.5), team, FLAT, BONE.head)
			for sx in [-1.0, 1.0]:
				_ball(acc, Vector3(sx * rx * 1.13, top - hh * 0.52, cz), Vector3(0.05, 0.1, 0.1), team, FLAT, BONE.head)
		"oracle":
			for i in 14:
				var an := TAU * float(i) / 14.0
				_ball(acc, Vector3(cos(an) * rx * 1.6, top + 0.07 + 0.035 * float(i % 2), cz + sin(an) * rz * 1.6),
					Vector3(0.035, 0.05, 0.035), LEAF_GOLD, GLOW, BONE.head)
			_ball(acc, Vector3(0, top - hh * 0.3, cz + rz * 1.02), Vector3(0.035, 0.035, 0.025), CYAN, GLOW, BONE.head)
		"helmet2":
			dome.call(Color(0.2, 0.24, 0.18), FLAT, 1.06, 0.52)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.5, cz + rz * 0.9)),
				Vector3(rx * 1.5, 0.05, rz * 0.5), Color(0.15, 0.17, 0.13), FLAT, BONE.head)


# ---------------------------------------------------------------- Equipo de las épocas Digital e IA

const CYAN := Color(0.3, 0.95, 1.0)
const CERAMIC := Color(0.9, 0.92, 0.94)
const GRAPHITE := Color(0.14, 0.16, 0.2)
const LEAF_GOLD := Color(0.75, 0.95, 0.35)


## Caja alineada con los ejes, unida a un hueso (coordenadas de la escena).
static func _bx(acc: Acc, pos: Vector3, size: Vector3, col: Color, a: float, bone: String, tilt: Vector3 = Vector3.ZERO) -> void:
	acc.add_prim("box", Transform3D(Basis.from_euler(tilt), pos), size, col, a, bone)


static func _ball(acc: Acc, pos: Vector3, size: Vector3, col: Color, a: float, bone: String) -> void:
	acc.add_prim("sph", Transform3D(Basis.IDENTITY, pos), size, col, a, bone)


static func _rest_of(acc: Acc, a: Transform3D, bone: String) -> Vector3:
	return (a * acc.sk.get_bone_global_rest(acc.sk.find_bone(bone))).origin


## Chaleco ligero con placa del equipo y piloto cian (operador y piloto de drones).
static func _add_tech_vest(acc: Acc, d: Dictionary, team: Color) -> void:
	var z: float = d["chest_z1"]
	var y: float = (float(d["torso_y"]) + float(d["shoulder_l"].y)) * 0.5
	var rx: float = d["chest_rx"]
	_bx(acc, Vector3(0, y, z + 0.005), Vector3(rx * 1.5, 0.22, 0.05), GRAPHITE, FLAT, BONE.chest)
	_bx(acc, Vector3(0, y + 0.04, z + 0.035), Vector3(rx * 0.8, 0.09, 0.02), team, FLAT, BONE.chest)
	_bx(acc, Vector3(0, y - 0.06, z + 0.035), Vector3(rx * 1.1, 0.014, 0.02), CYAN, GLOW, BONE.chest)
	_bx(acc, Vector3(0, y, float(d["chest_z0"]) - 0.07), Vector3(rx * 1.5, 0.28, 0.14), GRAPHITE.lightened(0.1), FLAT, BONE.chest)
	_bx(acc, Vector3(rx * 0.55, y + 0.3, float(d["chest_z0"]) - 0.09), Vector3(0.012, 0.3, 0.012), GRAPHITE, FLAT, BONE.chest)


## Carcasa del androide: cabeza cerámica con visor, peto del equipo, núcleo luminoso y juntas oscuras.
static func _add_android(acc: Acc, d: Dictionary, a: Transform3D, team: Color) -> void:
	var z: float = d["chest_z1"]
	var y: float = (float(d["torso_y"]) + float(d["shoulder_l"].y)) * 0.5
	var rx: float = d["chest_rx"]
	_bx(acc, Vector3(0, y + 0.04, z + 0.0), Vector3(rx * 1.7, 0.24, 0.07), team, FLAT, BONE.chest)
	_ball(acc, Vector3(0, y + 0.04, z + 0.045), Vector3(0.09, 0.09, 0.05), CYAN, GLOW, BONE.chest)
	_bx(acc, Vector3(0, y - 0.13, z - 0.01), Vector3(rx * 1.0, 0.07, 0.05), GRAPHITE, METAL, BONE.torso)
	_bx(acc, Vector3(0, y + 0.02, float(d["chest_z0"]) - 0.03), Vector3(rx * 1.3, 0.3, 0.1), CERAMIC, FLAT, BONE.chest)
	_bx(acc, Vector3(0, y + 0.02, float(d["chest_z0"]) - 0.085), Vector3(0.03, 0.26, 0.01), CYAN, GLOW, BONE.chest)
	var hips := _rest_of(acc, a, BONE.hips)
	_bx(acc, hips + Vector3(0, 0.02, 0.0), Vector3(rx * 1.75, 0.1, 0.24), GRAPHITE, METAL, BONE.hips)
	for side in ["l", "r"]:
		var sh := _rest_of(acc, a, BONE["arm_" + side])
		var el := _rest_of(acc, a, BONE["elbow_" + side])
		var th := _rest_of(acc, a, BONE["thigh_" + side])
		var kn := _rest_of(acc, a, BONE["calf_" + side])
		var sx := signf(sh.x)
		_ball(acc, sh + Vector3(sx * 0.015, 0.02, 0), Vector3(0.17, 0.15, 0.17), team, FLAT, BONE["arm_" + side])
		_ball(acc, el, Vector3(0.11, 0.11, 0.11), GRAPHITE, METAL, BONE["elbow_" + side])
		_ball(acc, el + Vector3(sx * 0.04, 0, 0), Vector3(0.05, 0.05, 0.05), CYAN, GLOW, BONE["elbow_" + side])
		_ball(acc, kn + Vector3(0, 0, 0.03), Vector3(0.14, 0.14, 0.14), GRAPHITE, METAL, BONE["calf_" + side])
		_ball(acc, th.lerp(kn, 0.45) + Vector3(0, 0, 0.055), Vector3(0.12, 0.26, 0.08), CERAMIC, FLAT, BONE["thigh_" + side])
		_ball(acc, kn + Vector3(0, -0.22, 0.05), Vector3(0.11, 0.28, 0.08), CERAMIC, FLAT, BONE["calf_" + side])


## Circuitos como raíces que suben por la túnica del oráculo.
static func _add_circuits(acc: Acc, d: Dictionary, a: Transform3D, team: Color) -> void:
	var z: float = float(d["chest_z1"]) + 0.02
	var sy: float = float(d["shoulder_l"].y)
	var ty: float = d["torso_y"]
	var rx: float = d["chest_rx"]
	_bx(acc, Vector3(0, ty + 0.06, z), Vector3(0.028, 0.34, 0.02), LEAF_GOLD, GLOW, BONE.chest)
	for sx in [-1.0, 1.0]:
		_bx(acc, Vector3(sx * rx * 0.32, sy - 0.14, z), Vector3(0.018, 0.2, 0.02), LEAF_GOLD, GLOW, BONE.chest, Vector3(0, 0, -sx * 0.75))
		_bx(acc, Vector3(sx * rx * 0.25, ty + 0.02, z), Vector3(0.014, 0.14, 0.02), LEAF_GOLD, GLOW, BONE.torso, Vector3(0, 0, -sx * 1.0))
		_ball(acc, Vector3(sx * rx * 0.6, sy - 0.07, z), Vector3(0.045, 0.045, 0.03), CYAN, GLOW, BONE.chest)
		_bx(acc, Vector3(sx * rx * 0.9, sy + 0.03, z - 0.08), Vector3(0.09, 0.05, 0.2), team, FLAT, BONE.chest)
	_ball(acc, Vector3(0, sy - 0.08, z + 0.01), Vector3(0.08, 0.08, 0.04), LEAF_GOLD, GLOW, BONE.chest)
	# Estola y fajín del equipo
	for sx in [-1.0, 1.0]:
		_bx(acc, Vector3(sx * rx * 0.55, (sy + ty) * 0.5 - 0.04, z - 0.005), Vector3(0.065, 0.42, 0.03), team, FLAT, BONE.chest)
	var hips := _rest_of(acc, a, BONE.hips)
	_bx(acc, hips + Vector3(0, 0.08, 0.0), Vector3(rx * 2.15, 0.11, 0.34), team, FLAT, BONE.hips)
	_bx(acc, hips + Vector3(0, -0.2, 0.19), Vector3(0.14, 0.5, 0.025), team, FLAT, BONE.hips)


# ---------------------------------------------------------------- Materiales

## Material compartido por modelo, variante de piel, época y equipo (pocos: 6 x 8 x 2).
static func body_material(model: String, variant: String, tier: int, team: int, kind: String = "") -> ShaderMaterial:
	var look := kind if kind in ["androide", "oraculo", "mediador"] else ""
	var key := "b:%s:%s:%d:%d:%s" % [model, variant, tier, team, look]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/characters/character.gdshader")
	m.set_shader_parameter("albedo_tex", tex(model, variant))
	m.set_shader_parameter("team_mask", load("%s%s_mask.png" % [DIR, model]) as Texture2D)
	var tc := Materials.team_color(team).srgb_to_linear()
	m.set_shader_parameter("team_col", Vector3(tc.r, tc.g, tc.b))
	var et: Array = ERA_TINT[clampi(tier, 0, ERA_TINT.size() - 1)]
	m.set_shader_parameter("tint", et[0])
	m.set_shader_parameter("saturation", float(et[1]))
	m.set_shader_parameter("synth", 1.0 if look == "androide" else 0.0)
	m.set_shader_parameter("pale", 0.85 if look == "oraculo" else (0.55 if look == "mediador" else 0.0))
	_mats[key] = m
	return m
