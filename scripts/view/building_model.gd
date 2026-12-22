class_name BuildingModel
extends RefCounted
## Modelo 3D de los edificios, por tipo y época: madera y paja (Piedra), adobe (Bronce), piedra (Hierro y Media),
## estuco (Renacimiento), ladrillo (Industrial), hormigón (Moderna y Atómica), y vidrio y acero (Digital) o cerámica con
## vetas luminosas (Inteligencia Artificial), que dibuja `BuildingFuture`.
## Estado en obras: cimientos, andamios y cuerpo que crece con `progress`. Bandera del equipo que ondea.
## Chimeneas con humo (fábrica), hogueras (templo de la Piedra, campamento kharo) y escombros al morir (en `FxView`).
## API estable:
##   BuildingModel.build(building) -> Node3D   con el método  refresh(building)  en el nodo devuelto.
##   BuildingModel.build_kind(kind, team, epoch) -> Node3D   modelo terminado (vista previa al colocar).
##   BuildingModel.height_of(kind) -> float   altura en metros (barras de vida).
## Edificios especiales de la campaña (se eligen por `kind`; funcionan aunque `data.gd` aún no los defina):
##   BuildingModel.set_tree_state(node, state)   "auto" (según la época), "normal", "bare", "bloom", "burning" o "ash".
##   BuildingModel.arca_ignite(node)             enciende los motores del Arca (fuego, humo y luz).
## `node` puede ser el modelo devuelto por `build` o cualquier nodo que lo contenga (p. ej. la vista de la entidad).

const HEIGHTS := {
	"centro": 5.2, "casa": 3.0, "granja": 1.0, "almacen": 2.8, "cuartel": 4.2,
	"templo": 5.0, "fabrica": 6.8, "torre": 7.5, "establo": 3.6, "taller": 4.6,
	"puerto": 3.2, "arbol_madre": 14.0, "arca": 26.0, "campamento_kharo": 3.6, "santuario": 6.0,
	"centro_datos": 4.6, "silo": 2.8, "antena": 11.2, "aerodromo": 4.4,
}
## Edificios sin fase de obra visible (siempre terminados).
const SOLID := ["arbol_madre", "santuario", "campamento_kharo", "silo", "antena"]
## Edificios con farola o antorcha que se enciende de noche.
const LAMP_KINDS := ["centro", "casa", "almacen", "cuartel", "templo", "fabrica", "torre", "establo", "taller", "puerto",
	"centro_datos", "aerodromo"]
const NO_FLAG := ["arbol_madre", "arca", "santuario", "granja"]

const WOOD := Color(0.45, 0.31, 0.17)
const WOOD_D := Color(0.31, 0.21, 0.12)
const STONE := Color(0.58, 0.56, 0.52)
const DOOR := Color(0.27, 0.17, 0.09)
const MOSS := Color(0.32, 0.46, 0.2)


static func height_of(kind: String) -> float:
	return float(HEIGHTS.get(kind, 3.0))


static func build(b) -> Node3D:
	var rig := Rig.new()
	rig.setup(b.kind, b.team, _epoch_of(b), b.radius)
	rig.refresh(b)
	if b.kind == "puerto":
		rig.rotation.y = port_yaw(b.world, b.position)
	return rig


## Rumbo (rad) con el que el muelle del Puerto mira al agua más cercana (el modelo apunta a +Z).
static func port_yaw(world, p: Vector2) -> float:
	if world == null or not world.has_water():
		return 0.0
	var d: Vector2 = world.nearest_water(p) - p
	if d.length_squared() < 1.0:
		return 0.0
	return atan2(d.x, d.y)


static func build_kind(kind: String, team: int, epoch: int) -> Node3D:
	var rig := Rig.new()
	rig.preview = true
	var r := 40.0
	if GameData.BUILDINGS.has(kind):
		r = float(GameData.BUILDINGS[kind]["radius"])
	rig.setup(kind, team, epoch, r)
	rig.set_progress(1.0, true)
	return rig


## Época que determina el aspecto (la del equipo; los neutrales usan la del jugador).
static func _epoch_of(b) -> int:
	if b.world == null:
		return 0
	var t: int = b.team
	if t < 0 or t > 1:
		t = b.world.local_team
	return b.world.epoch(t)


## Estilo constructivo: 0 madera y paja, 1 adobe, 2 piedra, 3 estuco, 4 ladrillo, 5 hormigón, 6 vidrio y acero
## (Digital) y 7 cerámica con vetas luminosas (Inteligencia Artificial).
static func style_of(epoch: int) -> int:
	if epoch >= 9:
		return 7
	if epoch == 8:
		return 6
	if epoch >= 6:
		return 5
	if epoch == 5:
		return 4
	if epoch == 4:
		return 3
	if epoch >= 2:
		return 2
	return maxi(epoch, 0)


## Colores de pared y tejado según la época.
static func palette(epoch: int) -> Array:
	var pal := _palette_colors(epoch)
	# Material real de paredes y tejados (texturas PBR), por estilo constructivo.
	var layers: Array = [[MeshUtil.L_MADERA, MeshUtil.L_TELA], [MeshUtil.L_ESTUCO, MeshUtil.L_TEJAS], [MeshUtil.L_PIEDRA, MeshUtil.L_TEJAS],
		[MeshUtil.L_ESTUCO, MeshUtil.L_TEJAS], [MeshUtil.L_LADRILLO, MeshUtil.L_TEJAS], [MeshUtil.L_HORMIGON, MeshUtil.L_METAL],
		[MeshUtil.L_HORMIGON, MeshUtil.L_METAL], [MeshUtil.L_ESTUCO, MeshUtil.L_METAL]]
	var l: Array = layers[style_of(epoch)]
	MeshUtil.hint(pal[0], l[0])
	MeshUtil.hint(pal[1], l[1])
	return pal


static func _palette_colors(epoch: int) -> Array:
	match style_of(epoch):
		0:
			return [Color(0.6, 0.45, 0.28), Color(0.74, 0.62, 0.32)]
		1:
			return [Color(0.8, 0.69, 0.5), Color(0.62, 0.34, 0.22)]
		2:
			return [Color(0.7, 0.69, 0.66), Color(0.34, 0.37, 0.47)]
		3:
			return [Color(0.9, 0.83, 0.68), Color(0.7, 0.3, 0.2)]
		4:
			return [Color(0.62, 0.3, 0.22), Color(0.34, 0.36, 0.4)]
		6:
			return [BuildingFuture.PANEL, BuildingFuture.SLATE]
		7:
			return [BuildingFuture.CER, BuildingFuture.CER_D]
	return [Color(0.76, 0.76, 0.74), Color(0.5, 0.52, 0.56)]


## Semianchura de la planta en metros.
static func _half(r_px: float) -> float:
	return r_px / Coords.PX_PER_M * 0.92


static func _mesh_epoch(kind: String, epoch: int) -> int:
	if kind == "arca" or kind == "santuario" or kind == "campamento_kharo":
		return 0
	return epoch


# ---------------------------------------------------------------- Piezas comunes

## Inclina el eje Y hacia la dirección horizontal `angle` (rad) un ángulo `theta`.
static func _lean(angle: float, theta: float) -> Basis:
	return Basis(Vector3(sin(angle), 0.0, -cos(angle)), theta)


## Tronco o rama cónica desde `base`, inclinada hacia `angle`; devuelve el extremo.
static func _limb(st: SurfaceTool, base: Vector3, angle: float, theta: float, length: float, radius: float, col: Color) -> Vector3:
	var bs := _lean(angle, theta)
	var center := base + bs * Vector3(0, length * 0.5, 0)
	MeshUtil.part(st, "taper", Transform3D(bs * Basis.from_scale(Vector3(radius * 2.0, length, radius * 2.0)), center), col)
	return base + bs * Vector3(0, length, 0)


static func _walls(st: SurfaceTool, w: float, d: float, h: float, s: int, wall: Color) -> void:
	var bh := 0.8
	MeshUtil.box(st, Vector3(0, (h - bh) * 0.5, 0), Vector3(w * 2.0, h + bh, d * 2.0), wall)
	if s != 5:
		MeshUtil.box(st, Vector3(0, 0.22, 0), Vector3(w * 2.0 + 0.14, 0.62, d * 2.0 + 0.14), STONE.darkened(0.08))
	else:
		MeshUtil.box(st, Vector3(0, 0.15, 0), Vector3(w * 2.0 + 0.1, 0.5, d * 2.0 + 0.1), wall.darkened(0.25))
	match s:
		0:   # postes de tronco, viga perimetral y tablones
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					MeshUtil.box(st, Vector3(sx * w, h * 0.5, sz * d), Vector3(0.26, h + 0.1, 0.26), WOOD_D)
			MeshUtil.box(st, Vector3(0, h - 0.12, 0), Vector3(w * 2.0 + 0.2, 0.24, d * 2.0 + 0.2), WOOD_D)
			MeshUtil.box(st, Vector3(0, h * 0.5, 0), Vector3(w * 2.0 + 0.06, 0.1, d * 2.0 + 0.06), WOOD_D.lightened(0.05))
			for i in 4:
				var x := (float(i) - 1.5) * w * 0.5
				MeshUtil.box(st, Vector3(x, h * 0.5, d + 0.02), Vector3(0.07, h - 0.4, 0.05), wall.darkened(0.2))
				MeshUtil.box(st, Vector3(x, h * 0.5, -d - 0.02), Vector3(0.07, h - 0.4, 0.05), wall.darkened(0.2))
		1:   # adobe con cornisa
			MeshUtil.box(st, Vector3(0, h - 0.1, 0), Vector3(w * 2.0 + 0.24, 0.22, d * 2.0 + 0.24), wall.lightened(0.1))
			MeshUtil.box(st, Vector3(0, h * 0.35, 0), Vector3(w * 2.0 + 0.04, 0.08, d * 2.0 + 0.04), wall.darkened(0.12))
		2:   # sillares y esquinas reforzadas
			for y in [1.0, 1.7, 2.4]:
				if y < h - 0.2:
					MeshUtil.box(st, Vector3(0, y, 0), Vector3(w * 2.0 + 0.05, 0.06, d * 2.0 + 0.05), wall.darkened(0.14))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					MeshUtil.box(st, Vector3(sx * w, h * 0.5, sz * d), Vector3(0.34, h, 0.34), wall.lightened(0.1))
			MeshUtil.box(st, Vector3(0, h - 0.1, 0), Vector3(w * 2.0 + 0.2, 0.2, d * 2.0 + 0.2), wall.darkened(0.08))
		3:   # entramado de madera sobre estuco
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					MeshUtil.box(st, Vector3(sx * w, h * 0.5, sz * d), Vector3(0.22, h, 0.22), WOOD_D)
			MeshUtil.box(st, Vector3(0, h * 0.55, 0), Vector3(w * 2.0 + 0.06, 0.12, d * 2.0 + 0.06), WOOD_D)
			MeshUtil.box(st, Vector3(0, h - 0.08, 0), Vector3(w * 2.0 + 0.16, 0.16, d * 2.0 + 0.16), WOOD_D)
			for x in [-0.5, 0.5]:
				MeshUtil.box(st, Vector3(x * w, h * 0.55, d + 0.02), Vector3(0.1, h * 0.9, 0.06), WOOD_D)
				MeshUtil.box(st, Vector3(x * w, h * 0.55, -d - 0.02), Vector3(0.1, h * 0.9, 0.06), WOOD_D)
		4:   # ladrillo con hiladas claras
			for y in [0.9, 1.5, 2.1, 2.7, 3.3]:
				if y < h - 0.2:
					MeshUtil.box(st, Vector3(0, y, 0), Vector3(w * 2.0 + 0.04, 0.07, d * 2.0 + 0.04), wall.lightened(0.14))
			MeshUtil.box(st, Vector3(0, h - 0.1, 0), Vector3(w * 2.0 + 0.2, 0.22, d * 2.0 + 0.2), wall.lightened(0.2))
		_:   # hormigón con forjados marcados
			MeshUtil.box(st, Vector3(0, h * 0.5, 0), Vector3(w * 2.0 + 0.08, 0.14, d * 2.0 + 0.08), wall.darkened(0.12))
			MeshUtil.box(st, Vector3(0, h - 0.1, 0), Vector3(w * 2.0 + 0.2, 0.2, d * 2.0 + 0.2), wall.darkened(0.08))


static func _win(st: SurfaceTool, p: Vector3, axis: int, ww: float, wh: float, s: int) -> void:
	var glass := Color(0.14, 0.1, 0.07)
	var frame := WOOD_D
	if s >= 2:
		glass = Color(0.2, 0.26, 0.32)
		frame = Color(0.88, 0.85, 0.78)
	if s == 5:
		glass = Color(0.42, 0.62, 0.78)
		frame = Color(0.35, 0.37, 0.4)
	var fr := Vector3(ww + 0.16, wh + 0.16, 0.07) if axis == 0 else Vector3(0.07, wh + 0.16, ww + 0.16)
	var gl := Vector3(ww, wh, 0.1) if axis == 0 else Vector3(0.1, wh, ww)
	MeshUtil.box(st, p, fr, frame)
	MeshUtil.box(st, p, gl, glass)


## Ventanas: dos en la fachada y en la trasera (si `front`) y `side_n` en cada lado.
static func _windows(st: SurfaceTool, w: float, d: float, h: float, s: int, front: bool, side_n: int) -> void:
	var ww := 0.42 if s <= 1 else (0.55 if s < 5 else 0.9)
	var wh := 0.5 if s <= 1 else (0.75 if s < 5 else 0.85)
	var y := h * 0.62
	if front:
		for sx in [-1.0, 1.0]:
			_win(st, Vector3(sx * w * 0.58, y, d), 0, ww, wh, s)
			_win(st, Vector3(sx * w * 0.58, y, -d), 0, ww, wh, s)
	for i in side_n:
		var z := (float(i) - float(side_n - 1) * 0.5) * d * 1.1
		_win(st, Vector3(w, y, z), 1, ww, wh, s)
		_win(st, Vector3(-w, y, z), 1, ww, wh, s)


static func _door(st: SurfaceTool, d: float, dw: float, dh: float, s: int, x: float = 0.0) -> void:
	MeshUtil.box(st, Vector3(x, dh * 0.5, d + 0.03), Vector3(dw, dh, 0.1), DOOR)
	var fcol := WOOD_D if s < 2 else Color(0.86, 0.83, 0.76)
	MeshUtil.box(st, Vector3(x, dh + 0.08, d + 0.05), Vector3(dw + 0.32, 0.16, 0.14), fcol)
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(x + sx * (dw * 0.5 + 0.07), dh * 0.5, d + 0.05), Vector3(0.14, dh, 0.14), fcol)
	if s >= 2:
		MeshUtil.box(st, Vector3(x, 0.07, d + 0.35), Vector3(dw + 0.7, 0.14, 0.7), STONE)


## Tejado con el caballete a lo largo de X (la fachada +Z ve la vertiente).
static func _roof(st: SurfaceTool, w: float, d: float, y: float, rh: float, s: int, roof: Color) -> void:
	match s:
		0:   # paja gruesa con alero
			MeshUtil.prism(st, Vector3(0, y + rh * 0.5, 0), Vector3(d * 2.0 + 1.0, rh, w * 2.0 + 0.9), roof, PI * 0.5)
			MeshUtil.box(st, Vector3(0, y + 0.02, 0), Vector3(w * 2.0 + 0.8, 0.14, d * 2.0 + 0.8), roof.darkened(0.2))
			MeshUtil.box(st, Vector3(0, y + rh, 0), Vector3(w * 2.0 + 0.9, 0.16, 0.2), roof.lightened(0.1))
		1:
			MeshUtil.prism(st, Vector3(0, y + rh * 0.45, 0), Vector3(d * 2.0 + 0.7, rh * 0.9, w * 2.0 + 0.5), roof, PI * 0.5)
		2, 3, 4:
			MeshUtil.prism(st, Vector3(0, y + rh * 0.5, 0), Vector3(d * 2.0 + 0.9, rh, w * 2.0 + 0.8), roof, PI * 0.5)
			MeshUtil.box(st, Vector3(0, y + 0.03, 0), Vector3(w * 2.0 + 0.7, 0.1, d * 2.0 + 0.5), WOOD_D)   # alero con viga
			MeshUtil.box(st, Vector3(0, y + rh, 0), Vector3(w * 2.0 + 0.5, 0.12, 0.16), roof.lightened(0.14))
		_:   # cubierta plana con antepecho y equipos
			MeshUtil.box(st, Vector3(0, y + 0.12, 0), Vector3(w * 2.0 + 0.3, 0.26, d * 2.0 + 0.3), roof)
			for sx in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * (w + 0.1), y + 0.4, 0), Vector3(0.12, 0.3, d * 2.0 + 0.3), roof.lightened(0.1))
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(0, y + 0.4, sz * (d + 0.1)), Vector3(w * 2.0 + 0.3, 0.3, 0.12), roof.lightened(0.1))
			MeshUtil.box(st, Vector3(-w * 0.4, y + 0.55, -d * 0.2), Vector3(w * 0.5, 0.5, d * 0.5), Color(0.6, 0.62, 0.64))


static func _chimney(st: SurfaceTool, pos: Vector3, h: float, s: int) -> void:
	var col := Color(0.55, 0.32, 0.25) if s != 5 else Color(0.5, 0.5, 0.5)
	MeshUtil.box(st, pos + Vector3(0, h * 0.5, 0), Vector3(0.4, h, 0.4), col)
	MeshUtil.box(st, pos + Vector3(0, h, 0), Vector3(0.52, 0.12, 0.52), col.darkened(0.2))


# ---------------------------------------------------------------- Edificios por tipo

static func _body_mesh(kind: String, team: int, epoch: int, r_px: float) -> ArrayMesh:
	var key := "b:%s:%d:%d:%d" % [kind, team, _mesh_epoch(kind, epoch), int(r_px)]
	return MeshUtil.cached(key, func(st: SurfaceTool):
		var pal := palette(epoch)
		var wall: Color = pal[0]
		var roof: Color = pal[1]
		var tc := Materials.team_color(team)
		var w := _half(r_px)
		var s := style_of(epoch)
		if s >= 6 and BuildingFuture.KINDS.has(kind):
			BuildingFuture.body(st, kind, w, s, tc)
			return
		match kind:
			"centro_datos":
				BuildingFuture.datacenter(st, w, s, tc)
			"aerodromo":
				BuildingFuture.aerodrome(st, w, s, tc)
			"silo":
				BuildingFuture.silo(st, w, tc)
			"antena":
				BuildingFuture.antenna(st, w, tc)
			"centro":
				_b_centro(st, w, s, wall, roof, tc)
			"casa":
				_b_casa(st, w, s, wall, roof)
			"granja":
				_b_granja(st, w, s)
			"almacen":
				_b_almacen(st, w, s, wall, roof)
			"cuartel":
				_b_cuartel(st, w, s, wall, roof, tc)
			"templo":
				_b_templo(st, w, epoch, wall, roof, tc)
			"fabrica":
				_b_fabrica(st, w, s, wall, roof, tc)
			"torre":
				_b_torre(st, w, s, wall, roof)
			"establo":
				_b_establo(st, w, s, wall, roof)
			"taller":
				_b_taller(st, w, s, wall, roof)
			"puerto":
				_b_puerto(st, w, s, wall, roof, tc)
			"campamento_kharo":
				_b_campamento(st, w, tc)
			"santuario":
				_b_santuario(st, w)
			_:
				var d := w * 0.9
				_walls(st, w, d, 2.4, s, wall)
				_door(st, d, 0.8, 1.6, s)
				_roof(st, w, d, 2.4, 1.2, s, roof)
	)


static func _b_casa(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color) -> void:
	var d := w * 0.9
	var h := 1.7 if s == 0 else 2.0
	_walls(st, w, d, h, s, wall)
	_door(st, d, 0.5, 1.15, s, -w * 0.15)
	_windows(st, w, d, h, s, false, 1)
	_win(st, Vector3(w * 0.5, h * 0.6, d), 0, 0.42 if s < 5 else 0.7, 0.55, s)
	_roof(st, w, d, h, 1.15, s, roof)
	if s >= 2 and s < 5:
		_chimney(st, Vector3(w * 0.5, h + 0.4, -d * 0.3), 1.0, s)


static func _b_centro(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color, tc: Color) -> void:
	var d := w * 0.85
	var h := 3.2
	_walls(st, w, d, h, s, wall)
	_door(st, d, w * 0.42, 2.0, s)
	_windows(st, w, d, h, s, true, 2)
	if s == 0:
		# Casa comunal de madera con techo de paja enorme, tótem y empalizada baja.
		_roof(st, w, d, h, 2.2, s, roof)
		for i in 7:
			var a := PI * 0.15 + float(i) * PI * 0.12
			MeshUtil.cyl(st, Vector3(cos(a) * w * 1.35, 0.7, sin(a) * d * 1.5 + d * 0.3), 0.12, 1.4, WOOD)
			MeshUtil.cone(st, Vector3(cos(a) * w * 1.35, 1.55, sin(a) * d * 1.5 + d * 0.3), 0.12, 0.35, WOOD)
		MeshUtil.cyl(st, Vector3(-w * 1.2, 1.7, d * 1.2), 0.2, 3.4, WOOD_D)
		MeshUtil.box(st, Vector3(-w * 1.2, 2.4, d * 1.2 + 0.2), Vector3(0.5, 0.45, 0.2), Color(0.75, 0.3, 0.2))
		MeshUtil.box(st, Vector3(-w * 1.2, 3.0, d * 1.2 + 0.2), Vector3(0.5, 0.4, 0.2), Color(0.9, 0.8, 0.4))
	elif s <= 2:
		# Fortaleza con torres redondas en las esquinas.
		_roof(st, w, d, h, 1.8, s, roof)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.cyl(st, Vector3(sx * w, 2.4, sz * d), w * 0.19, 4.8, wall.darkened(0.08))
				MeshUtil.cone(st, Vector3(sx * w, 5.5, sz * d), w * 0.27, 1.5, roof.darkened(0.1))
	elif s <= 4:
		# Ayuntamiento con torre del reloj.
		_roof(st, w, d, h, 1.6, s, roof)
		MeshUtil.box(st, Vector3(0, h + 1.7, 0), Vector3(w * 0.55, 3.4, w * 0.55), wall.lightened(0.05))
		MeshUtil.shape(st, "pyr", Vector3(0, h + 4.2, 0), Vector3(w * 0.8, 1.7, w * 0.8), roof.darkened(0.05), PI * 0.25)
		MeshUtil.cyl(st, Vector3(0, h + 2.6, w * 0.28), w * 0.16, 0.08, Color(0.95, 0.92, 0.8), Vector3(PI * 0.5, 0, 0))
		_chimney(st, Vector3(w * 0.7, h + 0.6, -d * 0.4), 1.4, s)
		_chimney(st, Vector3(-w * 0.7, h + 0.6, -d * 0.4), 1.4, s)
	else:
		# Edificio de oficinas de hormigón y cristal con antena.
		_roof(st, w, d, h, 1.0, s, roof)
		MeshUtil.box(st, Vector3(0, h + 1.9, 0), Vector3(w * 1.3, 3.4, d * 1.2), wall.lightened(0.04))
		for i in 3:
			MeshUtil.box(st, Vector3(0, h + 0.9 + float(i) * 1.0, d * 1.2 * 0.5 + 0.02), Vector3(w * 1.2, 0.5, 0.06), Color(0.42, 0.62, 0.78))
		MeshUtil.cyl(st, Vector3(w * 0.4, h + 4.7, 0), 0.06, 2.4, Color(0.3, 0.3, 0.32))
	# Estandarte del equipo en la fachada.
	MeshUtil.box(st, Vector3(0, h - 0.5, d + 0.07), Vector3(w * 0.9, 0.8, 0.06), tc)
	MeshUtil.box(st, Vector3(0, h - 0.05, d + 0.06), Vector3(w * 1.0, 0.1, 0.08), WOOD_D)


static func _b_granja(st: SurfaceTool, w: float, s: int) -> void:
	# Edificio en obras que luego se convierte en cultivo: una parcela de tierra labrada.
	MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(w * 2.1, 0.3, w * 1.7), Color(0.42, 0.3, 0.17))
	for i in 5:
		MeshUtil.box(st, Vector3(0, 0.24, -w * 0.6 + float(i) * w * 0.3), Vector3(w * 1.9, 0.08, 0.2), Color(0.5, 0.36, 0.2))


static func _b_almacen(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color) -> void:
	var d := w * 0.8
	var h := 2.1
	_walls(st, w, d, h, s, wall)
	_door(st, d, w * 0.9, 1.7, s)
	MeshUtil.box(st, Vector3(-w * 0.22, 0.85, d + 0.07), Vector3(0.06, 1.7, 0.06), WOOD_D)
	_windows(st, w, d, h, s, false, 1)
	_roof(st, w, d, h, 0.95, s, roof)
	# Cajas, sacos y barriles en la entrada.
	MeshUtil.box(st, Vector3(w * 0.75, 0.4, d + 0.7), Vector3(0.7, 0.7, 0.7), Color(0.56, 0.4, 0.22), 0.2)
	MeshUtil.box(st, Vector3(w * 0.7, 1.05, d + 0.7), Vector3(0.55, 0.55, 0.55), Color(0.5, 0.36, 0.2), 0.6)
	MeshUtil.box(st, Vector3(-w * 0.8, 0.35, d + 0.7), Vector3(0.6, 0.6, 0.6), Color(0.6, 0.44, 0.25), -0.2)
	MeshUtil.shape(st, "lowsph", Vector3(-w * 0.5, 0.3, d + 0.9), Vector3(0.55, 0.6, 0.5), Color(0.82, 0.74, 0.55))
	MeshUtil.cyl(st, Vector3(w * 1.15, 0.45, d * 0.2), 0.32, 0.9, Color(0.5, 0.33, 0.18))
	MeshUtil.cyl(st, Vector3(w * 1.15, 0.7, d * 0.2), 0.34, 0.08, Color(0.25, 0.25, 0.27))


static func _b_cuartel(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color, tc: Color) -> void:
	var d := w * 0.78
	var h := 2.6
	_walls(st, w, d, h, s, wall)
	_door(st, d, 0.95, 1.9, s)
	_windows(st, w, d, h, s, false, 2)
	_roof(st, w, d, h, 1.4, s, roof)
	# Pendones del equipo a los lados de la puerta.
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(sx * w * 0.55, h * 0.65, d + 0.06), Vector3(0.5, 1.2, 0.06), tc)
		MeshUtil.box(st, Vector3(sx * w * 0.55, h * 0.65 + 0.65, d + 0.07), Vector3(0.6, 0.08, 0.08), WOOD_D)
	# Soporte de armas y muñeco de entrenamiento.
	MeshUtil.box(st, Vector3(w * 1.2, 0.6, 0.4), Vector3(0.1, 1.2, 1.2), WOOD_D)
	for i in 3:
		MeshUtil.cyl(st, Vector3(w * 1.28, 0.8, -0.1 + float(i) * 0.4), 0.04, 1.5, Color(0.55, 0.55, 0.58), Vector3(0, 0, 0.2))
	MeshUtil.cyl(st, Vector3(-w * 1.25, 0.8, d * 0.9), 0.08, 1.6, WOOD_D)
	MeshUtil.shape(st, "lowsph", Vector3(-w * 1.25, 1.55, d * 0.9), Vector3(0.38, 0.4, 0.38), Color(0.8, 0.7, 0.5))
	MeshUtil.box(st, Vector3(-w * 1.25, 1.1, d * 0.9), Vector3(0.7, 0.1, 0.1), WOOD_D)


static func _b_establo(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color) -> void:
	var d := w * 0.7
	var h := 2.3
	_walls(st, w, d, h, s, wall.darkened(0.04))
	MeshUtil.box(st, Vector3(0, 0.95, d + 0.03), Vector3(w * 0.7, 1.9, 0.1), DOOR)
	MeshUtil.box(st, Vector3(0, 2.0, d + 0.05), Vector3(w * 0.85, 0.16, 0.14), WOOD_D)
	_windows(st, w, d, h, s, false, 1)
	_roof(st, w, d, h, 1.3, s, roof)
	# Cercado, heno y abrevadero.
	for i in 6:
		MeshUtil.box(st, Vector3((float(i) - 2.5) * w * 0.4, 0.5, d + 1.5), Vector3(0.12, 1.0, 0.12), WOOD)
	MeshUtil.box(st, Vector3(0, 0.85, d + 1.5), Vector3(w * 2.1, 0.08, 0.08), WOOD)
	MeshUtil.box(st, Vector3(0, 0.45, d + 1.5), Vector3(w * 2.1, 0.08, 0.08), WOOD)
	MeshUtil.box(st, Vector3(w * 0.9, 0.35, d + 0.8), Vector3(0.8, 0.6, 0.6), Color(0.85, 0.72, 0.3))
	MeshUtil.box(st, Vector3(-w * 0.9, 0.2, d + 0.8), Vector3(1.0, 0.3, 0.4), Color(0.4, 0.3, 0.2))
	MeshUtil.box(st, Vector3(-w * 0.9, 0.34, d + 0.8), Vector3(0.9, 0.06, 0.3), Color(0.25, 0.4, 0.6))


static func _b_taller(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color) -> void:
	var d := w * 0.85
	var h := 3.4
	# Nave abierta: cuatro postes, tejado y un ingenio de asedio en el centro.
	MeshUtil.box(st, Vector3(0, 0.2, -d * 0.2), Vector3(w * 2.0, 0.4, d * 1.6), STONE.darkened(0.15))
	MeshUtil.box(st, Vector3(0, h * 0.5, -d * 0.95), Vector3(w * 2.0, h, 0.2), wall)   # pared del fondo
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(sx * w, h * 0.5, -d * 0.2), Vector3(0.2, h, d * 1.4), wall.darkened(0.04))
		for sz in [0.55, -0.4]:
			MeshUtil.box(st, Vector3(sx * w, h * 0.5, d * sz), Vector3(0.28, h, 0.28), WOOD_D)
	_roof(st, w, d * 0.9, h, 1.2, s, roof)
	# Ingenio de asedio según la época.
	var z := d * 0.1
	var wood := WOOD if s < 4 else Color(0.35, 0.37, 0.4)
	for sx in [-1.0, 1.0]:
		MeshUtil.cyl(st, Vector3(sx * 0.75, 0.5, z), 0.5, 0.18, WOOD_D, Vector3(0, 0, PI * 0.5))
	MeshUtil.box(st, Vector3(0, 0.75, z), Vector3(1.2, 0.25, 2.0), wood)
	if s <= 1:   # catapulta de brazo
		MeshUtil.box(st, Vector3(0, 1.2, z), Vector3(0.12, 0.12, 2.2), WOOD, 0.0, Vector3(-0.55, 0, 0))
		MeshUtil.shape(st, "lowsph", Vector3(0, 1.95, z + 0.95), Vector3(0.45, 0.4, 0.45), Color(0.45, 0.42, 0.38))
	elif s <= 3:   # trabuquete
		MeshUtil.box(st, Vector3(0, 1.8, z - 0.3), Vector3(0.14, 2.2, 0.14), WOOD_D, 0.0, Vector3(0.25, 0, 0))
		MeshUtil.box(st, Vector3(0, 2.6, z - 0.7), Vector3(0.12, 0.12, 2.6), WOOD, 0.0, Vector3(-0.2, 0, 0))
		MeshUtil.box(st, Vector3(0, 2.1, z + 0.85), Vector3(0.7, 0.7, 0.7), Color(0.4, 0.38, 0.35))
	else:   # cañón o pieza de artillería
		MeshUtil.cyl(st, Vector3(0, 1.1, z + 0.2), 0.28, 2.2, Color(0.25, 0.26, 0.28), Vector3(PI * 0.5 - 0.15, 0, 0))
		MeshUtil.sph(st, Vector3(0, 0.95, z - 0.85), Vector3(0.3, 0.3, 0.3), Color(0.22, 0.23, 0.25))
	# Yunque y troncos.
	MeshUtil.box(st, Vector3(w * 0.85, 0.65, -d * 0.55), Vector3(0.5, 0.5, 0.4), Color(0.2, 0.2, 0.22))
	MeshUtil.cyl(st, Vector3(w * 0.85, 0.35, -d * 0.55), 0.25, 0.4, WOOD_D)
	for i in 3:
		MeshUtil.cyl(st, Vector3(-w * 0.8, 0.5 + float(i % 2) * 0.35, -d * 0.55 + float(i) * 0.2 - 0.1), 0.17, 1.2, WOOD, Vector3(0, 0, PI * 0.5))


## Puerto: almacén en la orilla y muelle sobre pilotes hacia +Z (la vista lo gira hacia el agua), con grúa y mercancías.
## Madera en las épocas antiguas, grúa de acero y cemento en las modernas.
static func _b_puerto(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color, tc: Color) -> void:
	var d := w * 0.8
	var h := 1.9 if s == 0 else 2.3
	_walls(st, w, d, h, s, wall)
	_door(st, d, 1.0, 1.5, s)
	_roof(st, w, d, h, 1.0, s, roof)
	MeshUtil.box(st, Vector3(w * 0.55, h * 0.6, d + 0.05), Vector3(0.9, 0.22, 0.06), tc)
	# Muelle: tablones sobre pilotes que llegan al fondo.
	var pl := 6.0
	var pw := 1.7
	var y := 0.32
	var z0 := d + 0.1
	var plank := WOOD if s < 5 else Color(0.5, 0.5, 0.52)
	MeshUtil.box(st, Vector3(0, y, z0 + pl * 0.5), Vector3(pw, 0.14, pl), plank)
	for i in int(pl / 0.5):
		MeshUtil.box(st, Vector3(0, y + 0.075, z0 + 0.25 + 0.5 * float(i)), Vector3(pw + 0.04, 0.02, 0.05), WOOD_D)
	MeshUtil.box(st, Vector3(0, y, z0 + pl - 0.5), Vector3(3.6, 0.14, 1.3), plank.darkened(0.05))   # cabeza en T
	for sx in [-1.0, 1.0]:
		for k in 4:
			MeshUtil.cyl(st, Vector3(sx * pw * 0.5, -1.6, z0 + 0.6 + float(k) * 1.5), 0.11, 4.0, WOOD_D)
		MeshUtil.cyl(st, Vector3(sx * 1.7, -1.6, z0 + pl - 0.5), 0.11, 4.0, WOOD_D)
		MeshUtil.cyl(st, Vector3(sx * 1.7, 0.55, z0 + pl - 0.1), 0.1, 0.35, Color(0.18, 0.18, 0.2))   # norays
		MeshUtil.cyl(st, Vector3(sx * 0.8, 0.55, z0 + pl * 0.5), 0.1, 0.35, Color(0.18, 0.18, 0.2))
		MeshUtil.box(st, Vector3(sx * (pw * 0.5 + 0.02), y + 0.35, z0 + pl * 0.5), Vector3(0.05, 0.05, pl), WOOD_D)   # barandilla
	# Mercancías: barriles y cajas.
	for i in 3:
		MeshUtil.cyl(st, Vector3(-0.5 + 0.3 * float(i), y + 0.35, z0 + 1.0), 0.17, 0.5, Color(0.5, 0.35, 0.2))
	MeshUtil.box(st, Vector3(0.45, y + 0.28, z0 + 1.6), Vector3(0.45, 0.42, 0.45), Color(0.62, 0.48, 0.3), 0.3)
	MeshUtil.box(st, Vector3(-0.45, y + 0.25, z0 + 2.4), Vector3(0.4, 0.36, 0.4), Color(0.58, 0.45, 0.28), -0.2)
	MeshUtil.box(st, Vector3(-w * 0.8, 0.3, d + 0.6), Vector3(0.8, 0.5, 0.6), Color(0.6, 0.45, 0.28), 0.2)
	# Grúa de pluma con polea.
	var cx := -pw * 0.5 - 0.05
	var cz := z0 + pl * 0.45
	if s >= 5:
		var steel := Color(0.78, 0.3, 0.22)
		MeshUtil.box(st, Vector3(cx - 0.3, 1.6, cz), Vector3(0.18, 3.2, 0.18), steel)
		MeshUtil.box(st, Vector3(cx + 0.9, 3.15, cz), Vector3(2.6, 0.16, 0.16), steel)
		MeshUtil.box(st, Vector3(cx + 1.9, 2.5, cz), Vector3(0.04, 1.2, 0.04), Color(0.2, 0.2, 0.22))
		MeshUtil.box(st, Vector3(cx + 1.9, 1.85, cz), Vector3(0.3, 0.2, 0.3), Color(0.2, 0.2, 0.22))
	elif s >= 2:
		MeshUtil.box(st, Vector3(cx - 0.2, 1.4, cz), Vector3(0.22, 2.8, 0.22), WOOD_D)
		UnitParts.rod(st, Vector3(cx - 0.2, 2.5, cz), Vector3(cx + 1.7, 3.0, cz), 0.14, WOOD)
		UnitParts.rod(st, Vector3(cx - 0.2, 1.2, cz), Vector3(cx + 0.8, 2.75, cz), 0.07, WOOD_D)
		MeshUtil.box(st, Vector3(cx + 1.7, 2.3, cz), Vector3(0.03, 1.4, 0.03), Color(0.55, 0.45, 0.3))
		MeshUtil.box(st, Vector3(cx + 1.7, 1.55, cz), Vector3(0.3, 0.3, 0.3), Color(0.5, 0.36, 0.2))
	# Farol de la cabeza del muelle.
	MeshUtil.box(st, Vector3(1.7, y + 0.9, z0 + pl - 0.1), Vector3(0.08, 1.5, 0.08), WOOD_D)
	MeshUtil.box(st, Vector3(1.7, y + 1.7, z0 + pl - 0.1), Vector3(0.22, 0.22, 0.22), Color(1.0, 0.85, 0.45))


## Chimeneas de la fábrica (extremos superiores), compartidas con el humo.
static func factory_chimneys(w: float) -> Array:
	return [Vector3(w * 0.75, 7.4, -w * 0.45), Vector3(w * 0.25, 6.9, -w * 0.45)]


static func _b_fabrica(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color, tc: Color) -> void:
	var d := w * 0.8
	var h := 4.0
	var mw := wall.darkened(0.06) if s != 4 else wall
	_walls(st, w, d, h, s if s >= 3 else 4, mw)
	# Tejado en dientes de sierra con claraboyas.
	for i in 3:
		var x := (float(i) - 1.0) * w * 0.68
		MeshUtil.prism(st, Vector3(x, h + 0.55, 0), Vector3(w * 0.7, 1.1, d * 2.0 + 0.3), roof.lightened(0.04), 0.0)
		MeshUtil.box(st, Vector3(x + w * 0.31, h + 0.55, 0), Vector3(0.05, 0.7, d * 1.9), Color(0.6, 0.78, 0.88))
	# Chimeneas altas de ladrillo.
	for c in factory_chimneys(w):
		var base := Vector3(c.x, 0.0, c.z)
		MeshUtil.shape(st, "taper", Vector3(base.x, c.y * 0.5, base.z), Vector3(0.9, c.y, 0.9), Color(0.55, 0.3, 0.24))
		MeshUtil.cyl(st, Vector3(base.x, c.y - 0.1, base.z), 0.5, 0.3, Color(0.2, 0.18, 0.17))
	# Puerta de carga con franja del equipo, ventanas y tuberías.
	MeshUtil.box(st, Vector3(0, 1.2, d + 0.03), Vector3(w * 0.9, 2.4, 0.1), Color(0.22, 0.22, 0.25))
	MeshUtil.box(st, Vector3(0, 2.6, d + 0.06), Vector3(w * 1.3, 0.22, 0.1), tc)
	for k in 3:
		MeshUtil.box(st, Vector3(0, 0.6 + float(k) * 0.55, d + 0.09), Vector3(w * 0.85, 0.05, 0.03), Color(0.4, 0.4, 0.43))
	_win(st, Vector3(-w * 0.62, 2.4, d), 0, 0.5, 0.6, 4)
	_win(st, Vector3(w * 0.62, 2.4, d), 0, 0.5, 0.6, 4)
	MeshUtil.cyl(st, Vector3(w + 0.15, 2.2, 0), 0.14, d * 1.6, Color(0.4, 0.4, 0.43), Vector3(PI * 0.5, 0, 0))
	MeshUtil.cyl(st, Vector3(w + 0.15, 1.2, 0), 0.1, 2.0, Color(0.4, 0.4, 0.43))
	MeshUtil.box(st, Vector3(-w * 0.9, 0.5, d + 0.9), Vector3(0.8, 0.8, 0.8), Color(0.35, 0.3, 0.26))


static func _b_torre(st: SurfaceTool, w: float, s: int, wall: Color, roof: Color) -> void:
	var r := w * 1.05
	if s == 0:
		# Atalaya de madera sobre postes cruzados.
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * r * 0.85, 2.6, sz * r * 0.85), Vector3(0.2, 5.4, 0.2), WOOD_D,
					0.0, Vector3(-sz * 0.07, 0, sx * 0.07))
		for y in [1.4, 3.0]:
			MeshUtil.box(st, Vector3(0, y, r * 0.85), Vector3(r * 1.7, 0.1, 0.1), WOOD)
			MeshUtil.box(st, Vector3(0, y, -r * 0.85), Vector3(r * 1.7, 0.1, 0.1), WOOD)
			MeshUtil.box(st, Vector3(r * 0.85, y, 0), Vector3(0.1, 0.1, r * 1.7), WOOD)
			MeshUtil.box(st, Vector3(-r * 0.85, y, 0), Vector3(0.1, 0.1, r * 1.7), WOOD)
		MeshUtil.box(st, Vector3(0, 5.35, 0), Vector3(r * 2.3, 0.25, r * 2.3), WOOD)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * r * 1.1, 5.9, 0), Vector3(0.1, 0.9, r * 2.2), WOOD_D)
			MeshUtil.box(st, Vector3(0, 5.9, sx * r * 1.1), Vector3(r * 2.2, 0.9, 0.1), WOOD_D)
		MeshUtil.shape(st, "pyr", Vector3(0, 7.0, 0), Vector3(r * 3.0, 1.5, r * 3.0), roof, PI * 0.25)
		for sx in [-1.0, 1.0]:
			MeshUtil.cyl(st, Vector3(sx * r * 1.0, 6.2, r * 1.0), 0.07, 1.8, WOOD_D)
		return
	var col := wall
	var body_h := 5.2
	MeshUtil.shape(st, "taper", Vector3(0, (body_h - 0.8) * 0.5, 0), Vector3(r * 2.2, body_h + 0.8, r * 2.2), col)
	MeshUtil.cyl(st, Vector3(0, 0.3, 0), r * 1.2, 0.6, STONE.darkened(0.1))
	MeshUtil.cyl(st, Vector3(0, body_h + 0.25, 0), r * 1.3, 0.5, col.darkened(0.1))
	if s == 5:
		# Torre de control de hormigón con radar y foco.
		MeshUtil.cyl(st, Vector3(0, body_h + 1.0, 0), r * 1.1, 1.2, Color(0.42, 0.62, 0.78))
		MeshUtil.cyl(st, Vector3(0, body_h + 1.75, 0), r * 1.35, 0.3, col.darkened(0.15))
		MeshUtil.cyl(st, Vector3(0, body_h + 2.4, 0), 0.06, 1.2, Color(0.3, 0.3, 0.32))
		MeshUtil.shape(st, "lowsph", Vector3(0.4, body_h + 3.0, 0), Vector3(1.0, 0.3, 0.7), Color(0.8, 0.8, 0.82), 0.6, Vector3(0, 0, 0.4))
	else:
		for i in 8:
			var a := float(i) * TAU / 8.0
			MeshUtil.box(st, Vector3(cos(a) * r * 1.3, body_h + 0.75, sin(a) * r * 1.3), Vector3(0.38, 0.55, 0.38), col.darkened(0.06), -a)
		if s != 4:
			MeshUtil.cone(st, Vector3(0, body_h + 1.6, 0), r * 1.35, 2.0, roof)
		else:
			MeshUtil.cyl(st, Vector3(0, body_h + 0.55, 0), r * 1.1, 0.12, roof)
	# Aspilleras y puerta.
	for k in 3:
		var a2 := PI * 0.5 + (float(k) - 1.0) * 1.6
		MeshUtil.box(st, Vector3(cos(a2) * r * 0.8, 3.4, sin(a2) * r * 0.8), Vector3(0.14, 0.7, 0.14), Color(0.1, 0.08, 0.06), -a2)
	MeshUtil.box(st, Vector3(0, 0.95, r * 0.97), Vector3(0.65, 1.5, 0.12), DOOR)


static func _b_templo(st: SurfaceTool, w: float, epoch: int, wall: Color, roof: Color, tc: Color) -> void:
	var d := w * 0.85
	var stone := Color(0.64, 0.62, 0.58)
	var light := Color(0.92, 0.9, 0.84)
	if epoch == 0:
		# Círculo de menhires con hoguera central.
		MeshUtil.cyl(st, Vector3(0, 0.05, 0), w * 1.2, 0.2, Color(0.42, 0.34, 0.24))
		for i in 8:
			var a := float(i) * TAU / 8.0
			var hh := 2.4 + float(i % 3) * 0.55
			MeshUtil.shape(st, "taper", Vector3(cos(a) * w * 1.0, hh * 0.5, sin(a) * w * 0.85), Vector3(0.75, hh, 0.55), stone.darkened(0.05 * float(i % 2)), -a,
				Vector3(0.04 * float(i % 3 - 1), 0, 0.05))
			MeshUtil.shape(st, "lowsph", Vector3(cos(a) * w * 1.0, hh - 0.1, sin(a) * w * 0.85), Vector3(0.6, 0.25, 0.45), MOSS.darkened(0.1))
		for i in 2:
			var a2 := float(i) * PI + 0.4
			MeshUtil.box(st, Vector3(cos(a2) * w * 0.35, 2.7, sin(a2) * w * 0.3), Vector3(w * 0.9, 0.5, 0.6), stone, -a2 * 0.5)
		for i in 6:
			var a3 := float(i) * TAU / 6.0
			MeshUtil.shape(st, "lowsph", Vector3(cos(a3) * 0.55, 0.28, sin(a3) * 0.55), Vector3(0.45, 0.35, 0.45), Color(0.4, 0.38, 0.35))
		MeshUtil.box(st, Vector3(0, 0.38, 0), Vector3(0.9, 0.12, 0.12), Color(0.3, 0.19, 0.09), 0.5)
		MeshUtil.box(st, Vector3(0, 0.38, 0), Vector3(0.9, 0.12, 0.12), Color(0.3, 0.19, 0.09), -0.5)
		return
	if epoch <= 2:
		# Templo de columnas con frontón.
		var mat := wall if epoch == 1 else light
		for i in 3:
			MeshUtil.box(st, Vector3(0, 0.15 + float(i) * 0.22, 0), Vector3(w * (2.3 - float(i) * 0.12), 0.3, d * (2.3 - float(i) * 0.12)), mat.darkened(0.08 - 0.03 * float(i)))
		MeshUtil.box(st, Vector3(0, 2.0, -d * 0.2), Vector3(w * 1.3, 2.7, d * 1.2), mat)
		for i in 5:
			var x := (float(i) - 2.0) * w * 0.44
			for sz in [-1.0, 1.0]:
				MeshUtil.cyl(st, Vector3(x, 2.05, sz * d * 0.85), 0.24, 2.7, light)
				MeshUtil.cyl(st, Vector3(x, 3.45, sz * d * 0.85), 0.32, 0.2, light.darkened(0.06))
				MeshUtil.cyl(st, Vector3(x, 0.75, sz * d * 0.85), 0.32, 0.2, light.darkened(0.06))
		MeshUtil.box(st, Vector3(0, 3.65, 0), Vector3(w * 2.15, 0.35, d * 2.0), light)
		MeshUtil.prism(st, Vector3(0, 4.5, 0), Vector3(d * 2.0, 1.4, w * 2.1), roof if epoch == 1 else Color(0.76, 0.74, 0.7), PI * 0.5)
		MeshUtil.sph(st, Vector3(0, 5.5, 0), Vector3(0.25, 0.25, 0.25), tc)
		MeshUtil.box(st, Vector3(0, 1.3, d * 0.52), Vector3(w * 0.4, 1.8, 0.1), DOOR)
		return
	if epoch <= 5:
		# Iglesia o catedral con nave, torre y cúpula.
		var stone2 := wall if epoch != 3 else Color(0.72, 0.7, 0.66)
		MeshUtil.box(st, Vector3(0, 1.4, 0), Vector3(w * 1.6, 3.4, d * 2.0), stone2)
		MeshUtil.prism(st, Vector3(0, 3.1 + 0.9, 0), Vector3(w * 1.9, 1.8, d * 2.1), roof, 0.0)
		MeshUtil.box(st, Vector3(-w * 0.9, 2.3, d * 0.2), Vector3(w * 0.55, 4.6, w * 0.55), stone2.lightened(0.05))
		MeshUtil.shape(st, "pyr", Vector3(-w * 0.9, 5.8, d * 0.2), Vector3(w * 0.75, 2.2, w * 0.75), roof.darkened(0.05), PI * 0.25)
		MeshUtil.sph(st, Vector3(w * 0.25, 3.5, 0), Vector3(w * 0.7, w * 0.62, w * 0.7), Color(0.55, 0.64, 0.72) if epoch == 4 else roof.lightened(0.1))
		MeshUtil.cone(st, Vector3(w * 0.25, 4.6, 0), 0.12, 0.7, Color(1.0, 0.85, 0.3))
		for k in 2:
			MeshUtil.box(st, Vector3(-w * 0.2 + float(k) * w * 0.6, 1.9, d + 0.03), Vector3(0.45, 1.1, 0.08), Color(0.35, 0.55, 0.85))
		MeshUtil.box(st, Vector3(0, 0.95, d + 0.04), Vector3(0.9, 1.7, 0.1), DOOR)
		MeshUtil.sph(st, Vector3(-w * 0.9, 6.9, d * 0.2), Vector3(0.2, 0.2, 0.2), Color(1.0, 0.85, 0.3))
		return
	# Época moderna: iglesia de hormigón con vidriera y aguja.
	MeshUtil.box(st, Vector3(0, 1.8, 0), Vector3(w * 1.9, 3.8, d * 1.8), wall)
	MeshUtil.prism(st, Vector3(0, 3.8 + 0.7, 0), Vector3(d * 1.9, 1.4, w * 1.95), roof, PI * 0.5)
	MeshUtil.box(st, Vector3(0, 2.2, d * 0.9 + 0.04), Vector3(w * 0.6, 2.6, 0.08), Color(0.42, 0.62, 0.8))
	MeshUtil.box(st, Vector3(w * 1.15, 3.0, d * 0.3), Vector3(0.7, 6.0, 0.7), wall.lightened(0.04))
	MeshUtil.box(st, Vector3(w * 1.15, 6.4, d * 0.3), Vector3(0.12, 1.4, 0.12), Color(0.85, 0.85, 0.88))
	MeshUtil.box(st, Vector3(w * 1.15, 6.7, d * 0.3), Vector3(0.7, 0.12, 0.12), Color(0.85, 0.85, 0.88))
	MeshUtil.box(st, Vector3(0, 0.9, d * 0.9 + 0.04), Vector3(0.9, 1.7, 0.1), Color(0.3, 0.22, 0.15))


## Campamento kharo: tiendas de pieles, empalizada con hueco al frente, hoguera y estandarte.
static func _b_campamento(st: SurfaceTool, w: float, tc: Color) -> void:
	var hide := [Color(0.55, 0.28, 0.2), Color(0.42, 0.3, 0.22), Color(0.5, 0.22, 0.18), Color(0.38, 0.27, 0.2)]
	MeshUtil.cyl(st, Vector3(0, 0.04, 0), w * 1.55, 0.1, Color(0.4, 0.31, 0.2))
	var pos := [Vector3(-w * 0.8, 0, -w * 0.5), Vector3(w * 0.85, 0, -w * 0.35), Vector3(-w * 0.55, 0, w * 0.75), Vector3(w * 0.5, 0, w * 0.85)]
	for i in 4:
		var p: Vector3 = pos[i]
		var rs := w * (0.5 + 0.05 * float(i % 2))
		MeshUtil.shape(st, "cone6", p + Vector3(0, 1.0, 0), Vector3(rs * 2.0, 2.0, rs * 2.0), hide[i], float(i))
		MeshUtil.shape(st, "pyr", p + Vector3(sin(float(i)) * rs * 0.78, 0.55, cos(float(i)) * rs * 0.78), Vector3(0.5, 1.0, 0.1), Color(0.12, 0.08, 0.06), float(i))
		MeshUtil.cyl(st, p + Vector3(0, 2.3, 0), 0.04, 0.9, WOOD_D)
		MeshUtil.box(st, p + Vector3(0, 0.9, 0), Vector3(rs * 2.05, 0.06, rs * 0.4), Color(0.8, 0.75, 0.6), float(i) * 0.7)
	# Empalizada de troncos afilados (con hueco al frente, +Z).
	var n := 26
	for i in n:
		var a := float(i) * TAU / float(n)
		if sin(a) > 0.82:
			continue
		var rx := w * 1.5
		var hh := 2.0 + 0.4 * float((i * 7) % 3)
		MeshUtil.cyl(st, Vector3(cos(a) * rx, hh * 0.5, sin(a) * rx), 0.17, hh, WOOD_D.lightened(0.03 * float(i % 3)))
		MeshUtil.cone(st, Vector3(cos(a) * rx, hh + 0.2, sin(a) * rx), 0.17, 0.45, WOOD)
	# Hoguera con piedras y troncos.
	for i in 7:
		var a2 := float(i) * TAU / 7.0
		MeshUtil.shape(st, "lowsph", Vector3(cos(a2) * 0.55, 0.15, sin(a2) * 0.55), Vector3(0.4, 0.3, 0.4), Color(0.45, 0.43, 0.4))
	MeshUtil.cyl(st, Vector3(0, 0.22, 0), 0.07, 0.9, Color(0.25, 0.15, 0.08), Vector3(0.0, 0, PI * 0.5 - 0.3))
	MeshUtil.cyl(st, Vector3(0, 0.22, 0), 0.07, 0.9, Color(0.22, 0.13, 0.07), Vector3(PI * 0.5 - 0.3, 0, 0.0))
	# Estandarte de guerra y armas apoyadas.
	MeshUtil.cyl(st, Vector3(w * 0.1, 1.9, w * 1.15), 0.06, 3.8, WOOD_D)
	MeshUtil.box(st, Vector3(w * 0.1 + 0.4, 3.3, w * 1.15), Vector3(0.8, 1.0, 0.05), Color(0.2, 0.08, 0.08))
	MeshUtil.box(st, Vector3(w * 0.1 + 0.4, 3.3, w * 1.18), Vector3(0.3, 0.3, 0.05), tc)
	for i in 3:
		MeshUtil.cyl(st, Vector3(-w * 1.05 + float(i) * 0.18, 0.95, w * 0.2), 0.03, 1.9, Color(0.5, 0.45, 0.4), Vector3(0, 0, 0.12))
	MeshUtil.cyl(st, Vector3(w * 0.9, 0.35, w * 0.3), 0.3, 0.7, Color(0.45, 0.3, 0.17))
	MeshUtil.box(st, Vector3(-w * 0.2, 0.3, -w * 1.0), Vector3(0.8, 0.6, 0.6), Color(0.5, 0.38, 0.2), 0.3)


## Santuario: templo antiguo cubierto de musgo.
static func _b_santuario(st: SurfaceTool, w: float) -> void:
	var st1 := Color(0.52, 0.51, 0.47)
	var st2 := Color(0.44, 0.43, 0.4)
	var rr := maxf(w, 3.0)
	# Plataforma escalonada.
	MeshUtil.shape(st, "hex", Vector3(0, 0.25, 0), Vector3(rr * 2.9, 0.7, rr * 2.9), st2, 0.0)
	MeshUtil.shape(st, "hex", Vector3(0, 0.75, 0), Vector3(rr * 2.4, 0.5, rr * 2.4), st1, 0.2)
	MeshUtil.shape(st, "hex", Vector3(0, 1.15, 0), Vector3(rr * 1.9, 0.4, rr * 1.9), st2.lightened(0.05), 0.0)
	# Columnas (algunas rotas) y arquitrabes.
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.3
		var cx := cos(a) * rr * 0.75
		var cz := sin(a) * rr * 0.75
		var broken := i % 3 == 1
		var hh := 2.2 if broken else 3.6
		MeshUtil.cyl(st, Vector3(cx, 1.3 + hh * 0.5, cz), 0.34, hh, st1.lightened(0.05))
		MeshUtil.cyl(st, Vector3(cx, 1.4, cz), 0.45, 0.25, st2)
		if broken:
			MeshUtil.cyl(st, Vector3(cx + 0.8, 1.55, cz + 0.4), 0.32, 1.2, st1, Vector3(0, 0, PI * 0.5 - 0.1))
			MeshUtil.box(st, Vector3(cx, 1.3 + hh, cz), Vector3(0.6, 0.35, 0.5), st1.darkened(0.1), 0.4, Vector3(0.2, 0, 0.3))
		else:
			MeshUtil.cyl(st, Vector3(cx, 4.9, cz), 0.45, 0.25, st2)
			MeshUtil.shape(st, "lowsph", Vector3(cx, 5.0, cz), Vector3(0.8, 0.3, 0.8), MOSS)
		# Musgo y enredaderas en las columnas.
		MeshUtil.shape(st, "lowsph", Vector3(cx, 1.9, cz), Vector3(0.78, 1.1, 0.78), MOSS.darkened(0.05))
		MeshUtil.box(st, Vector3(cx + 0.28, 3.0, cz), Vector3(0.05, 1.8, 0.14), Color(0.25, 0.42, 0.2))
	# Arquitrabes entre las columnas intactas.
	for i in [0, 2, 3, 5]:
		var a1 := float(i) * TAU / 6.0 + 0.3
		var a2 := float(i + 1) * TAU / 6.0 + 0.3
		if (i + 1) % 3 == 1 or i % 3 == 1:
			continue
		var mid := Vector2(cos(a1) + cos(a2), sin(a1) + sin(a2)) * 0.5 * rr * 0.75
		MeshUtil.box(st, Vector3(mid.x, 5.25, mid.y), Vector3(rr * 0.78, 0.45, 0.6), st1.darkened(0.04), -(a1 + a2) * 0.5 - PI * 0.5)
	# Santuario central: bloque con portal y tejado piramidal.
	MeshUtil.box(st, Vector3(0, 2.4, 0), Vector3(rr * 0.95, 2.6, rr * 0.95), st1)
	MeshUtil.box(st, Vector3(0, 1.8, rr * 0.48), Vector3(1.1, 2.0, 0.12), Color(0.08, 0.08, 0.07))
	MeshUtil.box(st, Vector3(0, 2.9, rr * 0.49), Vector3(1.5, 0.28, 0.2), st2)
	MeshUtil.shape(st, "pyr", Vector3(0, 4.4, 0), Vector3(rr * 1.4, 1.6, rr * 1.4), st2.darkened(0.05), PI * 0.25)
	MeshUtil.shape(st, "lowsph", Vector3(0, 5.1, 0), Vector3(rr * 0.9, 0.5, rr * 0.9), MOSS)
	MeshUtil.shape(st, "lowsph", Vector3(rr * 0.35, 3.8, rr * 0.3), Vector3(rr * 0.6, 0.35, rr * 0.5), MOSS.lightened(0.05))
	for i in 5:
		var a3 := float(i) * 1.3
		MeshUtil.box(st, Vector3(cos(a3) * rr * 0.48, 2.4, sin(a3) * rr * 0.48), Vector3(0.08, 2.0, 0.18), Color(0.25, 0.42, 0.2), -a3)
	# Escalones y grandes piedras con musgo alrededor.
	for i in 5:
		var a4 := float(i) * 1.37 + 0.5
		MeshUtil.shape(st, "lowsph", Vector3(cos(a4) * rr * 1.55, 0.4, sin(a4) * rr * 1.55), Vector3(1.2, 0.8, 1.0), st2.darkened(0.04), a4)
		MeshUtil.shape(st, "lowsph", Vector3(cos(a4) * rr * 1.55, 0.75, sin(a4) * rr * 1.55), Vector3(1.0, 0.3, 0.8), MOSS, a4)


## Brillo del santuario: cristal flotante y runas (se dibuja con material emisivo).
static func _santuario_glow_mesh() -> ArrayMesh:
	return MeshUtil.cached("glow:santuario", func(st: SurfaceTool):
		MeshUtil.shape(st, "lowsph", Vector3(0, 6.5, 0), Vector3(0.8, 1.2, 0.8), Color.WHITE, 0.0)
		for i in 6:
			var a := float(i) * TAU / 6.0 + 0.3
			MeshUtil.box(st, Vector3(cos(a) * 2.6, 2.6, sin(a) * 2.6), Vector3(0.08, 0.7, 0.08), Color.WHITE)
	)


# ---------------------------------------------------------------- Árbol Madre

static func _tree_trunk_mesh(ash: bool) -> ArrayMesh:
	return MeshUtil.cached("atree:trunk:%s" % ash, func(st: SurfaceTool):
		var col := Color(0.5, 0.34, 0.19) if not ash else Color(0.06, 0.055, 0.05)
		var bark2 := col.lightened(0.07)
		# Raíces visibles que se hunden en la tierra.
		for i in 9:
			var a := float(i) * TAU / 9.0 + 0.2
			var big := i % 2 == 0
			_limb(st, Vector3(cos(a) * 0.8, 2.0 if big else 1.4, sin(a) * 0.8), a, 2.1 if big else 2.0,
				3.4 if big else 2.4, 0.7 if big else 0.45, col.darkened(0.06))
		MeshUtil.shape(st, "lowsph", Vector3(0, 0.6, 0), Vector3(4.2, 2.0, 4.2), col.darkened(0.1))
		MeshUtil.shape(st, "lowsph", Vector3(0, 1.8, 0), Vector3(3.0, 2.4, 3.0), col.darkened(0.04))
		# Tronco en tres tramos con ligeras curvas.
		var t1 := _limb(st, Vector3.ZERO, 0.5, 0.05, 3.3, 1.45, col)
		var t2 := _limb(st, t1 - Vector3(0, 0.2, 0), 2.0, 0.12, 3.0, 1.0, bark2)
		var len3 := 2.7 if not ash else 1.1
		var t3 := _limb(st, t2 - Vector3(0, 0.2, 0), 3.6, 0.14, len3, 0.72, col)
		if ash:
			MeshUtil.box(st, t3 + Vector3(0.05, 0.05, 0), Vector3(0.7, 0.9, 0.5), col.lightened(0.04), 0.5, Vector3(0.3, 0, -0.4))
			MeshUtil.box(st, t3 + Vector3(-0.3, 0.2, 0.1), Vector3(0.3, 1.2, 0.3), col, 0.0, Vector3(0, 0, 0.3))
		# Ramas gruesas principales.
		var limbs := 7
		for i in limbs:
			var a2 := float(i) * TAU / float(limbs) + 0.5
			var ln := 3.4 if not ash else 1.3
			_limb(st, t2 + Vector3(0, 0.4 * float(i % 2), 0), a2, 0.8 + 0.12 * float(i % 3), ln, 0.3, col.lightened(0.03))
	)


## Posiciones de las masas de hojas de la copa (centro y tamaño), compartidas por las variantes con hojas.
static func _crown_blobs() -> Array:
	var out: Array = [[Vector3(0, 10.2, 0), Vector3(5.2, 4.0, 5.2)], [Vector3(0.6, 12.0, -0.4), Vector3(3.4, 2.6, 3.4)]]
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.3
		out.append([Vector3(cos(a) * 3.6, 9.0 + float(i % 2) * 0.9, sin(a) * 3.6), Vector3(3.4, 2.8, 3.4)])
	for i in 4:
		var a2 := float(i) * TAU / 4.0 + 0.9
		out.append([Vector3(cos(a2) * 4.4, 7.7, sin(a2) * 4.4), Vector3(2.7, 2.2, 2.7)])
	return out


static func _twigs(st: SurfaceTool, col: Color, count: int) -> void:
	for i in count:
		var a := float(i) * 2.399 + 0.3   # ángulo áureo
		var ring := 0.35 + 0.65 * float(i % 4) / 3.0
		var base := Vector3(cos(a) * 0.4, 7.4 + float(i % 3) * 0.6, sin(a) * 0.4)
		var tip := _limb(st, base, a, 0.75 + 0.1 * ring, 2.8 + 2.2 * ring, 0.17, col)
		_limb(st, tip, a + 0.9, 0.7, 1.6, 0.09, col)
		_limb(st, tip, a - 1.0, 0.6, 1.4, 0.08, col)


static func _tree_crown_mesh(state: String) -> ArrayMesh:
	return MeshUtil.cached("atree:crown:%s" % state, func(st: SurfaceTool):
		var bark := Color(0.46, 0.31, 0.17)
		match state:
			"wired":
				_twigs(st, bark, 16)
				for i in 9:
					var al := float(i) * 2.399
					var rl := 3.2 + 2.2 * float((i * 5) % 7) / 6.0
					MeshUtil.shape(st, "lowsph", Vector3(cos(al) * rl, 8.9 + float((i * 3) % 6) * 0.55, sin(al) * rl), Vector3(0.6, 0.42, 0.6), Color(0.92, 0.74, 0.2), al)
				_tree_wires(st)
			"bare":
				_twigs(st, bark, 16)
				var yel := [Color(0.9, 0.74, 0.2), Color(0.82, 0.55, 0.15), Color(0.75, 0.62, 0.2)]
				for i in 12:
					var a := float(i) * 2.399
					var r := 1.8 + 3.0 * float((i * 5) % 7) / 6.0
					MeshUtil.shape(st, "lowsph", Vector3(cos(a) * r, 8.8 + float((i * 3) % 6) * 0.6, sin(a) * r), Vector3(0.5, 0.35, 0.5), yel[i % 3], a)
			"bloom":
				_twigs(st, bark, 5)
				var pink := [Color(1.0, 0.84, 0.9), Color(0.98, 0.72, 0.83), Color(1.0, 0.94, 0.96), Color(0.96, 0.78, 0.86)]
				var k := 0
				for b in _crown_blobs():
					MeshUtil.shape(st, "lowsph", b[0], b[1] * 0.9, pink[k % 4].darkened(0.04), float(k))
					for j in 4:   # racimos de flores sobre cada masa
						var a6 := float(j) * 1.6 + float(k)
						var off := Vector3(cos(a6) * b[1].x * 0.3, b[1].y * (0.1 + 0.1 * float(j % 2)), sin(a6) * b[1].z * 0.3)
						MeshUtil.shape(st, "lowsph", b[0] + off, b[1] * 0.42, pink[(k + j) % 4].lightened(0.03 * float(j)), a6)
					k += 1
				for i in 8:   # alguna hoja verde entre las flores
					var a2 := float(i) * 2.0
					MeshUtil.shape(st, "lowsph", Vector3(cos(a2) * 3.9, 8.2 + float(i % 3) * 0.5, sin(a2) * 3.9), Vector3(0.9, 0.7, 0.9), Color(0.5, 0.68, 0.32))
			_:
				var g := Color(0.3, 0.58, 0.2)
				var k2 := 0
				for b in _crown_blobs():
					var c := g.lightened(0.05 * float(k2 % 4)) if k2 % 3 != 1 else g.darkened(0.1)
					MeshUtil.shape(st, "lowsph", b[0], b[1], c, float(k2))
					k2 += 1
				MeshUtil.shape(st, "lowsph", Vector3(0.3, 12.6, 0), Vector3(2.0, 1.4, 2.0), g.lightened(0.18))
	)


## Cables y sensores de la Edad Digital: corren por las raíces, rodean el tronco y cuelgan de las ramas.
static func _tree_wires(st: SurfaceTool) -> void:
	var cable := Color(0.12, 0.13, 0.17)
	var cyan := MeshUtil.glow(Color(0.25, 0.92, 1.0))
	var metal := Color(0.72, 0.75, 0.8)
	for i in 9:
		var a := float(i) * TAU / 9.0 + 0.2
		var reach := 3.5 if i % 2 == 0 else 2.7
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var pts := [dir * 1.45 + Vector3(0, 2.55, 0), dir * 2.2 + side * 0.25 + Vector3(0, 1.85, 0),
			dir * (reach + 0.1) - side * 0.2 + Vector3(0, 0.95, 0), dir * (reach + 0.9) + side * 0.15 + Vector3(0, 0.12, 0)]
		for k in 3:
			UnitParts.rod(st, pts[k], pts[k + 1], 0.1, cyan if i % 2 == 0 else cable)
		for k in [1, 2]:
			var p: Vector3 = pts[k]
			MeshUtil.box(st, p, Vector3(0.34, 0.24, 0.34), metal, -a)
			MeshUtil.sph(st, p + Vector3(0, 0.17, 0), Vector3(0.11, 0.11, 0.11), cyan)
		# Caja de registro al final del cable
		MeshUtil.box(st, pts[3] + Vector3(0, 0.15, 0), Vector3(0.55, 0.4, 0.45), Color(0.46, 0.51, 0.58), -a)
		MeshUtil.box(st, pts[3] + Vector3(0, 0.37, 0), Vector3(0.3, 0.05, 0.25), cyan, -a)
	for y in [3.0, 4.6]:
		var r := 1.5 if y < 4.0 else 1.22
		var cx := 0.0 if y < 4.0 else 0.12
		for i in 14:
			var a1 := float(i) * TAU / 14.0
			var a2 := float(i + 1) * TAU / 14.0
			UnitParts.rod(st, Vector3(cx + cos(a1) * r, y, sin(a1) * r), Vector3(cx + cos(a2) * r, y, sin(a2) * r), 0.09, cyan if y > 4.0 else metal)
	for i in 8:
		var a3 := float(i) * 2.399 + 0.8
		var rr := 1.7 + 0.4 * float(i % 3)
		var from := Vector3(cos(a3) * rr, 9.2 + 0.35 * float(i % 3), sin(a3) * rr)
		var to := from - Vector3(0, 1.6 + 0.4 * float(i % 2), 0)
		UnitParts.rod(st, from, to, 0.04, cable)
		MeshUtil.box(st, to, Vector3(0.24, 0.34, 0.24), metal, a3)
		MeshUtil.sph(st, to - Vector3(0, 0.24, 0), Vector3(0.14, 0.14, 0.14), cyan)


# ---------------------------------------------------------------- Arca

static func _arca_body_mesh() -> ArrayMesh:
	return MeshUtil.cached("arca:body", func(st: SurfaceTool):
		var stone := Color(0.6, 0.57, 0.5)
		var steel := Color(0.62, 0.66, 0.7)
		var dark := Color(0.26, 0.28, 0.32)
		var root := Color(0.4, 0.29, 0.17)
		var leaf := Color(0.32, 0.5, 0.22)
		# Plataforma de lanzamiento.
		MeshUtil.shape(st, "hex", Vector3(0, 0.2, 0), Vector3(11.5, 0.6, 11.5), stone.darkened(0.15))
		MeshUtil.shape(st, "hex", Vector3(0, 0.6, 0), Vector3(8.5, 0.3, 8.5), dark.lightened(0.1), 0.3)
		# Primera etapa de piedra con bandas, segunda de acero, ojiva.
		MeshUtil.cyl(st, Vector3(0, 4.7, 0), 2.1, 8.2, stone)
		for y in [1.6, 4.2, 6.8]:
			MeshUtil.cyl(st, Vector3(0, y, 0), 2.22, 0.3, stone.darkened(0.12))
		MeshUtil.cyl(st, Vector3(0, 12.9, 0), 2.0, 8.4, steel)
		for y in [9.6, 12.5, 15.4]:
			MeshUtil.cyl(st, Vector3(0, y, 0), 2.08, 0.18, steel.darkened(0.25))
		MeshUtil.cyl(st, Vector3(0, 17.3, 0), 2.1, 0.5, Color(0.2, 0.5, 0.95))
		MeshUtil.cyl(st, Vector3(0, 19.2, 0), 1.85, 3.3, steel.lightened(0.04))
		MeshUtil.cone(st, Vector3(0, 23.0, 0), 1.85, 4.6, steel.lightened(0.08))
		MeshUtil.cone(st, Vector3(0, 25.1, 0), 0.4, 0.6, Color(0.85, 0.25, 0.2))
		# Aletas y toberas.
		for i in 4:
			var a := float(i) * PI * 0.5 + PI * 0.25
			MeshUtil.box(st, Vector3(cos(a) * 2.7, 3.2, sin(a) * 2.7), Vector3(0.3, 5.4, 2.6), stone.darkened(0.05), -a + PI * 0.5,
				Vector3(0, 0, 0))
			MeshUtil.cone(st, Vector3(cos(a) * 1.0, 0.95, sin(a) * 1.0), 0.75, 1.3, dark, Vector3(PI, 0, 0))
		MeshUtil.cone(st, Vector3(0, 0.95, 0), 0.85, 1.4, dark, Vector3(PI, 0, 0))
		# Portillas y escotilla.
		for i in 4:
			var a2 := float(i) * PI * 0.5
			MeshUtil.shape(st, "lowsph", Vector3(cos(a2) * 2.0, 15.6, sin(a2) * 2.0), Vector3(0.7, 0.7, 0.7), Color(0.55, 0.82, 1.0))
		MeshUtil.box(st, Vector3(0, 3.0, 2.12), Vector3(1.2, 2.0, 0.18), dark)
		MeshUtil.shape(st, "lowsph", Vector3(0, 4.2, 2.1), Vector3(0.3, 0.3, 0.3), Color(0.8, 0.7, 0.3))
		# Raíces y enredaderas que abrazan la base y suben por el casco.
		for i in 9:
			var a3 := float(i) * TAU / 9.0 + 0.1
			_limb(st, Vector3(cos(a3) * 1.9, 1.7, sin(a3) * 1.9), a3, 1.9, 4.4, 0.4, root)
		for i in 12:
			var a4 := float(i) * 0.95
			var y0 := 0.9 + float(i) * 0.75
			var tip := _limb(st, Vector3(cos(a4) * 2.12, y0, sin(a4) * 2.12), a4 + PI * 0.5, 0.28, 2.6, 0.13, root if i % 2 == 0 else Color(0.3, 0.42, 0.2))
			MeshUtil.shape(st, "lowsph", tip, Vector3(0.7, 0.4, 0.7), leaf, a4)
		for i in 7:
			var a5 := float(i) * 0.9 + 0.4
			MeshUtil.shape(st, "lowsph", Vector3(cos(a5) * 2.0, 0.9 + float(i) * 0.5, sin(a5) * 2.0), Vector3(0.95, 0.5, 0.95), MOSS, a5)
	)


static func _arca_tower_mesh() -> ArrayMesh:
	return MeshUtil.cached("arca:tower", func(st: SurfaceTool):
		var steel := Color(0.52, 0.55, 0.6)
		var red := Color(0.7, 0.28, 0.22)
		var cx := 5.3
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(cx + sx * 0.95, 11.0, sz * 0.95), Vector3(0.32, 22.0, 0.32), steel)
		for i in 7:
			var y := 1.5 + float(i) * 3.3
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(cx, y, sz * 0.95), Vector3(1.9, 0.14, 0.14), steel)
				MeshUtil.box(st, Vector3(cx + sz * 0.95, y, 0), Vector3(0.14, 0.14, 1.9), steel)
				MeshUtil.box(st, Vector3(cx, y + 1.6, sz * 0.95), Vector3(0.12, 3.6, 0.12), steel, 0.0, Vector3(0, 0, 0.5 * sz * (1.0 if i % 2 == 0 else -1.0)))
		MeshUtil.box(st, Vector3(cx, 22.2, 0), Vector3(2.6, 0.5, 2.6), red)
		MeshUtil.box(st, Vector3(cx, 23.0, 0), Vector3(0.3, 1.4, 0.3), steel)
		# Brazo de acceso hacia la nave.
		MeshUtil.box(st, Vector3(cx - 1.9, 14.5, 0), Vector3(3.6, 0.35, 0.8), red)
		MeshUtil.box(st, Vector3(cx - 3.5, 14.8, 0), Vector3(0.3, 0.9, 0.9), steel)
		MeshUtil.box(st, Vector3(cx, 0.6, 0), Vector3(3.4, 1.0, 3.4), Color(0.45, 0.43, 0.4))
	)


static func _arca_scaffold_mesh() -> ArrayMesh:
	return MeshUtil.cached("arca:scaf", func(st: SurfaceTool):
		var wood := Color(0.55, 0.4, 0.22)
		var r := 3.9
		var n := 8
		for i in n:
			var a := float(i) * TAU / float(n)
			MeshUtil.box(st, Vector3(cos(a) * r, 10.5, sin(a) * r), Vector3(0.2, 21.0, 0.2), wood)
			var a2 := float(i + 1) * TAU / float(n)
			for lv in 6:
				var y := 2.0 + float(lv) * 3.6
				var mid := Vector3(cos(a) + cos(a2), 0.0, sin(a) + sin(a2)) * 0.5 * r
				MeshUtil.box(st, Vector3(mid.x, y, mid.z), Vector3(r * 0.78, 0.14, 0.14), wood, -(a + a2) * 0.5 - PI * 0.5)
				if lv % 2 == 0:
					MeshUtil.box(st, Vector3(mid.x, y - 0.1, mid.z), Vector3(r * 0.7, 0.1, 0.9), wood.lightened(0.1), -(a + a2) * 0.5 - PI * 0.5)
	)


# ---------------------------------------------------------------- Obras

static func _found_mesh(r_px: float) -> ArrayMesh:
	return MeshUtil.cached("bfd:%d" % int(r_px), func(st: SurfaceTool):
		var w := _half(r_px)
		var d := w * 0.85
		MeshUtil.box(st, Vector3(0, 0.12, 0), Vector3(w * 2.0 + 0.9, 0.34, d * 2.0 + 0.9), Color(0.5, 0.47, 0.42))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.shape(st, "lowsph", Vector3(sx * (w + 0.4), 0.3, sz * (d + 0.4)), Vector3(0.7, 0.5, 0.7), Color(0.46, 0.44, 0.4))
		# Montones de material junto a la obra.
		for i in 4:
			MeshUtil.cyl(st, Vector3(w + 1.3, 0.2 + float(i % 2) * 0.28, -d * 0.4 + float(i) * 0.25), 0.14, 1.4, Color(0.55, 0.4, 0.22), Vector3(PI * 0.5, 0, 0.0))
		MeshUtil.box(st, Vector3(-w - 1.1, 0.25, d * 0.5), Vector3(0.7, 0.5, 0.6), Color(0.6, 0.57, 0.5), 0.3)
		MeshUtil.box(st, Vector3(-w - 1.2, 0.7, d * 0.5), Vector3(0.5, 0.4, 0.5), Color(0.55, 0.52, 0.46), 0.6)
	)


static func _scaffold_mesh(r_px: float, h: float) -> ArrayMesh:
	return MeshUtil.cached("bs:%d:%d" % [int(r_px), int(h * 10.0)], func(st: SurfaceTool):
		var w := _half(r_px) + 0.5
		var d := _half(r_px) * 0.85 + 0.5
		var wood := Color(0.55, 0.4, 0.22)
		var wood2 := Color(0.62, 0.46, 0.27)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * w, h * 0.5, sz * d), Vector3(0.16, h, 0.16), wood)
		var levels := maxi(2, int(h / 1.2))
		for i in levels:
			var y := h * (float(i) + 1.0) / float(levels + 1)
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(0, y, sz * d), Vector3(w * 2.0, 0.1, 0.1), wood)
			for sx in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * w, y, 0), Vector3(0.1, 0.1, d * 2.0), wood)
			if i == 1:
				MeshUtil.box(st, Vector3(0, y - 0.07, d + 0.35), Vector3(w * 2.0, 0.08, 0.7), wood2)   # plataforma frontal
		# Diagonales y escalera en la fachada.
		for sz in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(0, h * 0.5, sz * d), Vector3(0.09, h * 1.1, 0.09), wood2, 0.0, Vector3(0, 0, atan2(w * 2.0, h) * sz))
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * (w * 0.4 + 0.1), h * 0.5, d + 0.9), Vector3(0.08, h, 0.08), wood2, 0.0, Vector3(0.12, 0, 0))
		for k in int(h / 0.5):
			MeshUtil.box(st, Vector3(w * 0.4, 0.3 + float(k) * 0.5, d + 0.88 + float(k) * 0.03), Vector3(0.5, 0.06, 0.06), wood2)
	)


static func _flag_pole_mesh(h: float) -> ArrayMesh:
	return MeshUtil.cached("bfp:%d" % int(h * 10.0), func(st: SurfaceTool):
		MeshUtil.cyl(st, Vector3(0, h * 0.5, 0), 0.05, h, Color(0.78, 0.76, 0.7))
		MeshUtil.sph(st, Vector3(0, h + 0.05, 0), Vector3(0.14, 0.14, 0.14), Color(1.0, 0.85, 0.3))
	)


static var _cloth: PlaneMesh


static func _cloth_mesh() -> PlaneMesh:
	if _cloth == null:
		_cloth = PlaneMesh.new()
		_cloth.size = Vector2(1.1, 0.7)
		_cloth.orientation = PlaneMesh.FACE_Z
		_cloth.subdivide_width = 8
		_cloth.subdivide_depth = 2
	return _cloth


## Posición de la bandera del equipo (la base del mástil) y su altura.
static func _flag_place(kind: String, w: float) -> Array:
	var h := height_of(kind)
	match kind:
		"torre":
			return [Vector3(0, h - 1.0, 0), 2.2]
		"centro":
			return [Vector3(w * 0.95, h * 0.55, w * 0.75), 3.0]
		"fabrica":
			return [Vector3(-w * 0.95, h * 0.4, w * 0.75), 2.8]
		"templo":
			return [Vector3(w * 1.1, 0.0, w * 0.7), 4.2]
		"campamento_kharo":
			return [Vector3(-w * 0.9, 0.0, w * 1.15), 3.4]
		"puerto":
			return [Vector3(-1.7, 0.4, w * 0.8 + 6.0), 2.6]
	return [Vector3(w * 0.95, h * 0.55, w * 0.75), 2.2 + h * 0.3]


static func release() -> void:
	_cloth = null


# ---------------------------------------------------------------- Acceso para la campaña

## Busca el modelo (Rig) a partir de un nodo: él mismo, un descendiente o un ancestro directo.
static func _find_rig(node: Node) -> Rig:
	if node == null:
		return null
	if node is Rig:
		return node
	for c in node.get_children():
		var r := _find_rig(c)
		if r != null:
			return r
	return null


## Estado visual del Árbol Madre: "auto" (según la época: hojas, desnudo en 5-7, con cables y sensores en 8 y en flor en 9), "wired",
## "normal" (frondoso), "bare", "bloom", "burning" (ardiendo) o "ash" (tronco negro sin copa).
static func set_tree_state(node: Node, state: String) -> void:
	var rig := _find_rig(node)
	if rig != null:
		rig.set_tree_state(state)


## Enciende los motores del Arca: fuego, humo de lanzamiento y luz anaranjada.
static func arca_ignite(node: Node) -> void:
	var rig := _find_rig(node)
	if rig != null:
		rig.ignite()


class Rig extends Node3D:
	var kind := ""
	var team := 0
	var epoch := 0
	var r_px := 20.0
	var preview := false   # vista previa al colocar: sin partículas ni luces
	var body: MeshInstance3D
	var top: MeshInstance3D       # copa del árbol, torre del arca o brillo del santuario
	var scaffold: MeshInstance3D
	var found: MeshInstance3D
	var flag: Node3D
	var extras: Node3D            # partículas y luces
	var tree_state := "auto"
	var _tree_shown := ""
	var _complete := true
	var _progress := 1.0
	var _extras_ready := false
	var _ignited := false
	var _light: OmniLight3D
	var _radar: MeshInstance3D    # antena giratoria del aeródromo
	var _ember_a: MeshInstance3D
	var _ember_b: MeshInstance3D
	var _t := 0.0

	func setup(k: String, t: int, e: int, r: float) -> void:
		kind = k
		team = t
		epoch = e
		r_px = r
		body = MeshUtil.instance(null)
		add_child(body)
		top = MeshUtil.instance(null)
		top.visible = false
		add_child(top)
		var h := BuildingModel.height_of(kind)
		found = MeshUtil.instance(null, false)
		add_child(found)
		scaffold = MeshUtil.instance(null, false)
		add_child(scaffold)
		extras = Node3D.new()
		add_child(extras)
		# Bandera ondeante.
		flag = Node3D.new()
		var w := BuildingModel._half(r_px)
		var place := BuildingModel._flag_place(kind, w)
		flag.position = place[0]
		var fh: float = place[1]
		var pole := MeshUtil.instance(BuildingModel._flag_pole_mesh(fh), false)
		pole.name = "mastil"
		flag.add_child(pole)
		var cloth := MeshInstance3D.new()
		cloth.mesh = BuildingModel._cloth_mesh()
		cloth.material_override = Materials.flag(team)
		cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloth.position = Vector3(0.55, fh - 0.4, 0)
		cloth.name = "tela"
		flag.add_child(cloth)
		add_child(flag)
		_apply_meshes()
		if kind == "arbol_madre":
			_apply_tree()
		if (kind == "santuario" or kind == "silo" or kind == "antena") and not preview:
			set_process(true)
		else:
			set_process(false)

	func _apply_meshes() -> void:
		var h := BuildingModel.height_of(kind)
		top.visible = false
		_place_flag()
		match kind:
			"arbol_madre":
				var s := (12.0 + 12.6 * clampf(float(epoch) / 9.0, 0.0, 1.0)) / 12.0
				scale = Vector3(s, s, s)
				return
			"arca":
				body.mesh = BuildingModel._arca_body_mesh()
				top.mesh = BuildingModel._arca_tower_mesh()
				top.visible = true
				scaffold.mesh = BuildingModel._arca_scaffold_mesh()
				found.mesh = BuildingModel._found_mesh(60.0)
				return
			"santuario":
				body.mesh = BuildingModel._body_mesh(kind, team, 0, r_px)
				top.mesh = BuildingModel._santuario_glow_mesh()
				top.material_override = Materials.emissive(Color(0.6, 1.0, 0.85, 0.85), 2.2)
				top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				top.visible = true
				return
		body.mesh = BuildingModel._body_mesh(kind, team, epoch, r_px)
		if kind == "silo" or kind == "antena":
			top.mesh = BuildingFuture.beacon_mesh(kind, BuildingModel._half(r_px))
			top.material_override = Materials.emissive(Color(1.0, 0.12, 0.08), 3.0)
			top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			top.visible = true
		scaffold.mesh = BuildingModel._scaffold_mesh(r_px, h * 0.8)
		found.mesh = BuildingModel._found_mesh(r_px)

	## En las épocas Digital e IA las formas son curvas o de vidrio: el mástil sale del suelo, junto al edificio.
	func _place_flag() -> void:
		var w := BuildingModel._half(r_px)
		var place := BuildingModel._flag_place(kind, w)
		var pos: Vector3 = place[0]
		var fh: float = place[1]
		if epoch >= 8 and BuildingFuture.KINDS.has(kind) and kind != "puerto":
			pos = Vector3(w * 1.12, 0.0, w * 0.82)
			fh = BuildingModel.height_of(kind) * 0.45 + 2.4
		elif kind == "centro_datos" or kind == "silo" or kind == "antena" or kind == "aerodromo":
			pos = Vector3(-w * 1.12, 0.0, w * 0.95)
			fh = 3.6
		flag.position = pos
		(flag.get_node("mastil") as MeshInstance3D).mesh = BuildingModel._flag_pole_mesh(fh)
		(flag.get_node("tela") as Node3D).position = Vector3(0.55, fh - 0.4, 0)

	## Estado de obra: altura del cuerpo según el progreso y andamios mientras no está terminado.
	func set_progress(frac: float, complete: bool) -> void:
		_complete = complete
		_progress = frac
		var f := clampf(frac, 0.0, 1.0)
		var solid := BuildingModel.SOLID.has(kind)
		var building := not complete and not solid
		found.visible = building and kind != "granja"
		scaffold.visible = building and kind != "granja"
		if scaffold.visible:
			scaffold.scale = Vector3(1.0, 0.3 + 0.7 * f, 1.0)
		if kind != "arbol_madre":
			body.visible = complete or f > 0.02
			body.scale = Vector3(1.0, 1.0 if complete or solid else lerpf(0.12, 1.0, f), 1.0)
		flag.visible = (complete or f > 0.15) and not BuildingModel.NO_FLAG.has(kind)
		if kind == "arca":
			top.visible = complete or f > 0.2
		extras.visible = complete
		if complete and not _extras_ready and not preview:
			_build_extras()

	func refresh(b) -> void:
		var ep := BuildingModel._epoch_of(b)
		if ep != epoch:
			epoch = ep
			_apply_meshes()
			if kind == "arbol_madre":
				_apply_tree()
			_rebuild_extras()
		set_progress(b.progress / maxf(b.build_time, 0.001), b.complete)

	# ---------------------------------------------------------------- Extras (partículas y luces)

	func _clear_extras() -> void:
		for c in extras.get_children():
			c.queue_free()
		_extras_ready = false
		_light = null
		_radar = null

	func _rebuild_extras() -> void:
		if _extras_ready:
			_clear_extras()
			if _complete and not preview:
				_build_extras()

	func _build_extras() -> void:
		_extras_ready = true
		var w := BuildingModel._half(r_px)
		if BuildingModel.LAMP_KINDS.has(kind):
			var lamp := NightLamp.new()
			lamp.position = Vector3(-w * 1.08, 0.0, w * 1.02)
			lamp.setup(epoch >= 3)
			extras.add_child(lamp)
		match kind:
			"fabrica":
				for c in (BuildingModel.factory_chimneys(w) if epoch < 8 else []):
					FxView.smoke(extras, c + Vector3(0, 0.3, 0), 0.9, epoch >= 6)
			"templo":
				if epoch == 0:
					FxView.fire(extras, Vector3(0, 0.55, 0), 0.9)
			"centro":
				if BuildingModel.style_of(epoch) in [3, 4]:
					FxView.smoke(extras, Vector3(w * 0.7, 4.6, -w * 0.34), 0.45)
			"taller":
				if BuildingModel.style_of(epoch) >= 1 and epoch < 8:
					FxView.fire(extras, Vector3(w * 0.85, 0.9, -w * 0.47), 0.3)
			"aerodromo":
				_radar = MeshUtil.instance(BuildingFuture.radar_mesh(BuildingModel.style_of(epoch), Materials.team_color(team)), false)
				_radar.position = BuildingFuture.radar_pos(w)
				extras.add_child(_radar)
				set_process(true)
			"centro_datos":
				for k in 2:   # vapor de las torres de refrigeración
					FxView.smoke(extras, Vector3(w * 0.74, 3.9, -w * 0.42 + w * 0.84 * float(k)), 0.5)
			"campamento_kharo":
				FxView.fire(extras, Vector3(0, 0.45, 0), 1.0)
				FxView.smoke(extras, Vector3(0, 1.4, 0), 0.5, true)
			"santuario":
				_light = OmniLight3D.new()
				_light.light_color = Color(0.6, 1.0, 0.8)
				_light.omni_range = 11.0
				_light.light_energy = 1.1
				_light.shadow_enabled = false
				_light.position = Vector3(0, 6.4, 0)
				extras.add_child(_light)
			"arbol_madre":
				_build_tree_extras()
			"arca":
				if _ignited:
					_build_arca_fire()

	# ---------------------------------------------------------------- Árbol Madre

	func set_tree_state(state: String) -> void:
		tree_state = state
		_apply_tree()
		_rebuild_extras()

	func _effective_tree_state() -> String:
		if tree_state != "auto":
			return tree_state
		if epoch >= 9:
			return "bloom"
		if epoch == 8:
			return "wired"
		if epoch >= 5:
			return "bare"
		return "normal"

	func _apply_tree() -> void:
		var st := _effective_tree_state()
		_tree_shown = st
		var ash := st == "ash"
		body.mesh = BuildingModel._tree_trunk_mesh(ash)
		body.visible = true
		top.visible = not ash
		if not ash:
			top.mesh = BuildingModel._tree_crown_mesh(st if st == "bare" or st == "bloom" or st == "wired" else "normal")
		# Brillo de las llamas sobre el modelo.
		if st == "burning":
			if _ember_a == null:
				_ember_a = MeshInstance3D.new()
				_ember_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_ember_b = MeshInstance3D.new()
				_ember_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var mat := Materials.emissive(Color(1.0, 0.38, 0.08, 0.38), 1.8)
				_ember_a.material_override = mat
				_ember_b.material_override = mat
				add_child(_ember_a)
				add_child(_ember_b)
			_ember_a.mesh = body.mesh
			_ember_b.mesh = top.mesh
			_ember_a.scale = Vector3(1.012, 1.0, 1.012)
			_ember_b.scale = Vector3(1.015, 1.01, 1.015)
			_ember_a.visible = true
			_ember_b.visible = true
		elif _ember_a != null:
			_ember_a.visible = false
			_ember_b.visible = false
		set_process(st == "burning" and not preview)

	func _build_tree_extras() -> void:
		var st := _tree_shown
		match st:
			"bloom":
				FxView.petals(extras, Vector3(0, 9.5, 0), 4.5, "rose")
				FxView.petals(extras, Vector3(1.5, 8.5, -1.0), 4.0, "rose")
			"bare", "wired":
				FxView.petals(extras, Vector3(0, 9.0, 0), 4.0, "leaf").amount = 8
			"burning":
				for i in 7:
					var a := float(i) * TAU / 7.0
					var r := 3.2 if i > 0 else 0.0
					FxView.fire(extras, Vector3(cos(a) * r, 8.6 + float(i % 3) * 0.9, sin(a) * r), 2.2)
				FxView.fire(extras, Vector3(0, 1.2, 0), 1.4)
				FxView.smoke(extras, Vector3(0, 12.5, 0), 3.2, true)
				_light = OmniLight3D.new()
				_light.light_color = Color(1.0, 0.5, 0.18)
				_light.omni_range = 36.0
				_light.light_energy = 3.2
				_light.position = Vector3(0, 8.0, 0)
				extras.add_child(_light)
			"ash":
				FxView.smoke(extras, Vector3(0, 4.5, 0), 1.5, true)
				var e := FxView.fire(extras, Vector3(0, 0.6, 0), 0.5)
				e.amount = 4

	func ignite() -> void:
		_ignited = true
		if _extras_ready and _light == null:
			_build_arca_fire()
		elif not _extras_ready and _complete:
			_build_extras()

	func _build_arca_fire() -> void:
		for i in 4:
			var a := float(i) * PI * 0.5 + PI * 0.25
			FxView.engine(extras, Vector3(cos(a) * 1.0, 0.5, sin(a) * 1.0), 1.0)
		FxView.engine(extras, Vector3(0, 0.5, 0), 1.3)
		FxView.launch_smoke(extras, Vector3(0, 1.0, 0), 1.3)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.62, 0.25)
		_light.omni_range = 40.0
		_light.light_energy = 4.0
		_light.position = Vector3(0, 2.0, 0)
		extras.add_child(_light)
		set_process(true)

	func _process(delta: float) -> void:
		_t += delta
		if _radar != null and is_instance_valid(_radar):
			_radar.rotation.y = _t * 1.7
		if _light != null and is_instance_valid(_light):
			if kind == "santuario":
				_light.light_energy = 1.0 + 0.35 * sin(_t * 1.6)
			else:
				_light.light_energy = (3.2 if kind == "arbol_madre" else 4.0) * (0.85 + 0.15 * sin(_t * 17.0) * sin(_t * 7.3))
		if (kind == "silo" or kind == "antena") and top != null:
			top.visible = fmod(_t, 1.4) < 0.85
		if kind == "santuario" and top != null:
			var k := 1.0 + 0.05 * sin(_t * 1.6)
			top.scale = Vector3(k, k, k)
			top.position.y = 0.2 * sin(_t * 0.9)
