shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Disco del equipo bajo cada unidad militar: aro fino y relleno tenue. Se ve de lejos y sobre cualquier
// terreno sin gastar luces ni sombras. `sel` (0 o 1) lo hace más grueso y brillante al seleccionar.

uniform vec3 team_col : source_color = vec3(0.2, 0.5, 1.0);
uniform float sel = 0.0;

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float inner = mix(0.74, 0.56, sel);
	float ring = smoothstep(inner, inner + 0.07, d) * smoothstep(1.0, 0.93, d);
	float fill = (1.0 - smoothstep(0.0, 1.0, d)) * mix(0.16, 0.3, sel);
	ALBEDO = mix(team_col, vec3(1.0), sel * 0.25 * ring);
	ALPHA = clamp(ring * mix(0.85, 1.0, sel) + fill, 0.0, 1.0);
}
