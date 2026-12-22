# Historia — «Raíces de Aldar: La Crónica del Árbol Madre»

Campaña de 10 capítulos, uno por época. La narra **Ilen, la Cronista**, que al principio parece una historiadora más. Solo se delata por cómo percibe el mundo: habla del suelo, de la savia, del calor de las raíces y del peso de las hachas, nunca de tronos ni de espadas. En el final se descubre que es el propio Árbol Madre.

## Premisa
Hace milenios, una gran crecida arrasó el valle de Aldar. Sobrevivieron dos hermanos, **Aren** y **Kael**, abrazados a las raíces de un árbol inmenso, el **Árbol Madre**. Al bajar las aguas, la crecida dejó un río, el **Aldar**, que parte el valle en dos orillas. Los hermanos discutieron: Aren quería quedarse junto al árbol y Kael quería conquistar las tierras altas. Kael cruzó el río y se separaron jurando no volver a verse. Desde entonces el río es frontera, despensa y campo de batalla: cada pueblo tiene su bahía, y las flotas crecen con las épocas (de la piragua al crucero de misiles).

El jugador dirige al pueblo de Aren: los **Aldaros** (azul). El enemigo son los descendientes de Kael: los **Kharos** (rojo). Con los siglos, las aldeas olvidaron que eran la misma familia. Solo los líderes kharos guardaron el secreto. El Árbol Madre sigue en pie en la aldea del jugador y crece con cada época.

**Regla de toda la campaña:** el Árbol Madre (`arbol_madre`) está junto al Centro Urbano del jugador. Si lo destruyen, el capítulo se pierde: «Sin raíces no hay pueblo». El árbol crece con las épocas: PV = `600 + 300 × época`, armadura = `2 + época`, donde `época` es el índice de `data.gd` empezando en 0 (Piedra = 600 PV, Atómica = 2700 PV), y su modelo es más grande en cada época. La IA no lo ataca mientras el jugador conserve torres o el CU cerca, pero en las últimas oleadas de cada capítulo (`aggression ≥ 0.6`) lo elige como objetivo.

**Objetivos:** por defecto se cumplen **en paralelo**. Un objetivo con `"phase": n` solo se activa (y se muestra) cuando están completos todos los de fases menores. Los temporizadores (`survive`, `build_wonder_countdown`) arrancan cuando **se activa su fase**, no al inicio del capítulo. Cada capítulo tiene `max_epoch`: el botón de avanzar de época se desactiva al llegar a ella. Si un objetivo pide avanzar de época, `max_epoch` es esa época objetivo (capítulo 3: Hierro → `max_epoch` = Media).

**Derrota (regla base de toda la campaña):** perder el Centro Urbano o el Árbol Madre. En el capítulo 9 también perder el Centro de datos y en el 10, el Arca (`defeat_if_lost`): solo cuando no queda ningún otro terminado. El objetivo `keep_tc` del capítulo 4 es solo un recordatorio visible de esa regla, sin lógica propia.

**Interludios:** un capítulo puede tener `interludes: [{after_phase, slides}]`. Al completarse esa fase se **pausa la partida** y se muestran las diapositivas en modal (como la intro). La revelación del capítulo 7 es un interludio tras capturar el Santuario.

**Los Kharos no mueren en los capítulos 5–7:** allí se destruyen ciudadelas fronterizas del valle, no su capital, que está en las tierras altas. Los textos de cierre lo dejan claro.

**Pistas sembradas para el capítulo 7:**
- Capítulo 2: el estandarte kharo lleva la mitad de un símbolo, un árbol partido; el aldaro, la otra mitad.
- Capítulo 3: el oro kharo lleva grabada la misma marca de raíces que las piedras aldaras más antiguas.
- Capítulo 4: durante el asedio, los Kharos cantan de noche una canción que las abuelas aldaras usan como nana.
- Capítulo 6: Ilen se queja del humo de **tus propias** fábricas: «el aire sabe a hierro; mis hojas amarillean». El modelo del árbol pierde hojas en las Edades Industrial y Moderna. En la Atómica y la Digital sigue desnudo; en la de la Inteligencia Artificial (capítulo 10) **florece una última vez** para soltar la semilla; la intro lo cuenta.

## Capítulos

| # | Época | Título | Objetivos (fase 0 en paralelo; «Fase n» indica lo que se activa después) | Enemigo |
|---|---|---|---|---|
| 1 | Piedra | **Las raíces** | Recoge 200 de comida · Construye 3 casas · Entrena 2 garroteros · Fase 1: expulsa a la partida de saqueo kharo (destruye su campamento, `campamento_kharo`) | Pasivo hasta el minuto 6; después, un ataque pequeño |
| 2 | Bronce | **El primer muro** | Construye un Templo · Construye un Puerto · Llega a 20 de población · Sobrevive a 3 oleadas | Oleadas cada 3 min (no construye economía grande) |
| 3 | Hierro | **La ruta del oro** | Reúne 600 de oro · Avanza a la Edad Media | Normal, ataca a tus aldeanos que recolectan oro |
| 4 | Media | **El asedio de Aldar** | Resiste 12 minutos mientras los Kharos asedian tu ciudad (recordatorio: tu Centro Urbano no debe caer) | Fuerte, empieza con ejército y catapultas |
| 5 | Pólvora | **Pólvora y ceniza** | Destruye las 4 torres kharas, que tienen +40 % de alcance (usa artillería o galeones desde el río) · Fase 2: destruye la ciudadela (CU) | Normal, defensivo |
| 6 | Industrial | **Humo sobre el valle** | Construye una Fábrica · Ten 30 unidades militares vivas · Fase 2: destruye 3 fábricas kharas y hunde 4 barcos kharos · Fase 3: resiste el contraataque (4 min) | Difícil |
| 7 | Moderna | **El eco de Kael** | Encuentra el Santuario (en la isla del centro del río; sus aguas las vigilan submarinos kharos) · Fase 2: captúralo con un religioso · Fase 3: destruye la ciudadela kharo | Difícil |
| 8 | Atómica | **El invierno de los silos** | Construye un Puerto · Hunde 4 cargueros kharos cargados de misiles · Fase 2: destruye los 3 silos | Difícil. Un carguero con escolta cada 100 s desde el minuto 4; si llega a la costa khara, el enemigo gana un lanzamisiles |
| 9 | Digital | **La red de raíces** | Construye un Centro de datos y un Aeródromo · Destruye las 3 antenas de ruido (dos en islotes: con barcos o aviones) · Fase 2: protege la transmisión 5 min | Difícil |
| 10 | Inteligencia Artificial | **El último amanecer** | Construye **el Arca** (maravilla) · Fase 2: defiéndela durante la cuenta atrás de lanzamiento (8 min). Si pierdes el Arca o el Árbol, es derrota | Muy difícil, oleadas constantes |

### El agua cuenta la historia
Todos los mapas son una isla rodeada de mar navegable. Además (`water` en `chapters.gd`): capítulo 1, lagunas que dejó la crecida; 3, sequía: el río se cruza a pie y no hay bahías; 4, un foso con tres pasos de tierra alrededor de la ciudad; 6, embalses de las fábricas; 9, lagunas que refrigeran las máquinas; 10, el mar ha subido, el río es más ancho y hay campos inundados.

### Capítulos 8 a 10: hilo del guion
- **8.** Las dos orillas llegan a tener el dedo sobre el botón y nadie lo pulsa. Firman una tregua, pero dejan silos dormidos bajo las tierras altas: «Nadie los desmontó. Solo dejaron de mirarlos.»
- **9.** La tregua solo hablaba de misiles, así que las dos orillas llenan el cielo de aeronaves (por eso no hay aviación antes de la Edad Digital). Por primera vez pueden hablarse, pero el ruido tapa la verdad. Al tender cables entre las raíces, los técnicos oyen «una voz que nadie había grabado» (pista de que Ilen es el árbol; no se confirma). La crónica se transmite entera y solo contesta una mujer: **Sira**, nieta de la Sira del capítulo 7: «Yo te creo». Es ella quien despega en la estela roja del final.
- **10.** Los Kharos entregan la guerra a una máquina a la que llaman **Kael**. Aprendió de las crónicas, y solo se habían guardado las de guerra. No odia: imita. Sus aviones vuelan «sin nadie dentro». Encuentra los silos dormidos del capítulo 8 y los abre. Las aeronaves no son una salida: ninguna abandona el mundo, y es el mundo entero el que se consume; por eso solo queda el Arca.

**Capítulo 7, Santuario:** es invulnerable y neutral. Un religioso propio a 160 px o menos lo captura en 20 s, con una barra de progreso visible. La captura avanza solo si no hay unidades enemigas a 220 px o menos; si las hay, se pausa y aparece el aviso «¡Despeja la zona!».

**Capítulo 10, momentos de guion durante la cuenta atrás:** a los 4 min, «Los silos dormidos de las tierras altas se están abriendo. Nadie ha dado la orden» y la luz se vuelve más cálida y rojiza. A 1 min, sirenas sintetizadas, cielo anaranjado y pétalos que caen del Árbol (partículas). En los últimos 10 s, cuenta atrás grande en el centro de la pantalla.

### Revelación (capítulo 7)
Al conquistar el Santuario aparece en su interior una talla en piedra: dos niños abrazados a un árbol. Las crónicas kharas cuentan la misma crecida, pero desde el otro lado. Narración: *«Llevamos mil años matando a nuestros hermanos.»* La líder kharo, **Sira**, envía un mensaje: *«Lo sabemos desde siempre. Admitirlo sería aceptar que matamos a nuestra sangre por nada. Por eso no podemos parar.»*

### Final (capítulo 10): triste y espectacular
El Arca es un cohete de piedra, acero y raíces. Lleva a bordo **una semilla del Árbol Madre** y a los últimos niños aldaros. Cuando la cuenta atrás llega a 0, empieza la **cinemática final** (sin control del jugador, con un botón «Saltar» discreto):

1. **Alerta**: la cámara se aleja despacio del Árbol Madre, en flor. Suenan sirenas lejanas y en el borde rojo del mapa se abren silos con un brillo naranja.
2. **Lanzamiento del Arca**: enciende motores con fuego, humo y temblor de cámara, y despega. La cámara la sigue hacia arriba.
3. **Desde lo alto**: se ve todo el valle. Suben los misiles kharos en arcos lentos con estelas de humo y caen sobre los dos imperios.
4. **Impacto**: destello blanco total. Un anillo naranja barre el valle, los edificios se hunden y arden, y el cielo pasa de naranja a gris.
5. **Silencio**: cae ceniza. El Árbol Madre arde como una antorcha y se apaga. La música sintetizada cae en un tono menor y se queda en una nota sola.
6. **Narración final** (texto letra a letra sobre la imagen gris):
   - *«Aren y Kael se separaron por una tierra. Sus hijos la quemaron entera.»*
   - *«Yo soy Ilen. Yo era el árbol. Os vi nacer y os vi caer.»*
   - *«Pero una semilla viaja ahora entre las estrellas, y lleva mi nombre.»*
7. **Último plano**: cielo estrellado. Una **estela azul**, el Arca, se aleja. Un parpadeo, y una **estela roja** sube en paralelo desde un punto lejano del horizonte, en el lado opuesto (las tierras altas kharas), lejos del Arca. No hay texto: el color lo cuenta (Sira sigue viva).
8. Pantalla negra: **«FIN DE LA PRIMERA CRÓNICA»** y, tras una pausa, **«Raíces de Aldar II — Nuevos Mundos»** con el texto *«La semilla ha encontrado tierra. Y no está sola.»* Después, los créditos.

## Requisitos técnicos de la campaña
- **Menú principal**: «Campaña» (con los capítulos desbloqueados por progreso; los demás, con candado) y «Partida libre» (el modo actual, con épocas y dificultad).
- **Progreso** en `user://campana.cfg` (ConfigFile): capítulo más alto desbloqueado y completados. Se guarda **en el instante** en que se cumplen los objetivos, antes del epílogo o la cinemática.
- **Escenas de historia**: antes y después de cada capítulo, de 2 a 4 diapositivas de texto con efecto de máquina de escribir (el primer toque o Intro revela el texto completo y el siguiente pasa de diapositiva; de 2 a 3 frases cortas), la cámara 3D orbitando despacio sobre el mapa de fondo y un botón «Continuar». Los textos de cada capítulo están en `scripts/campaign/chapters.gd`; escríbelos en el tono de las citas de arriba.
- **Objetivos**: panel plegable arriba a la izquierda con casillas de verificación y aviso sonoro al cumplir cada uno. Tipos genéricos: `discover` (se cumple cuando la posición de la entidad `kind` es visible sin niebla para el jugador, con `Fog.is_visible_at`), `army_count` (unidades militares vivas ≥ n), `keep_tc` (solo recordatorio), `gather`, `build_count`, `train_count`, `pop`, `reach_epoch`, `survive`, `destroy_kind`, `sink_ships` (n barcos enemigos hundidos desde que se activa la fase; lo cuenta `World.ships_lost`), `destroy_tc`, `capture` y `build_wonder_countdown`.
- **Edificios y elementos especiales** en `data.gd`: `arbol_madre` (PV y armadura según la regla de arriba; no entrena; no se puede construir; equipo del jugador), `arca` (construible solo en el capítulo 10; coste alto; construcción larga; al terminar se activa la fase de cuenta atrás), `campamento_kharo` (edificio enemigo pequeño y débil, sin entrenamiento) y `santuario` (templo neutral e invulnerable; se captura según el capítulo 7).
- La **cinemática final** es solo presentación (cámara, efectos y sonido). Debe poder ejecutarse sola con `-- --finale`: en ese caso monta una distribución fija y determinista (árbol, edificios de ambos bandos y el Arca), para que sea reproducible en pruebas y capturas.
- El autotest (partida libre) sigue funcionando. Además, `-- --autotest-campaign` arranca cada capítulo y fuerza el cumplimiento de sus objetivos para comprobar que el flujo completo llega al final y a «V2» sin errores. En cada capítulo comprueba que las entidades especiales existen al empezar (`arbol_madre` siempre y `santuario` en el 7). En el 10 comprueba primero que el `arca` aparece como construible en el HUD y, después de forzar su construcción, que existe en escena y, una vez, fuerza la muerte del `arbol_madre` para verificar que se dispara la derrota.

## IA naval y campaña

- Parámetros nuevos de `enemy`: `navy` (la IA construye Puerto, pesca y flota; por defecto no), `fleet` (tope de barcos de guerra), `starting_fleet` (barcos iniciales en la bahía kharo) y `sentries` (barcos fijos que vigilan el río junto a la isla; la IA no los usa). La flota enemiga defiende su puerto y solo sale a atacar con la segunda oleada o el contraataque.
- Posición simbólica nueva `enemy_shore` (con `t` a lo largo del río): orilla kharo, al alcance de los barcos. Capítulo 5: 2 de las 4 torres están en la orilla. Capítulo 6: 4 fragatas kharas y objetivo «Hunde 4 barcos kharos». Capítulo 7: un destructor y un submarino kharos vigilan la isla. Capítulos 6 a 10: la IA kharo tiene Puerto y flota.
- Posición simbólica `islet` (con `i`): islote del mar. `islet_guards`: barcos fijos junto a un islote. `convoy`: cargueros del capítulo 8 (`first`, `every`, `escort`, `cargo`), con el objetivo `sink_convoy`.
- `--autotest-campaign` fuerza `sink_ships` y `sink_convoy` y comprueba que el Puerto es construible en el capítulo 2.
