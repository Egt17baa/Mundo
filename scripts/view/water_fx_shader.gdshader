shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Efectos baratos sobre el agua (un quad plano en XZ, UV 0-1): 0 = ondas al vadear, 1 = estela de un barco
// (v=1 en la proa del quad, v=0 en la cola), 2 = mancha de un banco de peces con burbujas.
#include "res://scripts/view/weather_common.gdshaderinc"

uniform int mode = 0;

float ring(float d, float r, float w) {
	return smoothstep(w, 0.0, abs(d - r)) * (1.0 - r);
}

void fragment() {
	vec3 col = vec3(0.92, 0.96, 0.97) * (1.0 - 0.55 * g_night);
	float a = 0.0;
	vec2 c = UV - vec2(0.5);
	if (mode == 0) {
		float d = length(c) * 2.0;
		float r1 = fract(TIME * 0.6);
		float r2 = fract(TIME * 0.6 + 0.5);
		a = (ring(d, r1, 0.12) + ring(d, r2, 0.12)) * 0.5 * smoothstep(1.0, 0.85, d);
	} else if (mode == 1) {
		float along = 1.0 - UV.y;
		float x = c.x * 2.0;
		float arm = abs(abs(x) - (0.12 + along * 0.85));
		float arms = smoothstep(0.1 + 0.06 * along, 0.0, arm) * (1.0 - along);
		float core = smoothstep(0.32 * (1.0 - along) + 0.04, 0.0, abs(x)) * pow(1.0 - along, 1.4);
		float n = wx_noise(vec2(x * 5.0, along * 14.0 - TIME * 2.2));
		a = clamp(arms * 0.75 + core * 0.8, 0.0, 1.0) * smoothstep(0.25, 0.6, n + 0.3);
		a *= smoothstep(0.0, 0.06, along) * 0.85;
	} else {
		float d = length(c) * 2.0;
		float blob = smoothstep(1.0, 0.25, d);
		vec2 q = UV * 16.0 + vec2(0.0, -TIME * 0.7);
		float cell = wx_noise(q);
		float bub = smoothstep(0.9, 0.96, cell) * blob;
		float rr = fract(TIME * 0.35);
		float rg = ring(d, rr * 0.8, 0.06) * 0.3;
		col = mix(vec3(0.02, 0.1, 0.14), vec3(0.9, 0.97, 1.0), clamp(bub + rg, 0.0, 1.0));
		a = blob * 0.3 + bub * 0.7 + rg * 0.5;
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
