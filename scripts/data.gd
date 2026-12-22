class_name GameData
extends RefCounted
## Datos de equilibrio del juego: épocas, unidades, edificios y bonificaciones.
## Todo el balance está aquí para poder ajustarlo sin tocar la lógica.

const PLAYER := 0
const ENEMY := 1
## Equipo neutral (solo en campaña: el Santuario). Valor aparte de los equipos reales (0 a MAX_TEAMS - 1).
const NEUTRAL := 99
## Máximo de equipos en partida libre y multijugador (todos contra todos).
const MAX_TEAMS := 4
## Colores de equipo: azul, rojo, verde y amarillo (legibles de día y de noche y distinguibles entre sí).
const TEAM_COLORS := [Color(0.22, 0.5, 1.0), Color(0.92, 0.22, 0.2), Color(0.18, 0.74, 0.3), Color(0.98, 0.84, 0.12)]
const NEUTRAL_COLOR := Color(0.86, 0.84, 0.74)
const TEAM_NAMES := ["Jugador", "Enemigo", "Neutral"]
## Nombre del color de cada equipo (para los mensajes: «El equipo verde ha avanzado a…»).
const TEAM_COLOR_NAMES := ["azul", "rojo", "verde", "amarillo"]


## Color de un equipo (el neutral y cualquier índice fuera de rango dan el color neutral).
static func team_color(t: int) -> Color:
	return TEAM_COLORS[t] if t >= 0 and t < TEAM_COLORS.size() else NEUTRAL_COLOR


## Nombre del color de un equipo («azul», «rojo»…); «neutral» para el neutral.
static func team_color_name(t: int) -> String:
	return TEAM_COLOR_NAMES[t] if t >= 0 and t < TEAM_COLOR_NAMES.size() else "neutral"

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
	{"name": "Edad de la Pólvora", "cost": {"food": 1000, "wood": 600, "gold": 600, "stone": 300}},
	{"name": "Edad Industrial", "cost": {"food": 1200, "wood": 800, "gold": 800, "stone": 400}},
	{"name": "Edad Moderna", "cost": {"food": 1500, "wood": 800, "gold": 1000, "stone": 500}},
	{"name": "Edad Atómica", "cost": {"food": 1800, "wood": 900, "gold": 1300, "stone": 600}},
	{"name": "Edad Digital", "cost": {"food": 2000, "wood": 900, "gold": 1600, "stone": 700}},
	{"name": "Edad de la Inteligencia Artificial", "cost": {"food": 2200, "wood": 1000, "gold": 2000, "stone": 800}},
]
const EPOCH_SHORT := ["Piedra", "Bronce", "Hierro", "Media", "Pólvora", "Industrial", "Moderna", "Atómica", "Digital", "IA"]
const EPOCH_TIME := 30.0

## cls: villager, infantry, spear, ranged, cavalry, siege, religious, naval (barcos de guerra), fishing (pesquero)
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
	# ---- Edad de la Pólvora (4)
	"rodelero": {
		"name": "Rodelero", "hp": 140, "atk": 15, "range": 6, "cd": 1.0, "speed": 76, "armor": 4,
		"cost": {"food": 70, "gold": 40}, "time": 15, "cls": "infantry", "epoch": 4, "radius": 10, "sight": 200,
		"desc": "Espada y rodela. Infantería resistente.",
	},
	"piquero": {
		"name": "Piquero", "hp": 120, "atk": 12, "range": 14, "cd": 1.2, "speed": 70, "armor": 3,
		"cost": {"food": 60, "wood": 40}, "time": 14, "cls": "spear", "epoch": 4, "radius": 10, "sight": 200,
		"desc": "Pica larga. Muy fuerte contra caballería.",
	},
	"arcabucero": {
		"name": "Arcabucero", "hp": 70, "atk": 18, "range": 180, "cd": 2.4, "speed": 70, "armor": 1,
		"cost": {"food": 60, "gold": 50}, "time": 16, "cls": "ranged", "epoch": 4, "radius": 9, "sight": 240,
		"desc": "Arma de fuego lenta pero potente.",
	},
	"coracero": {
		"name": "Coracero", "hp": 220, "atk": 18, "range": 8, "cd": 1.2, "speed": 115, "armor": 5,
		"cost": {"food": 120, "gold": 90}, "time": 20, "cls": "cavalry", "epoch": 4, "radius": 13, "sight": 240,
		"desc": "Caballería acorazada con sable.",
	},
	"canon": {
		"name": "Cañón", "hp": 180, "atk": 60, "range": 280, "cd": 4.0, "speed": 42, "armor": 3,
		"cost": {"wood": 200, "gold": 150}, "time": 26, "cls": "siege", "epoch": 4, "radius": 15, "sight": 300,
		"desc": "Artillería de bronce. Derriba edificios.",
	},
	"predicador": {
		"name": "Predicador", "hp": 70, "atk": 0, "range": 185, "cd": 1.0, "speed": 66, "armor": 1,
		"cost": {"food": 80, "gold": 100}, "time": 22, "cls": "religious", "epoch": 4, "radius": 9, "sight": 250,
		"heal": 5.5, "convert": 6.0, "desc": "Cura a los tuyos y convierte enemigos con sus sermones.",
	},
	# ---- Edad Industrial (5)
	"granadero": {
		"name": "Granadero", "hp": 170, "atk": 18, "range": 10, "cd": 1.0, "speed": 78, "armor": 5,
		"cost": {"food": 80, "gold": 50}, "time": 16, "cls": "infantry", "epoch": 5, "radius": 10, "sight": 210,
		"desc": "Fusil con bayoneta para el cuerpo a cuerpo.",
	},
	"fusilero": {
		"name": "Fusilero", "hp": 85, "atk": 20, "range": 200, "cd": 2.0, "speed": 74, "armor": 2,
		"cost": {"food": 70, "gold": 60}, "time": 16, "cls": "ranged", "epoch": 5, "radius": 9, "sight": 250,
		"desc": "Tirador con fusil de largo alcance.",
	},
	"husar": {
		"name": "Húsar", "hp": 240, "atk": 20, "range": 8, "cd": 1.1, "speed": 125, "armor": 5,
		"cost": {"food": 130, "gold": 100}, "time": 20, "cls": "cavalry", "epoch": 5, "radius": 13, "sight": 250,
		"desc": "Caballería ligera muy rápida.",
	},
	"artilleria": {
		"name": "Artillería", "hp": 200, "atk": 75, "range": 300, "cd": 3.6, "speed": 45, "armor": 4,
		"cost": {"wood": 220, "gold": 180}, "time": 26, "cls": "siege", "epoch": 5, "radius": 15, "sight": 310,
		"desc": "Cañón de campaña de acero.",
	},
	"misionero": {
		"name": "Misionero", "hp": 80, "atk": 0, "range": 190, "cd": 1.0, "speed": 68, "armor": 1,
		"cost": {"food": 90, "gold": 110}, "time": 22, "cls": "religious", "epoch": 5, "radius": 9, "sight": 250,
		"heal": 6.0, "convert": 5.5, "desc": "Cura a los tuyos y convierte enemigos.",
	},
	# ---- Edad Moderna (6)
	"soldado": {
		"name": "Soldado", "hp": 110, "atk": 22, "range": 210, "cd": 1.5, "speed": 76, "armor": 3,
		"cost": {"food": 80, "gold": 60}, "time": 15, "cls": "ranged", "epoch": 6, "radius": 9, "sight": 260,
		"desc": "Infantería con fusil de cerrojo.",
	},
	"ametrallador": {
		"name": "Ametrallador", "hp": 120, "atk": 9, "range": 190, "cd": 0.35, "speed": 64, "armor": 3,
		"cost": {"food": 90, "gold": 90}, "time": 18, "cls": "ranged", "epoch": 6, "radius": 9, "sight": 250,
		"desc": "Fuego continuo. Arrasa a la infantería.",
	},
	"antitanque": {
		"name": "Antitanque", "hp": 110, "atk": 30, "range": 170, "cd": 2.6, "speed": 70, "armor": 2,
		"cost": {"food": 80, "gold": 90}, "time": 18, "cls": "spear", "epoch": 6, "radius": 9, "sight": 240,
		"desc": "Lanzagranadas. Muy fuerte contra tanques.",
	},
	"tanque": {
		"name": "Tanque", "hp": 450, "atk": 35, "range": 170, "cd": 2.2, "speed": 95, "armor": 10,
		"cost": {"wood": 100, "gold": 250, "stone": 100}, "time": 28, "cls": "cavalry", "epoch": 6, "radius": 16, "sight": 260,
		"desc": "Blindado con cañón. Débil contra antitanques.",
	},
	"obus": {
		"name": "Obús", "hp": 220, "atk": 100, "range": 330, "cd": 4.0, "speed": 40, "armor": 4,
		"cost": {"wood": 200, "gold": 250}, "time": 28, "cls": "siege", "epoch": 6, "radius": 15, "sight": 320,
		"desc": "Artillería pesada de largo alcance.",
	},
	"capellan": {
		"name": "Capellán", "hp": 90, "atk": 0, "range": 195, "cd": 1.0, "speed": 70, "armor": 2,
		"cost": {"food": 100, "gold": 120}, "time": 22, "cls": "religious", "epoch": 6, "radius": 9, "sight": 260,
		"heal": 7.0, "convert": 5.0, "desc": "Cura a los tuyos y convierte enemigos.",
	},
	# ---- Edad Atómica (7)
	"comando": {
		"name": "Comando", "hp": 140, "atk": 28, "range": 220, "cd": 1.3, "speed": 82, "armor": 4,
		"cost": {"food": 90, "gold": 80}, "time": 15, "cls": "ranged", "epoch": 7, "radius": 9, "sight": 270,
		"desc": "Soldado de élite con fusil de asalto.",
	},
	"bazuca": {
		"name": "Bazuca", "hp": 130, "atk": 45, "range": 190, "cd": 2.4, "speed": 74, "armor": 3,
		"cost": {"food": 90, "gold": 110}, "time": 18, "cls": "spear", "epoch": 7, "radius": 9, "sight": 250,
		"desc": "Cohetes antitanque. Destroza blindados.",
	},
	"tanque_moderno": {
		"name": "Tanque moderno", "hp": 650, "atk": 50, "range": 200, "cd": 2.0, "speed": 110, "armor": 14,
		"cost": {"wood": 100, "gold": 350, "stone": 150}, "time": 30, "cls": "cavalry", "epoch": 7, "radius": 17, "sight": 280,
		"desc": "Carro de combate rápido y muy blindado.",
	},
	"lanzamisiles": {
		"name": "Lanzamisiles", "hp": 260, "atk": 140, "range": 380, "cd": 4.5, "speed": 50, "armor": 5,
		"cost": {"wood": 200, "gold": 350}, "time": 30, "cls": "siege", "epoch": 7, "radius": 16, "sight": 340,
		"desc": "Misiles de largo alcance contra edificios.",
	},
	"guia": {
		"name": "Guía espiritual", "hp": 100, "atk": 0, "range": 200, "cd": 1.0, "speed": 72, "armor": 2,
		"cost": {"food": 110, "gold": 140}, "time": 22, "cls": "religious", "epoch": 7, "radius": 9, "sight": 270,
		"heal": 8.0, "convert": 4.5, "desc": "Gran sanador; convierte enemigos muy deprisa.",
	},
	# ---- Edad Digital (8)
	"operador": {
		"name": "Operador", "hp": 165, "atk": 33, "range": 230, "cd": 1.2, "speed": 84, "armor": 5,
		"cost": {"food": 100, "gold": 100}, "time": 15, "cls": "ranged", "epoch": 8, "radius": 9, "sight": 300,
		"desc": "Soldado conectado: visor digital y fusil de precisión.",
	},
	"dron": {
		"name": "Escuadra de drones", "hp": 120, "atk": 55, "range": 200, "cd": 2.2, "speed": 105, "armor": 3,
		"cost": {"food": 60, "gold": 150}, "time": 18, "cls": "spear", "epoch": 8, "radius": 10, "sight": 330,
		"desc": "Drones cazatanques. Rápidos, ven muy lejos y destrozan blindados.",
	},
	"blindado_digital": {
		"name": "Blindado digital", "hp": 760, "atk": 58, "range": 210, "cd": 1.9, "speed": 116, "armor": 16,
		"cost": {"wood": 100, "gold": 420, "stone": 170}, "time": 31, "cls": "cavalry", "epoch": 8, "radius": 17, "sight": 300,
		"desc": "Carro con torreta automática y blindaje reactivo.",
	},
	"lanzacohetes": {
		"name": "Lanzacohetes guiado", "hp": 300, "atk": 165, "range": 400, "cd": 4.3, "speed": 58, "armor": 6,
		"cost": {"wood": 200, "gold": 420}, "time": 31, "cls": "siege", "epoch": 8, "radius": 16, "sight": 350,
		"desc": "Cohetes guiados por satélite contra edificios.",
	},
	"mediador": {
		"name": "Mediadora", "hp": 115, "atk": 0, "range": 210, "cd": 1.0, "speed": 74, "armor": 3,
		"cost": {"food": 120, "gold": 160}, "time": 22, "cls": "religious", "epoch": 8, "radius": 9, "sight": 280,
		"heal": 9.0, "convert": 4.2, "desc": "Cura y convence: su mensaje llega a todas las pantallas.",
	},
	# ---- Edad de la Inteligencia Artificial (9)
	"androide": {
		"name": "Androide", "hp": 200, "atk": 38, "range": 235, "cd": 1.1, "speed": 86, "armor": 7,
		"cost": {"wood": 40, "gold": 150}, "time": 15, "cls": "ranged", "epoch": 9, "radius": 10, "sight": 310,
		"desc": "Infantería sintética. No come, no duerme, no duda.",
	},
	"enjambre": {
		"name": "Enjambre", "hp": 150, "atk": 32, "range": 190, "cd": 1.0, "speed": 125, "armor": 4,
		"cost": {"wood": 60, "gold": 190}, "time": 18, "cls": "spear", "epoch": 9, "radius": 11, "sight": 340,
		"desc": "Nube de microdrones que piensa como uno solo. Muy fuerte contra blindados.",
	},
	"coloso": {
		"name": "Coloso", "hp": 950, "atk": 72, "range": 215, "cd": 1.9, "speed": 98, "armor": 18,
		"cost": {"wood": 100, "gold": 520, "stone": 200}, "time": 33, "cls": "cavalry", "epoch": 9, "radius": 18, "sight": 310,
		"desc": "Caminante autónomo de cuatro patas con cañón de plasma.",
	},
	"riel": {
		"name": "Cañón de riel", "hp": 340, "atk": 200, "range": 420, "cd": 4.2, "speed": 60, "armor": 7,
		"cost": {"wood": 200, "gold": 500}, "time": 32, "cls": "siege", "epoch": 9, "radius": 17, "sight": 360,
		"desc": "Proyectil electromagnético que atraviesa cualquier muralla.",
	},
	"oraculo": {
		"name": "Oráculo", "hp": 130, "atk": 0, "range": 220, "cd": 1.0, "speed": 76, "armor": 4,
		"cost": {"food": 120, "gold": 190}, "time": 22, "cls": "religious", "epoch": 9, "radius": 9, "sight": 300,
		"heal": 10.0, "convert": 3.9, "desc": "Intérprete entre humanos y máquinas. Cura y convierte a ambos.",
	},
	"catapulta": {
		"name": "Catapulta", "hp": 120, "atk": 40, "range": 260, "cd": 4.0, "speed": 45, "armor": 2,
		"cost": {"wood": 150, "gold": 100}, "time": 22, "cls": "siege", "epoch": 3, "radius": 15, "sight": 280,
		"desc": "Destruye edificios desde lejos.",
	},

	# ---- Aviación (se entrena en el Aeródromo). cls "air": vuela sobre todo y no choca con nada.
	# alt: altura de vuelo en metros (solo la vista). hover: se queda quieto en el aire (los demás dan pasadas).
	# turn: giro en rad/s. anti_air: multiplicador contra otras aeronaves. ground_only: solo ataca tierra y mar.
	"helicoptero": {
		"name": "Helicóptero", "hp": 300, "atk": 42, "range": 210, "cd": 1.5, "speed": 135, "armor": 6,
		"cost": {"wood": 80, "gold": 260}, "time": 24, "cls": "air", "epoch": 8, "radius": 15, "sight": 320,
		"alt": 6.0, "hover": true, "desc": "Se queda en el aire y castiga a los blindados.",
	},
	"caza": {
		"name": "Caza", "hp": 240, "atk": 40, "range": 230, "cd": 1.0, "speed": 230, "armor": 4,
		"cost": {"wood": 60, "gold": 300}, "time": 26, "cls": "air", "epoch": 8, "radius": 14, "sight": 380,
		"alt": 9.0, "turn": 2.6, "anti_air": 2.2, "desc": "Rapidísimo. El mejor contra otras aeronaves.",
	},
	"bombardero": {
		"name": "Bombardero", "hp": 460, "atk": 105, "range": 60, "cd": 0.9, "speed": 150, "armor": 7,
		"cost": {"wood": 150, "gold": 420}, "time": 34, "cls": "air", "epoch": 8, "radius": 20, "sight": 300,
		"alt": 10.0, "turn": 1.7, "bombard": true, "ground_only": true, "desc": "Arrasa edificios en cada pasada. Indefenso ante los cazas.",
	},
	"halcon": {
		"name": "Halcón autónomo", "hp": 300, "atk": 50, "range": 240, "cd": 0.9, "speed": 255, "armor": 6,
		"cost": {"wood": 80, "gold": 390}, "time": 27, "cls": "air", "epoch": 9, "radius": 14, "sight": 400,
		"alt": 9.0, "turn": 3.0, "anti_air": 2.2, "desc": "Caza sin piloto: gira como ningún humano aguantaría.",
	},
	"espectro": {
		"name": "Espectro", "hp": 560, "atk": 135, "range": 60, "cd": 0.8, "speed": 165, "armor": 9,
		"cost": {"wood": 180, "gold": 540}, "time": 36, "cls": "air", "epoch": 9, "radius": 21, "sight": 320,
		"alt": 10.5, "turn": 1.8, "bombard": true, "ground_only": true, "desc": "Ala volante furtiva. Bombardea sin tripulación.",
	},
	"nodriza": {
		"name": "Nave nodriza", "hp": 1300, "atk": 88, "range": 250, "cd": 1.5, "speed": 72, "armor": 14,
		"cost": {"wood": 300, "gold": 800, "stone": 200}, "time": 55, "cls": "air", "epoch": 9, "radius": 32, "sight": 420,
		"alt": 12.0, "hover": true, "desc": "Fortaleza aérea con cañones de plasma. Lenta y casi imparable.",
	},

	# ---- Flota (se entrena en el Puerto). cls "naval" (guerra) o "fishing" (pesquero).
	# bombard: hace daño de asedio contra edificios (cañones). vs: multiplicador de daño por tipo de unidad.
	"pesquero": {
		"name": "Pesquero", "hp": 60, "atk": 0, "range": 6, "cd": 1.0, "speed": 70, "armor": 0,
		"cost": {"wood": 50}, "time": 10, "cls": "fishing", "epoch": 0, "radius": 16, "sight": 200,
		"always": true, "desc": "Pesca en el agua profunda y entrega la comida en el Puerto.",
	},
	"piragua": {
		"name": "Piragua", "hp": 70, "atk": 5, "range": 130, "cd": 1.5, "speed": 85, "armor": 0,
		"cost": {"wood": 60}, "time": 12, "cls": "naval", "epoch": 0, "radius": 16, "sight": 230,
		"desc": "Canoa con lanceros. Barata y frágil.",
	},
	"trirreme": {
		"name": "Trirreme", "hp": 160, "atk": 10, "range": 150, "cd": 1.4, "speed": 90, "armor": 2,
		"cost": {"wood": 100, "gold": 30}, "time": 16, "cls": "naval", "epoch": 1, "radius": 20, "sight": 250,
		"desc": "Galera de remos con arqueros.",
	},
	"galera": {
		"name": "Galera", "hp": 260, "atk": 14, "range": 190, "cd": 1.4, "speed": 85, "armor": 3,
		"cost": {"wood": 130, "gold": 60}, "time": 20, "cls": "naval", "epoch": 3, "radius": 22, "sight": 270,
		"desc": "Nave de guerra con ballesteros. Resistente.",
	},
	"galeon": {
		"name": "Galeón", "hp": 420, "atk": 40, "range": 280, "cd": 3.5, "speed": 70, "armor": 4,
		"cost": {"wood": 180, "gold": 120}, "time": 26, "cls": "naval", "epoch": 4, "radius": 26, "sight": 320,
		"bombard": true, "desc": "Cañones de a bordo. Bombardea la costa.",
	},
	"fragata": {
		"name": "Fragata", "hp": 520, "atk": 45, "range": 300, "cd": 3.0, "speed": 90, "armor": 6,
		"cost": {"wood": 200, "gold": 150}, "time": 28, "cls": "naval", "epoch": 5, "radius": 26, "sight": 330,
		"bombard": true, "desc": "Cañones de vapor. Rápida y de largo alcance.",
	},
	"destructor": {
		"name": "Destructor", "hp": 600, "atk": 40, "range": 280, "cd": 2.0, "speed": 115, "armor": 8,
		"cost": {"wood": 220, "gold": 200}, "time": 30, "cls": "naval", "epoch": 6, "radius": 26, "sight": 340,
		"vs": {"submarino": 2.0}, "desc": "Rápido. Hace doble daño a los submarinos.",
	},
	"submarino": {
		"name": "Submarino", "hp": 350, "atk": 90, "range": 200, "cd": 4.0, "speed": 85, "armor": 4,
		"cost": {"wood": 200, "gold": 280}, "time": 34, "cls": "naval", "epoch": 6, "radius": 22, "sight": 280,
		"desc": "Torpedos contra barcos. Solo lo ven los barcos, torres y puertos cercanos.",
	},
	"crucero": {
		"name": "Crucero", "hp": 800, "atk": 120, "range": 420, "cd": 4.5, "speed": 95, "armor": 10,
		"cost": {"wood": 300, "gold": 350}, "time": 38, "cls": "naval", "epoch": 7, "radius": 30, "sight": 380,
		"bombard": true, "desc": "Misiles de largo alcance contra edificios y flotas.",
	},
	"portadrones": {
		"name": "Portadrones", "hp": 950, "atk": 95, "range": 440, "cd": 3.0, "speed": 95, "armor": 11,
		"cost": {"wood": 320, "gold": 420}, "time": 40, "cls": "naval", "epoch": 8, "radius": 32, "sight": 440,
		"bombard": true, "vs": {"submarino": 1.5}, "desc": "Cubierta de drones: ve y golpea antes que nadie.",
	},
	# Mercante kharo del capítulo 8 (no se entrena): lleva misiles a su puerto y no ataca.
	"carguero": {
		"name": "Carguero", "hp": 420, "atk": 0, "range": 6, "cd": 1.0, "speed": 48, "armor": 4,
		"cost": {"wood": 200}, "time": 30, "cls": "naval", "epoch": 7, "radius": 28, "sight": 160,
		"desc": "Transporta misiles. Si llega a puerto, el enemigo los usará.",
	},
	"leviatan": {
		"name": "Leviatán", "hp": 1100, "atk": 150, "range": 440, "cd": 3.8, "speed": 105, "armor": 13,
		"cost": {"wood": 340, "gold": 520}, "time": 42, "cls": "naval", "epoch": 9, "radius": 32, "sight": 440,
		"bombard": true, "vs": {"submarino": 2.0}, "desc": "Buque sin tripulación con cañón de riel.",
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
		"trains": ["garrotero", "hondero", "lancero", "arquero", "espadachin", "ballestero", "rodelero", "piquero",
			"arcabucero", "granadero", "fusilero", "soldado", "ametrallador", "antitanque", "comando", "bazuca",
			"operador", "dron", "androide", "enjambre"],
		"dropoff": false, "epoch": 0, "armor": 2, "desc": "Entrena infantería y tiradores.",
	},
	"templo": {
		"name": "Templo", "hp": 600, "cost": {"wood": 120, "stone": 80}, "time": 35, "radius": 34, "pop": 0,
		"trains": ["chaman", "sacerdote", "profeta", "monje", "predicador", "misionero", "capellan", "guia", "mediador", "oraculo"], "dropoff": false, "epoch": 0, "armor": 2,
		"desc": "Forma chamanes, sacerdotes, profetas y monjes según la época.",
	},
	"fabrica": {
		"name": "Fábrica", "hp": 1000, "cost": {"wood": 300, "stone": 200, "gold": 100}, "time": 40, "radius": 46,
		"pop": 0, "trains": ["artilleria", "tanque", "tanque_moderno", "blindado_digital", "coloso"], "dropoff": false, "epoch": 5, "armor": 4,
		"desc": "Fabrica artillería de acero y tanques.",
	},
	"torre": {
		"name": "Torre", "hp": 700, "cost": {"wood": 50, "stone": 120}, "time": 25, "radius": 18, "pop": 0,
		"trains": [], "dropoff": false, "atk": 10, "range": 230, "cd": 1.6, "epoch": 1, "armor": 3,
		"desc": "Dispara flechas a los enemigos cercanos.",
	},
	"establo": {
		"name": "Establo", "hp": 700, "cost": {"wood": 200, "gold": 50}, "time": 30, "radius": 36, "pop": 0,
		"trains": ["jinete", "caballero", "coracero", "husar"], "dropoff": false, "epoch": 2, "armor": 2,
		"desc": "Entrena caballería.",
	},
	"taller": {
		"name": "Taller de Asedio", "hp": 700, "cost": {"wood": 250, "gold": 100}, "time": 35, "radius": 44,
		"pop": 0, "trains": ["catapulta", "canon", "artilleria", "obus", "lanzamisiles", "lanzacohetes", "riel"], "dropoff": false, "epoch": 3, "armor": 2,
		"desc": "Construye armas de asedio.",
	},
	"puerto": {
		"name": "Puerto", "hp": 600, "cost": {"wood": 150}, "time": 30, "radius": 34, "pop": 0,
		"trains": ["pesquero", "piragua", "trirreme", "galera", "galeon", "fragata", "destructor", "submarino", "crucero", "portadrones", "leviatan"],
		"dropoff": true, "epoch": 0, "armor": 2,
		"desc": "Se construye a la orilla del mar o del río. Entrena barcos y recibe la pesca.",
	},
	# Aeródromo: fabrica las aeronaves y repara las que esperan cerca (World.AIR_REPAIR).
	"aerodromo": {
		"name": "Aeródromo", "hp": 1100, "cost": {"wood": 300, "stone": 250, "gold": 200}, "time": 42, "radius": 50,
		"pop": 0, "trains": ["helicoptero", "caza", "bombardero", "halcon", "espectro", "nodriza"], "dropoff": false, "epoch": 8, "armor": 4,
		"desc": "Fabrica aeronaves y repara las que esperan cerca.",
	},
	# Centro de datos: el primero terminado acelera la recolección y la producción de todo el equipo (ver DATA_BONUS).
	"centro_datos": {
		"name": "Centro de datos", "hp": 1100, "cost": {"wood": 250, "stone": 300, "gold": 400}, "time": 45, "radius": 42,
		"pop": 0, "trains": [], "dropoff": false, "epoch": 8, "armor": 5,
		"desc": "Tu pueblo recoge y produce un 15 % más rápido (no se acumula).",
	},
	# ---- Edificios especiales de la campaña (no aparecen en la partida libre: "campaign": true).
	# El Árbol Madre: PV y armadura dependen de la época (ver tree_hp y tree_armor).
	"arbol_madre": {
		"name": "Árbol Madre", "hp": 600, "cost": {}, "time": 1, "radius": 34, "pop": 0,
		"trains": [], "dropoff": false, "epoch": 0, "armor": 2, "campaign": true, "team": 0,
		"desc": "Las raíces de tu pueblo. Si cae, el capítulo se pierde. Crece con cada época.",
	},
	# El Arca: solo se puede construir en el capítulo 10.
	"arca": {
		"name": "El Arca", "hp": 2500, "cost": {"wood": 800, "stone": 500, "gold": 700}, "time": 120, "radius": 56,
		"pop": 0, "trains": [], "dropoff": false, "epoch": 9, "armor": 6, "campaign": true, "team": 0,
		"desc": "Cohete de piedra, acero y raíces. Defiéndela hasta el lanzamiento.",
	},
	"campamento_kharo": {
		"name": "Campamento kharo", "hp": 250, "cost": {}, "time": 20, "radius": 28, "pop": 0,
		"trains": [], "dropoff": false, "epoch": 0, "armor": 0, "campaign": true, "team": 1,
		"desc": "Refugio de la partida de saqueo. No entrena tropas.",
	},
	# Silo de misiles (capítulo 8) y antena de interferencias (capítulo 9): objetivos kharos, no entrenan ni disparan.
	"silo": {
		"name": "Silo de misiles", "hp": 1400, "cost": {}, "time": 1, "radius": 34, "pop": 0,
		"trains": [], "dropoff": false, "epoch": 7, "armor": 7, "campaign": true, "team": 1,
		"desc": "Bajo la compuerta duerme un misil apuntando a tu pueblo.",
	},
	"antena": {
		"name": "Antena de ruido", "hp": 900, "cost": {}, "time": 1, "radius": 26, "pop": 0,
		"trains": [], "dropoff": false, "epoch": 8, "armor": 5, "campaign": true, "team": 1,
		"desc": "Repite mentiras tan deprisa que nadie oye la verdad.",
	},
	"santuario": {
		"name": "Santuario", "hp": 9999, "cost": {}, "time": 1, "radius": 38, "pop": 0,
		"trains": [], "dropoff": false, "epoch": 0, "armor": 99, "campaign": true, "team": NEUTRAL,
		"invulnerable": true, "desc": "Un templo que nadie recuerda haber construido. Un religioso puede capturarlo.",
	},
}

## Orden de los botones de construcción del aldeano.
const BUILD_ORDER := ["casa", "granja", "almacen", "cuartel", "templo", "torre", "establo", "taller", "fabrica", "puerto", "aerodromo", "centro_datos"]

## Recursos, aldeanos y casas extra al empezar en una época más avanzada (por cada época).
const ERA_BONUS_RES := {"food": 300.0, "wood": 250.0, "stone": 150.0, "gold": 200.0}
const ERA_BONUS_VILLAGERS := 2

## Multiplicador de recolección y producción con un Centro de datos terminado.
const DATA_BONUS := 1.15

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
	"naval:building": 0.3,
	"air:building": 0.35,
	"air:cavalry": 1.5,
	"building:air": 1.6,
	"spear:air": 1.3,
}

## Bonificación de recolección de la IA según dificultad (fácil, normal, difícil).
const AI_ECO_BONUS := [0.75, 1.0, 1.3]
const DIFFICULTY_NAMES := ["Fácil", "Normal", "Difícil"]


## PV y armadura del Árbol Madre según la época (índice desde 0: Piedra = 600 PV, IA = 3300 PV).
static func tree_hp(epoch: int) -> float:
	return 600.0 + 300.0 * float(epoch)


static func tree_armor(epoch: int) -> float:
	return 2.0 + float(epoch)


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
