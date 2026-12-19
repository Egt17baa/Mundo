class_name Chapters
extends RefCounted
## Datos de la campaña «La Crónica del Árbol Madre». Solo datos: sin lógica de juego.
## Posiciones simbólicas de `special`: "near_player_tc", "map_center", "enemy_side".

const V2_TITLE := "Mundo de Imperios V2 — Nuevos Mundos"
const V2_TAGLINE := "La semilla ha encontrado tierra. Y no está sola."

const FINALE_LINES: Array[String] = [
	"Aren y Kael se separaron por una tierra. Sus hijos la quemaron entera.",
	"Yo soy Ilen. Yo era el árbol. Os vi nacer y os vi caer.",
	"Pero una semilla viaja ahora entre las estrellas, y lleva mi nombre.",
]

const CREDITS: Array[String] = [
	"Mundo de Imperios",
	"La Crónica del Árbol Madre",
	"Una crónica creada con Godot",
	"Personajes MakeHuman, animaciones de Quaternius, texturas de Poly Haven (CC0)",
	"Música sintetizada en tiempo real",
	"Voz de Ilen: Inmaculada, generada con ElevenLabs (elevenlabs.io)",
	"Gracias por recordar a Aren, a Kael y a su árbol",
	"Fin de la primera crónica",
]

const LIST: Array = [
	{
		"id": 1, "title": "Las raíces", "era": 0, "max_epoch": 0, "lock_era": true, "difficulty": 0,
		"enemy": {"passive_until": 360.0, "wave_every": 0.0, "starting_army": [["garrotero", 3]], "raid_at": 360.0, "raid": [["garrotero", 4]],
			"aggression": 0.2, "target_gatherers": false},
		"intro": [
			{"text": "Hubo una crecida que se llevó el valle de Aldar. Solo quedó un árbol en pie, y dos niños abrazados a sus raíces."},
			{"text": "Soy Ilen, cronista. Aún noto en el suelo el eco de aquel agua. Hoy el pueblo de Aren despierta de nuevo bajo esa sombra."},
			{"text": "Alimenta a los tuyos y levanta techos. Pero vigila el horizonte: alguien enciende fuegos donde no debería haber nadie."},
		],
		"objectives": [
			{"type": "gather", "res": "food", "amount": 200, "phase": 0, "text": "Recoge 200 de comida"},
			{"type": "build_count", "kind": "casa", "n": 3, "phase": 0, "text": "Construye 3 casas"},
			{"type": "train_count", "kind": "garrotero", "n": 2, "phase": 0, "text": "Entrena 2 garroteros"},
			{"type": "destroy_kind", "kind": "campamento_kharo", "n": 1, "phase": 1, "text": "Expulsa a la partida de saqueo kharo (destruye su campamento)"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
			{"kind": "campamento_kharo", "pos": "enemy_side", "small": true},
		],
		"outro": [
			{"text": "Los saqueadores huyeron, y en sus rostros vi algo que no era solo odio. Era un parecido antiguo."},
			{"text": "El árbol sigue en pie. Mientras haya raíces, habrá pueblo."},
		],
	},
	{
		"id": 2, "title": "El primer muro", "era": 1, "max_epoch": 1, "lock_era": true, "difficulty": 1,
		"enemy": {"passive_until": 120.0, "wave_every": 180.0, "starting_army": [["lancero", 2]],
			"aggression": 0.5, "target_gatherers": false},
		"intro": [
			{"text": "El bronce llegó al valle y con él, la envidia. Los Kharos aprendieron a forjar, y lo primero que forjaron fue una amenaza."},
			{"text": "Cada tres minutos vendrán, como la marea. No busques vencerla: aprende a ser orilla."},
			{"text": "Levanta un templo y reúne gente. Un pueblo que reza unido resiste mejor."},
			{"text": "El río que nos separa también nos alimenta. Levanta un puerto en la orilla y echa las redes."},
		],
		"objectives": [
			{"type": "build_count", "kind": "templo", "n": 1, "text": "Construye un Templo"},
			{"type": "build_count", "kind": "puerto", "n": 1, "text": "Construye un Puerto"},
			{"type": "pop", "n": 20, "text": "Llega a 20 de población"},
			{"type": "survive", "seconds": 600, "text": "Sobrevive a 3 oleadas (10 min)"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
		],
		"outro": [
			{"text": "El muro aguantó. En un estandarte caído vi medio símbolo: un árbol partido. El nuestro lleva la otra mitad."},
			{"text": "Ninguna oleada es la última, pero esta noche el pueblo duerme."},
		],
	},
	{
		"id": 3, "title": "La ruta del oro", "era": 2, "max_epoch": 3, "lock_era": false, "difficulty": 1,
		"enemy": {"passive_until": 60.0, "wave_every": 150.0, "starting_army": [["espadachin", 3], ["jinete", 2]],
			"aggression": 0.6, "target_gatherers": true},
		"intro": [
			{"text": "El hierro abrió caminos, y en cada camino brilló el oro. Quien lo tenga, tendrá futuro; quien lo pierda, tendrá memoria."},
			{"text": "Los Kharos lo saben. No irán a por tus muros, irán a por las manos que trabajan. Protege a tus aldeanos."},
		],
		"objectives": [
			{"type": "gather", "res": "gold", "amount": 600, "text": "Reúne 600 de oro"},
			{"type": "reach_epoch", "era": 3, "text": "Avanza a la Edad Media"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
		],
		"outro": [
			{"text": "El oro kharo lleva grabada una marca de raíces. Es la misma de nuestras piedras más viejas. Las manos que la hicieron se parecían."},
			{"text": "Con oro se compra tiempo. Hoy compraste el suficiente."},
		],
	},
	{
		"id": 4, "title": "El asedio de Aldar", "era": 3, "max_epoch": 3, "lock_era": true, "difficulty": 2,
		"enemy": {"passive_until": 30.0, "wave_every": 120.0, "starting_army": [["caballero", 4], ["ballestero", 4], ["catapulta", 2]],
			"aggression": 0.85, "target_gatherers": false},
		"intro": [
			{"text": "Doce minutos. Eso es lo que el pueblo te pide: doce minutos de piedra firme mientras el cielo se llena de catapultas."},
			{"text": "No tienes que ganar esta batalla. Solo tienes que seguir ahí cuando acabe."},
			{"text": "Si el Centro Urbano cae, el árbol caerá con él. Y sin raíces no hay pueblo."},
		],
		"objectives": [
			{"type": "survive", "seconds": 720, "text": "Resiste 12 minutos de asedio (tu Centro Urbano no debe caer)"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
		],
		"outro": [
			{"text": "Por las noches, los Kharos cantaban. Era la nana que las abuelas aldaras cantan a los niños. Nadie se atrevió a decirlo en voz alta."},
			{"text": "Se retiran. No por miedo: por cansancio. Y el cansancio, algún día, escucha."},
		],
	},
	{
		"id": 5, "title": "Pólvora y ceniza", "era": 4, "max_epoch": 4, "lock_era": true, "difficulty": 1,
		"enemy": {"passive_until": 90.0, "wave_every": 150.0, "starting_army": [["arcabucero", 4], ["piquero", 4]],
			"aggression": 0.6, "target_gatherers": false, "tower_range_mult": 1.4},
		"intro": [
			{"text": "Llegó la pólvora y el mundo aprendió a gritar de lejos. Ya nadie mira a los ojos de quien mata."},
			{"text": "Sus torres vigilan el río y alcanzan más que tus armas. Rómpelas desde lejos, con artillería o con galeones; después irás a por la ciudadela."},
		],
		"objectives": [
			{"type": "destroy_kind", "kind": "torre", "n": 4, "phase": 0, "text": "Destruye las 4 torres kharas (usa artillería o galeones)"},
			{"type": "destroy_tc", "phase": 1, "text": "Destruye la ciudadela kharo"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
			# Dos torres en la orilla kharo del río (al alcance de los galeones) y dos tierra adentro.
			{"kind": "torre", "pos": "enemy_shore", "t": 0.3, "enemy": true},
			{"kind": "torre", "pos": "enemy_shore", "t": 0.62, "enemy": true},
			{"kind": "torre", "pos": "enemy_side", "enemy": true},
			{"kind": "torre", "pos": "enemy_side", "enemy": true},
		],
		"outro": [
			{"text": "Entre la ceniza encontré un juguete de madera. Los Kharos también tallan barquitos para sus hijos."},
			{"text": "Solo era una ciudadela fronteriza. Su capital sigue en las tierras altas, y allí no ha llegado nadie."},
		],
	},
	{
		"id": 6, "title": "Humo sobre el valle", "era": 5, "max_epoch": 5, "lock_era": true, "difficulty": 2,
		"enemy": {"passive_until": 60.0, "wave_every": 130.0, "starting_army": [["fusilero", 6], ["granadero", 4], ["artilleria", 2]],
			"starting_fleet": [["fragata", 4]], "navy": true, "fleet": 3, "aggression": 0.75, "target_gatherers": false, "counterattack_on_phase": 2},
		"intro": [
			{"text": "Las chimeneas crecieron más altas que los robles. El aire sabe a hierro y mis hojas amarillean. No es culpa solo de ellos."},
			{"text": "Construye tu fábrica y arma a tu gente: treinta soldados vivos. Después iremos a por las fábricas kharas y por su flota."},
			{"text": "Cuando caigan, vendrán a por ti con todo. Resiste cuatro minutos."},
		],
		"objectives": [
			{"type": "build_count", "kind": "fabrica", "n": 1, "phase": 0, "text": "Construye una Fábrica"},
			{"type": "army_count", "n": 30, "phase": 0, "text": "Ten 30 unidades militares vivas"},
			{"type": "destroy_kind", "kind": "fabrica", "n": 3, "phase": 1, "text": "Destruye 3 fábricas kharas"},
			{"type": "sink_ships", "n": 4, "phase": 1, "text": "Hunde 4 barcos kharos"},
			{"type": "survive", "seconds": 240, "phase": 2, "text": "Resiste el contraataque (4 min)"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
			{"kind": "fabrica", "pos": "enemy_side", "enemy": true},
			{"kind": "fabrica", "pos": "enemy_side", "enemy": true},
			{"kind": "fabrica", "pos": "enemy_side", "enemy": true},
		],
		"outro": [
			{"text": "El valle es un taller sin ventanas, y el árbol pierde hojas por nuestro humo. Ganar sabe cada vez menos a victoria."},
			{"text": "Eran fábricas del borde del valle. La capital kharo sigue intacta en las tierras altas. Algo se mueve en el centro del mapa."},
		],
	},
	{
		"id": 7, "title": "El eco de Kael", "era": 6, "max_epoch": 6, "lock_era": true, "difficulty": 2,
		"enemy": {"passive_until": 45.0, "wave_every": 120.0, "starting_army": [["soldado", 6], ["tanque", 2], ["bazuca", 4]],
			"sentries": [["destructor", 1], ["submarino", 1]], "navy": true, "fleet": 2, "aggression": 0.8, "target_gatherers": false},
		"intro": [
			{"text": "En una isla, en mitad del río, hay un templo que nadie recuerda haber construido. Los Kharos lo custodian con celo extraño."},
			{"text": "Explora hasta verlo. Después envía a un religioso: hay lugares que no se toman con armas, sino con respeto."},
		],
		"objectives": [
			{"type": "discover", "kind": "santuario", "phase": 0, "text": "Encuentra el Santuario (la isla del centro del río)"},
			{"type": "capture", "kind": "santuario", "radius": 160, "seconds": 20, "clear_radius": 220, "phase": 1, "text": "Captura el Santuario con un religioso"},
			{"type": "destroy_tc", "phase": 2, "text": "Destruye la ciudadela kharo"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
			{"kind": "santuario", "pos": "map_center", "neutral": true},
		],
		# Interludio a mitad de capítulo: pausa la partida (modal) al completarse la fase 1.
		"interludes": [
			{"after_phase": 1, "slides": [
				{"text": "Dentro había una talla en piedra: dos niños abrazados a un árbol. Las crónicas kharas cuentan la misma crecida, desde la otra orilla."},
				{"text": "Llevamos mil años matando a nuestros hermanos."},
				{"text": "Sira, la líder kharo, nos envió un mensaje: «Lo sabemos desde siempre. Admitirlo sería aceptar que matamos a nuestra sangre por nada. Por eso no podemos parar.»"},
			]},
		],
		"outro": [
			{"text": "Aquella ciudadela era solo una frontera. Su capital sigue en las tierras altas, y la guerra no se derriba con ejércitos."},
		],
	},
	{
		"id": 8, "title": "El último amanecer", "era": 7, "max_epoch": 7, "lock_era": false, "difficulty": 2,
		"enemy": {"passive_until": 20.0, "wave_every": 75.0, "starting_army": [["lanzamisiles", 3], ["tanque_moderno", 3], ["comando", 6]],
			"navy": true, "fleet": 3, "aggression": 1.0, "target_gatherers": true},
		"intro": [
			{"text": "Ya no hay vuelta atrás. El mundo se consume y solo queda una puerta: el Arca, hecha de piedra, acero y raíces."},
			{"text": "Esta mañana el árbol, desnudo desde que llegó el humo, ha florecido. Una última vez. Así sueltan la semilla los árboles viejos."},
			{"text": "Dentro viajará una semilla del Árbol Madre y los últimos niños aldaros. Ocho minutos de cuenta atrás. Ocho minutos de fuego."},
			{"text": "Defiéndela, y defiende el árbol. Es lo último que te pido, y lo primero que prometí al mundo."},
		],
		"objectives": [
			{"type": "build_count", "kind": "arca", "n": 1, "phase": 0, "text": "Construye el Arca"},
			{"type": "build_wonder_countdown", "kind": "arca", "seconds": 480, "phase": 1, "text": "Defiende el Arca hasta el lanzamiento (8 min)"},
		],
		"defeat_if_lost": ["arca", "arbol_madre"],
		"beats": [
			{"at_remaining": 240, "text": "Actividad térmica en las tierras altas", "fx": "warm_light"},
			{"at_remaining": 60, "text": "Un minuto. Las raíces tiemblan y el árbol suelta sus pétalos", "fx": "sirens_orange_petals"},
			{"at_remaining": 10, "fx": "big_countdown"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
		],
		"outro": [],
	},
]

static func get_chapter(i: int) -> Dictionary:
	## i: 0..7 (índice en LIST); también acepta el id 1..8 si i == LIST.size().
	if i < 0 or i >= LIST.size():
		return {}
	return LIST[i]
