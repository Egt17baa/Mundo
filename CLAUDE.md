# Mundo de Imperios — instrucciones para Claude

Juego de estrategia de imperios para Android (Kotlin, Jetpack Compose). Arquitectura técnica: `docs/ARQUITECTURA.md`.

## Equipo de agentes

La sesión principal es el **director**: Opus 5.5, esfuerzo `high` (fijado en `.claude/settings.json`; no lo cambies).

| Agente | Modelo / esfuerzo | Cuándo |
|---|---|---|
| director (sesión principal) | opus 5.5 / high | Diseño, decisiones de arquitectura, especificar tareas, integrar, commits. |
| `explorador` | haiku / low | Localizar código cuando haría falta abrir más de 3 ficheros. |
| `implementador` | sonnet / medium | Tareas de código bien especificadas (1 módulo, criterios claros). |
| `verificador` | haiku / low | Compilar, tests y lint; devuelve solo los fallos. |
| `revisor` | opus / high | Revisión del diff antes de cada commit con cambios en `:core:*`. |

### Reglas de delegación (ahorro de tokens)
- El director hace él mismo los cambios pequeños (< ~40 líneas, 1-2 ficheros): delegar cuesta más que hacerlo.
- Delega en `implementador` tareas medianas o grandes, con especificación cerrada: ficheros, firmas públicas, criterios de aceptación y tests esperados. Tareas independientes, en paralelo en un solo mensaje.
- Nunca leas logs completos de Gradle en la sesión principal: usa `verificador`.
- No vuelvas a leer ficheros que ya están en contexto ni re-derives decisiones ya tomadas en este documento.
- `revisor` solo al cerrar un bloque de trabajo, no tras cada edición.
- Las decisiones de diseño del juego que no estén en `docs/` se preguntan al usuario; no se inventan.

### Flujo por funcionalidad
1. Director: especifica (y actualiza `docs/` si cambia la arquitectura).
2. `implementador` (TDD en `:core:engine`).
3. `verificador` → si falla, vuelve al paso 2 con el error exacto.
4. `revisor` → corregir hallazgos.
5. Director: commit en la rama de trabajo.

## Comandos

```bash
./gradlew :core:engine:test          # lógica del juego, JVM puro (funciona sin SDK de Android)
./gradlew test                       # todos los tests unitarios (requiere SDK de Android)
./gradlew lint ktlintCheck detekt    # calidad (requiere SDK de Android)
./gradlew assembleDebug              # APK (requiere SDK de Android)
```

En la nube no hay SDK de Android: allí solo es verificable `:core:engine`. Dilo explícitamente al informar; no des por pasado lo que no se ejecutó.

## Reglas de código
- Kotlin, idioma del código en inglés; documentación y mensajes al usuario en español.
- `:core:engine` es Kotlin puro y determinista (ver ARQUITECTURA.md §3). Todo lo nuevo ahí lleva test.
- Sin secretos en el repo (`local.properties`, `google-services.json`, keystores están en `.gitignore`).
- No desactivar ni saltar tests para obtener verde.
