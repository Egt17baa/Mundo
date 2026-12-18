shader_type spatial;
// Material de las personas (personajes con esqueleto). Un ShaderMaterial compartido por modelo y época.
// COLOR.a = 1: píxel del atlas del personaje (con tinte de época);
// COLOR.a < 0.75: color plano del vértice (casco, capa del equipo, arma); un valor intermedio marca metal.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint = vec3(1.0);
uniform float saturation = 1.0;
uniform float rough = 0.82;

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	tex = mix(vec3(l), tex, saturation) * tint;
	float flat_k = 1.0 - step(0.75, COLOR.a);
	float metal = flat_k * clamp(COLOR.a * 1.4, 0.0, 1.0);
	ALBEDO = mix(tex, COLOR.rgb, flat_k);
	METALLIC = metal;
	ROUGHNESS = mix(rough, 0.45, metal);
}
