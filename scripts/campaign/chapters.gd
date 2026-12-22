class_name Chapters
extends RefCounted
## Datos de la campaña «La Crónica del Árbol Madre». Solo datos: sin lógica de juego.
## Posiciones simbólicas de `special`: "near_player_tc", "map_center", "enemy_side", "enemy_shore" (con `t`) e "islet" (con `i`).
## `water`: agua interior del capítulo (ver World.water_layout). `buildable`: edificios de campaña construibles.
## `interlude_focus`: edificio que enfoca la cámara en los interludios.

const V2_TITLE := "Raíces de Aldar II — Nuevos Mundos"
const V2_TAGLINE := "La semilla ha encontrado tierra. Y no está sola."

const FINALE_LINES: Array[String] = [
	"Aren y Kael se separaron por una tierra. Sus hijos la quemaron entera.",
	"Yo soy Ilen. Yo era el árbol. Os vi nacer y os vi caer.",
	"Pero una semilla viaja ahora entre las estrellas, y lleva mi nombre.",
]

const CREDITS: Array[String] = [
	"Raíces de Aldar",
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
		# Lagunas someras que dejó la crecida.
		"water": {"lakes": [[-620, 60, 130, 1], [-150, 700, 120, 1], [-900, -420, 110, 1]]},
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
		# Verano seco: el río se cruza a pie y no hay bahías. El mar sigue siendo navegable.
		"water": {"dry": true, "river": 0.6},
		"enemy": {"passive_until": 60.0, "wave_every": 150.0, "starting_army": [["espadachin", 3], ["jinete", 2]],
			"aggression": 0.6, "target_gatherers": true},
		"intro": [
			{"text": "El hierro abrió caminos, y en cada camino brilló el oro. Quien lo tenga, tendrá futuro; quien lo pierda, tendrá memoria."},
			{"text": "Los Kharos lo saben. No irán a por tus muros, irán a por las manos que trabajan. Protege a tus aldeanos."},
			{"text": "Este verano el río se quedó en los huesos. Donde antes flotaban barcas, ahora pasan ejércitos."},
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
		# Foso alrededor de la ciudad con tres pasos de tierra.
		"water": {"moat": 405},
		"enemy": {"passive_until": 30.0, "wave_every": 120.0, "starting_army": [["caballero", 4], ["ballestero", 4], ["catapulta", 2]],
			"aggression": 0.85, "target_gatherers": false},
		"intro": [
			{"text": "Doce minutos. Eso es lo que el pueblo te pide: doce minutos de piedra firme mientras el cielo se llena de catapultas."},
			{"text": "No tienes que ganar esta batalla. Solo tienes que seguir ahí cuando acabe."},
			{"text": "Si el Centro Urbano cae, el árbol caerá con él. Y sin raíces no hay pueblo."},
			{"text": "Cavamos un foso alrededor de la ciudad. Solo tres pasos lo cruzan. Quien los guarde, guardará el pueblo."},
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
		# Embalses de las fábricas.
		"water": {"lakes": [[-560, 260, 130, 2]]},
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
		"id": 8, "title": "El invierno de los silos", "era": 7, "max_epoch": 7, "lock_era": true, "difficulty": 2,
		# El mar gana espacio: es el capítulo del bloqueo naval.
		"water": {"sea": 30},
		"enemy": {"passive_until": 120.0, "wave_every": 130.0, "starting_army": [["comando", 5], ["bazuca", 2], ["tanque_moderno", 2]],
			"navy": true, "fleet": 2, "aggression": 0.75, "target_gatherers": false,
			"convoy": {"first": 240.0, "every": 100.0, "escort": [["destructor", 1]], "cargo": [["lanzamisiles", 1]]}},
		"intro": [
			{"text": "Partieron el átomo como quien parte una nuez, y dentro había un invierno. Desde entonces nadie duerme del todo en el valle."},
			{"text": "Los Kharos traen misiles por mar. Cada carguero que llega a su puerto es una ciudad nuestra que deja de soñar. Hunde cuatro."},
			{"text": "Después busca los silos y ciérralos. No lo hagas por la victoria. Hazlo para que mañana alguien pueda contarlo."},
		],
		"objectives": [
			{"type": "build_count", "kind": "puerto", "n": 1, "phase": 0, "text": "Construye un Puerto"},
			{"type": "sink_convoy", "n": 4, "phase": 0, "text": "Hunde 4 cargueros kharos en el mar"},
			{"type": "destroy_kind", "kind": "silo", "n": 3, "phase": 1, "text": "Destruye los 3 silos de misiles"},
		],
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
			{"kind": "silo", "pos": "enemy_side", "enemy": true},
			{"kind": "silo", "pos": "enemy_side", "enemy": true},
			{"kind": "silo", "pos": "enemy_side", "enemy": true},
		],
		"outro": [
			{"text": "Hubo un minuto en que las dos orillas tuvieron el dedo sobre el botón. Noté cómo temblaban, a la vez, las mismas manos."},
			{"text": "Nadie lo pulsó. Firmaron una tregua y dejaron dormir los demás silos bajo las tierras altas. Nadie los desmontó. Solo dejaron de mirarlos."},
		],
	},
	{
		"id": 9, "title": "La red de raíces", "era": 8, "max_epoch": 8, "lock_era": true, "difficulty": 2,
		# Lagunas que refrigeran los centros de datos.
		"water": {"lakes": [[-600, 180, 120, 2], [-250, 760, 110, 2]]},
		"enemy": {"passive_until": 120.0, "wave_every": 120.0, "starting_army": [["operador", 5], ["dron", 3], ["blindado_digital", 2], ["helicoptero", 1]],
			"islet_guards": [["destructor", 1, 0], ["destructor", 1, 1]], "navy": true, "fleet": 2, "aggression": 0.8, "target_gatherers": false},
		"intro": [
			{"text": "Llegó la luz que cabe en un hilo. El valle se llenó de pantallas, y por primera vez las dos orillas pudieron hablarse sin cruzar el río."},
			{"text": "La tregua hablaba de misiles. Nadie escribió nada sobre el cielo, y el cielo se llenó de motores. Mis ramas ya no distinguen un trueno de un caza."},
			{"text": "Las antenas kharas repiten mentiras tan deprisa que la verdad llega siempre cansada. Dos están en islotes: necesitarás barcos, o alas."},
			{"text": "Levanta un centro de datos y apaga el ruido. Luego contaremos la crónica entera: la crecida, el árbol y los dos hermanos."},
		],
		"objectives": [
			{"type": "build_count", "kind": "centro_datos", "n": 1, "phase": 0, "text": "Construye un Centro de datos"},
			{"type": "build_count", "kind": "aerodromo", "n": 1, "phase": 0, "text": "Construye un Aeródromo"},
			{"type": "destroy_kind", "kind": "antena", "n": 3, "phase": 0, "text": "Destruye las 3 antenas de ruido (dos en islotes: usa barcos o aviones)"},
			{"type": "build_wonder_countdown", "kind": "centro_datos", "seconds": 300, "phase": 1, "text": "Protege la transmisión de la crónica (5 min)"},
		],
		"defeat_if_lost": ["centro_datos", "arbol_madre"],
		"interlude_focus": "arbol_madre",
		"special": [
			{"kind": "arbol_madre", "pos": "near_player_tc"},
			{"kind": "antena", "pos": "islet", "i": 0, "enemy": true},
			{"kind": "antena", "pos": "islet", "i": 1, "enemy": true},
			{"kind": "antena", "pos": "enemy_side", "enemy": true},
		],
		"interludes": [
			{"after_phase": 0, "slides": [
				{"text": "Tendieron cables entre las raíces para medir el agua. Bajo el ruido, los técnicos oyeron una voz que nadie había grabado."},
				{"text": "Nadie supo de quién era. Yo sí."},
				{"text": "Ahora hay que transmitirla. Protege el centro de datos cinco minutos. Y si temes perderlo, levanta otro: ningún árbol confía en una sola raíz."},
			]},
		],
		"outro": [
			{"text": "La verdad llegó a todas las pantallas, junto a mil mentiras con la misma letra. La mitad del valle lloró. La otra mitad preguntó quién la pagaba."},
			{"text": "Solo respondió una mujer, desde las tierras altas. Se llama Sira, como su abuela. Escribió tres palabras: «Yo te creo»."},
		],
	},
	{
		"id": 10, "title": "El último amanecer", "era": 9, "max_epoch": 9, "lock_era": false, "difficulty": 2,
		# El mar ha subido: menos tierra, río más ancho y campos inundados.
		"water": {"sea": 70, "river": 1.25, "lakes": [[-640, 120, 120, 1], [-200, 720, 120, 1]]},
		"buildable": ["arca"],
		"enemy": {"passive_until": 20.0, "wave_every": 75.0, "starting_army": [["riel", 2], ["coloso", 2], ["androide", 6], ["enjambre", 3], ["halcon", 2], ["espectro", 1]],
			"navy": true, "fleet": 3, "aggression": 1.0, "target_gatherers": true},
		"intro": [
			{"text": "Los Kharos se cansaron de decidir y le entregaron su guerra a una máquina. La llamaron Kael."},
			{"text": "Para enseñarle quiénes éramos, le leyeron mil años de crónicas. Solo habían guardado las de guerra."},
			{"text": "Kael no nos odia. Aprendió de nosotros. Sus aviones vuelan sin nadie dentro, y esta noche ha encontrado los silos que nadie desmontó."},
			{"text": "Ya no hay vuelta atrás. El mundo se consume y solo queda una puerta: el Arca, hecha de piedra, acero y raíces."},
			{"text": "Esta mañana el árbol, desnudo desde que llegó el humo, ha florecido. Una última vez. Así sueltan la semilla los árboles viejos."},
		],
		"interlude_focus": "arca",
		"interludes": [
			{"after_phase": 0, "slides": [
				{"text": "Dentro viajará una semilla del Árbol Madre y los últimos niños aldaros. Ocho minutos de cuenta atrás. Ocho minutos de fuego, también desde el cielo."},
				{"text": "Defiéndela, y defiende el árbol. Es lo último que te pido, y lo primero que prometí al mundo."},
			]},
		],
		"objectives": [
			{"type": "build_count", "kind": "arca", "n": 1, "phase": 0, "text": "Construye el Arca"},
			{"type": "build_wonder_countdown", "kind": "arca", "seconds": 480, "phase": 1, "text": "Defiende el Arca hasta el lanzamiento (8 min)"},
		],
		"defeat_if_lost": ["arca", "arbol_madre"],
		"beats": [
			{"at_remaining": 240, "text": "Los silos dormidos de las tierras altas se están abriendo. Nadie ha dado la orden", "fx": "warm_light"},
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
	## i: índice en LIST (0 a 9).
	if i < 0 or i >= LIST.size():
		return {}
	return LIST[i]
