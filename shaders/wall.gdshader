shader_type spatial;
uniform vec3 color_a : source_color = vec3(0.50, 0.44, 0.60);
uniform vec3 color_b : source_color = vec3(0.40, 0.35, 0.52);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float b = mod(floor(wpos.y / 1.0) + floor((wpos.x + wpos.z) / 2.0), 2.0);
	ALBEDO = mix(color_a, color_b, b);
	ROUGHNESS = 0.85;
}
