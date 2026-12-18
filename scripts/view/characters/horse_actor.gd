class_name HorseActor
extends RefCounted
## Caballo animado (paquete de animales de Quaternius, CC0) para los jinetes. Comparte escena, animaciones y
## materiales de pelaje entre todas las instancias; el AnimationPlayer va en modo manual (lo avanza CharacterActor).

const HORSE_SCENE := "res://assets/characters/horse.fbx"
const BACK_HEIGHT := 1.15      ## altura del lomo (m) antes de la escala de vista
const COATS := [
	Color(0.36, 0.22, 0.12), Color(0.09, 0.08, 0.08), Color(0.62, 0.62, 0.6),
	Color(0.52, 0.28, 0.13), Color(0.88, 0.86, 0.8), Color(0.74, 0.58, 0.34),
]
const PREFS := {"idle": ["Idle"], "walk": ["WalkSlow", "Walk"], "run": ["Run"], "death": ["Death"]}

static var _scene: PackedScene
static var _info := {}
static var _mats := {}
static var _names := {}

var root: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var norm := 1.0
var torso_idx := -1
var _cur := ""
var _a := Transform3D.IDENTITY


static func release() -> void:
	_scene = null
	_info.clear()
	_mats.clear()
	_names.clear()


static func scene() -> PackedScene:
	if _scene == null:
		_scene = load(HORSE_SCENE) as PackedScene
	return _scene


func build(u, parent: Node3D) -> void:
	var n := scene().instantiate() as Node3D
	skel = n.find_child("Skeleton3D", true, false) as Skeleton3D
	var a := CharacterLibrary._skel_to_scene(skel)
	_a = a
	torso_idx = skel.find_bone("Torso")
	var back_y: float = (a * skel.get_bone_global_rest(torso_idx)).origin.y
	norm = BACK_HEIGHT / back_y
	n.scale = Vector3.ONE * norm
	var mi: MeshInstance3D
	for c in skel.get_children():
		if c is MeshInstance3D:
			mi = c
	var coat: Color = COATS[(UnitParts.look_hash(u) / 7) % COATS.size()]
	var key := "c:%s" % [coat]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = coat
		m.roughness = 0.85
		_mats[key] = m
	if DisplayServer.get_name() != "headless":   # el renderizador ficticio no tiene mallas con superficies
		mi.set_surface_override_material(0, _mats[key])
	# Manta del equipo sobre el lomo
	var att := BoneAttachment3D.new()
	att.bone_name = "Torso"
	skel.add_child(att)
	var team_col: Color = Materials.team_color(u.team)
	var blanket := MeshInstance3D.new()
	blanket.mesh = MeshUtil.cached("uhblanket:%d" % u.team, func(st: SurfaceTool): MeshUtil.box(st, Vector3.ZERO, Vector3(1.0, 0.07, 1.25), team_col))
	blanket.material_override = Materials.vertex()
	blanket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ab := a * skel.get_bone_global_rest(torso_idx)
	var want := Transform3D(Basis.from_scale(Vector3(0.55, 1.0, 0.55) * 1.0), Vector3(0, ab.origin.y + 0.1, ab.origin.z - 0.12))
	blanket.transform = ab.affine_inverse() * want
	att.add_child(blanket)
	player = n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.playback_default_blend_time = CharacterActor.BLEND
	if not _names.has("map"):
		var map := {}
		var avail := {}
		for an in player.get_animation_list():
			avail[String(an).get_slice("|", 1)] = an
		for k in PREFS:
			for cand in PREFS[k]:
				if avail.has(cand):
					map[k] = avail[cand]
					break
		for k in ["idle", "walk", "run"]:
			if map.has(k):
				(player.get_animation(map[k]) as Animation).loop_mode = Animation.LOOP_LINEAR
		_names["map"] = map
	root = n
	parent.add_child(n)
	play("idle", 1.0, float(UnitParts.look_hash(u) % 100) * 0.01)


func play(key: String, speed: float, from: float = -1.0) -> void:
	var real: String = _names["map"].get(key, "")
	if real == "":
		return
	if _cur == key and player.is_playing():
		player.speed_scale = speed
		return
	_cur = key
	player.play(real, CharacterActor.BLEND if from < 0.0 else 0.0, speed)
	if from >= 0.0:
		player.seek(fmod(from, 1.0) * player.get_animation(real).length, true)


## Punto del lomo (donde se sienta el jinete) en el espacio del cuerpo del modelo.
func seat() -> Vector3:
	var p := _a * skel.get_bone_global_pose(torso_idx).origin
	return p * norm


func die() -> void:
	var real: String = _names["map"].get("death", "")
	if real != "":
		(player.get_animation(real) as Animation).loop_mode = Animation.LOOP_NONE
		player.play(real, 0.1)
