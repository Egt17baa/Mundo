shader_type spatial;
render_mode fog_disabled;

uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform bool fog_on = false;
uniform vec2 map_size_m = vec2(200.0, 200.0);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
// Agua del mar más allá del anillo de colinas: color con ondas suaves y brillo.

void fragment() {
	vec2 p = UV * 400.0;
	float w = sin(p.x * 1.3 + TIME * 0.8) * cos(p.y * 1.1 - TIME * 0.6) + sin((p.x + p.y) * 0.7 + TIME * 0.5);
	vec3 deep = vec3(0.005, 0.04, 0.12);
	vec3 shallow = vec3(0.02, 0.12, 0.22);
	vec3 c = mix(deep, shallow, 0.5 + 0.25 * w);
	if (fog_on) {
		float f = texture(fog_tex, clamp(wpos.xz / map_size_m, vec2(0.0), vec2(1.0))).a;
		c = mix(c, vec3(0.0), f);
	}
	ALBEDO = c;
	ROUGHNESS = 0.12;
	METALLIC = 0.2;
	SPECULAR = 0.8;
	ALPHA = 0.88;
}
