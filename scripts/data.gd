class_name GameData
extends RefCounted
## Datos de equilibrio del juego: épocas, unidades, edificios y bonificaciones.
## Todo el balance está aquí para poder ajustarlo sin tocar la lógica.

const PLAYER := 0
const ENEMY := 1
const TEAM_COLORS := [Color(0.22, 0.5, 1.0), Color(0.92, 0.22, 0.2)]
const TEAM_NAMES := ["Jugador", "Enemigo"]

const RES_TYPES := ["food", "wood", "stone", "gold"]
const RES_NAMES := {"food": "Comida", "wood": "Madera", "stone": "Piedra", "gold": "Oro"}
const RES_SHORT := {"food": "C", "wood": "M", "stone": "P", "gold": "O"}
const RES_COLORS := {
	"food": Color(0.95, 0.4, 0.45),
	"wood": Color(0.65, 0.45, 0.2),
	"stone": Color(0.7, 0.7, 0.72),
	"gold": Color(1.0, 0.82, 0.2),
}
## Unidades recogidas por segundo y aldeano (antes de bonificaciones).
const GATHER_RATE := {"food": 1.0, "wood": 0.85, "stone": 0.65, "gold": 0.65}
const CARRY_MAX := 10.0
const MAX_POP := 100
const START_RES := {"food": 200.0, "wood": 250.0, "stone": 150.0, "gold": 100.0}

const EPOCHS := [
	{"name": "Edad de Piedra", "cost": {}},
	{"name": "Edad de Bronce", "cost": {"food": 300, "wood": 150}},
	{"name": "Edad de Hierro", "cost": {"food": 500, "wood": 300, "gold": 150}},
	{"name": "Edad Media", "cost": {"food": 800, "gold": 400, "stone": 200}},
]
const EPOCH_TIME := 30.0

## cls: villager, infantry, spear, ranged, cavalry, siege
const UNITS := {
	"aldeano": {
		"name": "Aldeano", "hp": 40, "atk": 3, "range": 6, "cd": 1.2, "speed": 70, "armor": 0,
		"cost": {"food": 50}, "time": 8, "cls": "villager", "epoch": 0, "radius": 9, "sight": 150,
		"desc": "Recoge recursos y construye edificios.",
	},
	"garrotero": {
		"name": "Garrotero", "hp": 60, "atk": 7, "range": 6, "cd": 1.1, "speed": 75, "armor": 1,
		"cost": {"food": 40, "wood": 20}, "time": 10, "cls": "infantry", "epoch": 0, "radius": 10, "sight": 200,
		"desc": "Infantería básica cuerpo a cuerpo.",
	},
	"hondero": {
		"name": "Hondero", "hp": 35, "atk": 5, "range": 140, "cd": 1.5, "speed": 72, "armor": 0,
		"cost": {"food": 30, "wood": 30}, "time": 10, "cls": "ranged", "epoch": 0, "radius": 9, "sight": 220,
		"desc": "Ataca a distancia. Fuerte contra infantería.",
	},
	"lancero": {
		"name": "Lancero", "hp": 80, "atk": 8, "range": 10, "cd": 1.2, "speed": 72, "armor": 2,
		"cost": {"food": 50, "wood": 30}, "time": 12, "cls": "spear", "epoch": 1, "radius": 10, "sight": 200,
		"desc": "Muy fuerte contra caballería.",
	},
	"arquero": {
		"name": "Arquero", "hp": 45, "atk": 7, "range": 170, "cd": 1.4, "speed": 74, "armor": 0,
		"cost": {"food": 30, "wood": 45}, "time": 12, "cls": "ranged", "epoch": 1, "radius": 9, "sight": 240,
		"desc": "Ataca a distancia. Fuerte contra infantería.",
	},
	"espadachin": {
		"name": "Espadachín", "hp": 110, "atk": 12, "range": 6, "cd": 1.1, "speed": 74, "armor": 3,
		"cost": {"food": 60, "gold": 30}, "time": 14, "cls": "infantry", "epoch": 2, "radius": 10, "sight": 200,
		"desc": "Infantería pesada resistente.",
	},
	"jinete": {
		"name": "Jinete", "hp": 120, "atk": 10, "range": 8, "cd": 1.2, "speed": 120, "armor": 2,
		"cost": {"food": 80, "gold": 50}, "time": 16, "cls": "cavalry", "epoch": 2, "radius": 13, "sight": 240,
		"desc": "Rápido. Fuerte contra tiradores.",
	},
	"caballero": {
		"name": "Caballero", "hp": 180, "atk": 15, "range": 8, "cd": 1.2, "speed": 112, "armor": 4,
		"cost": {"food": 100, "gold": 80}, "time": 18, "cls": "cavalry", "epoch": 3, "radius": 13, "sight": 240,
		"desc": "Caballería pesada de élite.",
	},
	"ballestero": {
		"name": "Ballestero", "hp": 60, "atk": 11, "range": 190, "cd": 1.6, "speed": 72, "armor": 1,
		"cost": {"wood": 50, "gold": 40}, "time": 14, "cls": "ranged", "epoch": 3, "radius": 9, "sight": 250,
		"desc": "Tirador de gran alcance.",
	},
	# Religiosos: no atacan; curan a los aliados cercanos y convierten enemigos.
	# range = alcance de conversión/curación, heal = vida por segundo, convert = segundos para convertir.
	"chaman": {
		"name": "Chamán", "hp": 35, "atk": 0, "range": 120, "cd": 1.0, "speed": 62, "armor": 0,
		"cost": {"food": 50, "wood": 30}, "time": 16, "cls": "religious", "epoch": 0, "radius": 9, "sight": 220,
		"heal": 2.0, "convert": 11.0, "desc": "Cura a los tuyos y convierte enemigos con sus rituales.",
	},
	"sacerdote": {
		"name": "Sacerdote", "hp": 45, "atk": 0, "range": 140, "cd": 1.0, "speed": 64, "armor": 0,
		"cost": {"food": 50, "gold": 50}, "time": 18, "cls": "religious", "epoch": 1, "radius": 9, "sight": 230,
		"heal": 3.0, "convert": 9.0, "desc": "Cura a los tuyos y convierte enemigos.",
	},
	"profeta": {
		"name": "Profeta", "hp": 55, "atk": 0, "range": 160, "cd": 1.0, "speed": 66, "armor": 1,
		"cost": {"food": 60, "gold": 70}, "time": 20, "cls": "religious", "epoch": 2, "radius": 9, "sight": 240,
		"heal": 4.0, "convert": 7.5, "desc": "Sus palabras convierten enemigos desde lejos.",
	},
	"monje": {
		"name": "Monje", "hp": 65, "atk": 0, "range": 180, "cd": 1.0, "speed": 66, "armor": 1,
		"cost": {"food": 70, "gold": 90}, "time": 22, "cls": "religious", "epoch": 3, "radius": 9, "sight": 250,
		"heal": 5.0, "convert": 6.0, "desc": "Gran sanador; convierte enemigos con rapidez.",
	},
	"catapulta": {
		"name": "Catapulta", "hp": 120, "atk": 40, "range": 260, "cd": 4.0, "speed": 45, "armor": 2,
		"cost": {"wood": 150, "gold": 100}, "time": 22, "cls": "siege", "epoch": 3, "radius": 15, "sight": 280,
		"desc": "Destruye edificios desde lejos.",
	},
}

const BUILDINGS := {
	"centro": {
		"name": "Centro Urbano", "hp": 1500, "cost": {"wood": 300, "stone": 100}, "time": 60, "radius": 48,
		"pop": 10, "trains": ["aldeano"], "dropoff": true, "atk": 6, "range": 210, "cd": 2.0, "epoch": 0,
		"armor": 3, "desc": "Corazón de tu civilización. Si cae, pierdes.",
	},
	"casa": {
		"name": "Casa", "hp": 300, "cost": {"wood": 50}, "time": 15, "radius": 22, "pop": 5,
		"trains": [], "dropoff": false, "epoch": 0, "armor": 1, "desc": "+5 de población.",
	},
	"granja": {
		"name": "Granja", "hp": 100, "cost": {"wood": 60}, "time": 10, "radius": 28, "pop": 0,
		"trains": [], "dropoff": false, "epoch": 0, "armor": 0, "desc": "Campo de cultivo con 450 de comida.",
	},
	"almacen": {
		"name": "Almacén", "hp": 400, "cost": {"wood": 100}, "time": 15, "radius": 24, "pop": 0,
		"trains": [], "dropoff": true, "epoch": 0, "armor": 1, "desc": "Punto de entrega de recursos.",
	},
	"cuartel": {
		"name": "Cuartel", "hp": 700, "cost": {"wood": 150}, "time": 30, "radius": 36, "pop": 0,
		"trains": ["garrotero", "hondero", "lancero", "arquero", "espadachin", "ballestero"],
		"dropoff": false, "epoch": 0, "armor": 2, "desc": "Entrena infantería y tiradores.",
	},
	"templo": {
		"name": "Templo", "hp": 600, "cost": {"wood": 120, "stone": 80}, "time": 35, "radius": 34, "pop": 0,
		"trains": ["chaman", "sacerdote", "profeta", "monje"], "dropoff": false, "epoch": 0, "armor": 2,
		"desc": "Forma chamanes, sacerdotes, profetas y monjes según la época.",
	},
	"torre": {
		"name": "Torre", "hp": 700, "cost": {"wood": 50, "stone": 120}, "time": 25, "radius": 18, "pop": 0,
		"trains": [], "dropoff": false, "atk": 10, "range": 230, "cd": 1.6, "epoch": 1, "armor": 3,
		"desc": "Dispara flechas a los enemigos cercanos.",
	},
	"establo": {
		"name": "Establo", "hp": 700, "cost": {"wood": 200, "gold": 50}, "time": 30, "radius": 36, "pop": 0,
		"trains": ["jinete", "caballero"], "dropoff": false, "epoch": 2, "armor": 2,
		"desc": "Entrena caballería.",
	},
	"taller": {
		"name": "Taller de Asedio", "hp": 700, "cost": {"wood": 250, "gold": 100}, "time": 35, "radius": 36,
		"pop": 0, "trains": ["catapulta"], "dropoff": false, "epoch": 3, "armor": 2,
		"desc": "Construye armas de asedio.",
	},
}

## Orden de los botones de construcción del aldeano.
const BUILD_ORDER := ["casa", "granja", "almacen", "cuartel", "templo", "torre", "establo", "taller"]

## Recursos, aldeanos y casas extra al empezar en una época más avanzada (por cada época).
const ERA_BONUS_RES := {"food": 300.0, "wood": 250.0, "stone": 150.0, "gold": 200.0}
const ERA_BONUS_VILLAGERS := 2

## Cuánto más (o menos) tarda en convertirse cada tipo de unidad.
const CONVERT_RESIST := {"villager": 0.8, "cavalry": 1.3, "siege": 0.8, "religious": 1.6}

## Multiplicador de daño "atacante:defensor" (piedra-papel-tijera).
const BONUS := {
	"spear:cavalry": 2.5,
	"cavalry:ranged": 1.8,
	"cavalry:siege": 2.0,
	"ranged:infantry": 1.4,
	"ranged:spear": 1.4,
	"infantry:spear": 1.3,
	"infantry:siege": 1.5,
	"siege:building": 4.0,
	"siege:infantry": 0.6,
	"ranged:building": 0.2,
	"infantry:building": 0.6,
	"spear:building": 0.5,
	"cavalry:building": 0.5,
	"villager:building": 0.5,
	"building:siege": 0.6,
}

## Bonificación de recolección de la IA según dificultad (fácil, normal, difícil).
const AI_ECO_BONUS := [0.75, 1.0, 1.3]
const DIFFICULTY_NAMES := ["Fácil", "Normal", "Difícil"]


static func damage_mult(attacker_cls: String, target_cls: String) -> float:
	return float(BONUS.get(attacker_cls + ":" + target_cls, 1.0))


static func cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for r in RES_TYPES:
		if cost.has(r):
			parts.append("%d%s" % [int(cost[r]), RES_SHORT[r]])
	return " ".join(PackedStringArray(parts))


static func epoch_name(e: int) -> String:
	return String(EPOCHS[clampi(e, 0, EPOCHS.size() - 1)]["name"])
