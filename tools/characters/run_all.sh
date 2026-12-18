#!/bin/bash
# Regenera los personajes MakeHuman (GLB + atlas) en assets/characters/mh/.
# Requisitos (solo herramientas de generacion, no van en el juego):
#  - Blender 4.2 LTS (BLENDER=/ruta/blender) con el add-on MPFB 2.0.18 instalado:
#      blender --command extension install-file -r user_default --enable add-on-mpfb-v2.0.18.zip
#  - Packs MakeHuman CC0 descomprimidos en ~/.config/blender/4.2/extensions/.user/user_default/mpfb/data
#    (makehuman_system_assets, suits02, shirts01, pants01, shoes01, skins02, bodyparts05, dress01, skirts01, equipment01)
#  - Quaternius "Universal Animation Library [Standard]" (CC0): UAL=/ruta/AnimationLibrary_Godot_Standard.glb
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${OUT:-$HERE/../../assets/characters/mh}"
BLENDER="${BLENDER:-blender}"
mkdir -p "$OUT"
for p in civil_m civil_f guerrero_antiguo soldado_medieval religioso; do
  "$BLENDER" -b --python "$HERE/build_character.py" -- $p "$OUT"
done
"$BLENDER" -b --python "$HERE/build_character.py" -- soldado_moderno "$OUT" --ual "$UAL" --anims
