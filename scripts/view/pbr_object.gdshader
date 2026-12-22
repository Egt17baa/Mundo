shader_type spatial;
render_mode fog_disabled;   // la neblina es propia (wx_fog_amount): empieza más allá del mapa
// Material PBR de edificios, unidades y recursos. Las mallas llevan color por vértice (el color "de diseño":
// paleta de la época, tinte del equipo) y, en UV, el material real: UV.x = capa de la textura + 1 (0 = ninguna),
// UV.y = densidad de teselas por metro. UV2.x = peso del viento (follaje; -1 = luminoso), UV2.y = factor de metálico. La textura se proyecta en triplanar
// sobre el espacio del objeto, así que no hace falta desenvolver UV. El albedo es: color de vértice x detalle
// de la textura normalizado a su media (los colores y el tinte del equipo se conservan).
// Calidad: 0 (Baja) solo color por vértice con un detalle barato; 1 (Media) una lectura de textura por la cara
// dominante, sin normales; 2 (Alta) triplanar completo con normales y rugosidad.
#include "res://scripts/view/weather_common.gdshaderinc"

uniform sampler2DArray tex_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // albedo
uniform sampler2DArray tex_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_rgh : filter_linear_mipmap, repeat_enable;
// Color medio lineal de cada textura (calculado de los albedo de assets/textures; si se cambian, recalcular).
const vec3 LAYER_AVG[11] = vec3[](
	vec3(0.1500, 0.1301, 0.1022),
	vec3(0.0823, 0.0685, 0.0545),
	vec3(0.1441, 0.0865, 0.0704),
	vec3(0.3419, 0.2623, 0.1878),
	vec3(0.1046, 0.0762, 0.0437),
	vec3(0.2623, 0.2346, 0.1590),
	vec3(0.4072, 0.2747, 0.0999),
	vec3(0.0762, 0.1651, 0.2705),
	vec3(0.0802, 0.0262, 0.0052),
	vec3(0.1746, 0.1119, 0.0369),
	vec3(0.3813, 0.3231, 0.2582)
);
uniform float rough_mul = 1.0;
uniform int quality = 2;
uniform bool use_tex = true;

// Por capa: x = tesela por metro, y = croma que se conserva de la textura, z = fuerza de la normal, w = metálico.
const vec4 CFG[11] = vec4[](
	vec4(0.8, 0.35, 1.0, 0.0),   // 0 madera
	vec4(0.5, 0.45, 1.2, 0.0),   // 1 piedra
	vec4(0.8, 0.75, 1.2, 0.0),   // 2 ladrillo
	vec4(0.4, 0.2, 0.8, 0.0),    // 3 estuco
	vec4(0.8, 0.5, 1.2, 0.0),    // 4 tejas
	vec4(0.45, 0.2, 0.8, 0.0),   // 5 hormigón
	vec4(0.7, 0.0, 0.7, 0.75),   // 6 metal
	vec4(1.0, 0.0, 0.8, 0.0),    // 7 tela
	vec4(1.0, 0.1, 0.7, 0.0),    // 8 cuero
	vec4(0.6, 0.35, 1.3, 0.0),   // 9 corteza
	vec4(0.4, 0.5, 1.4, 0.0)     // 10 roca
);

varying vec3 opos;
varying vec3 onrm;
varying vec3 wpos;
varying flat float vid;
varying float vdens;
varying float metal_mul;
varying float glow;      // 1 en las piezas luminosas (UV2.x = -1)
varying float cshade;   // sombra de las nubes en el origen del objeto (constante por objeto)

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	vid = UV.x - 1.0;
	vdens = UV.y;
	metal_mul = UV2.y;
	glow = step(UV2.x, -0.5);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cshade = wx_cloud_shade(MODEL_MATRIX[3].xz, TIME);
	if (UV2.x > 0.0) {
		float h = max(VERTEX.y - 1.2, 0.0);
		vec3 off = wx_wind(MODEL_MATRIX[3].xyz, h * UV2.x, TIME);
		VERTEX += (inverse(mat3(MODEL_MATRIX)) * off) * 0.045;
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = 0.85;
	float metal = 0.0;
	vec3 n = normalize(onrm);
	int id = int(vid + 0.5);
	if (use_tex && vid > -0.5) {
		vec4 cfg = CFG[id];
		metal = cfg.w;
		if (quality == 0) {
			// Baja: sin lecturas de textura, solo un detalle barato por celdas.
			float g = 0.9 + 0.2 * fract(sin(dot(floor(opos * cfg.x * vdens * 2.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			c *= g;
			rough = 0.8;
		} else {
			float sc = cfg.x * vdens;
			vec3 p = opos * sc;
			vec3 w = pow(abs(n), vec3(6.0));
			w /= (w.x + w.y + w.z);
			float fl = float(id);
			vec4 a;
			vec3 nrm_obj = n;
			if (quality > 1) {
				vec4 ax = texture(tex_alb, vec3(p.zy, fl));
				vec4 ay = texture(tex_alb, vec3(p.xz, fl));
				vec4 az = texture(tex_alb, vec3(p.xy, fl));
				a = ax * w.x + ay * w.y + az * w.z;
				a.a = texture(tex_rgh, vec3(p.zy, fl)).r * w.x + texture(tex_rgh, vec3(p.xz, fl)).r * w.y + texture(tex_rgh, vec3(p.xy, fl)).r * w.z;
				vec3 tx = texture(tex_nrm, vec3(p.zy, fl)).xyz * 2.0 - 1.0;
				vec3 ty = texture(tex_nrm, vec3(p.xz, fl)).xyz * 2.0 - 1.0;
				vec3 tz = texture(tex_nrm, vec3(p.xy, fl)).xyz * 2.0 - 1.0;
				tx.xy *= cfg.z; ty.xy *= cfg.z; tz.xy *= cfg.z;
				tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
				ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
				tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
				nrm_obj = normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
				NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nrm_obj, 0.0)).xyz);
			} else {
				// Media: una sola lectura por la cara dominante (la selección es aritmética, sin ramas de textura).
				vec2 uvp = (w.y > w.x && w.y > w.z) ? p.xz : ((w.x > w.z) ? p.zy : p.xy);
				a = texture(tex_alb, vec3(uvp, fl));
				a.a = 0.8;
			}
			vec3 avg = LAYER_AVG[id];
			float lum_t = dot(a.rgb, vec3(0.2126, 0.7152, 0.0722));
			float lum_a = dot(avg, vec3(0.2126, 0.7152, 0.0722));
			vec3 d = mix(vec3(lum_t / lum_a), a.rgb / max(avg, vec3(0.01)), cfg.y);
			c *= clamp(d, vec3(0.3), vec3(2.2));
			rough = clamp(a.a * rough_mul, 0.15, 1.0);
		}
	}
	// Lluvia: más oscuro y brillante.
	c *= 1.0 - 0.28 * g_wet;
	rough = mix(rough, 0.42, g_wet * 0.55);
	c *= cshade;
	float fa = wx_fog_amount(length(VERTEX));
	ALBEDO = c * (1.0 - fa);
	EMISSION = g_fog.rgb * fa + c * glow * (0.9 + 1.4 * g_night) * (1.0 - fa);
	ROUGHNESS = rough;
	METALLIC = metal * metal_mul * (1.0 - g_wet * 0.2);
	SPECULAR = 0.4 - 0.12 * g_wet;
}
