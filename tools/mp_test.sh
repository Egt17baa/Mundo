#!/bin/sh
# Prueba automática del multijugador (ver docs/ARQUITECTURA.md §8b). Lanza un anfitrión que arranca por sí mismo
# el invitado y los intrusos como procesos hijos; todo en 127.0.0.1. Devuelve 0 si imprime AUTOTEST MP OK.
# Con un argumento (2, 3 o 4) prueba esa cantidad de jugadores: tools/mp_test.sh 3
# Opcional: MP_LOG=ruta del registro y MP_PORT=puerto UDP (para no chocar con otras pruebas a la vez).
N=${1:-2}
LOG=${MP_LOG:-/tmp/mp.log}
timeout 800 godot --headless -- --autotest-mp=$N ${MP_PORT:+--port=$MP_PORT} > "$LOG" 2>&1
grep -E "SCRIPT ERROR|Parse Error|Failed to load|Invalid (call|get|set)" "$LOG" && exit 1
grep "AUTOTEST MP" "$LOG"
grep -q "AUTOTEST MP OK" "$LOG"
