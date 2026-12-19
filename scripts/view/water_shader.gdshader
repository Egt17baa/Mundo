shader_type spatial;
render_mode fog_disabled, cull_back;
// Agua: normales animadas (mapa de normales procedural a dos escalas + ondas), color por profundidad, fresnel con
// el cielo (reflejo del entorno + degradado del cielo actual), brillo del sol y espuma en la orilla.
// `shore_tex` guarda la altura del terreno cerca de la costa (R8: -8 m a +2 m) para saber la profundidad.
#include "res://scripts/view/fog_common.gdshaderinc"
#include "res://scripts/view/weather_common.gdshaderinc"

uniform sampler2D shore_tex : filter_linear, repeat_disable;
uniform sampler2D wave_nrm : filter_linear_mipmap, repeat_enable;
uniform vec2 shore_origin = vec2(-60.0, -60.0);
uniform vec2 shore_size = vec2(320.0, 320.0);
uniform float water_y = -1.4;
uniform vec3 sky_top : source_color = vec3(0.30, 0.52, 0.86);
uniform vec3 sky_horizon : source_color = vec3(0.78, 0.84, 0.92);
uniform float sun_k = 1.0;        // 0 = sin sol (noche, nublado), 1 = día
uniform int quality = 2;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 wave_normal(vec2 p, float t) {
	vec2 w = g_wind * 0.5 + vec2(0.35, 0.15);
	vec3 a = texture(wave_nrm, p * 0.045 + w * t * 0.05).xyz * 2.0 - 1.0;
	vec3 b = texture(wave_nrm, p * 0.13 - w.yx * t * 0.07 + 0.37).xyz * 2.0 - 1.0;
	vec2 g = a.xy * 0.55 + b.xy * 0.45;
	if (quality > 0) {
		vec3 c = texture(wave_nrm, p * 0.5 + w * t * 0.12 + 0.71).xyz * 2.0 - 1.0;
		g += c.xy * (0.2 + 0.25 * g_wet);   // la lluvia riza la superficie
	}
	g *= 0.55 + 0.35 * length(g_wind) + 0.2 * g_wet;
	// Ondulaciones largas.
	g += vec2(0.9, 0.35) * cos(dot(p, vec2(0.9, 0.35)) * 0.45 + t * 0.7) * 0.04;
	g += vec2(-0.4, 0.8) * cos(dot(p, vec2(-0.4, 0.8)) * 0.7 - t * 0.9) * 0.03;
	return normalize(vec3(-g.x, 1.0, -g.y));
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 wn = wave_normal(p, TIME);
	vec3 vn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float ndv = clamp(dot(vn, normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 4.0);

	// Profundidad a partir del mapa de la costa (fuera del mapa: profundo).
	vec2 suv = (p - shore_origin) / shore_size;
	float h = mix(-8.0, 2.0, texture(shore_tex, clamp(suv, vec2(0.0), vec2(1.0))).r);
	float depth = water_y - h;
	float d01 = clamp(depth / 5.0, 0.0, 1.0);
	vec3 shallow = vec3(0.1, 0.3, 0.3);
	vec3 deep = vec3(0.012, 0.07, 0.13);
	vec3 col = mix(shallow, deep, smoothstep(0.0, 1.0, sqrt(d01)));
	// Fondo arenoso visible en los bajíos.
	col = mix(col, vec3(0.28, 0.27, 0.2), (1.0 - smoothstep(0.0, 0.9, depth)) * 0.55);

	// Cielo reflejado (degradado del cielo actual; el reflejo del entorno se suma por la especular).
	vec3 sky = mix(sky_horizon, sky_top, 0.3 + 0.4 * ndv);
	col = mix(col, sky * 0.55, fres * 0.7);

	// Espuma: banda en la orilla con ondulación animada y borde roto por ruido.
	float n = wx_noise(p * 1.1 + vec2(TIME * 0.2, 0.0));
	float n2 = wx_noise(p * 3.7 - vec2(0.0, TIME * 0.35));
	float band = smoothstep(0.5 + n * 0.3, 0.0, depth);   // solo en la orilla: el vado (0,6 m) no es espuma
	float ripple = 0.5 + 0.5 * sin(depth * 12.0 - TIME * 1.5 + n * 6.0);
	float foam = clamp(band * ripple * 1.2, 0.0, 1.0);
	foam *= smoothstep(0.25, 0.6, n2 + band * 0.4);
	// Crestas de espuma con viento fuerte o lluvia.
	float crest = smoothstep(0.82, 1.0, wx_noise(p * 0.6 + TIME * 0.3) * (0.7 + length(g_wind) * 0.3 + g_wet * 0.4)) * 0.35;
	foam = clamp(foam + crest * smoothstep(0.0, 2.0, depth), 0.0, 1.0);
	col = mix(col, vec3(0.9, 0.94, 0.94) * (1.0 - 0.3 * g_night), foam);
	col *= wx_cloud_shade(p, TIME) * 0.5 + 0.5;
	col = fog_apply(col, wpos);
	float unex = fog_unexplored(fog_value(p));   // zona sin explorar: agua negra y mate, sin brillos ni transparencia

	float fa = wx_fog_amount(length(VERTEX));
	ALBEDO = col * (1.0 - fa);
	EMISSION = g_fog.rgb * fa;
	NORMAL = vn;
	ROUGHNESS = mix(mix(0.06, 0.2, clamp(g_wet + 1.0 - sun_k, 0.0, 1.0)) + foam * 0.7, 1.0, unex);
	METALLIC = 0.0;
	SPECULAR = 0.55 * (1.0 - unex);
	ALPHA = clamp(mix(0.5, 0.95, sqrt(d01)) + fres * 0.25 + foam * 0.6 + fa * 0.5 + unex, 0.0, 1.0);
}
