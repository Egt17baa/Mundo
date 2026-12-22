class_name UnitFuture
extends RefCounted
## Mallas de las máquinas de las épocas Digital e Inteligencia Artificial: drones, enjambre, blindado digital,
## coloso, lanzacohetes guiado y cañón de riel. Mismas convenciones que `UnitParts` (miran a +Z, cacheadas por tipo y
## equipo, claves "utk..." = dominio de vehículos). Los colores con `MeshUtil.glow` brillan.

const GRAPHITE := Color(0.23, 0.26, 0.32)
const GRAPHITE_HI := Color(0.27, 0.3, 0.37)
const DARK := Color(0.09, 0.1, 0.12)
const CERAMIC := Color(0.41, 0.46, 0.54)   # titanio: nada de blancos
const CYAN := Color(0.3, 0.95, 1.0)
const LEAF := Color(0.72, 0.95, 0.35)


static func _g(c: Color) -> Color:
	return MeshUtil.glow(c)


static func _team(team: int) -> Color:
	return Materials.team_color(team)


# ---------------------------------------------------------------- Drones

## Dron de cuatro rotores (envergadura ~0,9 m). Los discos representan las hélices girando.
static func _quad(st: SurfaceTool, c: Vector3, k: float, team: Color) -> void:
	MeshUtil.box(st, c, Vector3(0.3, 0.12, 0.42) * k, GRAPHITE)
	MeshUtil.box(st, c + Vector3(0, 0.08, -0.03) * k, Vector3(0.24, 0.06, 0.3) * k, team)
	MeshUtil.box(st, c + Vector3(0, 0.0, 0.22) * k, Vector3(0.14, 0.07, 0.03) * k, _g(CYAN))
	MeshUtil.sph(st, c + Vector3(0, -0.1, 0.1) * k, Vector3(0.07, 0.07, 0.07) * k, DARK)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var tip := c + Vector3(0.38 * sx, 0.04, 0.34 * sz) * k
			UnitParts.rod(st, c, tip, 0.045 * k, DARK)
			MeshUtil.cyl(st, tip + Vector3(0, 0.07, 0) * k, 0.19 * k, 0.012 * k, Color(0.62, 0.68, 0.74))
			MeshUtil.cyl(st, tip + Vector3(0, 0.05, 0) * k, 0.045 * k, 0.09 * k, team)
	for sx in [-1.0, 1.0]:   # munición guiada colgando
		UnitParts.tube(st, c + Vector3(0.1 * sx, -0.11, -0.16) * k, c + Vector3(0.1 * sx, -0.11, 0.18) * k, 0.035 * k, CERAMIC)


static func drone_mesh(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkd:drone:%d" % team, func(st: SurfaceTool): _quad(st, Vector3.ZERO, 1.0, _team(team)))


## Microdrón del enjambre (envergadura ~0,32 m): se instancia muchas veces.
static func micro_mesh(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkd:micro:%d" % team, func(st: SurfaceTool):
		var team_c := _team(team)
		MeshUtil.shape(st, "lowsph", Vector3.ZERO, Vector3(0.16, 0.11, 0.22), CERAMIC)
		MeshUtil.box(st, Vector3(0, 0.05, -0.02), Vector3(0.11, 0.035, 0.16), team_c)
		MeshUtil.box(st, Vector3(0, 0, 0.11), Vector3(0.07, 0.04, 0.02), _g(CYAN))
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(0.14 * sx, 0.02, -0.02), Vector3(0.18, 0.015, 0.1), team_c.darkened(0.15), -0.35 * sx)
			MeshUtil.box(st, Vector3(0.24 * sx, 0.025, -0.07), Vector3(0.03, 0.025, 0.07), _g(CYAN)))


## Nodo central del enjambre: un dron mayor con anillo luminoso.
static func core_mesh(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkd:core:%d" % team, func(st: SurfaceTool):
		var team_c := _team(team)
		MeshUtil.shape(st, "lowsph", Vector3.ZERO, Vector3(0.44, 0.34, 0.44), GRAPHITE)
		MeshUtil.shape(st, "lowsph", Vector3(0, 0.12, 0), Vector3(0.34, 0.22, 0.34), team_c)
		MeshUtil.sph(st, Vector3(0, -0.02, 0.19), Vector3(0.08, 0.08, 0.06), _g(CYAN))
		for i in 12:
			var a := TAU * float(i) / 12.0
			MeshUtil.box(st, Vector3(cos(a) * 0.4, 0, sin(a) * 0.4), Vector3(0.13, 0.035, 0.035), _g(CYAN), -a + PI * 0.5))


# ---------------------------------------------------------------- Blindado digital

static func digital_hull(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:dh:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		var hull := GRAPHITE_HI
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 1.0, 0.4, 0.0), Vector3(0.44, 0.48, 2.8), DARK)
			MeshUtil.cyl(st, Vector3(sx * 1.0, 0.4, 1.4), 0.24, 0.44, DARK, Vector3(0, 0, PI * 0.5))
			MeshUtil.cyl(st, Vector3(sx * 1.0, 0.4, -1.4), 0.24, 0.44, DARK, Vector3(0, 0, PI * 0.5))
			# Faldón anguloso con bloques de blindaje reactivo y línea luminosa
			MeshUtil.box(st, Vector3(sx * 1.22, 0.74, 0.0), Vector3(0.14, 0.36, 3.0), hull, 0.0, Vector3(0, 0, 0.3 * sx))
			for i in 6:
				MeshUtil.box(st, Vector3(sx * 1.3, 0.72, -1.2 + 0.48 * float(i)), Vector3(0.08, 0.26, 0.38), tc if i % 2 == 0 else hull.darkened(0.2), 0.0, Vector3(0, 0, 0.3 * sx))
			MeshUtil.box(st, Vector3(sx * 1.2, 0.54, 0.0), Vector3(0.04, 0.04, 2.8), _g(CYAN))
		MeshUtil.box(st, Vector3(0, 0.76, -0.1), Vector3(1.7, 0.46, 2.4), hull)
		MeshUtil.box(st, Vector3(0, 0.86, 1.28), Vector3(1.7, 0.16, 1.05), hull.lightened(0.08), 0.0, Vector3(0.38, 0, 0))
		MeshUtil.box(st, Vector3(0, 0.58, 1.46), Vector3(1.6, 0.16, 0.6), hull.darkened(0.15), 0.0, Vector3(-0.6, 0, 0))
		MeshUtil.box(st, Vector3(0, 1.04, -0.15), Vector3(1.5, 0.14, 2.0), hull.lightened(0.04))
		MeshUtil.box(st, Vector3(0, 1.12, -1.0), Vector3(1.2, 0.04, 0.7), DARK)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.55, 0.98, 1.32), Vector3(0.3, 0.05, 0.08), _g(CYAN), 0.0, Vector3(0.38, 0, 0))
		MeshUtil.box(st, Vector3(0, 0.95, 1.2), Vector3(0.5, 0.05, 0.6), tc, 0.0, Vector3(0.38, 0, 0))
		MeshUtil.box(st, Vector3(0, 0.82, -1.34), Vector3(1.4, 0.22, 0.08), tc))


static func digital_turret(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:dt:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		var hull := GRAPHITE_HI
		MeshUtil.cyl(st, Vector3(0, 0.06, 0), 0.62, 0.12, DARK)
		MeshUtil.box(st, Vector3(0, 0.3, -0.1), Vector3(0.95, 0.38, 1.35), hull)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.6, 0.3, -0.05), Vector3(0.3, 0.3, 1.1), tc, 0.0, Vector3(0, 0, -0.35 * sx))
			MeshUtil.box(st, Vector3(sx * 0.3, 0.3, 0.66), Vector3(0.36, 0.3, 0.3), hull.lightened(0.06), 0.45 * sx)
		MeshUtil.box(st, Vector3(0, 0.52, -0.35), Vector3(0.6, 0.1, 0.7), hull.darkened(0.2))
		MeshUtil.box(st, Vector3(0.28, 0.66, 0.15), Vector3(0.24, 0.2, 0.3), DARK)   # mira automática
		MeshUtil.box(st, Vector3(0.28, 0.66, 0.31), Vector3(0.16, 0.08, 0.02), _g(CYAN))
		MeshUtil.box(st, Vector3(0, 0.5, 0.5), Vector3(0.5, 0.03, 0.06), _g(CYAN)))


static func digital_barrel() -> ArrayMesh:
	return MeshUtil.cached("utkx:db", func(st: SurfaceTool):
		MeshUtil.box(st, Vector3(0, 0, 0.2), Vector3(0.34, 0.26, 0.5), GRAPHITE)
		UnitParts.tube(st, Vector3(0, 0, 0.3), Vector3(0, 0, 2.3), 0.09, DARK)
		MeshUtil.box(st, Vector3(0, 0, 1.0), Vector3(0.24, 0.24, 0.9), GRAPHITE_HI)
		MeshUtil.box(st, Vector3(0, 0.13, 1.0), Vector3(0.05, 0.02, 0.85), _g(CYAN))
		MeshUtil.box(st, Vector3(0, 0, 2.28), Vector3(0.28, 0.2, 0.18), GRAPHITE))


## Mástil de sensores que gira (radar, lidar y cámaras).
static func sensor_mesh(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:ds:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		UnitParts.tube(st, Vector3.ZERO, Vector3(0, 0.42, 0), 0.05, DARK)
		MeshUtil.box(st, Vector3(0, 0.5, 0), Vector3(0.62, 0.16, 0.12), CERAMIC)
		MeshUtil.box(st, Vector3(0, 0.5, 0.065), Vector3(0.52, 0.06, 0.02), _g(CYAN))
		MeshUtil.box(st, Vector3(0, 0.5, -0.07), Vector3(0.5, 0.1, 0.02), tc)
		MeshUtil.sph(st, Vector3(0, 0.66, 0), Vector3(0.09, 0.09, 0.09), _g(Color(1.0, 0.45, 0.3))))


# ---------------------------------------------------------------- Coloso

const HIP_Y := 2.05

## Las cuatro caderas: [posición, fase del paso].
static func walker_hips() -> Array:
	return [[Vector3(-0.75, HIP_Y, 0.85), 0.0], [Vector3(0.75, HIP_Y, 0.85), PI], [Vector3(-0.75, HIP_Y, -0.85), PI], [Vector3(0.75, HIP_Y, -0.85), 0.0]]


## Pata (origen en la cadera): muslo hacia fuera y arriba hasta la rodilla y caña hasta el pie.
static func walker_leg(team: int, sx: float, sz: float) -> ArrayMesh:
	return MeshUtil.cached("utkx:wl:%d:%d:%d" % [team, int(sx), int(sz)], func(st: SurfaceTool):
		var tc := _team(team)
		var knee := Vector3(0.85 * sx, 0.3, 0.55 * sz)
		var foot := Vector3(1.1 * sx, -HIP_Y + 0.12, 0.8 * sz)
		MeshUtil.sph(st, Vector3.ZERO, Vector3(0.26, 0.26, 0.26), DARK)
		UnitParts.rod(st, Vector3.ZERO, knee, 0.26, CERAMIC)
		UnitParts.rod(st, Vector3(0, 0.15, 0), knee + Vector3(0, 0.15, 0), 0.24, tc)
		MeshUtil.sph(st, knee, Vector3(0.24, 0.24, 0.24), DARK)
		MeshUtil.sph(st, knee + Vector3(0.14 * sx, 0, 0), Vector3(0.09, 0.09, 0.09), _g(CYAN))
		UnitParts.rod(st, knee, knee.lerp(foot, 0.55), 0.3, GRAPHITE_HI)
		UnitParts.rod(st, knee.lerp(foot, 0.5), foot, 0.17, CERAMIC)
		MeshUtil.shape(st, "taper", foot + Vector3(0, -0.02, 0), Vector3(0.6, 0.22, 0.6), DARK)
		MeshUtil.cyl(st, foot + Vector3(0, 0.1, 0), 0.19, 0.06, _g(CYAN)))


static func walker_body(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:wb:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		MeshUtil.shape(st, "lowsph", Vector3(0, HIP_Y + 0.15, 0), Vector3(2.0, 1.05, 2.5), CERAMIC)
		MeshUtil.box(st, Vector3(0, HIP_Y - 0.05, 0), Vector3(1.55, 0.45, 1.9), GRAPHITE)
		for sx in [-1.0, 1.0]:   # hombreras anchas del equipo, visibles desde arriba
			MeshUtil.box(st, Vector3(sx * 0.6, HIP_Y + 0.6, -0.05), Vector3(0.62, 0.1, 1.75), tc, 0.0, Vector3(0, 0, -0.34 * sx))
		MeshUtil.box(st, Vector3(0, HIP_Y + 0.66, 0.78), Vector3(0.66, 0.1, 0.55), tc, 0.0, Vector3(0.3, 0, 0))
		MeshUtil.shape(st, "lowsph", Vector3(0, HIP_Y - 0.4, 0.1), Vector3(0.8, 0.45, 1.0), DARK)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.86, HIP_Y + 0.32, -0.05), Vector3(0.22, 0.38, 1.6), tc, 0.0, Vector3(0, 0, 0.5 * sx))
			MeshUtil.box(st, Vector3(sx * 0.96, HIP_Y + 0.08, 0), Vector3(0.05, 0.05, 1.7), _g(CYAN))
		MeshUtil.box(st, Vector3(0, HIP_Y + 0.12, 1.22), Vector3(0.7, 0.3, 0.16), DARK)
		MeshUtil.box(st, Vector3(0, HIP_Y + 0.12, 1.31), Vector3(0.52, 0.09, 0.03), _g(CYAN))
		MeshUtil.box(st, Vector3(0, HIP_Y + 0.4, -1.1), Vector3(0.8, 0.35, 0.4), GRAPHITE)
		MeshUtil.box(st, Vector3(0, HIP_Y + 0.4, -1.31), Vector3(0.6, 0.1, 0.03), _g(Color(1.0, 0.55, 0.25))))


static func walker_turret(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:wt:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		MeshUtil.cyl(st, Vector3(0, 0.05, 0), 0.5, 0.16, DARK)
		MeshUtil.box(st, Vector3(0, 0.35, -0.05), Vector3(0.8, 0.45, 1.0), GRAPHITE_HI)
		MeshUtil.box(st, Vector3(0, 0.62, -0.1), Vector3(0.76, 0.13, 0.95), tc)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.5, 0.33, 0.0), Vector3(0.22, 0.3, 0.7), CERAMIC)
			MeshUtil.box(st, Vector3(sx * 0.62, 0.33, 0.0), Vector3(0.02, 0.07, 0.5), _g(CYAN))
		UnitParts.tube(st, Vector3(-0.3, 0.6, -0.4), Vector3(-0.34, 1.2, -0.55), 0.025, DARK)
		MeshUtil.sph(st, Vector3(-0.34, 1.22, -0.55), Vector3(0.06, 0.06, 0.06), _g(CYAN)))


## Cañón de plasma.
static func walker_barrel() -> ArrayMesh:
	return MeshUtil.cached("utkx:wg", func(st: SurfaceTool):
		MeshUtil.box(st, Vector3(0, 0, 0.2), Vector3(0.36, 0.34, 0.6), GRAPHITE)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.14, 0, 1.15), Vector3(0.09, 0.18, 1.5), CERAMIC)
		for i in 4:
			MeshUtil.cyl(st, Vector3(0, 0, 0.65 + 0.32 * float(i)), 0.11, 0.07, _g(CYAN), Vector3(PI * 0.5, 0, 0))
		MeshUtil.sph(st, Vector3(0, 0, 1.9), Vector3(0.13, 0.13, 0.13), _g(Color(0.7, 1.0, 1.0))))


# ---------------------------------------------------------------- Lanzacohetes guiado

static func truck_body(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:tb:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		var g := Color(0.42, 0.47, 0.52)
		MeshUtil.box(st, Vector3(0, 0.78, -0.25), Vector3(1.45, 0.28, 3.6), DARK.lightened(0.08))
		# Cabina adelantada de morro inclinado
		MeshUtil.box(st, Vector3(0, 1.28, 1.2), Vector3(1.55, 0.75, 0.95), g)
		MeshUtil.box(st, Vector3(0, 1.62, 1.68), Vector3(1.5, 0.12, 0.62), g.lightened(0.08), 0.0, Vector3(0.75, 0, 0))
		MeshUtil.box(st, Vector3(0, 1.5, 1.72), Vector3(1.34, 0.3, 0.06), _g(Color(0.2, 0.7, 0.85)), 0.0, Vector3(-0.2, 0, 0))
		MeshUtil.box(st, Vector3(0, 1.78, 1.1), Vector3(1.45, 0.1, 0.85), tc)
		MeshUtil.box(st, Vector3(0, 0.98, 1.72), Vector3(1.5, 0.3, 0.12), DARK)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.55, 1.05, 1.79), Vector3(0.28, 0.07, 0.03), _g(CYAN))
			MeshUtil.box(st, Vector3(sx * 0.79, 1.22, 1.15), Vector3(0.04, 0.26, 0.7), tc)
			MeshUtil.box(st, Vector3(sx * 0.82, 0.82, -0.6), Vector3(0.12, 0.12, 2.6), g.darkened(0.2))
			MeshUtil.box(st, Vector3(sx * 0.9, 0.82, -0.6), Vector3(0.02, 0.05, 2.4), _g(CYAN))
		MeshUtil.cyl(st, Vector3(-0.35, 1.98, 0.95), 0.3, 0.07, CERAMIC, Vector3(-0.6, 0, 0))   # antena de satélite
		MeshUtil.sph(st, Vector3(-0.35, 2.06, 1.0), Vector3(0.05, 0.05, 0.05), _g(CYAN)))


## Contenedor de cohetes (gira en su eje trasero para elevarse).
static func truck_container(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:tc:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		var g := Color(0.5, 0.54, 0.6)
		MeshUtil.box(st, Vector3(0, 0.28, 0.2), Vector3(1.5, 0.75, 2.5), g)
		MeshUtil.box(st, Vector3(0, 0.68, 0.2), Vector3(1.3, 0.08, 2.3), tc)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.765, 0.3, 0.2), Vector3(0.03, 0.34, 2.1), tc)
			for i in 4:
				MeshUtil.box(st, Vector3(sx * 0.77, 0.3, -0.8 + 0.66 * float(i)), Vector3(0.05, 0.78, 0.09), GRAPHITE)
		MeshUtil.box(st, Vector3(0, 0.28, 1.47), Vector3(1.46, 0.72, 0.06), DARK)
		for ix in 3:
			for iy in 2:
				var c := Vector3(-0.44 + 0.44 * float(ix), 0.11 + 0.35 * float(iy), 1.49)
				MeshUtil.cyl(st, c, 0.16, 0.05, GRAPHITE_HI, Vector3(PI * 0.5, 0, 0))
				UnitParts.spike(st, c, c + Vector3(0, 0, 0.2), 0.11, CERAMIC)
				MeshUtil.sph(st, c + Vector3(0, 0, 0.2), Vector3(0.035, 0.035, 0.035), _g(Color(1.0, 0.4, 0.25))))


# ---------------------------------------------------------------- Cañón de riel

static func rail_base(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:rb:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		MeshUtil.box(st, Vector3(0, 0.62, -0.15), Vector3(1.6, 0.34, 2.9), GRAPHITE_HI)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var p := Vector3(sx * 0.98, 0.34, -0.15 + sz * 1.05)
				MeshUtil.box(st, p, Vector3(0.5, 0.56, 0.95), DARK)          # orugas independientes
				MeshUtil.cyl(st, p + Vector3(0, -0.02, 0.45), 0.27, 0.5, DARK, Vector3(0, 0, PI * 0.5))
				MeshUtil.cyl(st, p + Vector3(0, -0.02, -0.45), 0.27, 0.5, DARK, Vector3(0, 0, PI * 0.5))
				MeshUtil.box(st, p + Vector3(sx * 0.02, 0.36, 0), Vector3(0.6, 0.14, 1.05), CERAMIC)
				MeshUtil.box(st, p + Vector3(-sx * 0.03, 0.455, 0), Vector3(0.44, 0.06, 0.86), tc)
				MeshUtil.box(st, p + Vector3(sx * 0.3, 0.3, 0), Vector3(0.02, 0.05, 0.8), _g(CYAN))
		# Banco de condensadores atrás
		for i in 3:
			MeshUtil.cyl(st, Vector3(-0.45 + 0.45 * float(i), 1.08, -1.25), 0.19, 0.6, CERAMIC)
			MeshUtil.cyl(st, Vector3(-0.45 + 0.45 * float(i), 1.2, -1.25), 0.2, 0.09, _g(CYAN))
			MeshUtil.cyl(st, Vector3(-0.45 + 0.45 * float(i), 1.42, -1.25), 0.15, 0.08, tc)
		MeshUtil.cyl(st, Vector3(0, 0.95, 0.05), 0.55, 0.34, DARK)
		MeshUtil.box(st, Vector3(0, 0.84, 1.31), Vector3(1.2, 0.2, 0.05), tc))


## Raíles y afuste (origen en el eje de elevación; apuntan a +Z).
static func rail_gun(team: int) -> ArrayMesh:
	return MeshUtil.cached("utkx:rg:%d" % team, func(st: SurfaceTool):
		var tc := _team(team)
		MeshUtil.box(st, Vector3(0, -0.02, -0.35), Vector3(0.9, 0.5, 1.0), GRAPHITE_HI)
		MeshUtil.box(st, Vector3(0, 0.27, -0.42), Vector3(0.82, 0.08, 0.86), tc)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.5, 0.02, -0.35), Vector3(0.12, 0.42, 0.9), tc)
			MeshUtil.box(st, Vector3(sx * 0.2, 0.08, 1.45), Vector3(0.14, 0.24, 3.1), CERAMIC)
			MeshUtil.box(st, Vector3(sx * 0.115, 0.08, 1.45), Vector3(0.03, 0.09, 3.0), _g(CYAN))   # cara emisiva del raíl
			MeshUtil.box(st, Vector3(sx * 0.2, 0.22, 1.45), Vector3(0.06, 0.03, 2.9), _g(CYAN))
		for i in 5:   # aros de las bobinas
			var z := 0.35 + 0.6 * float(i)
			MeshUtil.box(st, Vector3(0, -0.12, z), Vector3(0.62, 0.12, 0.14), GRAPHITE)
			MeshUtil.box(st, Vector3(0, 0.28, z), Vector3(0.62, 0.07, 0.14), GRAPHITE)
			for sx in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * 0.33, 0.08, z), Vector3(0.08, 0.46, 0.14), GRAPHITE)
		MeshUtil.sph(st, Vector3(0, 0.08, 3.0), Vector3(0.07, 0.07, 0.07), _g(Color(0.75, 1.0, 1.0))))
