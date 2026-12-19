# Arquitectura técnica — Raíces de Aldar

RTS en **Godot 4.3** (GDScript) para Android y PC. Todo se genera por código: no hay recursos de pago ni ficheros de modelos o de audio.

## 1. Principio: simulación en 2D, presentación en 3D
Es el patrón clásico de los RTS: la lógica vive en un plano lógico 2D y la escena 3D solo la representa.

- **Simulación (sin cambios de reglas):** `World`, `Unit`, `Building`, `ResourceNode`, `Projectile` y `Fog` siguen siendo nodos lógicos con `position: Vector2` en píxeles lógicos (mapa de 3200 × 3200). La IA, el combate, la economía y las búsquedas espaciales no cambian.
- El `World` (Node2D) y sus hijos **no se dibujan**: `World.visible = false` y ninguna entidad tiene `_draw()`. Así no hay coste de dibujo 2D, pero `_process` sigue ejecutándose.
- **Presentación 3D:** cada entidad lógica tiene una vista 3D (`EntityView3D`) bajo `View3D`. La vista lee el estado de la entidad en cada fotograma y nunca lo modifica.

### Conversión de coordenadas (`scripts/coords.gd`, `class_name Coords`, solo `static`)
- `const PX_PER_M := 16.0` → el mapa mide 200 × 200 m.
- `to3(p: Vector2, y := 0.0) -> Vector3` = `Vector3(p.x / PX_PER_M, y, p.y / PX_PER_M)`.
- `to2(v: Vector3) -> Vector2` = `Vector2(v.x, v.z) * PX_PER_M`.
- `ground_height(p: Vector2) -> float`: altura del terreno en ese punto (determinista, a partir de un ruido con semilla fija). Lo usan las vistas y el raycast. El terreno es **casi llano en la zona jugable** (relieve suave de ±0,6 m), así la lógica no cambia. Las colinas y montañas altas van solo en un anillo decorativo fuera de `MAP_SIZE`.

## 2. Escena

```
Main (Node)                         main.gd: orquesta y lleva el modo autotest/captura
├─ World (Node2D, invisible)        simulación
├─ View3D (Node3D)                  presentación
│  ├─ WorldEnvironment              cielo procedural, niebla de distancia, glow, tonemap filmic
│  ├─ DirectionalLight3D            sol con sombras
│  ├─ Terrain (MeshInstance3D)      malla en rejilla con colores por vértice + shader de niebla de guerra
│  ├─ Water (MeshInstance3D)        agua animada fuera del área jugable
│  ├─ Entities (Node3D)             una EntityView3D por entidad
│  └─ RtsCamera (Node3D + Camera3D) cámara RTS
├─ Controller (Node)                entrada (táctil y ratón)
├─ Overlay (CanvasLayer, capa 1)    barras de vida, recuadro de selección y textos flotantes en espacio de pantalla
├─ Hud (CanvasLayer, capa 10)       interfaz existente
└─ Sfx (Node)
```

## 3. Cámara (`scripts/rts_camera.gd`, `class_name RtsCamera`)
Sustituye a `Camera2D` en todo el código. Su API trabaja en coordenadas lógicas, para que el código que la usa cambie poco:
- `var focus: Vector2`: punto lógico al que mira. `var zoom: float` en [0,35, 2,2]; un valor mayor acerca la cámara, como antes. `var yaw: float`: giro.
- Inclinación de 55° y distancia `lerp(140, 22, t)` m, con `t` según el zoom. El movimiento se suaviza.
- `screen_to_world(screen: Vector2) -> Vector2`: lanza un rayo y lo corta con el terreno (plano y = 0 corregido con `ground_height`).
- `world_to_screen(p: Vector2, y := 0.0) -> Vector2` y `is_on_screen(p) -> bool`.
- `visible_world_rect() -> Rect2`: rectángulo que envuelve el trapecio de visión (para el minimapa y la selección en pantalla).
- `clamp_to_map()`.
- Gestos: arrastrar con un dedo desplaza, pellizcar hace zoom y girar con dos dedos cambia el `yaw`. En PC, la rueda hace zoom, Q/E giran y WASD o el botón central desplazan.

## 4. Vistas (`scripts/view/`)
- `entity_view_3d.gd` (`class_name EntityView3D`, extends Node3D): `bind(entity)`. En cada fotograma copia la posición, la orientación, la visibilidad (`entity.visible`, que la niebla ya gestiona) y el destello al recibir daño. Cuando la entidad deja de ser válida, hace una animación de muerte (se hunde y se desvanece en 1 s) y se libera.
- `unit_model.gd`: modelo por `kind`, `epoch_tier` y equipo. Las **personas** son personajes CC0 con esqueleto (`scripts/view/characters/`): `CharacterLibrary` elige modelo, casco, arma y adornos por unidad, hornea una malla por tipo con casco y arma procedurales y la cachea (más una versión ligera para lejos); los cuerpos son modelos MakeHuman/MPFB (`assets/characters/mh/`, regenerables con `tools/characters/`, rig `game_engine` de 23 huesos, animaciones compartidas en `anims.glb` retargeteadas del Quaternius UAL) y el color del equipo tiñe la prenda superior por máscara en `character.gdshader` (un `ShaderMaterial` por modelo, época y equipo); `CharacterActor` anima con un `AnimationPlayer` en modo manual (cada fotograma de cerca, 10 Hz a media distancia, 4 Hz lejos y nada fuera de pantalla; mezcla de 0,2 s; reposo, andar/correr a la velocidad de la unidad, ataque, trabajo y muerte) y `HorseActor` monta a los jinetes. Vehículos y asedio siguen siendo primitivas (`BoxMesh`, `CylinderMesh`, `SphereMesh`...) con animación procedural.
- `building_model.gd`: modelo por tipo y época (piedra, estuco, ladrillo, hormigón), estado «en obras» con andamios y altura según `progress`, y bandera del equipo.
- `resource_model.gd`: árboles con variantes, bayas, rocas, oro y granjas con surcos. Se encogen según la cantidad que queda.
- `projectile_view.gd` y `fx_view.gd`: proyectiles por época y marcadores de orden como anillos en el suelo.
- **Río y barcos (vista).** `View3D.on_game_started()` reconstruye el terreno y la hierba (el relieve depende del río, que `World.start` copia a `Coords.set_water`): el fondo baja bajo `WATER_Y`, la orilla lleva arena (UV2.y y color de vértice) y la hierba no crece bajo el agua. Fuera del mapa, `Coords._sink_water_out` baja el anillo de colinas a lo largo de la prolongación del río (el agua del punto más cercano del borde), así las esquinas NO y SE desembocan en el mar exterior sin escalón. `Coords.surface_height` (terreno o agua, la mayor) la usan la cámara, los proyectiles y los marcadores. El agua (`water_shader`) aplica la niebla de guerra (sin explorar: negra y mate) y la espuma solo en la orilla (el vado no espuma); su prioridad de render es -10 para que estelas, ondas y discos se pinten encima.
- `ship_model.gd` (`ShipModel`): un modelo procedural por barco (casco por secciones con `_loft`, velas en malla aparte, remos y torretas como nodos hijos; mallas cacheadas por tipo y equipo, claves `ushw:` madera = dominio 4 de `MeshUtil`, `ushm:` acero = dominio 3, `ushs:` velas). `EntityView3D` pone los barcos en `WATER_Y` (escala 1, sin la ampliación de las tropas), con disco y anillo elípticos y hundimiento con escora al morir. El `Rig` balancea el casco, boga los remos, gira las torretas, enciende los destellos (andanada por el costado que mira al objetivo) y dibuja la estela (`water_fx_shader`, modo 1; un quad compartido). Las unidades de tierra en el vado llevan ondas (modo 0) y los bancos de peces una mancha con burbujas, peces que giran bajo la superficie y un pez que salta (modo 2, `ResourceModel`). El Puerto (`BuildingModel._b_puerto`) es un almacén con muelle sobre pilotes que la vista gira hacia el agua más cercana (`port_yaw`).
- El minimapa dibuja el río (profundo y vado en dos tonos), los peces y los barcos (rombos).
- La selección es un anillo plano en el suelo. Las barras de vida se dibujan en `Overlay` proyectando con `world_to_screen`.

**Movimiento** (simulación): los árboles vivos son obstáculos (`World.TRUNK_R`, rejilla `tree_grid` de 64 px). `Pathfinder` (`scripts/pathfinder.gd`) mantiene un `AStarGrid2D` de celdas de 16 px con contadores de bloqueo por troncos y edificios, actualizado solo en las celdas afectadas al nacer o morir un árbol o un edificio. La unidad va recta si el tramo está libre y pide ruta si no (cola de como mucho 6 A* por frame y 4 ms, caché de 1 s para grupos, recálculo si el destino se mueve o si se atasca). `avoid_buildings`, `push_out_of_trees` y `_separate` quedan como capa local.

**Agua y guerra naval** (simulación). El río Aldar cruza el mapa en diagonal, del noroeste al sudeste, y separa las dos orillas: Aren al sudoeste y los Kharos al nordeste. Es la crecida de la historia.
- **Máscara** `World.water` (`PackedByteArray`, celdas de `World.WATER_CELL` = 32 px): 0 tierra, 1 vado (agua somera) y 2 agua profunda. La genera `_generate_water()` antes que el resto del mapa y es simétrica respecto al centro (`p -> MAP_SIZE - p`), igual que los recursos. La forma:
  - El cauce, de unos 300 px de ancho, va con meandros suaves.
  - En el centro hay una isla de tierra (radio ~130 px, donde va el Santuario del capítulo 7) rodeada de vado.
  - Dos vados más cruzan el río a un tercio y a dos tercios de su recorrido.
  - Cada base tiene una bahía que sale del río y acaba a 430-520 px de su Centro Urbano.
  - Las bases, las minas y los bosques quedan siempre en tierra.
- **API:** `World.water_at(p) -> int`, `is_land(p)`, `is_deep(p)`, `nearest_land(p)`, `nearest_water(p)`, `find_dock_spot(t, near) -> Vector2` (`Vector2.INF` si no hay) y `has_water() -> bool`. `Coords.set_water(mask, cell, w)` copia la máscara para el relieve: `ground_height` baja el fondo en el agua (vado ~0,6 m y profundo ~3 m bajo `WATER_Y`) con orillas suaves.
- **Rutas:** las rejillas `nav` y `nav_big` bloquean el agua profunda; el vado se puede cruzar, pero a pie se va al 60 % de la velocidad. `nav_sea` (margen 16) solo deja pasar el agua profunda y los vados. Ninguna unidad de tierra puede entrar en agua profunda y ningún barco puede salir a tierra: `_step_to` lo impide, y si una orden apunta al otro medio la unidad va al punto más cercano de su medio.
- **Barcos:** `Unit.is_ship` se cumple en las clases `naval` (de guerra) y `fishing` (pesquero). Se entrenan en el **Puerto**, un edificio de la orilla con radio 34 que cuesta 150 de madera (época 0) y sirve de punto de entrega de la comida. El Puerto se coloca en tierra con agua profunda a menos de radio + 24 px, y los barcos nacen en el agua más cercana.
- **Pesca:** bancos de peces (`ResourceNode` `food` con `is_fish`, 300 de comida) en el agua profunda. Solo los pescan los pesqueros, que los llevan al Puerto. Los aldeanos nunca los eligen.
- **Combate:**
  - Las unidades cuerpo a cuerpo de tierra no atacan barcos.
  - Las de distancia de tierra, las torres y el Centro Urbano disparan a los barcos que estén a su alcance, pero no los persiguen.
  - Los barcos atacan a lo que tengan a su alcance desde el agua.
  - El submarino solo ataca barcos y solo lo pueden atacar barcos. Además, el enemigo no lo ve salvo a 160 px de uno de sus barcos, torres o puertos (lo resuelve `Fog`).
- **Flota por época:**

| Época | Barco | Papel |
|---|---|---|
| Todas | Pesquero | Pesca |
| Piedra | Piragua | Lanzas, barata |
| Bronce | Trirreme | Flechas |
| Media | Galera | Arqueros, más vida |
| Pólvora | Galeón | Cañones, bombardea la costa |
| Industrial | Fragata | Cañones de vapor |
| Moderna | Destructor | Rápido, x2 contra submarinos |
| Moderna | Submarino | Torpedos, sigiloso |
| Atómica | Crucero | Misiles de largo alcance contra edificios |

- **Mapa de 3 y 4 equipos** (partida libre y multijugador; con 2 equipos se conserva el río diagonal, y la campaña siempre usa ese mapa). `World.start(diff, seed, era, lock_era, team_count, ai_teams)`. Mismo tamaño (3200 × 3200): las bases (`ffa_base(i)`) van en un círculo alrededor del centro (radio 1130 px con 3 equipos y 1400 con 4; el equipo 0 al sudoeste y los demás en el sentido de las agujas del reloj en pantalla). El río Aldar sale de la isla central en un **brazo por cada par de bases vecinas** (hasta el mar exterior, con meandros, vado a 900 px del centro y ensanchamiento en la isla) y una **bahía** va del centro a 540 px de cada base. Todo tiene simetría rotacional de orden N: los recursos de cada base salen de la misma semilla con los desplazamientos aleatorios girados (`_gen_rot`), y los bosques, zonas intermedias, comida y peces (`_spawn_fish_ffa`) se generan en el sector de la base 0 y se copian girados a los demás. `river_center(t)` devuelve un punto del brazo 0. El autotest comprueba que hay ruta por tierra entre todos los Centros Urbanos y por agua entre todos los puertos posibles.
- **Equipos.** `GameData.NEUTRAL = 99` (el Santuario de la campaña) ya no choca con los equipos reales (0 a `MAX_TEAMS - 1`); `GameData.team_color(t)` da el color (azul, rojo, verde, amarillo; neutral para cualquier otro índice) y `team_color_name(t)` su nombre para los mensajes. Todos los arrays por equipo del `World` (`teams`, `stats`, `pop_count`, `cap_cache`, `gathered_res`, `ships_lost`, `warships_*`, `eliminated`) tienen el tamaño `team_count`.
- **Eliminación y victoria** (`World._eliminate`): un equipo queda eliminado al perder su Centro Urbano (la regla de siempre); sus restos se retiran. Gana el último en pie (`winner_team`). En solitario, si cae el jugador la partida termina en derrota; en red, el eliminado recibe `team_eliminated`, su niebla queda congelada (`Fog.spectator`: ve en directo solo lo ya explorado) y puede seguir mirando o salir (`Hud.show_eliminated`); la partida termina cuando queda un equipo o ningún humano. `watch_mode` (pruebas todo IA) solo termina con un superviviente. Las bajas se atribuyen al último atacante (`Entity.killer_team`).
- **IA:** con más de 2 equipos elige como rival (`enemy_team`) al equipo vivo cuyo Centro Urbano está más cerca, penalizando al que tiene más ejército y edificios, y revisa la elección cada 20 s o cuando su rival es eliminado; las oleadas y la flota apuntan a ese equipo. Con 2 equipos el rival es siempre el otro. Levanta un Puerto en su bahía y mantiene entre 2 y 5 pesqueros. Además mantiene una flota del mejor barco de su época; cuando reúne 4 barcos ataca barcos, puertos y edificios de la costa enemiga, y defiende su puerto.

## 5. Niebla de guerra en 3D
`Fog` conserva su lógica (`explored` y `seen`) y su `ImageTexture`, pero deja de ser un `Sprite2D` y pasa a extender `Node`. El shader del terreno recibe esa textura como uniform: oscurece lo explorado y tapa lo no explorado. Las vistas enemigas siguen la visibilidad que ya calcula `Fog`.

## 6. Interfaz y controles
- `Hud` mantiene su estructura y solo cambia `Camera2D` por `RtsCamera`. El minimapa dibuja el área visible.
- `PlayerController` usa `cam.screen_to_world()` y `cam.world_to_screen()`. La vista previa al colocar un edificio es un modelo 3D translúcido, verde o rojo. El recuadro de selección se dibuja en `Overlay`.
- `Sfx`: el sonido posicional usa `cam.focus`.

## 7. Renderizado, calidad y rendimiento
**Renderizador.** `forward_plus` en escritorio y `mobile` en Android (`project.godot`), con `import_etc2_astc` activo para exportar texturas a Android. Todo funciona también con `--rendering-driver opengl3` (compatibilidad), que degrada sin errores (sin SSAO, SSIL, SDFGI ni niebla volumétrica). En Godot 4.3 no existe un ajuste de recurso a OpenGL cuando falta Vulkan (solo `fallback_to_vulkan` y `fallback_to_d3d12` en el sentido contrario), así que un móvil sin Vulkan necesitaría un APK con `gl_compatibility`.

**Calidad** (`scripts/settings/graphics.gd`, `GraphicsSettings`, estático, persistido en `user://ajustes.cfg`): 0 Baja, 1 Media, 2 Alta (por defecto Alta en PC y Media en Android). Además hay un tope de FPS (`set_fps(30|60)`, 30 por defecto en móvil y 60 en PC; en headless y en las pruebas automáticas no hay tope). `GraphicsSettings.apply(view3d)` ajusta el tope de FPS, sombras (atlas, filtro y modo; la distancia la fija `View3D` cada 0,25 s según la cámara: solo cubre lo que se ve), SSAO, SSIL, SDFGI (solo Alta, Forward+ y con GPU real), niebla volumétrica, glow (solo Alta, no en móvil), MSAA o FXAA, escala 3D, densidad de hierba, partículas, luces nocturnas, resolución de las texturas y el modo de los shaders. Para los ajustes del HUD: `set_quality(q, view3d)`, `set_fps(v)`, `set_vibration(on)`, `get_quality()`, `get_fps()`, `is_vibration()`, `vibrate(ms)`.

| | Baja | Media (barata, móvil) | Alta |
|---|---|---|---|
| Sombras | 1024, 1 división, filtro duro | 2048, 1 división | 4096, 4 cascadas |
| Efectos | sin SSAO, SSIL, SDFGI, volumétrica ni glow | igual | SSAO, SSIL, SDFGI y volumétrica (Forward+ de escritorio), glow |
| Antialiasing | FXAA | MSAA 2x | MSAA 4x |
| Escala 3D | 0,75 con FSR | 1,0 | 1,0 |
| Objetos (`pbr_object`) | solo color por vértice | 1 lectura de textura | triplanar con normales |
| Terreno | 1 lectura (capa dominante) | albedo a una escala | completo |
| Hierba / luces / lluvia | 20 % / 2 / 150 | 40 % / 4 / 350 | 100 % / 12 / 700 |

Texturas con mipmaps y anisotropía 4x (`project.godot` + `filter_linear_mipmap_anisotropic`). La hierba solo se dibuja con la cámara cerca (Baja y Media).

**Materiales.**
- Los modelos son procedurales con color por vértice. `MeshUtil.part` además escribe en UV la capa de textura (`UV.x` = capa + 1; se deduce del color y del dominio: edificio, unidad, recurso o vehículo; `BuildingModel.palette` registra pistas por estilo con `MeshUtil.hint`), la densidad (`UV.y`), el peso del viento (`UV2.x`) y el factor metálico (`UV2.y`).
- `Materials.vertex()` es un único `ShaderMaterial` (`pbr_object.gdshader`) compartido por todas las mallas: proyección triplanar en espacio de objeto con tres `Texture2DArray` (albedo, normal y rugosidad; 11 capas: madera, piedra, ladrillo, estuco, tejas, hormigón, metal, tela, cuero, corteza y roca). El albedo es color de vértice por detalle de la textura normalizado a su media, así que la paleta de época y el tinte del equipo se conservan. Si cambian los albedo de `assets/textures`, hay que recalcular los colores medios (`LAYER_AVG` y `T_AVG` en los shaders).
- Terreno (`terrain_shader.gdshader`): hierba, tierra, roca y arena mezcladas por pendiente, altura, ruido y las máscaras de tierra pisada y de orilla (UV2 de la malla), con dos escalas giradas para evitar la repetición, orilla mojada y la niebla de guerra (`fog_common.gdshaderinc`). Agua (`water_shader.gdshader`): normales procedurales a dos escalas, profundidad, fresnel con el cielo actual, reflejo del entorno y espuma.
- Texturas y HDRI CC0 de Poly Haven: ver `assets/CREDITOS.md` (tope de 40 MB en `assets/`).

**Cielo, día y clima** (`scripts/fx/atmosphere.gd`, `Atmosphere`, hijo de `View3D`). El cielo visible es una cúpula con el HDRI (`sky_dome.gdshader`: tinte, brillo, sol, luna y estrellas); el `ProceduralSkyMaterial` del entorno se conserva para la luz ambiente y los reflejos (y porque la campaña lo anima). Ciclo de 10 minutos por día: el sol y la luna giran, amanecer y atardecer cálidos y noche azulada legible. Clima aleatorio con transiciones suaves: despejado, nublado, lluvia (partículas alrededor de la cámara, suelo mojado) y niebla matinal; las nubes proyectan sombras móviles en los shaders. Variables globales de shader (`project.godot`): `g_wet`, `g_cloud`, `g_wind`, `g_night`, `g_fog` (color y cantidad máxima de neblina) y `g_fog_range` (distancias de inicio y de máximo). Viento en hierba y árboles por shader de vértice. **Neblina**: el entorno no aplica niebla; todos los shaders (terreno, agua, hierba y objetos) usan `wx_fog_amount` (`weather_common.gdshaderinc`), que empieza 110 m por detrás del punto que mira la cámara. Así el mapa jugable se ve nítido con cualquier clima y la bruma, la lluvia y la niebla matinal solo espesan el anillo exterior y el horizonte. La niebla de guerra (`fog_common.gdshaderinc`) usa una sola lectura de la textura y umbrales estrechos: borde nítido y oscuro. De noche, `NightLamp` (farolas y antorchas de los edificios) brilla por emisión y `Atmosphere` enciende como mucho 12 `OmniLight3D` (2, 4 y 12 según la calidad) en las más cercanas a la cámara.
- API de `View3D`: `set_time_of_day(h)` (0-24), `set_weather(kind, instant)` (`clear`, `cloudy`, `rain`, `mist`, `auto`), `freeze_cycle(bool)` y `set_quality(q)`. Si otro código cambia por su cuenta el color o la energía del sol (tweens de la campaña), el ciclo se rinde y no escribe más en el sol ni en el entorno. En `--autotest*` y `--finale` el ciclo y el clima arrancan congelados. Para capturas: `-- --hour=18 --weather=rain`.
- Vibración: `FxView.explosion` llama a `GraphicsSettings.vibrate` (más fuerte cerca de la cámara).

**Rendimiento (móvil).** Mallas y materiales cacheados (un solo material PBR para todo), sombras solo del sol, `MultiMesh` para la vegetación, luces nocturnas limitadas, partículas a 30 Hz y nada creado por fotograma. La atmósfera y el ciclo se actualizan a 4-5 Hz; el alcance de las sombras y la hierba, a 4 Hz. `EntityView3D` no recalcula la altura del suelo si la entidad no se ha movido. Objetivo: 30 FPS estables (el móvil no se calienta) con 150 unidades; 60 FPS opcionales.

**Visibilidad de las tropas.** La vista escala las unidades ×1,35 (`EntityView3D.UNIT_VIS_SCALE`; la simulación no cambia) y dibuja bajo cada unidad que no sea aldeano un disco del color del equipo (`team_disc.gdshader`; una malla compartida y un material por equipo y estado de selección). Las barras de vida del `Overlay` llevan marco y pasan de verde a rojo.

## 8. Verificación
- `godot --headless --editor --quit`: importa y comprueba la sintaxis.
- `godot --headless -- --autotest`: partida IA contra IA acelerada. Tiene que acabar con `AUTOTEST OK` y sin `SCRIPT ERROR` ni `Invalid ...`. Las vistas 3D también se crean en headless, así que también se prueban. `--autotest-ffa=3` y `--autotest-ffa=4`: lo mismo con 3 y 4 equipos todo IA (1500 s de juego acelerado como máximo; imprime el estado de cada equipo y la misma comprobación de agua, rutas y violaciones de medio entre todos los equipos). `--teams=N` en el modo captura genera `_ffa_mapa`, `_ffa_centro` y `_ffa_baseN`.
- `xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -- --screenshot=/ruta/captura.png`: genera capturas para revisarlas visualmente (además de `_vehiculos`, `_mapa` y `_pausa`: `_naval`, `_naval_cerca`, `_rio` y `_esquina`; la semilla es fija y se puede añadir `--hour=22`). Con Vulkan por software (lavapipe): `source /opt/lavapipe/use-lavapipe.sh` no sirve como script de shell (es para Chromium); basta exportar `VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json` y usar `--rendering-driver vulkan`.

## 8b. Multijugador: por internet (servidor de relevo), en red local o por VPN
**Modelo: anfitrión con autoridad e instantáneas interpoladas** (no lockstep). El anfitrión ejecuta la única simulación; los invitados solo dibujan y mandan órdenes. Por qué:
- El lockstep exige una simulación bit a bit determinista entre ARM y x86, y GDScript con `float`, `sin` o `randf` no lo garantiza.
- Con anfitrión no hay desincronizaciones posibles, y Rust no hace falta. La simulación es la de siempre y Godot ya trae ENet.
- En una LAN o en una VPN (20-60 ms) la latencia es imperceptible en un RTS: la orden llega al anfitrión en medio RTT y el invitado ve al instante el marcador y el sonido de la orden.
- Coste de red: del orden de 5-15 KB/s por invitado con 50-100 unidades (objetivo < 40 KB/s con 200).

**Partida.** De 2 a 4 jugadores (`max_players`, lo elige el anfitrión). Equipos por orden de llegada: anfitrión 0, invitados 1 a 3. Sala de espera: el anfitrión empieza cuando quiere (`begin_game`) con los invitados que haya. El anfitrión elige época, semilla y reglas. Parámetros de la partida (`params`, de `NetSession.begin_game` y de la partida libre): `{era, lock_era, seed, team_count (2 a 4), ai_teams, difficulty}`; `NetSession.normalize_params` los completa (al menos tantos equipos como humanos; todos los huecos sin humano van con IA y salen en `ai_teams`) y el invitado los sanea en `rpc_start`. `main.gd` crea el mundo con ellos (`start_free_game(params)` en solitario: jugador en el equipo 0 e IA en el resto; en red, el anfitrión crea una `EnemyAI` por cada equipo de `ai_teams` y el invitado una réplica de `team_count` equipos). `NetSession` y la réplica no asumen 2 equipos (todo va en arrays por equipo, tamaño `world.teams.size()`). Eventos de fin: `EV_ELIM` (un equipo eliminado, la partida sigue) y `EV_END` (ganador, 255 = nadie).

**Red.**
- Transporte: `ENetMultiplayerPeer`, puerto UDP 7777. `NetSession.host(port, max_players)` / `join(ip, pin, port)`.
- Interfaz (`lobby_ui.gd`, capa propia entre el HUD y la campaña): pantallas Multijugador, Crear partida, Unirse y sala de espera; indicador de conexión y nombres en partida. El nombre (16 caracteres saneados, `NetSession.clean_name`) viaja como cuarto campo del saludo de autenticación; el anfitrión reparte la lista de la sala con `rpc_roster` (`get_roster()`, señal `roster_changed`). Parámetros de `begin_game`: `{era, lock_era, seed, team_count, ai_teams, difficulty}`. Prueba: `-- --lobby-test` (capturas + segundo proceso invitado que entra por la propia interfaz).
- Descubrimiento (`lan_discovery.gd`): anuncio UDP por difusión en el puerto 7778 cada segundo (sin el PIN). Funciona en LAN y en OpenVPN en modo `tap`. Con OpenVPN en modo `tun` se escribe la IP del anfitrión (`NetSession.local_ips()` muestra las suyas, incluida la `10.8.x.x`).

**Seguridad** (que no se nos meta nadie):
- **PIN con reto-respuesta**: al crear la sala el anfitrión genera un PIN aleatorio de 4 dígitos (`Crypto`) que muestra en pantalla. La autenticación va en la capa de `SceneMultiplayer` (`auth_callback`, `auth_timeout` de 5 s). El anfitrión envía un nonce aleatorio de 16 bytes (de un solo uso) y el invitado responde `MDI2|versión|nombre|HMAC-SHA256(PIN, nonce)` (`HMACContext`): **el PIN nunca viaja por la red**, así que un anuncio falso de partida o un espía no lo obtiene (si captura nonce y respuesta podría probar los 10 000 PIN sin conexión; el tráfico de la partida va sin cifrar: confiar en la LAN o la VPN). Hasta validarlo no se procesa ninguna RPC de ese peer. Versión o PIN distintos, o respuesta que no llega a tiempo: se rechaza con motivo y se desconecta.
- **Fuerza bruta**: 5 fallos desde una IP la bloquean durante la sesión; **20 fallos en la sala** (de cualquier IP) generan un PIN nuevo, que se muestra en la pantalla del anfitrión con el aviso «Alguien ha intentado entrar con códigos erróneos; código nuevo: …» (señal `pin_changed`; los ya conectados no se ven afectados).
- **Solo LAN y VPN**: `_on_authenticating` rechaza las IPs que no sean loopback, privadas IPv4 (10/8, 172.16/12, 192.168/16), CGNAT 100.64/10 (algunas VPN), enlace local (169.254/16, fe80::/10) o ULA IPv6 (fc00::/7); una IP pública o IPv6 global se rechaza sin llegar al reto. La lista «Partidas encontradas» muestra la IP de cada anuncio para contrastarla con la del anfitrión. `server_relay = false`: los invitados no se hablan entre sí.
- **Aforo**: `max_clients = max_players - 1`; con la sala llena o la partida empezada se rechaza toda conexión nueva (`refuse_new_connections` y comprobación en la autenticación).
- **Nada de objetos ni código**: `allow_object_decoding = false`; las RPC llevan solo tipos simples (enteros, cadenas acotadas, `PackedByteArray`, `Dictionary` saneado). Los `kind` se comprueban contra `GameData` y los `net_id` contra la tabla y el equipo del remitente. Nunca se usa nada de la red como ruta, método o script. El invitado acota el equipo asignado a `team_count - 1` y la réplica valida los bytes de equipo y de tipo contra `teams.size()` y las tablas de tipos.
- **Autoridad**: las RPC de estado (instantáneas, eventos, inicio) solo se aceptan si vienen del anfitrión (`get_remote_sender_id() == 1`); el anfitrión nunca acepta estado del invitado, solo `Commands`. `Commands.clean` reconstruye cada orden con claves, tipos y rangos conocidos. `Commands.execute` (en el anfitrión): rechaza todo lo de un equipo eliminado; ignora las órdenes sobre entidades de otro equipo que el equipo que ordena no **conoce** (`NetSession.guest_knows`: unidades vistas, edificios y recursos recordados); `gather` exige recurso no-granja o granja propia.
- **Límites**: ~30 órdenes por segundo y peer (ráfaga de 100) y 64 órdenes por paquete (cada orden: como mucho 400 ids, 12 claves, `kind` de 32 caracteres, posición finita); el exceso se descarta. Los paquetes de estado hacia el invitado se limitan a 400 KB. Un paquete malformado o con demasiadas órdenes cuenta como falta y a las 5 se desconecta al peer (se deja de procesar el paquete).
- **Sin hacer trampas (niebla)**: el anfitrión calcula la niebla de cada equipo remoto (`Fog` con `compute_only`) y a cada invitado solo le envía lo que su equipo ve **ahora**: unidades visibles (más 2 s de margen para evitar parpadeos), edificios y granjas ajenos solo cuando los ve (no basta con haber explorado la zona), los recursos del mapa (árboles, minas, peces) y los recursos y población de su propio equipo. Lo ajeno que deja de ver queda «recordado» tal como estaba (niebla clásica): de un edificio ajeno **nunca** se envía la cola, el entrenamiento ni el punto de reunión (solo los propios); PV, progreso y estado de construcción, y las cantidades de los recursos, solo se actualizan mientras se ven (si no, se congelan); su destrucción o agotamiento se comunica cuando el invitado vuelve a ver ese sitio (si murió sin verlo, desaparece en silencio). Los mensajes, sonidos, conversiones y proyectiles con posición se filtran con esa niebla. Las construcciones en zona no explorada se rechazan en el anfitrión. El `World` no reutiliza un `net_id` que algún invitado aún recuerde.
- **Jugador que se va**: la partida no termina para los demás. Si un invitado se desconecta, su equipo se quita de `remote_teams` (y su niebla remota) y lo toma una `EnemyAI` (señal `guest_dropped` hacia `main.gd`; aviso «X se ha desconectado; la IA toma su pueblo»). Si no queda ningún invitado y el anfitrión sigue en pie, la partida continúa en local contra la IA y se cierra el puerto; solo si el anfitrión ya estaba eliminado y no queda nadie, termina. El anfitrión eliminado ve «Salir (la partida terminará para todos)» con confirmación; un invitado eliminado sale sin más.
- **Eliminado**: sus recursos pasan a cero y `Commands.execute` rechaza sus órdenes. Queda de espectador: ve solo lo que ya tenía explorado (niebla congelada, sin abrir el mapa; lo explorado se ve en directo) y recibe las instantáneas a 2 Hz (`SPECTATOR_EVERY`); en solitario igual (`World.set_spectator`).
- **Equipos humanos**: al empezar se compactan (anfitrión 0, invitados 1..n-1 por orden de equipo; `compact_teams`) para que «Huecos vacíos: se quedan vacíos» se respete.
- **Puertos**: solo se abre mientras se crea o se juega la partida y se cierra a los 6 s del fin (o al salir, o si se queda sin invitados). Sin UPnP.

**Simulación en red** (`scripts/net/`):
- `net_id`: entero de 16 bits de cada entidad (único entre las vivas), asignado por el `World` del anfitrión al crearla (`World.by_net_id`).
- `Commands` (`commands.gd`): toda acción del jugador (`order`, `move`, `attack`, `gather`, `build`, `stop`, `place`, `train`, `cancel_last`, `cancel_all`, `rally`, `advance`) es un `Dictionary` que se emite con `Commands.issue(cmd)`.
  - En solitario y en el anfitrión se ejecuta en el acto (`Commands.execute`), como antes.
  - En el invitado viaja por RPC fiable al anfitrión (agrupadas por fotograma), que las sanea, limita y ejecuta si las entidades son de su equipo. Los fallos vuelven como mensaje. El invitado da el marcador y el sonido al instante.
  - `PlayerController`, `Hud` y la IA ya no llaman directamente a métodos de las entidades (la IA, cuando corre en un mundo réplica, emite sus órdenes por `Commands`).
- Eventos fiables (un paquete por tick y por invitado): nacer y morir (o entrar y salir de la visión) de entidades, proyectiles, mensajes, sonidos, conversiones y fin de partida.
- Instantáneas a 10 Hz (2 Hz para el eliminado), canal 1 sin fiabilidad pero ordenado: equipos, edificios (PV, progreso; cola y punto de reunión solo de los propios), unidades (posición cuantizada a 1/20 px, PV, estado, equipo, carga, `attack_anim`, objetivo si ataca) y cantidades de recursos. Solo lo que cambia (repetido 3 veces) y un refresco cada 2 s.
- Réplica (`replica.gd`): el invitado tiene un `World` con `replica = true`: no ejecuta lógica de unidades, edificios, proyectiles ni épocas (`Unit._process` solo interpola con un búfer de un intervalo, ~100 ms, y anima). Crea, actualiza y destruye entidades a partir de la red. La niebla se calcula en local con `local_team`. Las vistas no cambian, porque leen las mismas propiedades; la cámara, el HUD y el controlador usan `world.local_team`.
- Desconexión: aviso y vuelta al menú. La pausa se desactiva en multijugador. Pings cada segundo miden el RTT.
- Línea de órdenes: `-- --host [--players=N] [--era=N] [--port=N]` (muestra el PIN) y `-- --join=IP --pin=NNNN [--port=N]`.

**Prueba automática.** `-- --autotest-mp[=N]` (N = 2 a 4 jugadores) lanza el anfitrión y N procesos más (invitados e intrusos) en 127.0.0.1; ver `tools/mp_test.sh` y `scripts/net/mp_test.gd`. Todas las IA juegan (la de cada invitado solo por `Commands` y por la red), con un combate dirigido en la isla central. Al final el anfitrión congela su mundo, cada invitado envía su recuento de entidades y se compara con lo que ese equipo debe ver; se miden RTT y KB/s. Casos negativos que hacen fallar la prueba: filtro de IPs y cambio de PIN tras 20 fallos (pruebas directas), PIN incorrecto rechazado, segundo cliente con el PIN bueno sin poder entrar con la sala llena y la partida empezada (el intruso imprime `rechazado` o `sin respuesta`; si entrara, sale con error), órdenes sobre unidades ajenas ignoradas, órdenes sobre una unidad no conocida o una granja ajena ignoradas, orden mal formada contabilizada y ráfaga de órdenes limitada. Un aldeano de cada invitado se asoma a la base del anfitrión y se retira; el anfitrión construye entonces en esa zona explorada, y cada invitado debe recibir solo las unidades que ve, solo edificios y granjas ajenos que su niebla ha visto alguna vez (medido por separado con `NetSession.test_probe`), todos los que ve ahora y ninguna cola ni punto de reunión ajenos. Resultado: `AUTOTEST MP OK` o `AUTOTEST MP FALLO: motivo`.

**Pendiente.** Servidor dedicado (headless, sin jugador local, equipos por orden de llegada; `NetSession` ya guarda a los invitados por peer y la réplica no cambia), descubrimiento LAN y pantalla de sala (menú).

### Por internet: servidor de relevo
Los datos móviles y muchos routers (CGNAT) no aceptan conexiones entrantes, así que ni el anfitrión ni los invitados pueden ser alcanzados. Solución: un **relevo** al que todos se conectan hacia fuera. La simulación sigue siendo la del anfitrión; el relevo solo reenvía bytes. Protocolo exacto: `docs/RELEVO_PROTOCOLO.md`.

- **Transporte** (`NetSession.host_online` / `join_online`): `RelayPeer`, un `MultiplayerPeerExtension` sobre `WebSocketPeer` (`wss://` en producción; `ws://` solo en local). Para `SceneMultiplayer` el anfitrión es el peer 1; las RPC, el reto del PIN y las instantáneas no cambian respecto a la LAN. El modo LAN/VPN sigue usando `ENetMultiplayerPeer`. `RelayConfig` guarda la URL (vacía = sin juego por internet).
- **Protocolo** (`RelayProtocol`): `HELLO_HOST`, `HELLO_JOIN`, `ROOM`, `JOINED`, `ERROR` (motivo en español), `PEER_JOINED`, `PEER_LEFT`, `LOCK` / `UNLOCK`, `KICK` y `DATA` (carga opaca). Rutas: `/host` y `/join/<SALA>`.
- **Códigos de sala**: 6 caracteres que da el relevo más el PIN de 6 cifras del anfitrión: `K7P4QX-123456` (`NetSession.share_code()`). `RelayProtocol.parse_join_code` acepta mayúsculas o minúsculas, con guion, espacio o sin separador. Si cambia el PIN (`pin_changed`) cambia el código para compartir.
- **Seguridad**: el relevo **no interpreta el juego** ni conoce el PIN: la autenticación por reto-respuesta HMAC va de extremo a extremo entre anfitrión e invitado, igual que en LAN; el cifrado hasta el relevo es el TLS de `wss`. Límites (los del documento del protocolo): 500 salas, 2000 conexiones, 8 conexiones y 3 salas por IP, 20 uniones por minuto por IP, bloqueo de 10 min tras 10 códigos de sala erróneos, 64 KB de invitado a anfitrión y 512 KB de anfitrión a invitado por mensaje, 300 KB/s por conexión, `HELLO` en 5 s y cierre tras 5 faltas. El relevo de Cloudflare aplica estos límites reales: (a) por IP, antes de llegar a la sala, el binding de Rate Limiting de Workers (`LIMITE_IP`, 20 conexiones nuevas por minuto contando `/host` y `/join`; clave = IPv4 o prefijo /64 en IPv6; si se excede, `ERROR "Demasiados intentos; espera unos minutos"`, o 429 si no es WebSocket); (b) por sala: máx. 16 conexiones abiertas (`La sala está llena`), invitados máximos, `LOCK`, tamaños, ancho de banda (una cubeta por conexión de origen; la del anfitrión es `max` veces mayor; un `DATA` fiable que la exceda cierra la conexión con 1008, los no fiables se descartan), 10 mensajes de control por segundo como máximo (el exceso es falta), `HELLO` en 5 s, 5 faltas y 20 uniones por minuto. No implementa los límites globales (500 salas, 2000 conexiones) ni el bloqueo por códigos erróneos ni conexiones/salas simultáneas por IP: eso queda al plan gratuito y al límite por IP. La configuración de la sala y las marcas de uniones viven en el attachment del WebSocket del anfitrión (no se usa `storage`, para no gastar las escrituras diarias). El token de origen es un HMAC de la IPv4 o del /64
- **Interfaz** (`lobby_ui.gd`): selector «¿Dónde jugáis?» (Por internet / En la misma WiFi o VPN; la primera se deshabilita si `RelayConfig.available()` es falso). Por internet no hay IP ni lista de partidas: el anfitrión ve el código y el invitado escribe un único código.
- **Servidores**: producción en Cloudflare, plan gratuito (`server/cloudflare/`: Worker + Durable Object `Sala` con la API de hibernación de WebSocket; sin dependencias salvo `wrangler`, `npm run deploy`). Para pruebas, un relevo local en Godot (`scripts/net/relay_server.gd`). Guía para no técnicos: `docs/SERVIDOR.md`.
- **Prueba**: `-- --autotest-mp-online` arranca un relevo local y repite la prueba multijugador a través de él.

## 9. Evolución: núcleo en Rust (opcional, futuro)
Godot ya exporta a Linux, Windows, macOS, Android e iOS con el mismo GDScript; para iOS solo se necesita un Mac con Xcode y una cuenta de desarrollador de Apple. Rust **no** hace falta para la portabilidad.

Un núcleo en Rust compensa solo si:
- una medición demuestra que GDScript es el cuello de botella (cientos de unidades, búsqueda de caminos o IA pesadas en móviles), o
- la V2 necesita **multijugador sincronizado**, que exige una simulación determinista: en cada fotograma, mismas órdenes ⇒ mismo estado.

Cómo hacerlo:
- **godot-rust (gdext)** como GDExtension: una librería nativa por plataforma que Godot expone como clases. En iOS se enlaza como librería estática, con soporte menos maduro.
- **Migración por partes**, gracias a la separación de §1: primero las búsquedas espaciales y los caminos, después combate y economía, y por último la IA. La presentación 3D, el HUD y la campaña no cambian, porque solo leen el estado.
- Para el multijugador: aritmética de punto fijo, orden de iteración estable, PRNG con semilla dentro del estado y paso de simulación fijo.

Coste: una cadena de herramientas por plataforma (NDK para Android, Xcode para iOS) y CI más lento. Hay que decidirlo al empezar la V2.
