class_name CharacterLibrary
extends RefCounted
## Biblioteca de personajes de las personas (fase G): modelos CC0 de Quaternius con esqueleto y animaciones
## (ver assets/CREDITOS.md). Cada FBX se carga una sola vez; por cada (unidad, equipo) se hornea una única malla
## con piel (cuerpo + adornos + casco + capa del equipo + arma), cacheada y compartida entre todas las instancias.
## Los materiales son compartidos por modelo y época. No toca la simulación: solo lee los datos de la unidad.

const DIR := "res://assets/characters/"
const BODY_HEIGHT := 1.7           ## altura de una persona (m) antes de la escala de vista
const OLD_TO_NEW := 1.62           ## escala de las armas procedurales (pensadas para 1,7 m) al personaje sin normalizar
const FLAT := 0.0                  ## COLOR.a: color plano mate
const METAL := 0.33                ## COLOR.a: color plano metálico

## Modelos: textura del cuerpo, textura y hueso del arma propia (si la tiene) y adornos que se funden en el cuerpo.
const MODELS := {
	"warrior": {"native": "Warrior_Sword", "pads": ["ShoulderPad_L", "ShoulderPad_R"]},
	"ranger": {"native": "Ranger_Bow", "pads": []},
	"wizard": {"native": "Wizard_Staff", "pads": []},
	"monk": {"native": "", "pads": []},
}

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
]

static var _scenes := {}     # nombre -> PackedScene
static var _info := {}       # nombre -> datos medidos del modelo
static var _baked := {}      # clave -> {mesh, skin}
static var _mats := {}       # clave -> material
static var _prims := {}      # primitivas unitarias normalizadas
static var _hooked := false
## Si es false se usan las figuras procedurales antiguas (solo para comparar el rendimiento en las pruebas).
static var enabled := true


static func release() -> void:
	_scenes.clear()
	_info.clear()
	_baked.clear()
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

## Qué modelo, arma, casco y adornos lleva una unidad humana.
static func spec_of(u) -> Dictionary:
	var t: int = u.epoch_tier
	var h := UnitParts.look_hash(u)
	var sp := {"model": "warrior", "weapon": "proc", "hat": "none", "mantle": "full", "drop": [], "tool": false}
	match String(u.kind):
		"aldeano":
			var female := h % 2 == 1
			sp.model = "ranger" if female else "monk"
			sp.weapon = "none"
			sp.mantle = "yoke"
			sp.drop = ["Pouch"]
			sp.tool = true
			if t >= 5:
				sp.hat = "cap"
		"garrotero": sp.hat = "none"
		"hondero": sp.model = "ranger"
		"lancero": sp.hat = "bronze"
		"arquero":
			sp.model = "ranger"
			sp.weapon = "native"
			sp.hat = "cap"
		"espadachin":
			sp.weapon = "native"
			sp.hat = "helm"
		"jinete":
			sp.weapon = "proc"
			sp.hat = "helm"
		"caballero":
			sp.weapon = "proc"
			sp.hat = "helm"
		"ballestero": sp.hat = "cap"
		"rodelero":
			sp.weapon = "native"
			sp.hat = "morion"
		"piquero": sp.hat = "morion"
		"arcabucero": sp.hat = "morion"
		"coracero":
			sp.weapon = "native"
			sp.hat = "morion"
		"granadero": sp.hat = "shako"
		"fusilero": sp.hat = "shako"
		"husar":
			sp.weapon = "native"
			sp.hat = "shako"
		"soldado":
			sp.hat = "helmet"
		"ametrallador":
			sp.hat = "helmet"
		"antitanque": sp.hat = "helmet"
		"comando": sp.hat = "helmet2"
		"bazuca": sp.hat = "helmet2"
		"chaman":
			sp.model = "monk"
			sp.mantle = "cape"
		"monje":
			sp.model = "monk"
			sp.mantle = "cape"
		"sacerdote":
			sp.model = "monk"
			sp.mantle = "cape"
		"profeta":
			sp.model = "wizard"
			sp.weapon = "native"
			sp.mantle = "cape"
		"predicador":
			sp.model = "wizard"
			sp.weapon = "none"
			sp.mantle = "cape"
		"misionero":
			sp.model = "wizard"
			sp.mantle = "cape"
		"capellan":
			sp.model = "monk"
			sp.mantle = "cape"
		"guia":
			sp.model = "wizard"
			sp.mantle = "cape"
		_:
			sp.weapon = "none"
	# Sin armadura en las épocas primitivas
	if t <= 1 and sp.model == "warrior":
		sp.drop = sp.drop + ["ShoulderPad_L", "ShoulderPad_R"]
	return sp


## Todos los modelos necesarios están cargados (si falta alguno, se usa la figura procedural).
static func available(u) -> bool:
	var sp := spec_of(u)
	return scene(sp.model) != null


static func is_supported(u) -> bool:
	return enabled and u.cls != "siege" and not (u.cls == "cavalry" and u.epoch_tier >= 6)


# ---------------------------------------------------------------- Carga y medidas

static func scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load("%s%s.fbx" % [DIR, name]) as PackedScene
	return _scenes[name]


static func tex(name: String) -> Texture2D:
	return load("%stex/%s.png" % [DIR, name]) as Texture2D


## Transformación del esqueleto (Z arriba, centímetros) al espacio de la escena importada.
static func _skel_to_scene(sk: Skeleton3D) -> Transform3D:
	var t := sk.transform
	var p := sk.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _find_skel(n: Node) -> Skeleton3D:
	return n.find_child("Skeleton3D", true, false) as Skeleton3D


static func _body_of(sk: Skeleton3D) -> MeshInstance3D:
	for c in sk.get_children():
		if c is MeshInstance3D:
			return c
	return null


## Datos medidos una vez por modelo: factor de escala, cabeza, hombros, caderas, marco de la mano.
static func info(model: String) -> Dictionary:
	if _info.has(model):
		return _info[model]
	_hook()
	var n := scene(model).instantiate()
	var sk := _find_skel(n)
	var a := _skel_to_scene(sk)
	var ab := a.basis
	var body := _body_of(sk)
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
	d["head_y"] = rest.call("Head").origin.y
	d["hips_y"] = rest.call("Hips").origin.y
	d["torso_y"] = rest.call("Torso").origin.y
	d["shoulder_l"] = rest.call("UpperArm.L").origin
	d["shoulder_r"] = rest.call("UpperArm.R").origin
	d["hand"] = rest.call("Weapon.R").origin
	d["a"] = a
	d["hand_rest"] = rest.call("Weapon.R")
	d["hips_rest"] = rest.call("Hips")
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
	# Torso: profundidad y anchura a la altura del pecho
	var cy: float = (float(d["torso_y"]) + float(d["shoulder_l"].y)) * 0.5
	var tz0 := 1e9
	var tz1 := -1e9
	var tx := 0.0
	for v in vs:
		var g2 := a * v
		if absf(g2.y - cy) < 0.12 and absf(g2.x) < 0.55:
			tz0 = minf(tz0, g2.z)
			tz1 = maxf(tz1, g2.z)
			tx = maxf(tx, absf(g2.x))
	d["chest_z0"] = tz0
	d["chest_z1"] = tz1
	d["chest_rx"] = tx
	# Marco de la mano: el eje del arma propia (espada) apunta a lo largo de su hueso
	var wb := sk.find_bone("Warrior_Sword")
	if wb >= 0:
		var rb := ab.orthonormalized() * sk.get_bone_global_rest(wb).basis.orthonormalized()
		d["frame_basis"] = Basis(rb.x, rb.z, -rb.y)   # y viejo (arriba) -> eje de la hoja
	else:
		d["frame_basis"] = Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	# Giro de la mano en reposo con arma respecto a la pose T (para orientar lanzas y báculos)
	d["idle_rd"] = Basis.IDENTITY
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		var idle := ""
		for an in ap.get_animation_list():
			var nm := String(an).get_slice("|", 1)
			if nm == "Idle_Weapon" or (nm == "Idle" and idle == ""):
				idle = an
		if idle != "":
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			ap.play(idle)
			ap.advance(0.01)
			var hb := sk.find_bone("Weapon.R")
			var pose := sk.get_bone_global_pose(hb).basis.orthonormalized()
			var rst := sk.get_bone_global_rest(hb).basis.orthonormalized()
			var rot := ab.orthonormalized() * (pose * rst.inverse()) * ab.orthonormalized().inverse()
			d["idle_rd"] = rot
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
			cols.append(Color(cc.r, cc.g, cc.b, CharacterLibrary.METAL if metal else CharacterLibrary.FLAT))
		add(vs, ns, pi, uvs, cols, bone)


# ---------------------------------------------------------------- Horneado de la malla

## Marco de la mano (espacio de la escena): lleva las coordenadas de herramientas del esquema antiguo (origen en la mano).
static func hand_frame(model: String) -> Transform3D:
	var d := info(model)
	var k := OLD_TO_NEW
	var fb: Basis = d["frame_basis"]
	return Transform3D(fb * Basis.from_scale(Vector3(k, k, k)), d["hand"])


## Armas largas: eje de la asta en coordenadas antiguas y inclinación hacia delante (grados) en reposo.
const POLE := {
	"lancero": [Vector3(0, 1.8, 1.25), 8.0], "piquero": [Vector3(0, 2.8, 2.2), 10.0],
	"jinete": [Vector3(0, 0.35, 2.6), 62.0], "caballero": [Vector3(0, 0.45, 2.95), 62.0],
	"garrotero": [Vector3(0, 0.69, 0.36), 22.0],
	"chaman": [Vector3(0, 1.9, 0.18), 4.0], "monje": [Vector3(0, 2.05, 0.18), 4.0],
	"misionero": [Vector3(0, 2.0, 0.18), 4.0], "guia": [Vector3(0, 2.0, 0.18), 4.0],
}


## Igual para las armas procedurales, cuyo origen era el hombro del brazo antiguo.
static func weapon_xf(model: String, kind: String = "") -> Transform3D:
	var xf := hand_frame(model)
	if POLE.has(kind):
		var d := info(model)
		var fb: Basis = d["frame_basis"]
		var rd: Basis = d["idle_rd"]
		var axis_old: Vector3 = POLE[kind][0]
		var cur := (fb * axis_old).normalized()
		var want := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(float(POLE[kind][1])))
		var target := (rd.inverse() * want).normalized()
		var q := Quaternion(cur, target)
		xf.basis = Basis(q) * xf.basis
	return xf * Transform3D(Basis.IDENTITY, -UnitParts.HAND)


static func baked(u) -> Dictionary:
	var sp := spec_of(u)
	var model: String = sp.model
	var key := "%s:%d:%s" % [u.kind, u.team, model]
	if _baked.has(key):
		return _baked[key]
	var res := _bake(u, sp)
	_baked[key] = res
	return res


## Malla completa y malla ligera (sin los adornos de muchos triángulos: pelo, barba...) que comparten el mismo Skin.
static func _bake(u, sp: Dictionary) -> Dictionary:
	var model: String = sp.model
	var d := info(model)
	var n := scene(model).instantiate()
	var sk := _find_skel(n)
	var a := _skel_to_scene(sk)
	var body := _body_of(sk)
	var skin: Skin = body.skin.duplicate()
	var full := _build_mesh(u, sp, d, sk, a, body, skin, false)
	var lite := _build_mesh(u, sp, d, sk, a, body, skin, true)
	n.free()
	return {"mesh": full, "lod": lite, "skin": skin}


const HEAVY_TRIS := 600     ## los adornos con más triángulos se omiten en la malla ligera


static func _build_mesh(u, sp: Dictionary, d: Dictionary, sk: Skeleton3D, a: Transform3D, body: MeshInstance3D,
		skin: Skin, lite: bool) -> ArrayMesh:
	var model: String = sp.model
	var arr := body.mesh.surface_get_arrays(0)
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
	for i in vs.size():
		acc.col.append(Color(1, 1, 1, 1))
	# Adornos del propio atlas (hombreras, cara, bolsa, capa...) fundidos en el cuerpo
	var native: String = MODELS[model]["native"]
	var drop: Array = sp.drop
	for c in sk.get_children():
		if not (c is BoneAttachment3D) or c.get_child_count() == 0:
			continue
		if c.name == native or drop.has(String(c.name)):
			continue
		var mi := c.get_child(0) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m2 := mi.mesh.surface_get_arrays(0)
		if lite and (m2[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > HEAVY_TRIS * 3 / 2:
			continue
		var rest := sk.get_bone_global_rest(sk.find_bone((c as BoneAttachment3D).bone_name))
		var xf := a * rest * mi.transform
		var ax := acc.a_inv * xf
		var pv: PackedVector3Array = m2[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = m2[Mesh.ARRAY_NORMAL]
		var pu: PackedVector2Array = m2[Mesh.ARRAY_TEX_UV]
		var pi: PackedInt32Array = m2[Mesh.ARRAY_INDEX]
		var nb := ax.basis.inverse().transposed()
		var ov := PackedVector3Array()
		var on := PackedVector3Array()
		var oc := PackedColorArray()
		for i in pv.size():
			ov.append(ax * pv[i])
			on.append((nb * pn[i]).normalized())
			oc.append(Color(1, 1, 1, 1))
		acc.add(ov, on, pi, pu, oc, (c as BoneAttachment3D).bone_name)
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
	var team: Color = Materials.team_color(u.team)
	var team_dark := team.darkened(0.25)
	# Capa, tabardo y hombreras del color del equipo: se ven desde la cámara RTS (hombros y espalda)
	var sl: Vector3 = d["shoulder_l"]
	var sr: Vector3 = d["shoulder_r"]
	var sh_y: float = maxf(sl.y, sr.y)
	var half_w: float = maxf(absf(sl.x), absf(sr.x)) + 0.06
	var z0: float = d["chest_z0"]
	var z1: float = d["chest_z1"]
	var hips_y: float = d["hips_y"]
	var mantle: String = sp.mantle
	if mantle != "none":
		var yw: float = absf(sl.x) * 1.5
		acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, sh_y + 0.02, (z0 + z1) * 0.5)),
			Vector3(yw * 1.45, 0.1, (z1 - z0) + 0.12), team.lightened(0.05), FLAT, "Torso")
		if mantle == "full" or mantle == "cape":
			# Capa trasera: cuelga desde los hombros hasta la cintura (o las rodillas si es túnica)
			var bottom := hips_y - 0.3 if mantle == "full" else hips_y - 0.55
			var ch := sh_y - bottom
			acc.add_prim("box", Transform3D(Basis.from_euler(Vector3(0.1, 0, 0)), Vector3(0, bottom + ch * 0.5, z0 - 0.06)),
				Vector3(yw * 1.7, ch, 0.03), team.darkened(0.2), FLAT, "Torso", true)
		if mantle == "full":
			# Tabardo delantero, más estrecho que el pecho
			var tb := hips_y - 0.2
			var th := sh_y - 0.05 - tb
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, tb + th * 0.5, z1 + 0.035)),
				Vector3(maxf(yw * 0.9, 0.3), th, 0.03), team, FLAT, "Torso", true)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, hips_y + 0.02, (z0 + z1) * 0.5)),
				Vector3(yw * 1.7, 0.06, (z1 - z0) + 0.07), Color(0.25, 0.17, 0.1), FLAT, "Torso")
	# Casco o sombrero
	_add_hat(acc, String(sp.hat), d, team)
	# Arma procedural
	if sp.weapon == "proc":
		var wm := UnitParts.weapon_mesh(u)
		if wm != null:
			acc.add_mesh(wm, weapon_xf(sp.model, String(u.kind)), "Weapon.R")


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
			Vector3(rx * 2.0 * grow, top + 0.03 * grow - by, rz * 2.0 * grow), col, a, "Head")
	match hat:
		"cap":
			dome.call(Color(0.42, 0.3, 0.18), FLAT, 1.06, 0.42)
		"bronze":
			dome.call(Color(0.72, 0.5, 0.2), METAL, 1.08, 0.55)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, base_y + hh * 0.05, cz + rz * 1.02)),
				Vector3(0.05, hh * 0.35, 0.03), Color(0.72, 0.5, 0.2), METAL, "Head")
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.05, cz)),
				Vector3(0.05, 0.14, rz * 1.6), team, FLAT, "Head")
		"helm":
			dome.call(steel, METAL, 1.1, 0.62)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, base_y - hh * 0.05, cz + rz * 1.08)),
				Vector3(0.05, hh * 0.45, 0.03), steel, METAL, "Head")
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.62, cz)),
				Vector3(rx * 2.45, 0.035, rz * 2.45), steel.darkened(0.15), METAL, "Head")
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.06, cz - 0.02)),
				Vector3(0.06, 0.12, rz * 1.3), team, FLAT, "Head")
		"morion":
			dome.call(Color(0.5, 0.5, 0.54), METAL, 1.08, 0.58)
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.58, cz)),
				Vector3(rx * 3.1, 0.03, rz * 3.1), Color(0.48, 0.48, 0.52), METAL, "Head")
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top + 0.05, cz)),
				Vector3(0.035, 0.11, rz * 1.9), Color(0.55, 0.55, 0.58), METAL, "Head")
		"shako":
			var sh := hh * 0.78
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.42 + sh * 0.5, cz)),
				Vector3(rx * 1.85, sh, rz * 1.85), Color(0.12, 0.12, 0.2), FLAT, "Head")
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.42 + sh + 0.01, cz)),
				Vector3(rx * 2.05, 0.03, rz * 2.05), Color(0.7, 0.55, 0.2), METAL, "Head")
			acc.add_prim("sph", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.42 + sh + 0.09, cz)),
				Vector3(0.12, 0.14, 0.12), team, FLAT, "Head")
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.4 + sh * 0.35, cz + rz * 0.95)),
				Vector3(0.1, 0.1, 0.03), Color(0.85, 0.7, 0.25), METAL, "Head")
		"helmet":
			dome.call(Color(0.3, 0.36, 0.21), FLAT, 1.14, 0.6)
			acc.add_prim("cyl", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.6, cz)),
				Vector3(rx * 2.6, 0.03, rz * 2.6), Color(0.27, 0.32, 0.19), FLAT, "Head")
		"helmet2":
			dome.call(Color(0.2, 0.24, 0.18), FLAT, 1.12, 0.52)
			acc.add_prim("box", Transform3D(Basis.IDENTITY, Vector3(0, top - hh * 0.5, cz + rz * 0.9)),
				Vector3(rx * 1.5, 0.05, rz * 0.5), Color(0.15, 0.17, 0.13), FLAT, "Head")


# ---------------------------------------------------------------- Materiales

## Material compartido por modelo y época.
static func body_material(model: String, tier: int) -> ShaderMaterial:
	var key := "b:%s:%d" % [model, tier]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/view/characters/character.gdshader")
	m.set_shader_parameter("albedo_tex", tex(model))
	var et: Array = ERA_TINT[clampi(tier, 0, ERA_TINT.size() - 1)]
	m.set_shader_parameter("tint", et[0])
	m.set_shader_parameter("saturation", float(et[1]))
	_mats[key] = m
	return m


## Material del arma propia del modelo (atlas aparte).
static func weapon_material(model: String) -> StandardMaterial3D:
	var key := "w:" + model
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(model + "_weapon")
	m.roughness = 0.6
	m.metallic = 0.25
	_mats[key] = m
	return m
