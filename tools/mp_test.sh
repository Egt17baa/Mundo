#!/bin/sh
# Prueba automática del multijugador (ver docs/ARQUITECTURA.md §8b). Lanza un anfitrión que arranca por sí mismo
# el invitado y los intrusos como procesos hijos; todo en 127.0.0.1. Devuelve 0 si imprime AUTOTEST MP OK.
# Con un argumento (2, 3 o 4) prueba esa cantidad de jugadores: tools/mp_test.sh 3
N=${1:-2}
timeout 800 godot --headless -- --autotest-mp=$N > /tmp/mp.log 2>&1
grep -E "SCRIPT ERROR|Parse Error|Failed to load|Invalid (call|get|set)" /tmp/mp.log && exit 1
grep "AUTOTEST MP" /tmp/mp.log
grep -q "AUTOTEST MP OK" /tmp/mp.log
