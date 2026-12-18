# Mundo de Imperios — instrucciones para Claude

RTS en 3D hecho con Godot 4.3 (GDScript) para Android y PC. Arquitectura: `docs/ARQUITECTURA.md`. Historia y campaña: `docs/HISTORIA.md`. Contenido y controles: `README.md`. Balance: `scripts/data.gd`.

El usuario ha delegado el diseño del juego: decide tú las mecánicas nuevas, con coherencia con lo que ya hay. Prioridades: 3D bonito, buena jugabilidad en el móvil y cero errores.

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

### Flujo por funcionalidad
1. Director: especifica (y actualiza `docs/` si cambia la arquitectura).
2. `implementador` (TDD en `:core:engine`).
3. `verificador` → si falla, vuelve al paso 2 con el error exacto.
4. `revisor` → corregir hallazgos.
5. Director: commit en la rama de trabajo.

## Comandos

```bash
godot --headless --editor --quit > /tmp/import.log 2>&1        # importar y comprobar la sintaxis
timeout 600 godot --headless -- --autotest > /tmp/auto.log 2>&1  # partida IA contra IA (unos 4 min)
grep -E "SCRIPT ERROR|Parse Error|Failed to load|Invalid (call|get|set)" /tmp/*.log; grep "AUTOTEST OK" /tmp/auto.log
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -- --screenshot=/tmp/shot.png   # capturas
```

En la nube, Godot no viene instalado: descarga `Godot_v4.3-stable_linux.x86_64.zip` de las releases de GitHub de godotengine en `$HOME/godot` y enlázalo en `/usr/local/bin/godot`. Revisa las capturas (Read sobre el PNG) tras cada cambio visual.

## Reglas de código
- GDScript tipado cuando sea posible; los comentarios, los textos del juego y la documentación, en español (como el código existente).
- La simulación (`world`, `unit`, `building`, `ai`, `data`) no depende de la presentación (`scripts/view/`, cámara, HUD). La vista lee el estado y nunca lo modifica.
- Todo lo nuevo debe funcionar en el autotest headless. Mantén `README.md` al día cuando cambie el contenido o los controles.
- `android/debug.keystore` es una clave de depuración intencionada (ver README); no añadas claves reales.
- No desactivar ni saltar tests para obtener verde.
