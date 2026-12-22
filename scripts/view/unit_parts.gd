class_name UnitParts
extends RefCounted
## Piezas de malla de las unidades (fase B1): personas articuladas, caballos, vehículos y asedio.
## Cada pieza se construye una sola vez por (tipo, equipo, variante) y se comparte entre instancias.
## Convención: el modelo mira hacia +Z; las personas miden ~1,75 m (cadera a 0,8 m del suelo).

const SKINS := [Color(0.96, 0.8, 0.66), Color(0.86, 0.66, 0.5), Color(0.7, 0.5, 0.36), Color(0.55, 0.38, 0.26)]
const HAIRS := [Color(0.13, 0.09, 0.06), Color(0.32, 0.2, 0.1), Color(0.62, 0.45, 0.2), Color(0.5, 0.5, 0.52)]
const IRON := Color(0.62, 0.64, 0.68)
const STEEL := Color(0.78, 0.8, 0.84)
const BRONZE := Color(0.76, 0.55, 0.24)
const GOLD := Color(0.95, 0.78, 0.25)
const WOOD := Color(0.45, 0.3, 0.16)
const DARK := Color(0.16, 0.16, 0.18)
const LEATHER := Color(0.4, 0.27, 0.15)
const BONE := Color(0.93, 0.9, 0.8)
const OLIVE := Color(0.45, 0.52, 0.32)
const WHITE := Color(0.95, 0.95, 0.92)

## Posición de la mano respecto al hombro (el antebrazo está doblado hacia delante).
const HAND := Vector3(0.0, -0.46, 0.22)


# ---------------------------------------------------------------- Auxiliares

static func look_hash(u) -> int:
	return absi(hash(int(u.get_instance_id())))


static func skin_idx(u) -> int:
	return look_hash(u) % 4


static func hair_idx(u) -> int:
	return (look_hash(u) / 4) % 4


static func bearded(u) -> bool:
	return (look_hash(u) / 16) % 3 == 0 and u.cls != "villager" and u.epoch_tier != 5 and u.epoch_tier != 7


static func coat_idx(u) -> int:
	return (look_hash(u) / 64) % 5


static func tc(u) -> Color:
	return Materials.team_color(u.team)


## Varilla (caja orientada) entre dos puntos.
static func rod(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color, d: float = -1.0) -> void:
	var dir := b - a
	var ln := dir.length()
	if ln < 0.0001:
		return
	var z := dir / ln
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	var basis := Basis(x * w, y * (w if d < 0.0 else d), z * ln)
	MeshUtil.part(st, "box", Transform3D(basis, (a + b) * 0.5), col)


## Cilindro con el eje entre a y b.
static func tube(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var dir := b - a
	var ln := dir.length()
	if ln < 0.0001:
		return
	var y := dir / ln
	var up := Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(y).normalized()
	var z := x.cross(y)
	var basis := Basis(x * r * 2.0, y * ln, z * r * 2.0)
	MeshUtil.part(st, "cyl", Transform3D(basis, (a + b) * 0.5), col)


## Cono con la base en a y la punta en b.
static func spike(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var dir := b - a
	var ln := dir.length()
	if ln < 0.0001:
		return
	var y := dir / ln
	var up := Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(y).normalized()
	var z := x.cross(y)
	var basis := Basis(x * r * 2.0, y * ln, z * r * 2.0)
	MeshUtil.part(st, "cone", Transform3D(basis, (a + b) * 0.5), col)


## Rueda con el eje en X (llanta, buje y radios).
static func wheel(st: SurfaceTool, c: Vector3, r: float, thick: float, col: Color, spokes: int = 6) -> void:
	MeshUtil.cyl(st, c, r, thick, col, Vector3(0, 0, PI * 0.5))
	MeshUtil.cyl(st, c, r * 0.78, thick * 1.3, col.darkened(0.45), Vector3(0, 0, PI * 0.5))
	for i in spokes:
		var a := TAU * float(i) / float(spokes)
		rod(st, c, c + Vector3(0, cos(a), sin(a)) * r * 0.9, thick * 0.55, col.lightened(0.1))
	MeshUtil.cyl(st, c, r * 0.22, thick * 1.8, col.darkened(0.3), Vector3(0, 0, PI * 0.5))


# ---------------------------------------------------------------- Paleta por época

## Colores de la ropa de una persona según su época y clase.
static func pal(u) -> Dictionary:
	var t: int = u.epoch_tier
	var team := tc(u)
	var d := {"tunic": team, "trim": team, "pants": Color(0.36, 0.26, 0.16), "boots": Color(0.2, 0.14, 0.09)}
	if u.cls == "villager":
		d.tunic = team.lerp(Color(0.78, 0.68, 0.46), 0.4)
		if t >= 5:
			d.pants = Color(0.3, 0.3, 0.34)
		return d
	match t:
		0:
			d.tunic = Color(0.52, 0.38, 0.22)
			d.pants = Color(0.46, 0.33, 0.19)
			d.boots = Color(0.38, 0.28, 0.18)
		1:
			d.pants = Color(0.62, 0.5, 0.32)
		2, 3:
			d.pants = Color(0.3, 0.28, 0.3)
		4:
			d.pants = team.lerp(Color(0.15, 0.12, 0.1), 0.5)
		5:
			d.pants = Color(0.92, 0.9, 0.84)
			d.boots = Color(0.07, 0.07, 0.07)
		6:
			d.tunic = OLIVE.lerp(team, 0.18)
			d.pants = Color(0.42, 0.46, 0.3)
			d.boots = Color(0.12, 0.1, 0.08)
		_:
			d.tunic = Color(0.4, 0.47, 0.3)
			d.pants = Color(0.36, 0.42, 0.27)
			d.boots = Color(0.1, 0.1, 0.09)
	return d


# ---------------------------------------------------------------- Persona: torso

static func torso(st: SurfaceTool, u, skin: Color) -> void:
	var p := pal(u)
	var t: int = u.epoch_tier
	var team := tc(u)
	var tun: Color = p.tunic
	var k: String = u.kind
	if u.cls == "religious":
		_robe(st, u, skin)
		return
	# Cuello
	MeshUtil.cyl(st, Vector3(0, 0.66, 0), 0.07, 0.1, skin.darkened(0.08))
	# Pelvis y torso base
	MeshUtil.box(st, Vector3(0, 0.07, 0), Vector3(0.42, 0.16, 0.27), p.pants)
	MeshUtil.box(st, Vector3(0, 0.36, 0), Vector3(0.46, 0.5, 0.28), tun)
	if u.cls == "villager":
		MeshUtil.box(st, Vector3(0, 0.2, 0.0), Vector3(0.48, 0.07, 0.3), LEATHER)
		if t >= 5:
			MeshUtil.box(st, Vector3(0, 0.34, 0.145), Vector3(0.3, 0.38, 0.02), p.pants)   # peto de peto de trabajo
		else:
			MeshUtil.box(st, Vector3(0, 0.22, 0.15), Vector3(0.3, 0.3, 0.02), Color(0.85, 0.8, 0.65))   # delantal
		return
	match t:
		0:
			# Piel de animal sobre el hombro + faldilla de pelo + banda del equipo
			MeshUtil.box(st, Vector3(0, 0.36, 0), Vector3(0.44, 0.5, 0.26), skin.darkened(0.04))
			MeshUtil.box(st, Vector3(-0.16, 0.5, 0.0), Vector3(0.22, 0.2, 0.32), tun, 0.0, Vector3(0, 0, 0.3))
			MeshUtil.box(st, Vector3(0, 0.04, 0), Vector3(0.48, 0.22, 0.32), tun)
			for i in 5:
				MeshUtil.prism(st, Vector3(-0.19 + float(i) * 0.095, -0.1, 0.16), Vector3(0.1, 0.14, 0.04), tun.darkened(0.15))
				MeshUtil.prism(st, Vector3(-0.19 + float(i) * 0.095, -0.1, -0.16), Vector3(0.1, 0.14, 0.04), tun.darkened(0.15))
			rod(st, Vector3(-0.23, 0.58, 0.14), Vector3(0.22, 0.16, 0.15), 0.05, team)
			rod(st, Vector3(-0.23, 0.58, -0.14), Vector3(0.22, 0.16, -0.15), 0.05, team)
			MeshUtil.box(st, Vector3(0, 0.15, 0.0), Vector3(0.49, 0.06, 0.3), LEATHER)
			if k == "hondero":
				MeshUtil.sph(st, Vector3(0.2, 0.12, 0.17), Vector3(0.1, 0.1, 0.08), LEATHER.lightened(0.1))
		1:
			MeshUtil.box(st, Vector3(0, 0.04, 0), Vector3(0.5, 0.22, 0.31), tun)      # faldón corto del equipo
			MeshUtil.box(st, Vector3(0, 0.16, 0), Vector3(0.49, 0.06, 0.3), LEATHER)
			if u.cls != "ranged":
				MeshUtil.box(st, Vector3(0, 0.4, 0.0), Vector3(0.44, 0.34, 0.31), BRONZE)   # coraza de bronce
				MeshUtil.box(st, Vector3(0, 0.4, 0.16), Vector3(0.1, 0.3, 0.01), BRONZE.lightened(0.25))
			else:
				rod(st, Vector3(-0.23, 0.58, 0.0), Vector3(0.23, 0.12, 0.0), 0.06, LEATHER)
				# Carcaj a la espalda
				rod(st, Vector3(0.16, 0.1, -0.2), Vector3(0.08, 0.66, -0.2), 0.12, LEATHER)
				MeshUtil.box(st, Vector3(0.09, 0.7, -0.2), Vector3(0.1, 0.05, 0.1), team)
				for i in 3:
					rod(st, Vector3(0.08, 0.68, -0.2), Vector3(0.08 + 0.04 * (float(i) - 1.0), 0.78, -0.2), 0.02, BONE)
		2:
			MeshUtil.box(st, Vector3(0, 0.04, 0), Vector3(0.52, 0.24, 0.33), team)     # faldón del equipo bajo la cota
			MeshUtil.box(st, Vector3(0, 0.4, 0), Vector3(0.5, 0.4, 0.32), IRON)          # cota de malla
			MeshUtil.box(st, Vector3(0, 0.3, 0.165), Vector3(0.4, 0.04, 0.01), IRON.darkened(0.25))
			MeshUtil.box(st, Vector3(0, 0.45, 0.165), Vector3(0.4, 0.04, 0.01), IRON.darkened(0.25))
			MeshUtil.box(st, Vector3(0, 0.17, 0), Vector3(0.52, 0.06, 0.33), LEATHER)
			if u.cls == "cavalry":
				MeshUtil.box(st, Vector3(0, 0.2, 0.0), Vector3(0.54, 0.04, 0.34), BRONZE)
		3:
			# Cota con sobrevesta (tabardo) del equipo, larga, con cruz blanca
			MeshUtil.box(st, Vector3(0, 0.4, 0), Vector3(0.5, 0.4, 0.32), IRON)
			MeshUtil.box(st, Vector3(0, 0.2, 0.0), Vector3(0.48, 0.74, 0.31), team)
			MeshUtil.box(st, Vector3(0, 0.0, 0.0), Vector3(0.56, 0.22, 0.34), team.darkened(0.12))
			if u.cls != "ranged":
				MeshUtil.box(st, Vector3(0, 0.35, 0.165), Vector3(0.1, 0.5, 0.01), WHITE)
				MeshUtil.box(st, Vector3(0, 0.46, 0.165), Vector3(0.34, 0.09, 0.01), WHITE)
			MeshUtil.box(st, Vector3(0, 0.14, 0), Vector3(0.52, 0.06, 0.33), LEATHER)
			if k == "ballestero":
				MeshUtil.box(st, Vector3(0.16, 0.12, 0.17), Vector3(0.14, 0.18, 0.08), LEATHER)   # bolsa de virotes
		4:
			# Jubón con mangas acuchilladas, golilla blanca y coraza
			MeshUtil.box(st, Vector3(0, 0.36, 0), Vector3(0.46, 0.5, 0.29), tun)
			MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(0.5, 0.2, 0.32), tun.darkened(0.15))
			MeshUtil.cyl(st, Vector3(0, 0.63, 0), 0.15, 0.05, WHITE)
			if u.cls == "ranged":
				rod(st, Vector3(-0.23, 0.58, 0.14), Vector3(0.22, 0.1, 0.15), 0.06, LEATHER)   # bandolera
				for i in 6:
					var f := 0.1 + 0.14 * float(i)
					MeshUtil.cyl(st, Vector3(-0.2 + 0.4 * f, 0.55 - 0.45 * f, 0.18), 0.025, 0.1, WOOD.lightened(0.3))
				MeshUtil.box(st, Vector3(0.22, 0.12, 0.0), Vector3(0.1, 0.16, 0.12), LEATHER)
			else:
				MeshUtil.box(st, Vector3(0, 0.4, 0.015), Vector3(0.48, 0.38, 0.3), STEEL.darkened(0.1))   # peto
				MeshUtil.sph(st, Vector3(0, 0.4, 0.1), Vector3(0.26, 0.2, 0.15), STEEL)
				MeshUtil.box(st, Vector3(0, 0.15, 0.02), Vector3(0.5, 0.1, 0.32), STEEL.darkened(0.2))   # faldar
				MeshUtil.box(st, Vector3(0, 0.0, 0.0), Vector3(0.52, 0.16, 0.33), team)
		5:
			# Casaca larga del equipo con solapas, correajes blancos y botones dorados
			MeshUtil.box(st, Vector3(0, 0.34, 0), Vector3(0.48, 0.58, 0.3), tun)
			MeshUtil.box(st, Vector3(0, -0.02, -0.04), Vector3(0.5, 0.28, 0.22), tun)    # faldones
			MeshUtil.box(st, Vector3(0, 0.45, 0.155), Vector3(0.18, 0.3, 0.01), WHITE)   # pechera
			MeshUtil.box(st, Vector3(-0.17, 0.5, 0.155), Vector3(0.1, 0.28, 0.01), tun.lightened(0.25))
			MeshUtil.box(st, Vector3(0.17, 0.5, 0.155), Vector3(0.1, 0.28, 0.01), tun.lightened(0.25))
			rod(st, Vector3(-0.22, 0.58, 0.16), Vector3(0.22, 0.12, 0.16), 0.045, WHITE)
			rod(st, Vector3(0.22, 0.58, 0.16), Vector3(-0.22, 0.12, 0.16), 0.045, WHITE)
			MeshUtil.box(st, Vector3(0, 0.16, 0.16), Vector3(0.49, 0.045, 0.01), LEATHER)
			MeshUtil.box(st, Vector3(0, 0.16, 0.168), Vector3(0.07, 0.07, 0.01), GOLD)
			for i in 3:
				MeshUtil.sph(st, Vector3(0, 0.55 - 0.1 * float(i), 0.165), Vector3(0.022, 0.022, 0.02), GOLD)
			for sx in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(0.25 * sx, 0.6, 0.0), Vector3(0.14, 0.04, 0.12), GOLD)   # charreteras
			if u.cls == "ranged":
				MeshUtil.box(st, Vector3(0, 0.3, -0.19), Vector3(0.34, 0.34, 0.1), Color(0.4, 0.3, 0.2))   # mochila
		6:
			# Uniforme de campaña: guerrera con bolsillos, correaje y mochila
			MeshUtil.box(st, Vector3(0, 0.34, 0), Vector3(0.46, 0.55, 0.29), tun)
			MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(0.45, 0.16, 0.28), p.pants)
			MeshUtil.box(st, Vector3(0, 0.15, 0.0), Vector3(0.48, 0.07, 0.3), LEATHER.darkened(0.2))
			MeshUtil.box(st, Vector3(-0.1, 0.4, 0.15), Vector3(0.12, 0.12, 0.02), tun.darkened(0.2))
			MeshUtil.box(st, Vector3(0.1, 0.4, 0.15), Vector3(0.12, 0.12, 0.02), tun.darkened(0.2))
			for sx in [-0.1, 0.1]:
				MeshUtil.box(st, Vector3(sx, 0.18, 0.18), Vector3(0.09, 0.1, 0.06), LEATHER.darkened(0.2))   # cartucheras
			MeshUtil.box(st, Vector3(0.0, 0.52, 0.0), Vector3(0.5, 0.08, 0.31), tun.darkened(0.1))
			MeshUtil.box(st, Vector3(0, 0.34, -0.2), Vector3(0.36, 0.38, 0.14), OLIVE.darkened(0.2))     # mochila
			MeshUtil.box(st, Vector3(0, 0.55, -0.2), Vector3(0.3, 0.1, 0.16), Color(0.5, 0.45, 0.3))     # manta
			MeshUtil.box(st, Vector3(0.0, 0.46, 0.151), Vector3(0.1, 0.07, 0.01), team)                   # distintivo
		_:
			# Equipo de combate moderno: camuflaje, chaleco táctico y mochila
			MeshUtil.box(st, Vector3(0, 0.34, 0), Vector3(0.46, 0.55, 0.29), tun)
			MeshUtil.box(st, Vector3(-0.12, 0.45, 0.145), Vector3(0.14, 0.14, 0.01), Color(0.2, 0.24, 0.16))
			MeshUtil.box(st, Vector3(0.12, 0.25, 0.146), Vector3(0.14, 0.1, 0.01), Color(0.4, 0.44, 0.3))
			MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(0.45, 0.16, 0.28), p.pants)
			MeshUtil.box(st, Vector3(0, 0.37, 0.02), Vector3(0.49, 0.38, 0.3), Color(0.19, 0.21, 0.19))   # chaleco
			for sx in [-0.14, 0.0, 0.14]:
				MeshUtil.box(st, Vector3(sx, 0.28, 0.18), Vector3(0.1, 0.13, 0.06), Color(0.14, 0.16, 0.14))
			MeshUtil.box(st, Vector3(0.1, 0.5, 0.176), Vector3(0.11, 0.07, 0.01), team)
			MeshUtil.box(st, Vector3(0, 0.34, -0.2), Vector3(0.34, 0.4, 0.14), Color(0.22, 0.26, 0.18))
			if k == "comando":
				MeshUtil.box(st, Vector3(0.23, 0.12, 0.05), Vector3(0.07, 0.25, 0.1), Color(0.14, 0.14, 0.14))   # funda
			if k == "bazuca":
				MeshUtil.box(st, Vector3(-0.2, 0.2, -0.22), Vector3(0.1, 0.1, 0.4), Color(0.28, 0.32, 0.2))      # munición


## Ropa larga de los religiosos, según su época.
static func _robe(st: SurfaceTool, u, skin: Color) -> void:
	var t: int = u.epoch_tier
	var team := tc(u)
	var robe := Color(0.5, 0.36, 0.2)
	match t:
		0: robe = Color(0.56, 0.42, 0.25)
		1: robe = Color(0.93, 0.91, 0.85)
		2: robe = Color(0.45, 0.27, 0.52)
		3: robe = Color(0.42, 0.29, 0.18)
		4: robe = Color(0.14, 0.14, 0.17)
		5: robe = Color(0.8, 0.72, 0.54)
		6: robe = OLIVE
		7: robe = Color(0.95, 0.95, 0.97)
	MeshUtil.cyl(st, Vector3(0, 0.66, 0), 0.07, 0.1, skin.darkened(0.08))
	if t == 6:
		# Capellán militar: guerrera y pantalón
		MeshUtil.box(st, Vector3(0, 0.34, 0), Vector3(0.46, 0.55, 0.29), robe)
		MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(0.45, 0.16, 0.28), robe.darkened(0.15))
		MeshUtil.box(st, Vector3(0, 0.16, 0.0), Vector3(0.48, 0.06, 0.3), LEATHER.darkened(0.2))
		MeshUtil.box(st, Vector3(0, 0.45, 0.152), Vector3(0.05, 0.14, 0.01), WHITE)
		MeshUtil.box(st, Vector3(0, 0.47, 0.152), Vector3(0.12, 0.04, 0.01), WHITE)
		MeshUtil.cyl(st, Vector3(0, 0.62, 0), 0.12, 0.04, WHITE)
		MeshUtil.box(st, Vector3(0, 0.34, -0.19), Vector3(0.32, 0.36, 0.1), OLIVE.darkened(0.2))
		return
	# Túnica hasta los pies: tronco cónico + pecho + adornos del equipo
	MeshUtil.cone(st, Vector3(0, -0.09, 0), 0.4, 1.46, robe)
	MeshUtil.box(st, Vector3(0, 0.37, 0), Vector3(0.46, 0.5, 0.3), robe)
	MeshUtil.cyl(st, Vector3(0, 0.15, 0), 0.25, 0.07, team)                   # cíngulo del equipo
	MeshUtil.box(st, Vector3(0.0, 0.0, 0.2), Vector3(0.1, 0.72, 0.03), team)   # franja central
	MeshUtil.cyl(st, Vector3(0, -0.76, 0), 0.4, 0.05, team)                    # orla inferior
	match t:
		0:
			for i in 6:
				var a := PI * (0.15 + 0.14 * float(i))
				MeshUtil.sph(st, Vector3(cos(a) * 0.2, 0.55 - absf(float(i) - 2.5) * 0.02, sin(a) * 0.16 + 0.02), Vector3(0.04, 0.04, 0.04), BONE)
			MeshUtil.box(st, Vector3(-0.2, 0.55, 0), Vector3(0.22, 0.14, 0.34), Color(0.78, 0.7, 0.5))   # capa de plumas
		1:
			MeshUtil.box(st, Vector3(0, 0.5, 0), Vector3(0.5, 0.1, 0.32), GOLD)
			MeshUtil.box(st, Vector3(0, 0.33, 0.158), Vector3(0.12, 0.4, 0.01), GOLD)
		2:
			MeshUtil.box(st, Vector3(0, 0.5, 0), Vector3(0.54, 0.12, 0.34), robe.darkened(0.2))
			MeshUtil.sph(st, Vector3(0, 0.4, 0.17), Vector3(0.05, 0.05, 0.03), GOLD)
		3:
			MeshUtil.sph(st, Vector3(0, 0.58, -0.1), Vector3(0.2, 0.15, 0.17), robe.darkened(0.1))   # capucha
			for i in 6:
				MeshUtil.sph(st, Vector3(0.16, 0.12 - 0.07 * float(i), 0.17), Vector3(0.025, 0.025, 0.025), WOOD.darkened(0.3))   # soga
		4:
			MeshUtil.box(st, Vector3(0, 0.6, 0.15), Vector3(0.1, 0.1, 0.02), WHITE)
		5:
			MeshUtil.box(st, Vector3(0, 0.5, 0), Vector3(0.5, 0.08, 0.32), robe.lightened(0.15))
		_:
			MeshUtil.box(st, Vector3(0, 0.5, 0), Vector3(0.52, 0.1, 0.32), GOLD)
			MeshUtil.box(st, Vector3(0, 0.33, 0.158), Vector3(0.14, 0.4, 0.01), GOLD)
			MeshUtil.cyl(st, Vector3(0, 0.62, 0), 0.19, 0.06, GOLD)


# ---------------------------------------------------------------- Persona: cabeza

static func head(st: SurfaceTool, u, skin: Color, hair: Color, beard: bool) -> void:
	MeshUtil.sph(st, Vector3(0, 0, 0.01), Vector3(0.165, 0.18, 0.17), skin)
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(0.062 * sx, 0.025, 0.162), Vector3(0.035, 0.035, 0.02), Color(0.1, 0.08, 0.06))
	MeshUtil.box(st, Vector3(0, -0.015, 0.178), Vector3(0.04, 0.06, 0.05), skin.darkened(0.08))
	var covered := _headgear(st, u, hair)
	if not covered:
		MeshUtil.sph(st, Vector3(0, 0.045, -0.03), Vector3(0.178, 0.15, 0.18), hair)
		if u.epoch_tier == 0 or u.kind == "profeta":
			MeshUtil.box(st, Vector3(0, -0.08, -0.16), Vector3(0.2, 0.3, 0.07), hair)   # melena
	if beard:
		MeshUtil.box(st, Vector3(0, -0.115, 0.1), Vector3(0.13, 0.13, 0.08), hair)
		if u.kind == "profeta":
			MeshUtil.box(st, Vector3(0, -0.24, 0.1), Vector3(0.1, 0.16, 0.06), hair)


## Sombrero, casco o tocado. Devuelve true si cubre el pelo.
static func _headgear(st: SurfaceTool, u, hair: Color) -> bool:
	var team := tc(u)
	var t: int = u.epoch_tier
	match u.kind:
		"aldeano":
			if t < 5:
				MeshUtil.cyl(st, Vector3(0, 0.12, 0), 0.3, 0.03, Color(0.84, 0.72, 0.42))
				MeshUtil.cyl(st, Vector3(0, 0.17, 0), 0.16, 0.12, Color(0.84, 0.72, 0.42))
				MeshUtil.cyl(st, Vector3(0, 0.15, 0), 0.165, 0.035, team)
			else:
				MeshUtil.cyl(st, Vector3(0, 0.12, 0), 0.18, 0.07, Color(0.35, 0.36, 0.42))
				MeshUtil.box(st, Vector3(0, 0.1, 0.19), Vector3(0.22, 0.02, 0.12), Color(0.35, 0.36, 0.42))
			return true
		"garrotero":
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.178, 0.05, team)
			return false
		"hondero":
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.178, 0.05, LEATHER)
			MeshUtil.box(st, Vector3(0.1, 0.18, 0.0), Vector3(0.02, 0.18, 0.06), BONE, 0.0, Vector3(0, 0, -0.3))
			return false
		"lancero":
			MeshUtil.sph(st, Vector3(0, 0.06, 0), Vector3(0.19, 0.16, 0.19), BRONZE)
			MeshUtil.box(st, Vector3(0, 0.0, 0.17), Vector3(0.04, 0.12, 0.02), BRONZE)
			MeshUtil.box(st, Vector3(0, 0.2, -0.02), Vector3(0.05, 0.12, 0.28), team)
			return true
		"arquero":
			MeshUtil.sph(st, Vector3(0, 0.05, -0.01), Vector3(0.185, 0.15, 0.19), LEATHER.lightened(0.05))
			MeshUtil.cone(st, Vector3(0, 0.16, -0.02), 0.13, 0.12, LEATHER.lightened(0.05))
			rod(st, Vector3(0.1, 0.12, 0.0), Vector3(0.2, 0.3, -0.12), 0.03, team)   # pluma
			return true
		"espadachin", "jinete":
			MeshUtil.sph(st, Vector3(0, 0.06, 0), Vector3(0.19, 0.16, 0.19), IRON)
			MeshUtil.box(st, Vector3(0, 0.0, 0.17), Vector3(0.04, 0.16, 0.02), IRON)
			MeshUtil.box(st, Vector3(0, 0.0, -0.17), Vector3(0.2, 0.1, 0.04), IRON)
			MeshUtil.box(st, Vector3(0, 0.2, 0.0), Vector3(0.06, 0.1, 0.3), team)
			return true
		"caballero":
			MeshUtil.cyl(st, Vector3(0, 0.03, 0), 0.19, 0.4, IRON)
			MeshUtil.cone(st, Vector3(0, 0.27, 0), 0.19, 0.12, IRON.lightened(0.05))
			MeshUtil.box(st, Vector3(0, 0.03, 0.19), Vector3(0.24, 0.04, 0.02), DARK)
			MeshUtil.box(st, Vector3(0, -0.07, 0.19), Vector3(0.03, 0.1, 0.02), DARK)
			rod(st, Vector3(0, 0.3, 0.0), Vector3(0, 0.46, -0.28), 0.1, team)
			return true
		"ballestero":
			MeshUtil.sph(st, Vector3(0, 0.05, 0), Vector3(0.19, 0.15, 0.19), IRON)
			MeshUtil.cyl(st, Vector3(0, 0.03, 0), 0.28, 0.025, IRON)
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.19, 0.04, team)
			return true
		"rodelero", "piquero", "coracero":
			MeshUtil.sph(st, Vector3(0, 0.07, 0), Vector3(0.19, 0.15, 0.19), STEEL.darkened(0.1))
			MeshUtil.cyl(st, Vector3(0, 0.025, 0), 0.26, 0.025, STEEL.darkened(0.1))
			MeshUtil.box(st, Vector3(0, 0.17, 0.0), Vector3(0.03, 0.09, 0.34), STEEL)
			if u.kind != "rodelero":
				rod(st, Vector3(0, 0.2, -0.05), Vector3(0.0, 0.42, -0.24), 0.07, team)
			return true
		"arcabucero":
			MeshUtil.cyl(st, Vector3(0, 0.09, 0), 0.31, 0.03, Color(0.14, 0.12, 0.12))
			MeshUtil.cyl(st, Vector3(0, 0.16, 0), 0.17, 0.14, Color(0.14, 0.12, 0.12))
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.175, 0.04, team)
			rod(st, Vector3(0.12, 0.2, 0.0), Vector3(0.3, 0.3, -0.2), 0.045, team.lightened(0.3))
			return true
		"granadero":
			MeshUtil.cyl(st, Vector3(0, 0.26, 0), 0.17, 0.46, Color(0.14, 0.12, 0.12))
			MeshUtil.box(st, Vector3(0, 0.16, 0.16), Vector3(0.18, 0.2, 0.03), team)
			MeshUtil.sph(st, Vector3(0, 0.12, 0.17), Vector3(0.03, 0.03, 0.03), GOLD)
			return true
		"fusilero":
			MeshUtil.cyl(st, Vector3(0, 0.2, 0), 0.15, 0.3, Color(0.1, 0.1, 0.12))
			MeshUtil.cyl(st, Vector3(0, 0.08, 0), 0.155, 0.04, team)
			MeshUtil.box(st, Vector3(0, 0.1, 0.17), Vector3(0.07, 0.07, 0.03), GOLD)
			MeshUtil.sph(st, Vector3(0, 0.4, 0), Vector3(0.05, 0.05, 0.05), WHITE)
			MeshUtil.box(st, Vector3(0, 0.0, 0.18), Vector3(0.15, 0.04, 0.05), Color(0.1, 0.1, 0.12))
			return true
		"husar":
			MeshUtil.cyl(st, Vector3(0, 0.22, 0), 0.17, 0.3, Color(0.3, 0.22, 0.16))
			MeshUtil.box(st, Vector3(0.14, 0.26, 0.0), Vector3(0.05, 0.26, 0.18), team)
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.175, 0.04, GOLD)
			return true
		"soldado", "ametrallador", "antitanque":
			MeshUtil.sph(st, Vector3(0, 0.06, 0), Vector3(0.2, 0.15, 0.21), OLIVE.darkened(0.05))
			MeshUtil.cyl(st, Vector3(0, 0.03, 0), 0.24, 0.025, OLIVE.darkened(0.05))
			MeshUtil.cyl(st, Vector3(0, 0.09, 0), 0.2, 0.04, team)
			if u.kind == "ametrallador":
				MeshUtil.box(st, Vector3(0, 0.0, 0.18), Vector3(0.18, 0.05, 0.03), DARK)   # gafas
			return true
		"comando":
			MeshUtil.sph(st, Vector3(0, 0.07, -0.02), Vector3(0.19, 0.1, 0.19), team)       # boina del equipo
			MeshUtil.box(st, Vector3(0.1, 0.1, 0.0), Vector3(0.1, 0.03, 0.14), team.darkened(0.2))
			MeshUtil.box(st, Vector3(0, 0.02, 0.172), Vector3(0.2, 0.05, 0.02), DARK)      # gafas
			MeshUtil.box(st, Vector3(0, -0.07, 0.15), Vector3(0.14, 0.04, 0.04), DARK)     # pintura
			return false
		"bazuca":
			MeshUtil.sph(st, Vector3(0, 0.06, 0), Vector3(0.2, 0.15, 0.21), Color(0.28, 0.34, 0.22))
			MeshUtil.box(st, Vector3(0, 0.0, 0.18), Vector3(0.18, 0.05, 0.03), DARK)
			MeshUtil.box(st, Vector3(0, 0.14, 0.12), Vector3(0.06, 0.04, 0.06), DARK)
			return true
		"chaman":
			# Cuernos y plumas sobre una máscara de cráneo
			MeshUtil.sph(st, Vector3(0, 0.09, -0.01), Vector3(0.18, 0.1, 0.18), BONE.darkened(0.15))
			for sx in [-1.0, 1.0]:
				rod(st, Vector3(0.1 * sx, 0.1, 0.0), Vector3(0.22 * sx, 0.3, 0.0), 0.05, BONE)
			for i in 5:
				var cols := [team, GOLD, Color(0.9, 0.3, 0.2), Color(0.2, 0.7, 0.4), team]
				rod(st, Vector3(-0.12 + 0.06 * float(i), 0.14, -0.1), Vector3(-0.2 + 0.1 * float(i), 0.4 - 0.04 * absf(float(i) - 2.0), -0.2), 0.04, cols[i])
			MeshUtil.box(st, Vector3(-0.06, -0.04, 0.17), Vector3(0.06, 0.025, 0.02), team)   # pintura facial
			MeshUtil.box(st, Vector3(0.06, -0.04, 0.17), Vector3(0.06, 0.025, 0.02), team)
			return false
		"sacerdote":
			MeshUtil.cone(st, Vector3(0, 0.25, 0), 0.17, 0.38, WHITE)
			MeshUtil.cyl(st, Vector3(0, 0.07, 0), 0.18, 0.06, GOLD)
			MeshUtil.sph(st, Vector3(0, 0.12, 0.17), Vector3(0.025, 0.025, 0.02), team)
			return false
		"profeta":
			MeshUtil.sph(st, Vector3(0, 0.05, -0.02), Vector3(0.2, 0.17, 0.2), Color(0.38, 0.22, 0.45))
			MeshUtil.box(st, Vector3(0, -0.1, -0.15), Vector3(0.24, 0.34, 0.08), Color(0.38, 0.22, 0.45))
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.19, 0.04, GOLD)
			return false
		"monje":
			MeshUtil.sph(st, Vector3(0, 0.04, -0.06), Vector3(0.21, 0.19, 0.21), Color(0.42, 0.29, 0.18))   # capucha
			MeshUtil.box(st, Vector3(0, -0.1, -0.14), Vector3(0.26, 0.26, 0.1), Color(0.42, 0.29, 0.18))
			return false
		"predicador":
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.3, 0.03, Color(0.1, 0.1, 0.12))
			MeshUtil.cyl(st, Vector3(0, 0.2, 0), 0.17, 0.2, Color(0.1, 0.1, 0.12))
			MeshUtil.cyl(st, Vector3(0, 0.12, 0), 0.175, 0.04, team)
			return true
		"misionero":
			MeshUtil.sph(st, Vector3(0, 0.07, 0), Vector3(0.2, 0.15, 0.2), Color(0.86, 0.8, 0.66))
			MeshUtil.cyl(st, Vector3(0, 0.03, 0), 0.27, 0.03, Color(0.86, 0.8, 0.66))
			MeshUtil.cyl(st, Vector3(0, 0.08, 0), 0.2, 0.035, team)
			return true
		"capellan":
			MeshUtil.sph(st, Vector3(0, 0.06, 0), Vector3(0.2, 0.15, 0.21), OLIVE.darkened(0.05))
			MeshUtil.cyl(st, Vector3(0, 0.03, 0), 0.24, 0.025, OLIVE.darkened(0.05))
			MeshUtil.box(st, Vector3(0, 0.1, 0.205), Vector3(0.03, 0.1, 0.01), WHITE)
			MeshUtil.box(st, Vector3(0, 0.12, 0.205), Vector3(0.09, 0.03, 0.01), WHITE)
			return true
		"guia":
			MeshUtil.cyl(st, Vector3(0, 0.1, 0), 0.19, 0.04, GOLD)
			for i in 12:
				var a := TAU * float(i) / 12.0
				MeshUtil.sph(st, Vector3(cos(a) * 0.3, 0.38 + sin(a) * 0.04, sin(a) * 0.04 - 0.1), Vector3(0.03, 0.03, 0.03), GOLD.lightened(0.3))
			return false
	return false


# ---------------------------------------------------------------- Persona: piernas

static func leg(st: SurfaceTool, u, skin: Color, foot_only: bool) -> void:
	var p := pal(u)
	var t: int = u.epoch_tier
	var boots: Color = p.boots
	if foot_only:
		# Túnica larga: solo se ven los pies
		MeshUtil.box(st, Vector3(0, -0.76, 0.05), Vector3(0.14, 0.09, 0.26), boots)
		return
	var pants: Color = p.pants
	if t == 0 and u.cls != "villager":
		MeshUtil.box(st, Vector3(0, -0.34, 0), Vector3(0.17, 0.68, 0.19), skin)
		MeshUtil.box(st, Vector3(0, -0.62, 0.0), Vector3(0.19, 0.06, 0.21), LEATHER)   # tiras de cuero
		MeshUtil.box(st, Vector3(0, -0.5, 0.0), Vector3(0.19, 0.05, 0.21), LEATHER)
		MeshUtil.box(st, Vector3(0, -0.74, 0.04), Vector3(0.19, 0.1, 0.3), boots)
		return
	if t == 1 and u.cls != "villager":
		MeshUtil.box(st, Vector3(0, -0.2, 0), Vector3(0.18, 0.4, 0.2), pants)
		MeshUtil.box(st, Vector3(0, -0.6, 0), Vector3(0.15, 0.4, 0.17), skin)
		MeshUtil.box(st, Vector3(0, -0.75, 0.04), Vector3(0.17, 0.09, 0.28), LEATHER)   # sandalia
		MeshUtil.box(st, Vector3(0, -0.62, 0.0), Vector3(0.17, 0.04, 0.19), LEATHER)
		return
	if t == 4 and u.cls != "villager":
		MeshUtil.box(st, Vector3(0, -0.14, 0), Vector3(0.26, 0.3, 0.26), pants)           # gregüescos
		MeshUtil.box(st, Vector3(0, -0.14, 0.131), Vector3(0.06, 0.3, 0.01), p.tunic)     # tajos
		MeshUtil.box(st, Vector3(0, -0.42, 0), Vector3(0.15, 0.3, 0.17), WHITE.darkened(0.1))   # medias
		MeshUtil.box(st, Vector3(0, -0.65, 0.01), Vector3(0.18, 0.28, 0.2), boots)
		MeshUtil.box(st, Vector3(0, -0.76, 0.05), Vector3(0.19, 0.08, 0.3), boots)
		return
	MeshUtil.box(st, Vector3(0, -0.3, 0), Vector3(0.18, 0.6, 0.2), pants)
	var tall := t >= 2 and t != 5
	if t == 5:
		MeshUtil.box(st, Vector3(0, -0.6, 0.0), Vector3(0.19, 0.3, 0.21), Color(0.08, 0.08, 0.08))   # polainas
	elif tall:
		MeshUtil.box(st, Vector3(0, -0.6, 0.0), Vector3(0.19, 0.3, 0.21), boots)
	MeshUtil.box(st, Vector3(0, -0.76, 0.05), Vector3(0.19, 0.09, 0.3), boots)


# ---------------------------------------------------------------- Persona: brazos

static func arm(st: SurfaceTool, u, right: bool, skin: Color) -> void:
	var p := pal(u)
	var t: int = u.epoch_tier
	var team := tc(u)
	var sleeve: Color = p.tunic
	var bare := false
	if u.cls == "religious":
		sleeve = Color(0.9, 0.88, 0.8) if t != 6 else OLIVE
		match t:
			0: sleeve = Color(0.56, 0.42, 0.25)
			2: sleeve = Color(0.45, 0.27, 0.52)
			3: sleeve = Color(0.42, 0.29, 0.18)
			4: sleeve = Color(0.14, 0.14, 0.17)
			5: sleeve = Color(0.8, 0.72, 0.54)
			7: sleeve = Color(0.95, 0.95, 0.97)
	elif t == 0 and u.cls != "villager":
		bare = true
	elif t == 2 and u.cls != "villager" and u.cls != "ranged":
		sleeve = IRON
	elif t == 3 and u.cls != "villager":
		sleeve = IRON
	elif t == 4 and u.cls != "villager" and u.cls != "ranged" and u.kind != "arcabucero":
		sleeve = p.tunic
	var wide := 0.12 if u.cls != "religious" else 0.16
	var base: Color = skin if bare else sleeve
	var fore: Color = skin if (bare or t == 1 or (t <= 1 and u.cls != "villager")) else sleeve
	if u.cls == "religious":
		fore = sleeve
	MeshUtil.box(st, Vector3(0, -0.15, 0), Vector3(wide, 0.32, wide), base)
	# Antebrazo doblado hacia delante
	var elbow := Vector3(0, -0.3, 0)
	rod(st, elbow, HAND, wide * 0.9, fore)
	if t >= 3 and u.cls != "religious" and u.cls != "villager":
		rod(st, elbow + Vector3(0, -0.02, 0.01), elbow + (HAND - elbow) * 0.7, wide * 1.15, IRON.darkened(0.1) if t < 6 else sleeve.darkened(0.1))
	MeshUtil.sph(st, HAND, Vector3(0.075, 0.075, 0.075), skin)
	# Hombrera / brazalete del equipo
	if t >= 6 and u.cls != "villager":
		MeshUtil.box(st, Vector3(0, -0.1, 0), Vector3(wide + 0.02, 0.07, wide + 0.02), team)
	elif t == 2 and u.cls != "villager":
		MeshUtil.sph(st, Vector3(0, 0.03, 0), Vector3(0.1, 0.07, 0.1), IRON)
	elif t >= 3 and t <= 4 and u.cls != "villager" and u.cls != "religious" and u.cls != "ranged":
		MeshUtil.sph(st, Vector3(0, 0.03, 0), Vector3(0.11, 0.08, 0.11), STEEL.darkened(0.1))
	if right:
		_weapon_right(st, u)
	else:
		_item_left(st, u)


static func muzzle_of(kind: String) -> Vector3:
	match kind:
		"arcabucero": return HAND + Vector3(0, 0.07, 1.0)
		"fusilero": return HAND + Vector3(0, 0.08, 1.2)
		"soldado": return HAND + Vector3(0, 0.08, 1.0)
		"ametrallador": return HAND + Vector3(0, 0.1, 0.95)
		"comando": return HAND + Vector3(0, 0.09, 0.72)
		"ballestero": return HAND + Vector3(0, 0.08, 0.6)
		"antitanque": return HAND + Vector3(0, 0.22, 0.85)
		"bazuca": return HAND + Vector3(0, 0.22, 1.0)
		"operador": return HAND + Vector3(0, 0.09, 0.95)
		"androide": return HAND + Vector3(0, 0.09, 0.9)
	return HAND + Vector3(0, 0, 0.5)


## Arma procedural suelta (sin brazo), con el origen en el hombro del esquema antiguo; la usa CharacterLibrary.
static func weapon_mesh(u) -> ArrayMesh:
	return MeshUtil.cached("uwp:%s:%d" % [u.kind, u.team], func(st: SurfaceTool): _weapon_right(st, u))


## Objeto de la mano izquierda (el arco del arquero), con el origen en la mano del esquema antiguo; lo usa CharacterLibrary.
static func item_left_mesh(u) -> ArrayMesh:
	return MeshUtil.cached("uil:%s:%d" % [u.kind, u.team], func(st: SurfaceTool): _item_left(st, u))


static func _weapon_right(st: SurfaceTool, u) -> void:
	var h := HAND
	var team := tc(u)
	match u.kind:
		"garrotero":
			rod(st, h + Vector3(0, -0.14, -0.06), h + Vector3(0, 0.55, 0.3), 0.07, WOOD)
			MeshUtil.sph(st, h + Vector3(0, 0.6, 0.33), Vector3(0.13, 0.15, 0.13), WOOD.darkened(0.15))
			for i in 4:
				var a := TAU * float(i) / 4.0
				MeshUtil.cone(st, h + Vector3(cos(a) * 0.07, 0.6, 0.33 + sin(a) * 0.07), 0.025, 0.07, BONE)
		"hondero":
			rod(st, h, h + Vector3(0, 0.34, 0.08), 0.015, LEATHER)
			MeshUtil.sph(st, h + Vector3(0, 0.36, 0.09), Vector3(0.05, 0.04, 0.05), LEATHER.lightened(0.15))
		"lancero":
			rod(st, h + Vector3(0, -0.5, -0.55), h + Vector3(0, 1.3, 0.7), 0.05, WOOD)
			spike(st, h + Vector3(0, 1.3, 0.7), h + Vector3(0, 1.62, 0.89), 0.07, BRONZE)
		"piquero":
			rod(st, h + Vector3(0, -0.7, -0.85), h + Vector3(0, 2.1, 1.35), 0.055, WOOD)
			spike(st, h + Vector3(0, 2.1, 1.35), h + Vector3(0, 2.42, 1.55), 0.055, STEEL)
			MeshUtil.box(st, h + Vector3(0, 1.95, 1.27), Vector3(0.04, 0.2, 0.04), team)
		"espadachin":
			rod(st, h + Vector3(0, 0.0, 0.0), h + Vector3(0, 0.78, 0.5), 0.06, STEEL)
			rod(st, h + Vector3(-0.1, 0.02, 0.0), h + Vector3(0.1, 0.02, 0.0), 0.04, BRONZE)
			MeshUtil.sph(st, h + Vector3(0, -0.07, -0.04), Vector3(0.04, 0.04, 0.04), BRONZE)
		"rodelero":
			rod(st, h + Vector3(0, 0.0, 0.0), h + Vector3(0, 0.82, 0.6), 0.03, STEEL.lightened(0.1))
			MeshUtil.sph(st, h + Vector3(0, 0.02, 0.04), Vector3(0.1, 0.07, 0.1), BRONZE)
		"coracero":
			rod(st, h, h + Vector3(0, 0.85, 0.4), 0.04, STEEL, 0.07)
			rod(st, h + Vector3(-0.08, 0.02, 0.0), h + Vector3(0.08, 0.02, 0.0), 0.04, GOLD)
		"husar":
			rod(st, h, h + Vector3(0, 0.55, 0.3), 0.035, STEEL, 0.07)
			rod(st, h + Vector3(0, 0.55, 0.3), h + Vector3(0, 0.78, 0.5), 0.035, STEEL, 0.05)
			rod(st, h + Vector3(-0.08, 0.02, 0.0), h + Vector3(0.08, 0.02, 0.0), 0.035, GOLD)
		"jinete":
			rod(st, h + Vector3(0, -0.2, -0.9), h + Vector3(0, 0.15, 1.7), 0.05, WOOD)
			spike(st, h + Vector3(0, 0.15, 1.7), h + Vector3(0, 0.2, 2.0), 0.06, IRON)
			MeshUtil.box(st, h + Vector3(0, 0.1, 1.45), Vector3(0.02, 0.2, 0.34), team)
		"caballero":
			rod(st, h + Vector3(0, -0.25, -0.95), h + Vector3(0, 0.2, 2.0), 0.06, WOOD)
			spike(st, h + Vector3(0, 0.2, 2.0), h + Vector3(0, 0.26, 2.35), 0.07, STEEL)
			MeshUtil.box(st, h + Vector3(0, 0.1, 1.65), Vector3(0.02, 0.26, 0.42), team)
		"granadero":
			MeshUtil.sph(st, h + Vector3(0, 0.1, 0.1), Vector3(0.1, 0.1, 0.1), Color(0.12, 0.12, 0.14))
			rod(st, h + Vector3(0, 0.18, 0.1), h + Vector3(0, 0.26, 0.12), 0.02, WOOD)
			MeshUtil.sph(st, h + Vector3(0, 0.28, 0.12), Vector3(0.025, 0.025, 0.025), Color(1.0, 0.7, 0.2))
		"ballestero":
			rod(st, h + Vector3(0, 0.0, -0.4), h + Vector3(0, 0.02, 0.55), 0.08, WOOD)
			rod(st, h + Vector3(-0.34, 0.0, 0.42), h + Vector3(0.34, 0.0, 0.42), 0.05, DARK, 0.05)
			rod(st, h + Vector3(-0.34, 0.0, 0.42), h + Vector3(0.0, 0.05, 0.05), 0.012, BONE)
			rod(st, h + Vector3(0.34, 0.0, 0.42), h + Vector3(0.0, 0.05, 0.05), 0.012, BONE)
			rod(st, h + Vector3(0, 0.06, 0.05), h + Vector3(0, 0.06, 0.55), 0.03, IRON)
		"arcabucero":
			rod(st, h + Vector3(0, -0.04, -0.4), h + Vector3(0, 0.0, 0.1), 0.09, WOOD)
			rod(st, h + Vector3(0, 0.03, 0.0), h + Vector3(0, 0.07, 1.0), 0.05, DARK)
			MeshUtil.sph(st, h + Vector3(0.05, 0.08, 0.05), Vector3(0.04, 0.04, 0.04), BRONZE)
			rod(st, h + Vector3(0, -0.02, -0.4), h + Vector3(0, -0.14, -0.56), 0.07, WOOD)
		"fusilero":
			rod(st, h + Vector3(0, -0.04, -0.45), h + Vector3(0, 0.0, 0.2), 0.09, WOOD)
			rod(st, h + Vector3(0, 0.03, 0.0), h + Vector3(0, 0.08, 1.15), 0.04, DARK)
			rod(st, h + Vector3(0, 0.08, 1.1), h + Vector3(0, 0.1, 1.55), 0.02, STEEL)    # bayoneta
			rod(st, h + Vector3(0, -0.02, -0.45), h + Vector3(0, -0.14, -0.6), 0.07, WOOD)
		"soldado":
			rod(st, h + Vector3(0, -0.04, -0.4), h + Vector3(0, 0.0, 0.25), 0.08, WOOD)
			rod(st, h + Vector3(0, 0.03, 0.0), h + Vector3(0, 0.08, 1.0), 0.04, DARK)
			MeshUtil.box(st, h + Vector3(0, 0.1, 0.1), Vector3(0.03, 0.04, 0.1), DARK)
		"ametrallador":
			rod(st, h + Vector3(0, 0.0, -0.3), h + Vector3(0, 0.08, 0.6), 0.1, DARK)
			tube(st, h + Vector3(0, 0.1, 0.5), h + Vector3(0, 0.11, 0.98), 0.045, IRON.darkened(0.25))
			MeshUtil.box(st, h + Vector3(0.12, -0.04, 0.05), Vector3(0.12, 0.16, 0.2), OLIVE.darkened(0.1))
			for i in 4:
				MeshUtil.box(st, h + Vector3(0.12, -0.15 - 0.06 * float(i), 0.05 + 0.02 * float(i)), Vector3(0.03, 0.05, 0.04), GOLD)
			rod(st, h + Vector3(0, 0.1, 0.8), h + Vector3(-0.1, -0.2, 0.75), 0.02, DARK)
			rod(st, h + Vector3(0, 0.1, 0.8), h + Vector3(0.1, -0.2, 0.75), 0.02, DARK)
			rod(st, h + Vector3(0, 0.0, -0.3), h + Vector3(0, -0.12, -0.5), 0.09, WOOD.darkened(0.2))
		"comando":
			rod(st, h + Vector3(0, -0.02, -0.28), h + Vector3(0, 0.08, 0.6), 0.07, DARK)
			rod(st, h + Vector3(0, 0.06, 0.4), h + Vector3(0, 0.08, 0.72), 0.03, DARK)
			MeshUtil.box(st, h + Vector3(0, 0.15, 0.25), Vector3(0.05, 0.05, 0.18), Color(0.1, 0.1, 0.12))   # mira
			MeshUtil.box(st, h + Vector3(0, -0.14, 0.12), Vector3(0.05, 0.2, 0.07), DARK)     # cargador
			rod(st, h + Vector3(0, 0.0, -0.28), h + Vector3(0, -0.1, -0.45), 0.06, DARK)
		"antitanque":
			tube(st, h + Vector3(0, 0.14, -0.6), h + Vector3(0, 0.24, 0.85), 0.085, Color(0.26, 0.3, 0.22))
			spike(st, h + Vector3(0, 0.12, -0.55), h + Vector3(0, 0.1, -0.78), 0.12, DARK)
			MeshUtil.box(st, h + Vector3(0, 0.32, 0.2), Vector3(0.04, 0.1, 0.1), DARK)
			MeshUtil.cyl(st, h + Vector3(0, 0.22, 0.8), 0.1, 0.05, team, Vector3(PI * 0.5, 0, 0))
		"bazuca":
			tube(st, h + Vector3(0, 0.15, -0.7), h + Vector3(0, 0.26, 1.0), 0.1, Color(0.3, 0.34, 0.26))
			spike(st, h + Vector3(0, 0.26, 0.92), h + Vector3(0, 0.27, 1.3), 0.09, team)    # cohete con la punta del equipo
			MeshUtil.cyl(st, h + Vector3(0, 0.15, -0.66), 0.13, 0.06, DARK, Vector3(PI * 0.5, 0, 0))
			MeshUtil.box(st, h + Vector3(0, 0.38, 0.1), Vector3(0.04, 0.12, 0.14), DARK)
		"chaman":
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0, 1.0, 0.08), 0.06, WOOD.darkened(0.1))
			MeshUtil.sph(st, h + Vector3(0, 1.1, 0.1), Vector3(0.12, 0.12, 0.12), BONE)
			MeshUtil.box(st, h + Vector3(0, 1.08, 0.2), Vector3(0.1, 0.04, 0.02), DARK)
			for i in 3:
				rod(st, h + Vector3(0, 0.95 - 0.08 * float(i), 0.08), h + Vector3(0.1 + 0.05 * float(i), 0.8 - 0.1 * float(i), 0.1), 0.03, [team, GOLD, Color(0.9, 0.3, 0.2)][i])
		"sacerdote":
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0, 1.1, 0.08), 0.05, WOOD)
			MeshUtil.cyl(st, h + Vector3(0, 1.2, 0.1), 0.15, 0.04, GOLD, Vector3(PI * 0.5, 0, 0))
			for i in 8:
				var a := TAU * float(i) / 8.0
				spike(st, h + Vector3(cos(a) * 0.15, 1.2 + sin(a) * 0.15, 0.1), h + Vector3(cos(a) * 0.26, 1.2 + sin(a) * 0.26, 0.1), 0.035, GOLD)
		"profeta":
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0, 1.15, 0.08), 0.05, WOOD.lightened(0.1))
			rod(st, h + Vector3(0, 1.15, 0.08), h + Vector3(0.0, 1.35, 0.3), 0.05, WOOD.lightened(0.1))
			rod(st, h + Vector3(0, 1.35, 0.3), h + Vector3(0.0, 1.22, 0.42), 0.05, WOOD.lightened(0.1))
			MeshUtil.sph(st, h + Vector3(0, 1.2, 0.44), Vector3(0.06, 0.06, 0.06), GOLD)
		"monje":
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0, 1.15, 0.08), 0.05, WOOD)
			for i in 8:
				var a := TAU * float(i) / 8.0
				MeshUtil.sph(st, h + Vector3(cos(a) * 0.1, 1.28 + sin(a) * 0.1, 0.1), Vector3(0.035, 0.035, 0.035), GOLD)
		"predicador":
			pass
		"misionero":
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0, 1.1, 0.08), 0.05, WOOD)
			rod(st, h + Vector3(0, 1.1, 0.08), h + Vector3(0, 1.45, 0.1), 0.07, GOLD)
			rod(st, h + Vector3(-0.13, 1.35, 0.1), h + Vector3(0.13, 1.35, 0.1), 0.06, GOLD)
		"capellan":
			rod(st, h + Vector3(0, -0.2, 0.0), h + Vector3(0, 0.0, 0.14), 0.02, GOLD)
		"guia":
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0, 1.1, 0.08), 0.04, GOLD.darkened(0.15))
			MeshUtil.sph(st, h + Vector3(0, 1.28, 0.1), Vector3(0.14, 0.14, 0.14), Color(1.0, 0.95, 0.7))
			for i in 8:
				var a := TAU * float(i) / 8.0
				MeshUtil.sph(st, h + Vector3(cos(a) * 0.24, 1.28 + sin(a) * 0.24, 0.1), Vector3(0.03, 0.03, 0.03), GOLD)
		"aldeano":
			pass
		"operador":
			# Fusil de precisión con mira digital y piloto cian
			rod(st, h + Vector3(0, -0.01, -0.34), h + Vector3(0, 0.06, 0.55), 0.09, Color(0.16, 0.18, 0.22), 0.12)
			rod(st, h + Vector3(0, 0.07, 0.5), h + Vector3(0, 0.09, 0.98), 0.035, DARK)
			MeshUtil.box(st, h + Vector3(0, 0.18, 0.14), Vector3(0.07, 0.07, 0.24), Color(0.25, 0.28, 0.32))
			MeshUtil.box(st, h + Vector3(0, 0.18, 0.27), Vector3(0.05, 0.05, 0.02), MeshUtil.glow(Color(0.3, 0.95, 1.0)))
			MeshUtil.box(st, h + Vector3(0, 0.07, 0.12), Vector3(0.11, 0.025, 0.46), MeshUtil.glow(Color(0.3, 0.95, 1.0)))
			MeshUtil.box(st, h + Vector3(0, -0.11, 0.14), Vector3(0.055, 0.18, 0.08), DARK)
		"androide":
			MeshUtil.box(st, h + Vector3(0, 0.07, 0.16), Vector3(0.13, 0.15, 0.74), Color(0.85, 0.88, 0.92))
			MeshUtil.box(st, h + Vector3(0, 0.09, 0.66), Vector3(0.075, 0.08, 0.34), Color(0.2, 0.22, 0.27))
			MeshUtil.box(st, h + Vector3(0, 0.09, 0.2), Vector3(0.14, 0.03, 0.5), MeshUtil.glow(Color(0.3, 0.95, 1.0)))
			MeshUtil.sph(st, h + Vector3(0, 0.09, 0.86), Vector3(0.035, 0.035, 0.035), MeshUtil.glow(Color(0.3, 0.95, 1.0)))
			MeshUtil.box(st, h + Vector3(0, -0.06, -0.04), Vector3(0.06, 0.16, 0.09), Color(0.2, 0.22, 0.27))
		"dron":
			# Mando de control con antenas y pantalla, sujeto con las dos manos
			var c := h + Vector3(-0.12, 0.06, 0.12)
			MeshUtil.box(st, c, Vector3(0.36, 0.07, 0.2), Color(0.18, 0.2, 0.24))
			MeshUtil.box(st, c + Vector3(0, 0.05, -0.02), Vector3(0.22, 0.02, 0.13), MeshUtil.glow(Color(0.3, 0.95, 1.0)))
			for sx in [-1.0, 1.0]:
				rod(st, c + Vector3(0.14 * sx, 0.02, 0.08), c + Vector3(0.2 * sx, 0.3, 0.14), 0.018, DARK)
				MeshUtil.sph(st, c + Vector3(0.2 * sx, 0.31, 0.14), Vector3(0.022, 0.022, 0.022), team)
		"oraculo":
			# Bastón de raíz viva con una semilla de luz
			var root := Color(0.82, 0.76, 0.62)
			rod(st, h + Vector3(0, -0.9, -0.1), h + Vector3(0.0, 0.3, 0.02), 0.05, root)
			rod(st, h + Vector3(0.0, 0.3, 0.02), h + Vector3(0.05, 1.05, 0.09), 0.045, root)
			rod(st, h + Vector3(0, -0.6, -0.05), h + Vector3(0.02, 0.9, 0.12), 0.016, MeshUtil.glow(Color(0.75, 0.95, 0.35)))
			for i in 3:
				var a := TAU * float(i) / 3.0
				var mid := h + Vector3(0.05 + cos(a) * 0.17, 1.25, 0.09 + sin(a) * 0.17)
				rod(st, h + Vector3(0.05, 1.02, 0.09), mid, 0.03, root)
				rod(st, mid, h + Vector3(0.05 + cos(a) * 0.08, 1.45, 0.09 + sin(a) * 0.08), 0.022, root)
			MeshUtil.sph(st, h + Vector3(0.05, 1.27, 0.09), Vector3(0.11, 0.11, 0.11), MeshUtil.glow(Color(0.7, 1.0, 0.75)))


static func _item_left(st: SurfaceTool, u) -> void:
	var h := HAND
	var team := tc(u)
	var tilt := Vector3(PI * 0.5, 0, 0)
	match u.kind:
		"lancero":
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.04), 0.3, 0.05, team, tilt)
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.08), 0.12, 0.05, BRONZE, tilt)
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.0), 0.31, 0.04, WOOD.darkened(0.2), tilt)
		"espadachin":
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.04), 0.3, 0.05, STEEL, tilt)
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.0), 0.32, 0.04, team, tilt)
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.08), 0.11, 0.05, STEEL.darkened(0.2), tilt)
			rod(st, h + Vector3(-0.1, -0.3, 0.08), h + Vector3(-0.1, 0.3, 0.08), 0.04, team.lightened(0.25))
		"jinete":
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.04), 0.27, 0.05, team, tilt)
			MeshUtil.cyl(st, h + Vector3(-0.1, 0.0, 0.08), 0.1, 0.05, IRON, tilt)
		"caballero":
			MeshUtil.box(st, h + Vector3(-0.1, 0.02, 0.05), Vector3(0.5, 0.56, 0.05), team)
			MeshUtil.box(st, h + Vector3(-0.1, -0.33, 0.05), Vector3(0.34, 0.2, 0.05), team, 0.0, Vector3(0, 0, 0.0))
			MeshUtil.box(st, h + Vector3(-0.1, 0.02, 0.085), Vector3(0.08, 0.5, 0.02), WHITE)
			MeshUtil.box(st, h + Vector3(-0.1, 0.1, 0.085), Vector3(0.4, 0.08, 0.02), WHITE)
			MeshUtil.box(st, h + Vector3(-0.1, 0.02, 0.0), Vector3(0.52, 0.58, 0.04), STEEL.darkened(0.25))
		"rodelero":
			MeshUtil.cyl(st, h + Vector3(-0.08, 0.0, 0.04), 0.2, 0.05, STEEL.darkened(0.1), tilt)
			MeshUtil.cyl(st, h + Vector3(-0.08, 0.0, 0.07), 0.07, 0.05, team, tilt)
		"mediador":
			# Tableta con pantalla y un pequeño holograma del equipo
			MeshUtil.box(st, h + Vector3(0.02, 0.06, 0.06), Vector3(0.3, 0.03, 0.22), Color(0.18, 0.2, 0.24))
			MeshUtil.box(st, h + Vector3(0.02, 0.08, 0.06), Vector3(0.26, 0.012, 0.18), MeshUtil.glow(Color(0.35, 0.9, 1.0)))
			for i in 3:
				MeshUtil.box(st, h + Vector3(0.02, 0.15 + 0.055 * float(i), 0.06), Vector3(0.2 - 0.05 * float(i), 0.018, 0.012),
					MeshUtil.glow(team.lightened(0.35)))
		"arquero":
			# Arco vertical con cuerda
			var pts := [Vector3(0, -0.6, -0.1), Vector3(0, -0.3, 0.07), Vector3(0, 0.0, 0.12), Vector3(0, 0.3, 0.07), Vector3(0, 0.6, -0.1)]
			for i in 4:
				rod(st, h + pts[i], h + pts[i + 1], 0.045, WOOD.lightened(0.05))
			rod(st, h + pts[0], h + pts[4], 0.012, BONE)
			MeshUtil.box(st, h + Vector3(0, 0.0, 0.12), Vector3(0.06, 0.12, 0.07), LEATHER)
		"predicador", "misionero":
			MeshUtil.box(st, h + Vector3(0, 0.02, 0.03), Vector3(0.2, 0.05, 0.27), Color(0.16, 0.12, 0.1))
			MeshUtil.box(st, h + Vector3(0, 0.05, 0.03), Vector3(0.17, 0.02, 0.24), WHITE.darkened(0.1))
			MeshUtil.box(st, h + Vector3(0, 0.003, 0.03), Vector3(0.06, 0.005, 0.12), GOLD)
		"capellan":
			MeshUtil.box(st, h + Vector3(0, 0.02, 0.03), Vector3(0.19, 0.05, 0.26), Color(0.12, 0.12, 0.14))
			MeshUtil.box(st, h + Vector3(0, 0.05, 0.03), Vector3(0.16, 0.02, 0.22), WHITE.darkened(0.1))
		"ametrallador", "arcabucero", "fusilero", "soldado", "comando", "ballestero", "antitanque", "bazuca":
			pass
	# Brazalete del equipo en religiosos de la era moderna
	if u.kind == "capellan":
		MeshUtil.box(st, Vector3(0, -0.12, 0), Vector3(0.15, 0.08, 0.15), WHITE)


# ---------------------------------------------------------------- Herramientas y cargas del aldeano

static func tool_mesh(kind: String) -> ArrayMesh:
	return MeshUtil.cached("ut:" + kind, func(st: SurfaceTool):
		match kind:
			"axe":
				rod(st, Vector3(0, -0.15, -0.08), Vector3(0, 0.55, 0.3), 0.05, WOOD)
				rod(st, Vector3(0, 0.5, 0.28), Vector3(0, 0.62, 0.34), 0.05, IRON, 0.05)
				MeshUtil.box(st, Vector3(0, 0.56, 0.36), Vector3(0.04, 0.22, 0.2), IRON, 0.0, Vector3(0.5, 0, 0))
			"pick":
				rod(st, Vector3(0, -0.15, -0.08), Vector3(0, 0.55, 0.3), 0.05, WOOD)
				rod(st, Vector3(0, 0.52, 0.18), Vector3(0, 0.6, 0.5), 0.05, IRON.darkened(0.2))
				spike(st, Vector3(0, 0.6, 0.5), Vector3(0, 0.7, 0.66), 0.05, IRON.darkened(0.2))
				spike(st, Vector3(0, 0.5, 0.2), Vector3(0, 0.42, 0.04), 0.05, IRON.darkened(0.2))
			"hammer":
				rod(st, Vector3(0, -0.12, -0.05), Vector3(0, 0.38, 0.2), 0.045, WOOD)
				MeshUtil.box(st, Vector3(0, 0.42, 0.22), Vector3(0.14, 0.12, 0.2), IRON.darkened(0.25), 0.0, Vector3(0.5, 0, 0))
			"basket":
				MeshUtil.cyl(st, Vector3(0, 0.06, 0.05), 0.15, 0.2, Color(0.72, 0.55, 0.3))
				MeshUtil.cyl(st, Vector3(0, 0.17, 0.05), 0.13, 0.03, Color(0.95, 0.8, 0.25))
				for i in 4:
					MeshUtil.sph(st, Vector3(-0.06 + 0.04 * float(i), 0.2, 0.04 + 0.03 * sin(float(i) * 2.0)), Vector3(0.04, 0.04, 0.04), Color(0.9, 0.35, 0.2))
	)


static func bundle_mesh(res: String) -> ArrayMesh:
	return MeshUtil.cached("ubd:" + res, func(st: SurfaceTool):
		var sack := Color(0.7, 0.6, 0.42)
		MeshUtil.sph(st, Vector3(0, 0.0, 0), Vector3(0.22, 0.24, 0.16), sack)
		match res:
			"food":
				for i in 5:
					rod(st, Vector3(-0.1 + 0.05 * float(i), 0.1, -0.02), Vector3(-0.14 + 0.07 * float(i), 0.34, -0.02), 0.04, Color(0.92, 0.78, 0.25))
			"wood":
				for i in 3:
					tube(st, Vector3(-0.15, 0.05 + 0.1 * float(i), -0.02), Vector3(0.15, 0.05 + 0.1 * float(i), -0.02), 0.06, WOOD.lightened(0.1 * float(i)))
				MeshUtil.box(st, Vector3(0, 0.12, 0.05), Vector3(0.32, 0.03, 0.03), LEATHER)
			"stone":
				MeshUtil.sph(st, Vector3(-0.08, 0.2, 0), Vector3(0.11, 0.09, 0.1), Color(0.6, 0.6, 0.62))
				MeshUtil.sph(st, Vector3(0.08, 0.22, 0.03), Vector3(0.1, 0.1, 0.09), Color(0.5, 0.5, 0.54))
				MeshUtil.sph(st, Vector3(0.0, 0.3, 0), Vector3(0.08, 0.07, 0.08), Color(0.66, 0.65, 0.66))
			"gold":
				MeshUtil.sph(st, Vector3(-0.08, 0.2, 0), Vector3(0.1, 0.08, 0.09), GOLD)
				MeshUtil.sph(st, Vector3(0.08, 0.22, 0.03), Vector3(0.09, 0.09, 0.08), GOLD.lightened(0.15))
				MeshUtil.sph(st, Vector3(0.0, 0.3, 0), Vector3(0.07, 0.06, 0.07), GOLD)
	)


# ---------------------------------------------------------------- Efectos compartidos

static func flash_mesh() -> ArrayMesh:
	return MeshUtil.cached("uflash", func(st: SurfaceTool):
		var c := Color(1.0, 0.9, 0.5)
		MeshUtil.sph(st, Vector3(0, 0, 0.05), Vector3(0.11, 0.11, 0.11), c)
		spike(st, Vector3(0, 0, 0.0), Vector3(0, 0, 0.55), 0.09, c)
		spike(st, Vector3(0, 0, 0.0), Vector3(0.28, 0, 0.18), 0.05, c)
		spike(st, Vector3(0, 0, 0.0), Vector3(-0.28, 0, 0.18), 0.05, c)
		spike(st, Vector3(0, 0, 0.0), Vector3(0, 0.28, 0.18), 0.05, c)
		spike(st, Vector3(0, 0, 0.0), Vector3(0, -0.28, 0.18), 0.05, c)
	)


static func aura_ring_mesh() -> ArrayMesh:
	return MeshUtil.cached("uaura_ring", func(st: SurfaceTool):
		for i in 16:
			var a := TAU * float(i) / 16.0
			MeshUtil.box(st, Vector3(cos(a), 0, sin(a)), Vector3(0.2, 0.03, 0.3), WHITE, -a)
	)


static func aura_sparks_mesh() -> ArrayMesh:
	return MeshUtil.cached("uaura_sparks", func(st: SurfaceTool):
		for i in 6:
			var a := TAU * float(i) / 6.0
			MeshUtil.sph(st, Vector3(cos(a) * 0.7, 0.4 + 0.35 * float(i % 3), sin(a) * 0.7), Vector3(0.07, 0.07, 0.07), WHITE)
	)


# ---------------------------------------------------------------- Caballo

static func horse_body(u) -> ArrayMesh:
	var ci := coat_idx(u)
	var barded: bool = u.epoch_tier == 3 or u.epoch_tier == 4
	return MeshUtil.cached("uhb:%d:%d:%d" % [u.team, ci, int(barded) + 2 * u.epoch_tier], func(st: SurfaceTool):
		var coats := [Color(0.45, 0.3, 0.18), Color(0.17, 0.14, 0.13), Color(0.86, 0.85, 0.8), Color(0.58, 0.32, 0.16), Color(0.7, 0.55, 0.36)]
		var coat: Color = coats[ci]
		var mane := coat.darkened(0.55)
		var team := tc(u)
		MeshUtil.box(st, Vector3(0, 0.98, 0.0), Vector3(0.52, 0.56, 1.0), coat)
		MeshUtil.box(st, Vector3(0, 1.0, 0.5), Vector3(0.5, 0.62, 0.42), coat)
		MeshUtil.box(st, Vector3(0, 1.0, -0.5), Vector3(0.52, 0.6, 0.44), coat.darkened(0.04))
		MeshUtil.sph(st, Vector3(0, 1.02, -0.66), Vector3(0.28, 0.3, 0.2), coat)
		rod(st, Vector3(0, 1.2, 0.58), Vector3(0, 1.72, 0.9), 0.24, coat, 0.28)   # cuello
		rod(st, Vector3(0, 1.28, 0.55), Vector3(0, 1.76, 0.84), 0.07, mane, 0.12)  # crin
		MeshUtil.box(st, Vector3(0, 1.74, 1.02), Vector3(0.2, 0.24, 0.32), coat)   # cabeza
		rod(st, Vector3(0, 1.7, 1.1), Vector3(0, 1.56, 1.3), 0.15, coat.lightened(0.05), 0.14)   # hocico
		MeshUtil.box(st, Vector3(0, 1.56, 1.31), Vector3(0.12, 0.1, 0.06), coat.darkened(0.3))
		for sx in [-1.0, 1.0]:
			spike(st, Vector3(0.07 * sx, 1.84, 0.95), Vector3(0.08 * sx, 2.0, 0.92), 0.05, coat)
			MeshUtil.sph(st, Vector3(0.105 * sx, 1.78, 1.08), Vector3(0.03, 0.03, 0.03), Color(0.08, 0.06, 0.05))
		# Silla y manta con el color del equipo
		MeshUtil.box(st, Vector3(0, 1.28, -0.05), Vector3(0.6, 0.05, 0.62), team)
		MeshUtil.box(st, Vector3(0, 1.34, -0.02), Vector3(0.36, 0.07, 0.4), LEATHER)
		MeshUtil.box(st, Vector3(0.295, 1.0, -0.05), Vector3(0.03, 0.46, 0.5), team.darkened(0.1))
		MeshUtil.box(st, Vector3(-0.295, 1.0, -0.05), Vector3(0.03, 0.46, 0.5), team.darkened(0.1))
		MeshUtil.box(st, Vector3(0, 0.98, 0.3), Vector3(0.54, 0.05, 0.06), LEATHER)     # cincha
		if barded:
			# Caparazón de tela del equipo y testera metálica
			MeshUtil.box(st, Vector3(0, 0.95, 0.0), Vector3(0.58, 0.5, 0.95), team)
			MeshUtil.box(st, Vector3(0, 0.95, 0.0), Vector3(0.6, 0.08, 0.97), WHITE)
			MeshUtil.box(st, Vector3(0, 1.0, 0.5), Vector3(0.54, 0.56, 0.36), team.darkened(0.1))
			MeshUtil.box(st, Vector3(0, 1.8, 1.04), Vector3(0.23, 0.26, 0.24), IRON)
			MeshUtil.box(st, Vector3(0, 1.6, 1.28), Vector3(0.16, 0.16, 0.12), IRON)
			MeshUtil.box(st, Vector3(0, 1.4, 0.7), Vector3(0.3, 0.44, 0.3), IRON.darkened(0.1), 0.0, Vector3(-0.55, 0, 0))
		elif u.epoch_tier >= 5:
			MeshUtil.box(st, Vector3(0, 1.0, 0.0), Vector3(0.56, 0.1, 0.95), GOLD)    # galón
			MeshUtil.box(st, Vector3(0, 1.3, -0.5), Vector3(0.5, 0.04, 0.3), Color(0.2, 0.2, 0.22))
	)


static func horse_tail(u) -> ArrayMesh:
	return MeshUtil.cached("uht:%d" % coat_idx(u), func(st: SurfaceTool):
		var coats := [Color(0.45, 0.3, 0.18), Color(0.17, 0.14, 0.13), Color(0.86, 0.85, 0.8), Color(0.58, 0.32, 0.16), Color(0.7, 0.55, 0.36)]
		var c: Color = coats[coat_idx(u)].darkened(0.5)
		rod(st, Vector3(0, 0, 0), Vector3(0, -0.28, -0.14), 0.1, c, 0.12)
		rod(st, Vector3(0, -0.28, -0.14), Vector3(0, -0.62, -0.1), 0.08, c, 0.1)
	)


static func horse_leg(u, front: bool) -> ArrayMesh:
	return MeshUtil.cached("uhg:%d:%s" % [coat_idx(u), front], func(st: SurfaceTool):
		var coats := [Color(0.45, 0.3, 0.18), Color(0.17, 0.14, 0.13), Color(0.86, 0.85, 0.8), Color(0.58, 0.32, 0.16), Color(0.7, 0.55, 0.36)]
		var c: Color = coats[coat_idx(u)].darkened(0.1)
		var k := 1.0 if front else -1.0
		rod(st, Vector3(0, 0, 0), Vector3(0, -0.38, 0.03 * k), 0.15, c, 0.16)
		rod(st, Vector3(0, -0.38, 0.03 * k), Vector3(0, -0.66, -0.03 * k), 0.09, c, 0.09)
		MeshUtil.box(st, Vector3(0, -0.73, -0.01 * k), Vector3(0.11, 0.1, 0.13), Color(0.12, 0.1, 0.09))
	)


# ---------------------------------------------------------------- Vehículos y asedio

## Casco y orugas del tanque (la torreta y el cañón son nodos aparte).
static func tank_hull(u) -> ArrayMesh:
	return MeshUtil.cached("utkh:%d:%d" % [u.team, u.epoch_tier], func(st: SurfaceTool):
		var modern: bool = u.epoch_tier >= 7
		var hull := Color(0.4, 0.47, 0.3) if not modern else Color(0.38, 0.42, 0.34)
		var team := tc(u)
		var tr := Color(0.14, 0.14, 0.15)
		var w := 0.95 if not modern else 1.0
		# Oruga y faldones
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * w, 0.45, 0.0), Vector3(0.42, 0.5, 2.9), tr)
			MeshUtil.cyl(st, Vector3(sx * w, 0.45, 1.45), 0.25, 0.42, tr, Vector3(0, 0, PI * 0.5))
			MeshUtil.cyl(st, Vector3(sx * w, 0.45, -1.45), 0.25, 0.42, tr, Vector3(0, 0, PI * 0.5))
			MeshUtil.box(st, Vector3(sx * w, 0.88, 0.0), Vector3(0.5, 0.06, 3.0), hull.darkened(0.1))   # guardabarros
			for i in 5:
				MeshUtil.cyl(st, Vector3(sx * (w + 0.22), 0.4, -1.1 + 0.55 * float(i)), 0.2, 0.06, Color(0.32, 0.32, 0.34), Vector3(0, 0, PI * 0.5))
			if modern:
				MeshUtil.box(st, Vector3(sx * (w + 0.24), 0.66, 0.0), Vector3(0.05, 0.4, 2.7), hull.darkened(0.12))
		# Casco con glacis inclinado
		MeshUtil.box(st, Vector3(0, 0.78, -0.2), Vector3(1.6, 0.55, 2.4), hull)
		MeshUtil.box(st, Vector3(0, 0.86, 1.2), Vector3(1.5, 0.12, 1.1), hull.lightened(0.04), 0.0, Vector3(-0.4, 0, 0))
		MeshUtil.box(st, Vector3(0, 0.62, -1.45), Vector3(1.55, 0.55, 0.2), hull.darkened(0.05), 0.0, Vector3(0.2, 0, 0))
		# Cubierta del motor con rejillas y tubos de escape
		for i in 4:
			MeshUtil.box(st, Vector3(0, 1.08, -1.2 + 0.18 * float(i)), Vector3(1.0, 0.03, 0.08), DARK)
		tube(st, Vector3(-0.6, 1.0, -1.5), Vector3(-0.6, 1.2, -1.5), 0.06, DARK)
		tube(st, Vector3(0.6, 1.0, -1.5), Vector3(0.6, 1.2, -1.5), 0.06, DARK)
		MeshUtil.box(st, Vector3(0, 1.1, 0.7), Vector3(0.5, 0.16, 0.3), hull.darkened(0.15))  # conductor
		MeshUtil.box(st, Vector3(0, 0.74, 1.41), Vector3(0.5, 0.05, 0.4), team)                 # marca del equipo
		MeshUtil.box(st, Vector3(-0.78, 1.0, -0.6), Vector3(0.3, 0.12, 0.9), Color(0.4, 0.3, 0.2))   # equipaje
		MeshUtil.box(st, Vector3(0.78, 1.0, -0.9), Vector3(0.3, 0.2, 0.5), team.darkened(0.2))
		if modern:
			MeshUtil.box(st, Vector3(0, 0.55, 1.55), Vector3(1.45, 0.4, 0.2), hull.darkened(0.2), 0.0, Vector3(0.7, 0, 0))
	)


static func tank_turret(u) -> ArrayMesh:
	return MeshUtil.cached("utkt:%d:%d" % [u.team, u.epoch_tier], func(st: SurfaceTool):
		var modern: bool = u.epoch_tier >= 7
		var hull := Color(0.42, 0.49, 0.32) if not modern else Color(0.4, 0.44, 0.36)
		var team := tc(u)
		if not modern:
			MeshUtil.cyl(st, Vector3(0, 0.22, -0.05), 0.62, 0.44, hull)
			MeshUtil.box(st, Vector3(0, 0.22, 0.5), Vector3(0.9, 0.4, 0.4), hull.lightened(0.04))
			MeshUtil.box(st, Vector3(0, 0.22, -0.7), Vector3(0.9, 0.3, 0.3), hull.darkened(0.05))    # cesta trasera
			MeshUtil.box(st, Vector3(0, 0.46, -0.8), Vector3(0.7, 0.1, 0.3), Color(0.4, 0.3, 0.2))
			MeshUtil.cyl(st, Vector3(0.28, 0.5, -0.1), 0.15, 0.08, hull.darkened(0.2))
			MeshUtil.sph(st, Vector3(-0.2, 0.58, -0.1), Vector3(0.1, 0.07, 0.1), skin_tone(u))      # jefe de carro
			MeshUtil.cyl(st, Vector3(-0.2, 0.5, -0.1), 0.15, 0.1, hull.darkened(0.2))
			MeshUtil.box(st, Vector3(0, 0.22, 0.0), Vector3(1.3, 0.1, 0.5), team)                    # franja del equipo
			rod(st, Vector3(0.45, 0.45, -0.8), Vector3(0.45, 1.5, -0.9), 0.025, DARK)                # antena
		else:
			MeshUtil.box(st, Vector3(0, 0.22, 0.0), Vector3(1.3, 0.4, 1.7), hull)
			MeshUtil.box(st, Vector3(0, 0.3, 0.9), Vector3(1.1, 0.34, 0.5), hull.lightened(0.04), 0.0, Vector3(-0.35, 0, 0))
			MeshUtil.box(st, Vector3(0, 0.22, -1.0), Vector3(1.2, 0.34, 0.5), hull.darkened(0.06))
			for sx in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(0.7 * sx, 0.24, 0.1), Vector3(0.12, 0.34, 1.1), hull.darkened(0.15))
				MeshUtil.box(st, Vector3(0.766 * sx, 0.26, 0.1), Vector3(0.02, 0.22, 0.8), team)      # panel del equipo
				for i in 3:
					tube(st, Vector3(0.52 * sx, 0.46, 0.6 - 0.1 * float(i)), Vector3(0.62 * sx, 0.62, 0.6 - 0.1 * float(i)), 0.03, DARK)
			MeshUtil.box(st, Vector3(-0.35, 0.5, -0.2), Vector3(0.3, 0.12, 0.3), DARK.lightened(0.1))   # mira térmica
			MeshUtil.cyl(st, Vector3(0.3, 0.5, -0.2), 0.18, 0.1, hull.darkened(0.2))
			MeshUtil.box(st, Vector3(0.3, 0.6, -0.2), Vector3(0.05, 0.05, 0.4), DARK)    # ametralladora
			rod(st, Vector3(-0.5, 0.45, -1.1), Vector3(-0.5, 1.3, -1.15), 0.025, DARK)
			MeshUtil.box(st, Vector3(0, 0.1, -1.18), Vector3(1.0, 0.1, 0.16), team)
	)


static func skin_tone(u) -> Color:
	return SKINS[skin_idx(u)]


static func tank_barrel(u) -> ArrayMesh:
	return MeshUtil.cached("utkb:%d" % u.epoch_tier, func(st: SurfaceTool):
		var modern: bool = u.epoch_tier >= 7
		var col := Color(0.2, 0.22, 0.2)
		var ln := 2.1 if not modern else 2.7
		var r := 0.085 if not modern else 0.11
		tube(st, Vector3(0, 0, 0.0), Vector3(0, 0, ln), r, col)
		MeshUtil.box(st, Vector3(0, 0, 0.35), Vector3(r * 4.0, r * 4.0, 0.7), hull_dark())   # mantelete
		if modern:
			tube(st, Vector3(0, 0, 1.2), Vector3(0, 0, 2.0), r * 1.35, col.lightened(0.1))
			MeshUtil.cyl(st, Vector3(0, r * 1.6, 1.8), r * 0.8, r * 0.7, col.lightened(0.15))
		else:
			MeshUtil.box(st, Vector3(0, 0, ln - 0.05), Vector3(r * 3.0, r * 2.4, 0.22), col.lightened(0.1))   # freno de boca
	)


static func hull_dark() -> Color:
	return Color(0.22, 0.26, 0.2)


static func catapult_base(u) -> ArrayMesh:
	return MeshUtil.cached("ucp:%d" % u.team, func(st: SurfaceTool):
		var team := tc(u)
		MeshUtil.box(st, Vector3(0, 0.62, 0), Vector3(1.2, 0.2, 2.3), WOOD)
		MeshUtil.box(st, Vector3(0, 0.78, 0.0), Vector3(0.3, 0.12, 2.0), WOOD.darkened(0.1))
		for sx in [-0.5, 0.5]:
			MeshUtil.box(st, Vector3(sx, 1.0, 0.0), Vector3(0.14, 0.75, 0.14), WOOD.darkened(0.25))
			rod(st, Vector3(sx, 0.7, -0.7), Vector3(sx, 1.35, 0.0), 0.09, WOOD.darkened(0.15))
			rod(st, Vector3(sx, 0.7, 0.7), Vector3(sx, 1.35, 0.0), 0.09, WOOD.darkened(0.15))
		MeshUtil.cyl(st, Vector3(0, 1.38, 0.0), 0.08, 1.2, LEATHER, Vector3(0, 0, PI * 0.5))   # eje del brazo
		MeshUtil.box(st, Vector3(0, 0.82, 1.05), Vector3(0.9, 0.1, 0.1), WOOD.darkened(0.3))    # tope
		# Rocas de munición y estandarte
		MeshUtil.sph(st, Vector3(0.3, 0.84, -0.95), Vector3(0.14, 0.12, 0.14), Color(0.55, 0.55, 0.58))
		MeshUtil.sph(st, Vector3(0.12, 0.84, -1.0), Vector3(0.12, 0.1, 0.12), Color(0.5, 0.5, 0.52))
		MeshUtil.box(st, Vector3(-0.55, 1.5, -0.95), Vector3(0.04, 1.1, 0.04), WOOD.lightened(0.2))
		MeshUtil.box(st, Vector3(-0.55, 1.85, -0.72), Vector3(0.03, 0.4, 0.46), team)
	)


static func catapult_arm() -> ArrayMesh:
	return MeshUtil.cached("uca", func(st: SurfaceTool):
		rod(st, Vector3(0, 0, 0.5), Vector3(0, 0, -1.55), 0.13, WOOD.lightened(0.1))
		MeshUtil.box(st, Vector3(0, 0.0, 0.5), Vector3(0.3, 0.22, 0.28), Color(0.5, 0.45, 0.4))      # contrapeso
		MeshUtil.box(st, Vector3(0, 0.12, -1.5), Vector3(0.4, 0.06, 0.4), LEATHER)
		MeshUtil.box(st, Vector3(0, 0.2, -1.38), Vector3(0.4, 0.2, 0.04), LEATHER)
		MeshUtil.sph(st, Vector3(0, 0.26, -1.5), Vector3(0.17, 0.15, 0.17), Color(0.52, 0.52, 0.55))
	)


static func wheel_mesh(kind: String) -> ArrayMesh:
	return MeshUtil.cached("uwh:" + kind, func(st: SurfaceTool):
		match kind:
			"wood":
				wheel(st, Vector3.ZERO, 0.45, 0.09, WOOD.darkened(0.2), 8)
			"cannon":
				wheel(st, Vector3.ZERO, 0.52, 0.1, WOOD.darkened(0.1), 8)
			"field":
				wheel(st, Vector3.ZERO, 0.6, 0.1, WOOD.lightened(0.05), 10)
				MeshUtil.cyl(st, Vector3.ZERO, 0.61, 0.07, IRON.darkened(0.3), Vector3(0, 0, PI * 0.5))
			"rubber":
				MeshUtil.cyl(st, Vector3.ZERO, 0.5, 0.26, Color(0.1, 0.1, 0.11), Vector3(0, 0, PI * 0.5))
				MeshUtil.cyl(st, Vector3.ZERO, 0.28, 0.3, Color(0.36, 0.38, 0.32), Vector3(0, 0, PI * 0.5))
				MeshUtil.cyl(st, Vector3.ZERO, 0.1, 0.34, Color(0.25, 0.25, 0.26), Vector3(0, 0, PI * 0.5))
				for i in 6:
					var a := TAU * float(i) / 6.0
					MeshUtil.box(st, Vector3(0, cos(a) * 0.48, sin(a) * 0.48), Vector3(0.27, 0.08, 0.1), Color(0.07, 0.07, 0.08), 0.0, Vector3(a, 0, 0))
	)


## Cañón de pólvora (época 4) y de campaña (época 5): cureña, estandarte y munición.
static func cannon_carriage(u) -> ArrayMesh:
	return MeshUtil.cached("ucc:%d:%d" % [u.team, u.epoch_tier], func(st: SurfaceTool):
		var team := tc(u)
		var t: int = u.epoch_tier
		var wood := WOOD if t == 4 else Color(0.38, 0.4, 0.3)
		MeshUtil.box(st, Vector3(0, 0.72, 0.0), Vector3(0.62, 0.22, 1.2), wood)
		MeshUtil.box(st, Vector3(-0.28, 0.74, 0.05), Vector3(0.08, 0.34, 0.9), wood.darkened(0.15))
		MeshUtil.box(st, Vector3(0.28, 0.74, 0.05), Vector3(0.08, 0.34, 0.9), wood.darkened(0.15))
		MeshUtil.cyl(st, Vector3(0, 0.55, 0.15), 0.06, 1.3, DARK, Vector3(0, 0, PI * 0.5))     # eje
		rod(st, Vector3(-0.2, 0.7, -0.4), Vector3(-0.3, 0.1, -1.4), 0.1, wood.darkened(0.2))    # afuste
		rod(st, Vector3(0.2, 0.7, -0.4), Vector3(0.3, 0.1, -1.4), 0.1, wood.darkened(0.2))
		MeshUtil.box(st, Vector3(0, 0.1, -1.4), Vector3(0.7, 0.07, 0.1), DARK)
		if t == 4:
			for i in 4:
				MeshUtil.sph(st, Vector3(0.55 - 0.12 * float(i % 2), 0.12, 0.7 - 0.2 * float(i)), Vector3(0.09, 0.09, 0.09), Color(0.2, 0.2, 0.22))
			rod(st, Vector3(-0.6, 0.15, -0.5), Vector3(-0.6, 0.15, 0.9), 0.04, WOOD.lightened(0.2))   # baqueta
			MeshUtil.box(st, Vector3(0.45, 1.5, -0.4), Vector3(0.04, 1.2, 0.04), WOOD.lightened(0.2))
			MeshUtil.box(st, Vector3(0.45, 1.85, -0.18), Vector3(0.03, 0.4, 0.44), team)
		else:
			# Escudo protector con el color del equipo
			MeshUtil.box(st, Vector3(0, 1.05, 0.55), Vector3(0.95, 0.62, 0.05), IRON.darkened(0.25))
			MeshUtil.box(st, Vector3(0, 1.05, 0.58), Vector3(0.5, 0.3, 0.03), team)
			for i in 3:
				MeshUtil.sph(st, Vector3(0.5 - 0.1 * float(i % 2), 0.12, 0.5 - 0.2 * float(i)), Vector3(0.09, 0.09, 0.09), Color(0.22, 0.22, 0.24))
			MeshUtil.box(st, Vector3(0.0, 0.1, -1.4), Vector3(0.2, 0.2, 0.1), DARK)
	)


static func cannon_barrel(u) -> ArrayMesh:
	return MeshUtil.cached("ucb:%d" % u.epoch_tier, func(st: SurfaceTool):
		var t: int = u.epoch_tier
		var col := Color(0.62, 0.45, 0.22) if t == 4 else Color(0.3, 0.33, 0.3)
		tube(st, Vector3(0, 0, -0.45), Vector3(0, 0, 0.9), 0.17 if t == 4 else 0.14, col)
		tube(st, Vector3(0, 0, 0.7), Vector3(0, 0, 1.0), 0.2 if t == 4 else 0.16, col.lightened(0.1))
		MeshUtil.sph(st, Vector3(0, 0, -0.5), Vector3(0.12, 0.12, 0.12), col.darkened(0.15))
		tube(st, Vector3(0, 0, -0.05), Vector3(0, 0, 0.08), 0.21 if t == 4 else 0.17, GOLD.darkened(0.2))
		tube(st, Vector3(0, 0, 0.45), Vector3(0, 0, 0.55), 0.19 if t == 4 else 0.155, GOLD.darkened(0.2))
	)


static func howitzer_carriage(u) -> ArrayMesh:
	return MeshUtil.cached("uhc:%d" % u.team, func(st: SurfaceTool):
		var team := tc(u)
		var g := Color(0.44, 0.5, 0.34)
		MeshUtil.box(st, Vector3(0, 0.62, 0.0), Vector3(1.0, 0.3, 0.9), g)
		MeshUtil.box(st, Vector3(0, 1.0, 0.1), Vector3(0.5, 0.5, 0.5), g.darkened(0.1))
		MeshUtil.cyl(st, Vector3(0, 0.55, 0.0), 0.07, 1.8, DARK, Vector3(0, 0, PI * 0.5))
		rod(st, Vector3(-0.3, 0.6, -0.3), Vector3(-0.8, 0.1, -1.8), 0.12, g.darkened(0.2))
		rod(st, Vector3(0.3, 0.6, -0.3), Vector3(0.8, 0.1, -1.8), 0.12, g.darkened(0.2))
		MeshUtil.box(st, Vector3(-0.8, 0.07, -1.8), Vector3(0.22, 0.12, 0.3), DARK)
		MeshUtil.box(st, Vector3(0.8, 0.07, -1.8), Vector3(0.22, 0.12, 0.3), DARK)
		MeshUtil.box(st, Vector3(0, 1.15, 0.5), Vector3(1.1, 0.7, 0.05), g.darkened(0.15))
		MeshUtil.box(st, Vector3(0, 1.2, 0.54), Vector3(0.4, 0.3, 0.03), team)
		for i in 3:
			MeshUtil.cyl(st, Vector3(-0.35 + 0.35 * float(i), 0.78, -0.7), 0.1, 0.5, Color(0.55, 0.5, 0.2), Vector3(PI * 0.5, 0, 0))   # proyectiles
	)


static func howitzer_barrel() -> ArrayMesh:
	return MeshUtil.cached("uhbar", func(st: SurfaceTool):
		var g := Color(0.4, 0.45, 0.32)
		tube(st, Vector3(0, 0, -0.5), Vector3(0, 0, 1.6), 0.15, g.darkened(0.1))
		tube(st, Vector3(0, 0, -0.5), Vector3(0, 0, 0.5), 0.23, g)
		tube(st, Vector3(0, 0, 1.5), Vector3(0, 0, 1.75), 0.2, DARK)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(0.0, 0.26 * sx, 0.1), Vector3(0.08, 0.1, 0.9), DARK)
	)


static func launcher_body(u) -> ArrayMesh:
	return MeshUtil.cached("ulb:%d" % u.team, func(st: SurfaceTool):
		var team := tc(u)
		var g := Color(0.4, 0.45, 0.32)
		MeshUtil.box(st, Vector3(0, 0.78, -0.3), Vector3(1.5, 0.3, 3.4), g.darkened(0.1))       # chasis
		MeshUtil.box(st, Vector3(0, 1.25, 1.1), Vector3(1.5, 0.9, 1.1), g)                      # cabina
		MeshUtil.box(st, Vector3(0, 1.45, 1.66), Vector3(1.3, 0.5, 0.03), Color(0.25, 0.4, 0.5))   # parabrisas
		MeshUtil.box(st, Vector3(0, 1.82, 1.1), Vector3(1.4, 0.07, 1.0), g.darkened(0.1))
		MeshUtil.box(st, Vector3(0, 1.0, 1.62), Vector3(1.4, 0.3, 0.1), DARK)                   # parachoques
		MeshUtil.box(st, Vector3(0, 1.2, 1.64), Vector3(0.75, 0.16, 0.02), team)
		for sx in [-0.82, 0.82]:
			MeshUtil.box(st, Vector3(sx, 0.6, 0.0), Vector3(0.1, 0.1, 3.0), g.darkened(0.2))
		MeshUtil.box(st, Vector3(0, 1.0, -0.3), Vector3(1.2, 0.1, 2.0), g.darkened(0.15))
		for sx in [-0.5, 0.5]:
			MeshUtil.box(st, Vector3(sx, 0.95, -1.9), Vector3(0.14, 0.4, 0.3), DARK)            # estabilizadores
	)


static func launcher_rack(u) -> ArrayMesh:
	return MeshUtil.cached("ulr:%d" % u.team, func(st: SurfaceTool):
		var team := tc(u)
		var g := Color(0.34, 0.39, 0.29)
		MeshUtil.box(st, Vector3(0, -0.12, 0.0), Vector3(1.3, 0.1, 2.5), DARK)
		for ix in 4:
			for iy in 2:
				var c := Vector3(-0.45 + 0.3 * float(ix), 0.05 + 0.28 * float(iy), 0.0)
				tube(st, c + Vector3(0, 0, -1.2), c + Vector3(0, 0, 1.3), 0.12, g)
				spike(st, c + Vector3(0, 0, 1.1), c + Vector3(0, 0, 1.6), 0.1, team)   # cohete asomando con el color del equipo
	)


# ---------------------------------------------------------------- Altura aproximada (m, antes de escalar)

static func base_height(u) -> float:
	match String(u.kind):
		"coloso": return 3.6
		"blindado_digital": return 2.1
		"lanzacohetes": return 2.5
		"riel": return 2.1
		"enjambre": return 2.3
		"dron": return 2.7
	if u.cls == "cavalry":
		return 2.35 if u.epoch_tier < 6 else (1.9 if u.epoch_tier == 6 else 1.8)
	if u.cls == "siege":
		return 2.0 if u.epoch_tier != 3 else 2.4
	if u.cls == "religious":
		return 2.0
	return 1.95
