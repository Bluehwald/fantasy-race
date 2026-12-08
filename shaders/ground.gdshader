shader_type spatial;
// World-space checker so you can feel your speed.
uniform vec3 color_a : source_color = vec3(0.36, 0.62, 0.26);
uniform vec3 color_b : source_color = vec3(0.29, 0.52, 0.21);
uniform vec3 side_color : source_color = vec3(0.45, 0.33, 0.22);
uniform float tile = 4.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 c = floor(wpos.xz / tile);
	float chk = mod(c.x + c.y, 2.0);
	vec3 top = mix(color_a, color_b, chk);
	// subtle edge lines
	vec2 f = fract(wpos.xz / tile);
	float line = step(0.97, max(f.x, f.y));
	top *= 1.0 - line * 0.12;
	float up = smoothstep(0.6, 0.9, wnorm.y);
	vec3 side = side_color * (0.85 + 0.15 * step(0.5, fract(wpos.y * 0.5)));
	ALBEDO = mix(side, top, up);
	ROUGHNESS = 0.9;
}
