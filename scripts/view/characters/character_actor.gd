class_name CharacterActor
extends RefCounted
## Instancia animada de una persona (o jinete): escena importada del personaje con la malla horneada compartida,
## un AnimationPlayer en modo manual (se avanza a menor frecuencia si la unidad está lejos o fuera de pantalla)
## y mezcla suave entre animaciones. Lee el estado de la unidad; nunca lo modifica.

const BLEND := 0.2
const NEAR_DIST := 42.0      ## por debajo: se anima cada fotograma
const MID_DIST := 95.0       ## por debajo: 10 Hz; más lejos, 4 Hz
const WALK_STRIDE := 1.7     ## metros por ciclo de la animación de andar (personaje de 1,7 m)
const RUN_STRIDE := 3.2
const LOD_DIST := 26.0       ## más lejos: malla ligera
const SHADOW_DIST := 60.0    ## más lejos: sin sombra propia

## Animaciones lógicas -> candidatas (se usa la primera que exista en la librería común, ver tools/characters/).
const PREFS := {
	"idle": ["idle"],
	"idle_arm": ["idle_arm", "idle"],
	"idle_gun": ["idle_gun", "idle_arm", "idle"],
	"walk": ["walk"],
	"walk_arm": ["walk_arm", "walk"],
	"walk_gun": ["walk_gun", "walk_arm", "walk"],
	"run": ["run"],
	"run_arm": ["run_arm", "run"],
	"run_gun": ["run_gun", "run_arm", "run"],
	"melee": ["melee", "punch"],
	"shoot": ["shoot", "aim", "punch"],
	"aim": ["aim", "shoot", "punch"],
	"thrust": ["melee", "thrust", "punch"],
	"cast": ["cast", "punch"],
	"punch": ["punch"],
	"pick": ["pick", "punch"],
	"death": ["death"],
}
const LOOPING := ["idle", "idle_arm", "idle_gun", "walk", "walk_arm", "walk_gun", "run", "run_arm", "run_gun", "punch", "pick"]

static var _names := {}   # modelo -> {lógica: nombre real}

var root: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var model := ""
var spec := {}
var norm := 1.0
var tool_mi: MeshInstance3D
var flash: MeshInstance3D
var bundle_mi: MeshInstance3D
var armed := false
var seated := false
var style := ""
var _cur := ""
var _acc := 0.0
var _last_attack := 0.0
var _tool_key := ""
var _bundle_key := ""
var _dead := false
var _in_attack := false
var _attack_t := 0.0
var _was_healing := false
var horse: HorseActor
var body_mi: MeshInstance3D
var _mesh_full: ArrayMesh
var _mesh_lod: ArrayMesh
var _lod := 0
var _shadows := true
var _hips_off := Vector3.ZERO


## Crea el personaje y lo añade a `parent` en el origen (pies en y = 0).
func build(u, parent: Node3D, sit: bool = false) -> void:
	spec = CharacterLibrary.spec_of(u)
	model = spec.model
	seated = sit
	style = UnitModel.style_of(u)
	var d := CharacterLibrary.info(model)
	norm = d["norm"]
	if sit:
		horse = HorseActor.new()
		horse.build(u, parent)
		var hr: Transform3D = d["hips_rest"]
		_hips_off = hr.origin * norm
	var n := CharacterLibrary.scene(model).instantiate() as Node3D
	n.scale = Vector3.ONE * norm
	skel = n.find_child("Skeleton3D", true, false) as Skeleton3D
	var body := CharacterLibrary._body_of(skel, model)
	var lod_node := CharacterLibrary._body_of(skel, model, true)
	if lod_node != null:
		skel.remove_child(lod_node)
		lod_node.free()
	var bk := CharacterLibrary.baked(u)
	body.mesh = bk.mesh
	body.skin = bk.skin
	body_mi = body
	_mesh_full = bk.mesh
	_mesh_lod = bk.lod
	body.material_override = CharacterLibrary.body_material(model, String(spec.variant), u.epoch_tier, u.team, u.kind)
	armed = spec.weapon != "none"
	root = n
	parent.add_child(n)
	# Herramienta del aldeano, fogonazo del arma de fuego y bulto de carga
	var hand_rest: Transform3D = d["hand_rest_r"]
	var inv := hand_rest.affine_inverse()
	if spec.tool:
		tool_mi = _attach(CharacterLibrary.BONE.hand_r, inv * CharacterLibrary.hand_frame(model, false, "work"))
		tool_mi.material_override = Materials.vertex()
		tool_mi.visible = false
	# Fogonazo solo en armas de fuego: ni la honda ni la ballesta escupen fuego.
	if style == "gun" and u.kind != "ballestero":
		flash = _attach(CharacterLibrary.BONE.hand_r, inv * CharacterLibrary.hand_frame(model, false, "gun") * Transform3D(Basis.IDENTITY, UnitParts.muzzle_of(u.kind) - UnitParts.HAND))
		flash.mesh = UnitParts.flash_mesh()
		flash.material_override = Materials.unlit(Color(0.45, 0.95, 1.0) if u.epoch_tier >= 8 else Color(1.0, 0.85, 0.4))
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.visible = false
	if u.cls == "villager":
		var a: Transform3D = d["a"]
		var tr: Transform3D = a * skel.get_bone_global_rest(skel.find_bone(CharacterLibrary.BONE.chest))
		var bk_s := CharacterLibrary.weapon_k(model)
		var bx := Transform3D(Basis.from_scale(Vector3.ONE * bk_s), Vector3(0, d["torso_y"] + 0.05, float(d["chest_z0"]) - 0.22 * bk_s / 1.6))
		bundle_mi = _attach(CharacterLibrary.BONE.chest, tr.affine_inverse() * bx)
		bundle_mi.material_override = Materials.vertex()
		bundle_mi.visible = false
		bundle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player = CharacterLibrary.make_player(n)
	player.playback_default_blend_time = BLEND
	_prepare_names()
	_acc = float(UnitParts.look_hash(u) % 97) * 0.001
	_play(_idle_key(), 1.0, float(UnitParts.look_hash(u) % 100) * 0.01)


func _attach(bone: String, local: Transform3D) -> MeshInstance3D:
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.transform = local
	att.add_child(mi)
	return mi


func _prepare_names() -> void:
	if not _names.has(model):
		var map := {}
		var avail := {}
		for a in player.get_animation_list():
			avail[String(a)] = a
		for k in PREFS:
			for cand in PREFS[k]:
				if avail.has(cand):
					map[k] = avail[cand]
					break
		for k in LOOPING:
			if map.has(k):
				(player.get_animation(map[k]) as Animation).loop_mode = Animation.LOOP_LINEAR
		_names[model] = map
	# Un esqueleto distinto por instancia, pero las animaciones (recursos) se comparten entre todas.


static func release() -> void:
	_names.clear()


func _play(key: String, speed: float, from: float = -1.0) -> void:
	var map: Dictionary = _names[model]
	var real: String = map.get(key, map.get("idle", ""))
	if real == "":
		return
	if _cur == key and player.is_playing():
		player.speed_scale = speed
		return
	_cur = key
	player.play(real, BLEND if from < 0.0 else 0.0, speed)
	if from >= 0.0:
		var an := player.get_animation(real)
		player.seek(fmod(from, 1.0) * an.length, true)


## Pone la pose de montar: las piernas abiertas hacia delante (se reaplica tras cada avance de la animación).
## Se gira en el espacio del esqueleto (el personaje mira a +Z), así no depende de los ejes locales de cada hueso.
func _sit_pose() -> void:
	for side in ["l", "r"]:
		var sgn := 1.0 if side == "l" else -1.0
		var up := skel.find_bone(CharacterLibrary.BONE["thigh_" + side])
		var lo := skel.find_bone(CharacterLibrary.BONE["calf_" + side])
		var up_rest := skel.get_bone_global_rest(up).basis.orthonormalized()
		var want_up := Basis(Quaternion(Vector3.RIGHT, -1.35)) * Basis(Quaternion(Vector3.FORWARD, sgn * 0.25)) * up_rest
		var par := skel.get_bone_parent(up)
		var par_g := CharacterLibrary.global_pose(skel, par).basis.orthonormalized()
		skel.set_bone_pose_rotation(up, (par_g.inverse() * want_up).get_rotation_quaternion())
		var want_lo := Basis(Quaternion(Vector3.RIGHT, 1.1)) * want_up * (up_rest.inverse() * skel.get_bone_global_rest(lo).basis.orthonormalized())
		skel.set_bone_pose_rotation(lo, (want_up.inverse() * want_lo).get_rotation_quaternion())


# ---------------------------------------------------------------- Animación

## Animación de reposo: sin arma, con arma blanca/bastón o con arma de fuego/arco.
func _idle_key() -> String:
	if not armed:
		return "idle"
	return "idle_gun" if CharacterLibrary.family_of_style(style) else "idle_arm"


## Animación de marcha: con arma el brazo va quieto (empuñándola), según el tipo de agarre.
func _move_key(run: bool) -> String:
	var base := "run" if run else "walk"
	if not armed:
		return base
	return base + ("_gun" if CharacterLibrary.family_of_style(style) else "_arm")


## Animación de ataque según el estilo de la unidad: [clave lógica, velocidad].
func _attack_key() -> Array:
	match style:
		"bow": return ["shoot", 1.0]
		"gun", "sling": return ["shoot", 1.5]
		"thrust", "lance": return ["thrust", 1.3]
		"sword": return ["melee", 1.15]
		"staff", "control": return ["cast", 1.0]
	return ["punch", 1.3]


## Estado deseado de la animación según la unidad.
func _decide(u, delta: float) -> void:
	var walking: bool = u.is_walking and not seated   # el jinete va sentado: se mueve el caballo
	var st: int = u.state
	var attack_left: float = u.attack_anim
	var rising := attack_left > _last_attack + 0.0001
	_last_attack = attack_left
	if walking:
		var pace: float = float(u.speed) / Coords.PX_PER_M
		var sc: float = UnitModel.scale_of(u)
		var run := pace > 3.0
		var sp := clampf(pace / ((RUN_STRIDE if run else WALK_STRIDE) * sc), 0.7, 2.2)
		_in_attack = false
		_play(_move_key(run), sp)
		return
	var healing: bool = u.cls == "religious" and u.heal_fx_t > 0.0
	if healing and not _was_healing and not _in_attack:
		attack_left = 0.3   # un gesto de curación se anima como un conjuro corto
		rising = true
	_was_healing = healing
	if attack_left > 0.0 and (rising or not _in_attack):
		var ak := _attack_key()
		_in_attack = true
		_cur = ""
		_play(ak[0], ak[1])
		var real: String = _names[model].get(ak[0], "")
		_attack_t = (player.get_animation(real).length / float(ak[1])) if real != "" else 0.4
		return
	if _in_attack:
		_attack_t -= delta
		if _attack_t > 0.0:
			return   # el golpe en curso termina antes de volver al reposo
		_in_attack = false
	if (st == Unit.State.GATHER or st == Unit.State.BUILD):
		var food := st == Unit.State.GATHER and String(u.gather_type) == "food"
		_play("pick" if food else "punch", 0.8 if food else 1.0)
		return
	_play(_idle_key(), 1.0)


## Avanza la animación. `dist` = distancia a la cámara; `visible_now` = dentro del encuadre.
func update(u, delta: float, dist: float, visible_now: bool) -> void:
	if _dead or player == null:
		return
	if not visible_now:
		_acc = 0.0
		return
	var lod := 0 if dist <= LOD_DIST else 1
	if lod != _lod:
		_lod = lod
		body_mi.mesh = _mesh_lod if lod == 1 else _mesh_full
	var sh := dist <= SHADOW_DIST
	if sh != _shadows:
		_shadows = sh
		body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_acc += delta
	var step := 0.0
	if dist > MID_DIST:
		step = 0.25
	elif dist > NEAR_DIST:
		step = 0.1
	if _acc < step:
		return
	var dt := _acc
	_acc = 0.0
	_decide(u, dt)
	player.advance(dt)
	if seated:
		_sit_pose()
		_update_horse(u, dt)
	_update_props(u)


func _update_horse(u, dt: float) -> void:
	var sc: float = UnitModel.scale_of(u)
	if u.is_walking:
		var pace: float = float(u.speed) / Coords.PX_PER_M
		var run := pace > 3.5
		horse.play("run" if run else "walk", clampf(pace / ((3.8 if run else 1.6) * sc), 0.6, 2.0))
	else:
		horse.play("idle", 1.0)
	horse.player.advance(dt)
	root.position = horse.seat() - _hips_off + Vector3(0, 0.3, -0.02)


func _update_props(u) -> void:
	if tool_mi != null:
		var want := ""
		if u.state == Unit.State.BUILD:
			want = "hammer"
		else:
			match String(u.gather_type):
				"wood": want = "axe"
				"stone", "gold": want = "pick"
				"food": want = "basket"
		if u.state != Unit.State.GATHER and u.state != Unit.State.BUILD:
			want = ""
		if want != _tool_key:
			_tool_key = want
			if want == "":
				tool_mi.visible = false
			else:
				tool_mi.mesh = UnitParts.tool_mesh(want)
				tool_mi.visible = true
	if bundle_mi != null:
		var show: bool = u.carry > 0.5 and String(u.carry_type) != ""
		if show:
			var ck := String(u.carry_type)
			if ck != _bundle_key:
				_bundle_key = ck
				bundle_mi.mesh = UnitParts.bundle_mesh(ck)
		bundle_mi.visible = show


## Muerte: reproduce la animación de muerte y se detiene al final.
func die() -> void:
	if _dead or player == null:
		return
	_dead = true
	if tool_mi != null:
		tool_mi.visible = false
	if horse != null:
		horse.die()
	var map: Dictionary = _names.get(model, {})
	if map.has("death"):
		(player.get_animation(map["death"]) as Animation).loop_mode = Animation.LOOP_NONE
		player.play(map["death"], 0.1)


func advance_death(delta: float) -> void:
	if player != null and _dead:
		player.advance(delta)
		if horse != null:
			horse.player.advance(delta)
			root.position = horse.seat() - _hips_off + Vector3(0, 0.3, -0.02)
