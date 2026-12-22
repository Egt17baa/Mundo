# Raíces de Aldar

Juego de estrategia en tiempo real (RTS) gratuito para **Android** y **PC**: recoge recursos,
construye tu ciudad, avanza de la **Edad de Piedra** a la **Edad de la Inteligencia Artificial** y destruye el
Centro Urbano enemigo.

Hecho con [Godot 4.8](https://godotengine.org) (gratis y de código abierto). Los gráficos
se dibujan por código, así que no hace falta ningún recurso de pago.

## Cómo jugar en el móvil (Android)

1. Cada vez que se sube código, GitHub Actions compila el juego automáticamente.
2. En el móvil, abre la página **Releases** del repositorio → **«Última versión»** y descarga
   `RaicesDeAldar.apk`.
3. Ábrelo y permite «instalar apps de origen desconocido» cuando Android lo pida.

En PC: descarga `RaicesDeAldar-Windows.zip` o `RaicesDeAldar-Linux.zip` desde la misma página.

Esa descarga solo se actualiza desde la rama `main`. Las demás ramas pasan las mismas pruebas y dejan sus ejecutables
en su compilación (pestaña **Actions** → la compilación → **Artifacts** → `RaicesDeAldar`).

> **Requisito:** Android 7 o superior. Lo ideal es un móvil con **Vulkan**; si no lo tiene, Godot 4.8 cambia solo a OpenGL
> y el juego funciona con menos efectos (comprobado en PC, sin probar en un móvil real).

> El APK va firmado con una clave de depuración: sirve para jugar tú, no para publicarlo en Google Play.

## Controles

| Acción | Móvil | PC |
|---|---|---|
| Seleccionar | Tocar una unidad o edificio | Clic izquierdo |
| Seleccionar varias | Botón **Área** + arrastrar · doble toque = todas las iguales en pantalla | Arrastrar con clic izquierdo · doble clic |
| Mover / atacar / recoger / construir | Con algo seleccionado, tocar el suelo, un enemigo, un recurso o una obra | Clic derecho |
| Deseleccionar | Botón **X** del panel · tocar otra vez la unidad · mantener pulsado el mapa · botón Atrás | `Esc` · clic en el suelo |
| Mover cámara | Arrastrar con un dedo · tocar el minimapa | WASD / flechas · botón central · minimapa |
| Zoom | Pellizcar | Rueda del ratón |
| Girar la cámara | Girar con dos dedos | `Q` / `E` |
| Pausa | Botón **Pausa** o botón Atrás | Botón **Pausa** |
| Atajos | Botones laterales: Ociosos, Ejército, Centro, Alerta | `.` aldeano ocioso · `,` ejército · `H` centro · `Esc` cancelar |

## Campaña: «La Crónica del Árbol Madre»

Desde el menú principal, **Campaña** abre la lista de 10 capítulos, uno por época (los que aún no has
desbloqueado aparecen con candado). **Partida libre** es el modo de siempre, con épocas y dificultad a elegir.

**Partida libre y multijugador con 2 a 4 equipos** (todos contra todos; la campaña sigue siendo Aldaros contra Kharos).
Colores: azul, rojo, verde y amarillo. Con 3 o 4 equipos las bases se reparten en círculo alrededor de la isla central,
con un brazo del río Aldar entre cada par de bases vecinas (con vado), una bahía por base y los mismos recursos en cada una.
Un equipo queda eliminado al perder su Centro Urbano: se avisa a todos, el eliminado puede seguir mirando (solo lo que ya había
explorado) o salir, y gana el último en pie. La IA elige como rival al equipo más cercano o más débil y puede cambiar de objetivo.

La narra **Ilen, la Cronista**. Hace milenios una gran crecida arrasó el valle de Aldar y solo dos hermanos,
Aren y Kael, se salvaron abrazados a las raíces de un árbol inmenso. Discutieron al bajar las aguas y se
separaron para siempre. Tú diriges al pueblo de Aren, los **Aldaros** (azul), junto al **Árbol Madre**, que
crece con cada época; enfrente están los descendientes de Kael, los **Kharos** (rojo). Cada capítulo tiene
objetivos por fases, una introducción y un epílogo. Si pierdes el Centro Urbano **o el Árbol Madre**
(o el Centro de datos en el capítulo 9 y el Arca en el último, cuando ya están terminados), el capítulo se pierde. Lo que ocurre al final de la crónica,
mejor descubrirlo jugando.

- **Objetivos**: panel plegable arriba a la izquierda con casillas; cada fase se activa al completar la anterior.
  Hay objetivos de recoger, construir, entrenar, población, época, sobrevivir, destruir, explorar y capturar.
- **Historia**: diapositivas con efecto de máquina de escribir (un toque o Intro revela el texto; el siguiente avanza)
  mientras la cámara orbita sobre el mapa.
- **Progreso**: se guarda en `user://campana.cfg` en el instante en que cumples los objetivos de un capítulo.
- Datos de los capítulos: `scripts/campaign/chapters.gd`; guion y reglas: `docs/HISTORIA.md`.

## Jugar en red (multijugador)

Hasta 4 jugadores, en la misma WiFi o conectados por una VPN (para jugar a distancia, ver «Jugar a distancia con Tailscale»).
No hace falta saber de redes.

- **Crear partida** (menú principal, «Multijugador»): elige cuántos jugadores (2, 3 o 4), la época y si los huecos vacíos
  los ocupa la IA. Verás en grande un **Código** de 4 cifras y la **Dirección** de tu equipo (la de la VPN va marcada).
  Pasa el código a tus amigos y pulsa «Empezar» cuando estén en la sala (hace falta al menos uno).
- **Unirse**: las partidas de tu WiFi aparecen solas; toca una, escribe el código de 4 cifras y pulsa «Entrar».
  Si juegas por VPN, escribe la dirección que te diga el anfitrión (se recuerda la última).
- Tu nombre es opcional (se guarda). Cada jugador tiene un color: azul, rojo, verde o amarillo.
- En la partida, arriba a la izquierda, ves los jugadores y un punto de conexión (verde bien, amarillo regular, rojo mal).
  No hay pausa en red. Si un invitado se desconecta, aparece un aviso y la IA toma su pueblo (la partida
  sigue para los demás; si se va el anfitrión, termina para todos).
- Si no entras: «código incorrecto» (pídelo otra vez), «partida llena», «versión distinta» (los dos con la misma versión)
  o «no se encuentra la partida» (comprueba que estáis en la misma WiFi o VPN y que la dirección es correcta).
- Seguridad: sin el código nadie puede entrar (el PIN no viaja por la red) y solo se admiten jugadores de tu red local o VPN.
  Tras demasiados intentos fallidos el código cambia solo. «Opciones avanzadas» permite cambiar el puerto (UDP 7777; el
  descubrimiento usa el 7778). El detalle técnico está en `docs/ARQUITECTURA.md` §8b.

### Jugar a distancia con Tailscale

[Tailscale](https://tailscale.com) es una VPN gratuita para uso personal; sirve también con datos móviles.

1. Instalad Tailscale en los dos móviles (o PC) y dejadlo conectado.
2. Iniciad sesión con la misma cuenta, o compartid el dispositivo del anfitrión con la cuenta de tu amigo desde el panel de Tailscale.
3. El anfitrión pulsa «Crear partida» y dice a su amigo la «Dirección VPN» que aparece (empieza por `100.`) y el código de 4 cifras.
4. El amigo pulsa «Unirse», escribe esa dirección y el código, y pulsa «Entrar».

## Contenido del prototipo (v0.1)

- **10 épocas**: Piedra → Bronce → Hierro → Media → Pólvora → Industrial → Moderna → Atómica → Digital → Inteligencia Artificial.
  Se avanza desde el Centro Urbano.
  En el menú eliges la **época en la que quieres jugar** y si se puede avanzar o te quedas en ella.
- **4 recursos**: comida (bayas y granjas), madera (árboles), piedra y oro.
- **64 unidades** (11 de ellas barcos y 6 aeronaves): desde garroteros, honderos y catapultas hasta arcabuceros, cañones, fusileros,
  ametralladoras, tanques, bazucas y lanzamisiles; en la Edad Digital, operadores, drones y cohetes guiados; en la de la
  Inteligencia Artificial, androides, enjambres, colosos y cañones de riel. Los menús solo muestran las de la época actual y la anterior.
- Religiosos del **Templo** en cada época: Chamán, Sacerdote, Profeta, Monje, Predicador, Misionero,
  Capellán, Guía espiritual, Mediadora y Oráculo (curan a los tuyos y convierten enemigos).
- **13 edificios**: Centro Urbano, Casa, Granja, Almacén, Cuartel, Templo, Torre, Establo, Taller de Asedio, Fábrica (tanques), Puerto (barcos),
  Aeródromo (aeronaves, desde la Edad Digital) y Centro de datos (Edad Digital: +15 % de recolección y de producción para todo tu pueblo; basta con uno).
  Los edificios cambian de aspecto con la época (piedra, estuco, ladrillo, hormigón).
- **Mar jugable**: el mapa es una isla rodeada de mar navegable, con islotes y bancos de peces frente a cada costa. Puedes
  construir Puertos en la orilla del mar, en tu bahía o en el río. En la campaña el agua cambia con la historia: lagunas tras la
  crecida, un río seco que se cruza a pie, un foso alrededor de la ciudad, embalses y, al final, un mar que ha subido.
- **Río y guerra naval** (simulación): el río Aldar cruza el mapa; el agua profunda solo la pisan los barcos y el vado (al 60 % de velocidad) los de tierra. El Puerto (en la orilla) entrena pesqueros, piraguas, trirremes, galeras, galeones, fragatas, destructores, submarinos (sigilosos: solo los ven barcos, torres y puertos a 160 px) y cruceros. Los bancos de peces solo los pescan los pesqueros.
- **Aviación**: en la Edad Digital, helicópteros (se quedan en el aire y castigan blindados), cazas (los mejores contra otras
  aeronaves) y bombarderos (arrasan edificios en pasadas, pero no se defienden del aire). En la de la Inteligencia Artificial,
  halcones autónomos, espectros furtivos y la nave nodriza. Vuelan sobre todo, también hasta los islotes. Les disparan la
  infantería de alcance, las torres, los barcos y otras aeronaves; no los carros, el asedio ni el cuerpo a cuerpo. Se reparan
  solas esperando cerca de un Aeródromo.
- **Ventajas entre tipos**: lanceros > caballería > tiradores > infantería; la catapulta destroza edificios.
- **IA enemiga** con 3 dificultades: gestiona su economía, avanza de época, se defiende y ataca en oleadas.
- **Niebla de guerra**: el mapa empieza oculto; tus unidades y edificios revelan lo que les rodea.
  Las zonas exploradas quedan oscurecidas y en ellas no ves las tropas enemigas.
- **Sonido y música** generados por código (sin archivos de audio), **distintos en cada época**:
  música tribal, de lira, de arpa, medieval, de clave, de banda militar, de tambores y horns, y electrónica;
  armas que suenan según su época (garrote, bronce, acero, mosquete, fusil, ametralladora, tanque, misil...)
  y una fanfarria propia al avanzar de época. Se pueden desactivar desde la pausa.
- Personas realistas (MakeHuman, CC0) animadas: caminan, trabajan y atacan, con ropa por época teñida del color de su
  equipo, aldeanos y aldeanas, y cascos y armas que cambian con cada época. De noche llevan un contorno de luz suave
  para que se lean sobre el terreno.
- Los árboles son sólidos: las tropas los rodean (cálculo de rutas por rejilla) y pasan por los huecos del bosque.
- La historia se narra en voz alta (voz de Ilen generada con ElevenLabs; si falta un audio, voz del sistema).
- Minimapa, punto de reunión, cola de entrenamiento de hasta 50 unidades con lotes de 1, 5, 10, 25 o 50 por toque (botón «Lote»), y pantalla de victoria o derrota.
- **Gráficos realistas**: texturas PBR CC0 (Poly Haven, ver `assets/CREDITOS.md`) en terreno, edificios y unidades,
  cielo HDRI, agua con olas y espuma, sombras suaves, **ciclo de día y noche** de 10 minutos (con farolas y antorchas
  encendidas de noche), **clima** variable (lluvia, nubes con sombra y niebla matinal) y viento en hierba y árboles.
  La neblina y la lluvia nunca tapan la zona jugable (solo el anillo exterior y el horizonte). Las unidades militares
  llevan un disco del color de su equipo en el suelo y se ven un 35 % más grandes.
  **Ajustes** en el menú principal y en el de pausa: «Calidad: Baja/Media/Alta» (un botón que cicla; se aplica al instante y se
  guarda; Alta en PC y Media en Android por defecto; Media es la opción barata para el móvil: nítida pero con pocas
  sombras y efectos), «FPS: 30 (ahorro) / 60» (30 por defecto en Android: menos batería y calor) y «Vibración: Sí/No»
  (vibra al explotar en el móvil).
  Funciona con Vulkan (Forward+ y Mobile); con `--rendering-driver opengl3` se ve algo más sencillo, sin SSAO ni SDFGI.

## Estructura

```
project.godot          Configuración (horizontal, táctil; Forward+ en PC y Mobile en Android)
scenes/main.tscn       Escena principal
scripts/data.gd        Balance: épocas, unidades, edificios, costes y bonificaciones
scripts/world.gd       Mapa, economía, épocas y búsquedas espaciales
scripts/unit.gd        Unidades (movimiento, recolección, construcción, combate)
scripts/building.gd    Edificios (construcción, entrenamiento, defensa)
scripts/ai.gd          IA del enemigo
scripts/player_controller.gd  Controles táctiles y de ratón
scripts/hud.gd         Interfaz, minimapa y menús
scripts/fog.gd         Niebla de guerra (lógica y textura para el shader del terreno)
scripts/coords.gd      Conversión píxeles lógicos 2D <-> metros 3D y altura del terreno
scripts/rts_camera.gd  Cámara RTS 3D (zoom, giro, proyecciones)
scripts/view/          Presentación 3D: terreno, modelos, shaders PBR, overlay de barras de vida (ver docs/ARQUITECTURA.md)
scripts/fx/            Ciclo de día y noche, clima y luces nocturnas (Atmosphere, NightLamp)
scripts/settings/      Ajustes gráficos persistentes (GraphicsSettings)
assets/                Texturas PBR y HDRI CC0 (assets/CREDITOS.md)
scripts/sfx.gd         Efectos de sonido y música sintetizados
scripts/campaign/      Campaña: datos (chapters.gd), gestor de objetivos y enemigo (campaign.gd),
                       interfaz de historia y objetivos (campaign_ui.gd), efectos del último capítulo (chapter_fx.gd)
                       y cinemática final (finale.gd)
.github/workflows/build.yml   Prueba automática y exportación a Android, Windows y Linux
```

Para editarlo en tu ordenador: instala Godot 4.8 y abre `project.godot`.
`godot --headless -- --autotest` juega una partida IA contra IA acelerada para comprobar que todo funciona.

### Modos de prueba

```bash
godot --headless --editor --quit                              # importar y comprobar la sintaxis
godot --headless -- --autotest                                # partida libre IA contra IA (imprime AUTOTEST OK)
godot --headless -- --autotest-ffa=3                          # partida libre de 3 (o 4) equipos, todo IA (AUTOTEST OK)
godot --headless -- --autotest-mp[=3]                         # multijugador local: anfitrión + 1 (o 2) invitados (AUTOTEST MP OK)
xvfb-run -a godot --rendering-driver vulkan --rendering-method mobile -- --lobby-test --screenshot=/tmp/x.png   # pantallas del multijugador (LOBBY TEST OK)
godot --headless -- --autotest-campaign                       # recorre los 10 capítulos acelerados, la cinemática hasta V2
                                                              # y una derrota aislada (imprime CAMPAIGN AUTOTEST OK;
                                                              # no escribe en user://campana.cfg)
godot -- --hour=18 --weather=rain                              # fija la hora (0-24) y el clima (clear, cloudy, rain, mist)
godot -- --finale                                             # cinemática final con una distribución fija
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -- --screenshot=/tmp/x.png --teams=4
                                                              # capturas de un mapa de 4 equipos: _ffa_mapa, _ffa_centro, _ffa_base0..3
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -- --finale --screenshot=/tmp/fin.png
                                                              # capturas: _despegue, _destello, _onda, _ceniza, _estelas, _v2
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -- --campaign-shot=/tmp/cap.png
                                                              # capturas de una diapositiva y del panel de objetivos
```

## Próximos pasos posibles

Guardar partida, héroes, mejoras tecnológicas y murallas.
