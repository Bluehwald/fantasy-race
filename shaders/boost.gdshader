shader_type spatial;
// Scrolling chevrons for boost pads. Arrows point along local -Z (or local +Y for wall pads).
uniform vec3 base_color : source_color = vec3(1.0, 0.45, 0.05);
uniform vec3 arrow_color : source_color = vec3(1.0, 0.95, 0.4);
uniform float speed = 2.0;
uniform float count = 3.0;

void fragment() {
	vec2 uv = UV;
	float along = uv.y;
	float across = abs(uv.x - 0.5);
	float v = fract(along * count + TIME * speed - across * 1.2);
	float arrow = step(0.55, v) * step(v, 0.85);
	vec3 col = mix(base_color, arrow_color, arrow);
	ALBEDO = col;
	EMISSION = col * (1.2 + 0.6 * arrow);
	ROUGHNESS = 0.4;
}
