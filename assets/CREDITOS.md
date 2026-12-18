# Créditos de los recursos

Todos los recursos de esta carpeta proceden de [Poly Haven](https://polyhaven.com) y se publican bajo
**CC0 1.0 (dominio público)**, comprobado en <https://polyhaven.com/license> ("Our assets are all licensed as CC0").
No exige atribución; se indica por cortesía. Descargados con la API pública (`api.polyhaven.com`, ficheros de
`dl.polyhaven.org`) en JPG de 1K (albedo = `Diffuse`, normal = `nor_gl` y rugosidad = `Rough`; recomprimidos a
calidad 80-82 y la rugosidad en escala de grises). No se han modificado más.

## Texturas PBR (`assets/textures/<nombre>/{albedo,normal,rough}.jpg`)

| Carpeta | Recurso Poly Haven | Autor | Uso |
|---|---|---|---|
| hierba | `leafy_grass` | Charlotte Baglioni | terreno |
| tierra | `brown_mud_dry` | Rob Tuytel | terreno (camino y tierra pisada) |
| roca | `rock_boulder_dry` | Dimitrios Savva (foto), Rico Cilliers (proceso) | terreno y rocas |
| arena | `coast_sand_01` | Rob Tuytel | terreno (orilla) |
| madera | `brown_planks_03` | Rob Tuytel | edificios |
| piedra | `rock_wall_08` | Amal Kumar | edificios |
| ladrillo | `red_brick_03` | Rob Tuytel | edificios |
| estuco | `beige_wall_001` | Dimitrios Savva (foto), Rico Cilliers (proceso) | edificios |
| tejas | `roof_tiles_14` | Rob Tuytel | tejados |
| hormigon | `concrete_wall_008` | Charlotte Baglioni (foto), Dario Barresi (proceso) | edificios modernos |
| metal | `rusty_metal_02` | Rob Tuytel | metal de edificios, unidades y vehículos |
| tela | `denim_fabric` | Rob Tuytel | ropa de las unidades |
| cuero | `brown_leather` | Rob Tuytel | cuero de las unidades |
| corteza | `bark_brown_01` | Rob Tuytel | troncos |

## Cielo (`assets/sky/cielo_nubes_1k.hdr`)

`kloofendal_48d_partly_cloudy_puresky` (HDRI 1K, cielo de día parcialmente nublado, versión solo cielo).
Autores: Greg Zaal (original) y Jarod Guest (edición del cielo). CC0.

## Personajes (`assets/characters/mh/`)

Humanos creados con **MakeHuman** (add-on **MPFB 2.0.18** para Blender 4.2; Blender y MPFB son solo herramientas de
generación, no se distribuyen) a partir de los *asset packs* oficiales de MakeHuman Community
(<https://static.makehumancommunity.org/assets/assetpacks.html>), usando **únicamente packs CC0** (licencia comprobada
en la página de cada pack). En el juego solo se distribuyen la malla y el atlas horneados (un material y un atlas de
1024 px por modelo, sin normal maps). Algunos ficheros de material (`.mhmat`) de los packs llevan una cabecera de texto
«AGPLv3» heredada de MakeHuman; no se distribuyen (solo se usa el atlas de píxeles y la geometría), y los packs se
publican como CC0. Se regenera con `tools/characters/run_all.sh`.

| Pack MakeHuman (CC0) | Autores de los assets usados | Uso |
|---|---|---|
| `makehuman_system_assets` | MakeHuman (proxies, ojos, cejas, pelo, pieles) | cuerpo, ojos, cejas, pelo y pieles de las mujeres |
| `skins02` | toigo, mindfront, rehmanpolanski | pieles masculinas |
| `shirts01` | Elvaerwyn, namuhekam | camisa de aldeano, polo del soldado moderno |
| `pants01` | MargaretToigo (toigo), Cortu | pantalones |
| `shoes01` | MargaretToigo (toigo) | botas del soldado moderno |
| `suits02` | RehmanPolanski (túnica, pantalón, botas y barba vikingas), Donitz (hábito) | soldado medieval, religiosos |
| `bodyparts05` | RehmanPolanski, WDG | barbas |
| `dress01` | WDG (túnica micénica) | guerrero antiguo |
| `skirts01` | MargaretToigo (toigo) | falda de la aldeana |

Los cascos, las armas, las capas y el tabardo del equipo se generan por código (no se usa ningún casco ni arma de MakeHuman).

**Animaciones** (`assets/characters/mh/anims.glb`): clips del *Universal Animation Library [Standard]* de
**Quaternius** ([quaternius.com](https://quaternius.com), OpenGameArt), **CC0 1.0**, retargeteados al esqueleto de
MPFB (`game_engine`, sin dedos) con `tools/characters/build_character.py`.

## Caballo (`assets/characters/horse.fbx`)

| Fichero | Paquete (OpenGameArt) | Autor | Licencia | Uso |
|---|---|---|---|---|
| `horse.fbx` | [LowPoly Animated Farm Animal Pack](https://opengameart.org/content/lowpoly-animated-farm-animal-pack) | Quaternius | CC0 | caballo de la caballería |

## Narración (`assets/voice/*.mp3`)

La voz de Ilen, la cronista, se ha generado con **ElevenLabs** ([elevenlabs.io](https://elevenlabs.io)), voz
«Inmaculada - Composed and Warm» de su biblioteca, modelo `eleven_v4`, con el plan gratuito. Ese plan **exige
atribución y solo permite uso no comercial**: si el juego se vende, hay que regenerar los audios con un plan de
pago (o quitarlos; sin ellos, el juego usa la voz del sistema). Cada fichero se llama como el identificador de la
diapositiva que narra (`cap<N>_intro_<i>`, `cap<N>_inter<j>_<i>`, `cap<N>_outro_<i>`, `final_<i>`, `v2_tagline`).
