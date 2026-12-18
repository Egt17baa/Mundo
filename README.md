# Mundo de Imperios

Juego de estrategia en tiempo real (RTS) gratuito para **Android** y **PC**: recoge recursos,
construye tu ciudad, avanza de la **Edad de Piedra** a la **Edad Media** y destruye el
Centro Urbano enemigo.

Hecho con [Godot 4.3](https://godotengine.org) (gratis y de código abierto). Los gráficos
se dibujan por código, así que no hace falta ningún recurso de pago.

## Cómo jugar en el móvil (Android)

1. Cada vez que se sube código, GitHub Actions compila el juego automáticamente.
2. En el móvil, abre la página **Releases** del repositorio → **«Última versión»** y descarga
   `MundoDeImperios.apk`.
3. Ábrelo y permite «instalar apps de origen desconocido» cuando Android lo pida.

En PC: descarga `MundoDeImperios-Windows.zip` o `MundoDeImperios-Linux.zip` desde la misma página.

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

## Contenido del prototipo (v0.1)

- **8 épocas**: Piedra → Bronce → Hierro → Media → Pólvora → Industrial → Moderna → Atómica.
  Se avanza desde el Centro Urbano.
  En el menú eliges la **época en la que quieres jugar** y si se puede avanzar o te quedas en ella.
- **4 recursos**: comida (bayas y granjas), madera (árboles), piedra y oro.
- **33 unidades**: desde garroteros, honderos y catapultas hasta arcabuceros, cañones, fusileros,
  ametralladoras, tanques, bazucas y lanzamisiles. Los menús solo muestran las de la época actual y la anterior.
- Religiosos del **Templo** en cada época: Chamán, Sacerdote, Profeta, Monje, Predicador, Misionero,
  Capellán y Guía espiritual (curan a los tuyos y convierten enemigos).
- **10 edificios**: Centro Urbano, Casa, Granja, Almacén, Cuartel, Templo, Torre, Establo, Taller de Asedio y Fábrica (tanques).
  Los edificios cambian de aspecto con la época (piedra, estuco, ladrillo, hormigón).
- **Ventajas entre tipos**: lanceros > caballería > tiradores > infantería; la catapulta destroza edificios.
- **IA enemiga** con 3 dificultades: gestiona su economía, avanza de época, se defiende y ataca en oleadas.
- **Niebla de guerra**: el mapa empieza oculto; tus unidades y edificios revelan lo que les rodea.
  Las zonas exploradas quedan oscurecidas y en ellas no ves las tropas enemigas.
- **Sonido y música** generados por código (sin archivos de audio), **distintos en cada época**:
  música tribal, de lira, de arpa, medieval, de clave, de banda militar, de tambores y horns, y electrónica;
  armas que suenan según su época (garrote, bronce, acero, mosquete, fusil, ametralladora, tanque, misil...)
  y una fanfarria propia al avanzar de época. Se pueden desactivar desde la pausa.
- Personas animadas (caminan, trabajan y atacan) con ropa, armaduras y cascos que cambian con cada época.
- Minimapa, punto de reunión, cola de entrenamiento y pantalla de victoria o derrota.

## Estructura

```
project.godot          Configuración (horizontal, táctil, renderizador compatible con móviles)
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
scripts/view/          Presentación 3D: terreno, modelos, overlay de barras de vida (ver docs/ARQUITECTURA.md)
scripts/sfx.gd         Efectos de sonido y música sintetizados
.github/workflows/build.yml   Prueba automática y exportación a Android, Windows y Linux
```

Para editarlo en tu ordenador: instala Godot 4.3 y abre `project.godot`.
`godot --headless -- --autotest` juega una partida IA contra IA acelerada para comprobar que todo funciona.

## Próximos pasos posibles

Héroes, aviones y barcos,
mejoras tecnológicas, murallas, mapas con agua y barcos, guardar partida y multijugador.
