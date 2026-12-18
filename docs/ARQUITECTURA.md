# Arquitectura técnica — Mundo de Imperios 3D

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
- `unit_model.gd`: modelo low-poly por `kind`, `epoch_tier` y equipo, hecho con primitivas (`CapsuleMesh`, `BoxMesh`, `CylinderMesh`, `SphereMesh` y `PrismMesh`). Materiales compartidos mediante la caché `Materials`. Animación procedural: andar, atacar y trabajar.
- `building_model.gd`: modelo por tipo y época (piedra, estuco, ladrillo, hormigón), estado «en obras» con andamios y altura según `progress`, y bandera del equipo.
- `resource_model.gd`: árboles con variantes, bayas, rocas, oro y granjas con surcos. Se encogen según la cantidad que queda.
- `projectile_view.gd` y `fx_view.gd`: proyectiles por época y marcadores de orden como anillos en el suelo.
- La selección es un anillo plano en el suelo. Las barras de vida se dibujan en `Overlay` proyectando con `world_to_screen`.

## 5. Niebla de guerra en 3D
`Fog` conserva su lógica (`explored` y `seen`) y su `ImageTexture`, pero deja de ser un `Sprite2D` y pasa a extender `Node`. El shader del terreno recibe esa textura como uniform: oscurece lo explorado y tapa lo no explorado. Las vistas enemigas siguen la visibilidad que ya calcula `Fog`.

## 6. Interfaz y controles
- `Hud` mantiene su estructura y solo cambia `Camera2D` por `RtsCamera`. El minimapa dibuja el área visible.
- `PlayerController` usa `cam.screen_to_world()` y `cam.world_to_screen()`. La vista previa al colocar un edificio es un modelo 3D translúcido, verde o rojo. El recuadro de selección se dibuja en `Overlay`.
- `Sfx`: el sonido posicional usa `cam.focus`.

## 7. Rendimiento (móvil)
- Renderizador `gl_compatibility`, que funciona en todos los Android y en la integración continua con xvfb.
- Mallas y materiales cacheados, sombras solo del sol, `MultiMesh` para la vegetación y sin luces por unidad.
- Objetivo: 60 FPS con 150 unidades en un móvil de gama media.

## 8. Verificación
- `godot --headless --editor --quit`: importa y comprueba la sintaxis.
- `godot --headless -- --autotest`: partida IA contra IA acelerada. Tiene que acabar con `AUTOTEST OK` y sin `SCRIPT ERROR` ni `Invalid ...`. Las vistas 3D también se crean en headless, así que también se prueban.
- `xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -- --screenshot=/ruta/captura.png`: genera capturas para revisarlas visualmente.
