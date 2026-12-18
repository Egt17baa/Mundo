shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Partícula suave aditiva (fuego, chispas, destellos): siempre mira a la cámara, disco con borde difuminado y color de la partícula.
// Las partículas aún sin nacer llegan en negro puro: se descartan.

void vertex() {
	mat4 w = mat4(
		normalize(INV_VIEW_MATRIX[0]) * length(MODEL_MATRIX[0]),
		normalize(INV_VIEW_MATRIX[1]) * length(MODEL_MATRIX[1]),
		normalize(INV_VIEW_MATRIX[2]) * length(MODEL_MATRIX[2]),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * w;
}

void fragment() {
	if (COLOR.r + COLOR.g + COLOR.b < 0.03) {
		discard;
	}
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ALPHA = COLOR.a * smoothstep(1.0, 0.2, d);
}
