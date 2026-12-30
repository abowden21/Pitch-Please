shader_type spatial;

varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float patch(vec2 tile) {
	return fract(sin(dot(tile, vec2(17.21, 92.83))) * 4375.51);
}

void fragment() {
	vec2 p = ground_position;
	// Broad triangular color planes and a winding trail through the grass.
	vec2 tile = mat2(vec2(0.73, 0.33), vec2(-0.18, 0.87)) * p;
	vec2 local = fract(tile);
	float tint = patch(floor(tile) + step(1.0, local.x + local.y) * vec2(0.27, 0.51));
	float roll = 0.5 + 0.25 * sin(p.x * 0.64 + p.y) + 0.25 * sin(p.y * 0.52 - p.x);
	vec3 grass = mix(vec3(0.12, 0.40, 0.092), vec3(0.38, 0.62, 0.10), roll * 0.7 + tint * 0.3);
	vec3 soil = mix(vec3(0.52, 0.33, 0.14), vec3(0.65, 0.46, 0.21), tint);
	float trail = abs(p.x - 0.39 * p.y + 0.53 * sin(p.y)) - 0.82 + max(-p.y, 0.0);
	float clearing = min(length(p) - 3.05, length(p - vec2(4.0)) - 1.85);
	float margin = min(clearing, trail) + (tint - 0.5) * 0.61 + 0.16 * sin(5.0 * p.x + p.y);
	ALBEDO = mix(soil, grass, smoothstep(-0.06, 0.06, margin));
	ROUGHNESS = 1.0;
}
