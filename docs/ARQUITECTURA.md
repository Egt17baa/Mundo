# Arquitectura técnica — Mundo de Imperios

Estado: propuesta inicial. Las mecánicas concretas del juego (recursos, unidades, mapa, victoria) están pendientes de definir con el usuario; esta arquitectura no las presupone.

## 1. Principios
1. **Simulación separada de la presentación.** Toda la lógica del juego vive en un módulo Kotlin puro, testeable en JVM sin emulador.
2. **Determinismo.** `estado + comando + semilla ⇒ nuevo estado`, siempre igual. Permite tests reproducibles, repeticiones, guardado compacto y, en el futuro, multijugador por intercambio de comandos.
3. **Flujo de datos unidireccional (UDF).** La UI envía intenciones; el ViewModel las traduce a comandos; el motor devuelve un estado nuevo e inmutable; la UI lo pinta.
4. **Módulos pequeños** para compilar rápido y mantener el contexto de cada tarea acotado (también reduce tokens).

## 2. Módulos

```
:app                 Punto de entrada, navegación, inyección de dependencias (Hilt)
:feature:map         Pantalla de mapa (Compose + Canvas)
:feature:empire      Gestión del imperio (economía, edificios, investigación)
:feature:menu        Menú, partidas guardadas, ajustes
:core:ui             Tema, componentes Compose comunes
:core:data           Persistencia (Room / DataStore), repositorios, serialización de partidas
:core:engine         Simulación del juego — Kotlin/JVM puro
```

Dependencias permitidas (nada más):

```
:app → :feature:* , :core:*
:feature:* → :core:ui, :core:data, :core:engine
:core:data → :core:engine
:core:ui → (nada interno)
:core:engine → (nada; solo stdlib de Kotlin y kotlinx.serialization)
```

Un `:feature` nunca depende de otro `:feature`.

## 3. `:core:engine`
- Plugin `kotlin("jvm")`, no `com.android.library`. Prohibido `android.*`.
- `GameState`: `data class` inmutable, serializable (kotlinx.serialization).
- `Command`: `sealed interface` con todas las acciones del jugador y de la IA.
- `GameEngine.apply(state, command): Result` y `GameEngine.tick(state): GameState`. Funciones puras.
- Aleatoriedad solo mediante un PRNG con semilla guardado dentro de `GameState`.
- Sin reloj del sistema: el tiempo del juego es el número de tick.
- Colecciones cuyo orden afecta al resultado: `List` o `LinkedHashMap`/`sortedMap`, nunca iteración sobre `HashMap`/`HashSet`.
- IA de rivales como `fun decide(state, playerId): List<Command>`, dentro del motor.
- Tests: JUnit 5 + kotest assertions; tests de propiedad para invariantes (recursos ≥ 0, etc.) y un test de determinismo (misma semilla y comandos ⇒ mismo estado).

## 4. Capa Android
- Compose + Material 3. El mapa se dibuja con `Canvas`; nada de vistas XML.
- ViewModel por pantalla: expone `StateFlow<UiState>`, recibe `onIntent(Intent)`.
- El bucle de juego corre en un `GameSession` (ámbito de la partida) sobre `Dispatchers.Default`; la UI solo observa.
- Guardado: se serializa `GameState` (o semilla + lista de comandos) en Room.

## 5. Herramientas
- Gradle con version catalog (`gradle/libs.versions.toml`) y convention plugins en `build-logic/` para no repetir configuración.
- Calidad: Android Lint, ktlint, detekt.
- CI (GitHub Actions): `:core:engine:test` en cada push; `test lint assembleDebug` con SDK de Android.

## 6. Pendiente de decidir (con el usuario)
- Tipo de partida: por turnos o tiempo real con ticks.
- Mapa: casillas cuadradas, hexagonales o regiones.
- Recursos, unidades, tecnologías y condiciones de victoria.
- Un jugador contra IA, o multijugador.
